extends RefCounted
# Deterministic fixed-step lightweight dynamics; positions are metres, angles radians.
# No touch or UI dependencies. Two substeps per 60 Hz tick for stability.
const STEP := 1.0/120.0
const G := 9.81
const GLASS_RADIUS := 0.43
const GLASS_BOTTOM := 0.10
const GLASS_RIM := 1.30
# v5: filled closer to the rim (was 0.96) so even modest sway starts to spill;
# wild or abrupt tilts knock the glass over (see GLASS_TIP_* below).
const GLASS_FULL_DEPTH := 1.06
const GLASS_TRAY_X := 0.46
const GLASS_TRAY_Y := 0.36
const GLASS_TRAY_RATE := 9.0
const GLASS_RATE_KICK := 0.13
const GLASS_SPRING := 52.0
const GLASS_SLOSH_DAMP := 2.1
const GLASS_OVERFLOW_RATE := 95.0
const GLASS_TIP_SLOSH := 1.10
const GLASS_TIP_TILT := 0.90
const GLASS_TIP_HOLD := 0.24
const GLASS_TIP_DUMP := 130.0
const GLASS_TIP_TIME := 0.32
const PAN_RADIUS := 1.38
const FOOD_RADIUS := 0.66
const MAX_TOWER := 14
const PERSON_H := 1.30
const LOG_WAVE_SCALE := 1.06
const GLASS_OBSTACLE_WIDTH := 0.96
const PAN_CATCH_FACTOR := 0.89
const TOWER_WIND_SCALE := 1.06
var kind := ""
var elapsed := 0.0
var accumulator := 0.0
var player := Vector2.ZERO
var player_vel := Vector2.ZERO
var log_roll := 0.0
var log_omega := 0.0
var log_spin := 0.0
var log_heave := 0.0
var log_pitch := 0.0
var wave_phase := 0.0
var danger := 0.0
var water := 100.0
var slosh := Vector2.ZERO
var slosh_vel := Vector2.ZERO
var spill := 0.0
var distance := 0.0
var prev_distance := 0.0
var course: Array[Dictionary] = []
var course_index := 0
var wall_cooldown := 0.0
var forward_speed := 5.1
var tray_angle := Vector2.ZERO
# v5 glass tip-over: 0 upright .. 1 fully overturned. tip_dir uses tilt space
# (x = right, y = back); the glass falls toward the wild tilt / slosh side.
var glass_tipped := false
var glass_tip := 0.0
var glass_tip_dir := Vector2.ZERO
var glass_tip_hold := 0.0
var food := Vector3.ZERO
var food_vel := Vector3.ZERO
var food_angle := 0.0
var food_spin := 0.0
var flip_count := 0
var airborne := false
var armed := true
var cooldown := 0.0
var pan_angle := Vector2.ZERO
var prev_pan_angle := Vector2.ZERO
var pan_offset := Vector2.ZERO
var initial_face := 0
var last_tilt := Vector2.ZERO
var tower_offsets: Array[Vector2] = []
var tower_vels: Array[Vector2] = []
var tower_count := 2
var tower_com := Vector2.ZERO
var fall_timer := 0.0
var terminal := false
var won := false
var terminal_reason := ""
var score := 0.0
var events: Array[String] = []
var rng := RandomNumberGenerator.new()
var finish_visual_time := 0.0

func setup(id: String, seed_value: int) -> void:
	kind = id
	rng.seed = seed_value
	wave_phase = rng.randf_range(-0.25,0.25)
	food = Vector3(0,0.11,0)
	if kind == "glass":
		# Separate staggered obstacles, each crossed once; guaranteed free lane.
		var d := 13.0
		for i in 20:
			var lane := (i+rng.randi_range(0,2))%3
			course.append({"distance":d, "x":float(lane-1)*2.2,"width":GLASS_OBSTACLE_WIDTH,"kind":"bump" if i%4==2 else "crate"})
			d += rng.randf_range(8.8,11.2)
	if kind == "tower":
		tower_offsets = [Vector2.ZERO,Vector2.ZERO]
		tower_vels = [Vector2.ZERO,Vector2.ZERO]
		score = 2.0

func step(dt: float, raw_tilt: Vector2) -> void:
	if terminal: return
	var tilt := raw_tilt.limit_length(1.0) if raw_tilt.is_finite() else Vector2.ZERO
	accumulator += clampf(dt,0,0.1)
	while accumulator >= STEP-0.0000001 and not terminal:
		accumulator = maxf(0.0,accumulator-STEP)
		elapsed += STEP
		match kind:
			"log": tick_log(STEP,tilt)
			"glass": tick_glass(STEP,tilt)
			"pan": tick_pan(STEP,tilt)
			"tower": tick_tower(STEP,tilt)
		last_tilt = tilt

func end_run(success: bool, reason: String) -> void:
	if terminal: return
	terminal = true
	won = success
	terminal_reason = reason
	events.append("success" if success else "collapse" if kind=="tower" else "splash" if kind=="log" else "impact")

func tick_log(dt: float, tilt: Vector2) -> void:
	# Driven rolling cylinder. The top surface moves right when omega > 0.
	# Multiple seeded wave frequencies create long rolls and irregular reversals.
	var difficulty := 1.0+minf(elapsed/35.0,1.0)*0.55
	var target_omega := (sin(elapsed*0.82+wave_phase)*1.40+sin(elapsed*1.83+0.7)*0.65+sin(elapsed*3.2+wave_phase)*0.27)*difficulty
	log_omega += (target_omega-log_omega)*2.1*dt
	log_spin += log_omega*dt
	log_roll = lerpf(log_roll,clampf(log_omega*0.30,-1.0,1.0),1.0-exp(-3.0*dt))
	log_heave = sin(elapsed*2.3+wave_phase)*0.13+sin(elapsed*4.2)*0.035
	log_pitch = sin(elapsed*1.25)*0.07*difficulty
	# v4 sharper, slightly slippery footing: more direct tilt drive and lower foot drag.
	var accel := Vector2(tilt.x*7.0 + player.x*1.15 + log_omega*1.65,tilt.y*5.0+sin(log_pitch)*3.2)
	player_vel += (accel-player_vel*2.7)*dt
	player += player_vel*dt
	danger = clampf(maxf(absf(player.x)/0.86,absf(player.y)/2.45),0,1)
	fall_timer = fall_timer+dt if absf(player.x)>0.86 or absf(player.y)>2.45 else maxf(0,fall_timer-dt*2.0)
	# Bounded edge position keeps fall animation finite.
	player.x = clampf(player.x,-1.15,1.15)
	player.y = clampf(player.y,-2.7,2.7)
	score=elapsed
	if fall_timer>0.14: end_run(false,"fall")

func liquid_height() -> float:
	return GLASS_BOTTOM+GLASS_FULL_DEPTH*water*0.01
func rim_excess() -> float:
	return liquid_height()+GLASS_RADIUS*slosh.length()-GLASS_RIM

func tick_glass(dt: float, tilt: Vector2) -> void:
	var before_vel := player_vel.x
	var prev_tray := tray_angle
	var target_x := tilt.x*3.6
	player_vel.x += (target_x-player_vel.x)*4.6*dt
	player.x += player_vel.x*dt
	wall_cooldown=maxf(0,wall_cooldown-dt)
	if absf(player.x)>2.90:
		player.x=clampf(player.x,-2.90,2.90)
		if wall_cooldown<=0.0 and absf(player_vel.x)>0.35:
			wall_cooldown=0.75
			water=maxf(0.0,water-3.0)
			slosh_vel.x-=signf(player.x)*4.2
			spill=maxf(spill,0.4)
			events.append("bump")
		player_vel.x*=0.2
	var old_speed:=forward_speed
	forward_speed=lerpf(forward_speed,clampf(5.1+tilt.y*1.30,3.5,6.5),1.0-exp(-3.2*dt))
	var longitudinal_accel:=(forward_speed-old_speed)/dt
	prev_distance=distance
	distance+=forward_speed*dt
	# v4: deeper tray tilt so bold input visibly sloshes the water, plus a
	# rate-driven kick (angular velocity) when the phone is flicked or reversed.
	# v5: stronger tilt/rate coupling, livelier slosh and a tighter rim margin.
	tray_angle=tray_angle.lerp(Vector2(-tilt.x*GLASS_TRAY_X,tilt.y*GLASS_TRAY_Y),1.0-exp(-GLASS_TRAY_RATE*dt))
	var tray_rate := (tray_angle-prev_tray)/maxf(dt,0.0001)
	var lateral_accel := (player_vel.x-before_vel)/dt
	var target_slope := Vector2(-tan(tray_angle.x)-lateral_accel/G-clampf(tray_rate.x,-9.0,9.0)*GLASS_RATE_KICK, tan(tray_angle.y)+longitudinal_accel/G+clampf(tray_rate.y,-9.0,9.0)*GLASS_RATE_KICK)
	slosh_vel += ((target_slope-slosh)*GLASS_SPRING-slosh_vel*GLASS_SLOSH_DAMP)*dt
	slosh += slosh_vel*dt
	slosh=slosh.limit_length(2.6)
	while course_index<course.size() and distance>=float(course[course_index].distance):
		var o := course[course_index]
		if absf(player.x-float(o.x)) < float(o.width)*0.5+0.62:
			if o.kind=="crate":
				slosh_vel+=Vector2(-signf(player.x-float(o.x)+0.001)*4.2,3.8)
				water=maxf(0,water-9.0)
				spill=maxf(spill,0.7)
				events.append("impact")
			else:
				slosh_vel.y+=5.2
				events.append("bump")
		course_index+=1
	# v5: a wild or abrupt tilt (large sustained tilt or violent slosh) knocks
	# the glass over. It flips upside down and the water gushes out in one go.
	if glass_tipped:
		glass_tip=minf(1.0,glass_tip+dt/GLASS_TIP_TIME)
		water=maxf(0.0,water-GLASS_TIP_DUMP*dt)
		spill=1.0
		danger=1.0
		score=water
		if water<=0.0 and not terminal: end_run(false,"empty")
		return
	var tilt_mag:=tilt.length()
	if tilt_mag>=GLASS_TIP_TILT: glass_tip_hold+=dt
	else: glass_tip_hold=maxf(0.0,glass_tip_hold-dt*2.0)
	if slosh.length()>=GLASS_TIP_SLOSH or glass_tip_hold>=GLASS_TIP_HOLD:
		glass_tipped=true
		glass_tip=0.0
		glass_tip_hold=0.0
		if tilt_mag>0.18: glass_tip_dir=tilt.normalized()
		elif slosh.length()>0.01: glass_tip_dir=slosh.normalized()
		else: glass_tip_dir=Vector2(1,0)
		events.append("glass_flip")
		spill=1.0
		danger=1.0
		score=water
		return
	var overflow := maxf(0,rim_excess())
	if overflow>0 and water>0:
		var rate := overflow*GLASS_OVERFLOW_RATE
		water=maxf(0.0,water-rate*dt)
		if spill<0.12: events.append("spill")
		spill=maxf(spill,clampf(overflow*3.0,0.1,1.0))
	spill=maxf(0,spill-dt*1.4)
	danger=clampf(rim_excess()/0.26,0,1)
	score=water
	if water<=0.0: end_run(false,"empty")

func tick_pan(dt: float, tilt: Vector2) -> void:
	cooldown=maxf(0,cooldown-dt)
	prev_pan_angle=pan_angle
	# v4: snappier pan, steeper tilt response and a much slicker non-stick surface.
	pan_angle=pan_angle.lerp(Vector2(-tilt.x*0.36,tilt.y*0.40),1.0-exp(-16.0*dt))
	pan_offset=pan_offset.lerp(Vector2(tilt.x,tilt.y)*0.56,1.0-exp(-9.0*dt))
	if tilt.y>-0.23 and not airborne: armed=true
	var rel := Vector2(food.x-pan_offset.x,food.z-pan_offset.y)
	# Food rests on the pan plane, with gravity-driven slide and kinetic friction.
	var surface_y := 0.11+tan(pan_angle.y)*rel.y-tan(pan_angle.x)*rel.x
	if not airborne:
		var slide := Vector2(tan(pan_angle.x),-tan(pan_angle.y))*G*1.30
		var horizontal := Vector2(food_vel.x,food_vel.z)
		if slide.length()>0.28:
			horizontal += slide*dt
		horizontal*=exp(-2.4*dt)
		food_vel.x=horizontal.x
		food_vel.z=horizontal.y
		# Plate friction carries food toward the pan's centre as the pan moves.
		food.x+=food_vel.x*dt
		food.z+=food_vel.z*dt
		food.y=surface_y
		var edge := rel.length()
		danger=clampf(edge/(PAN_RADIUS-FOOD_RADIUS),0,1)
		if edge>PAN_RADIUS-FOOD_RADIUS*0.44:
			end_run(false,"slide")
			return
		# One forward excursion per flip. Holding a tilt cannot repeatedly launch.
		if armed and cooldown<=0 and tilt.y < -0.62 and last_tilt.y>=-0.62:
			armed=false
			airborne=true
			cooldown=0.3
			var speed := 5.6+clampf((-tilt.y-0.62),0.0,0.38)*1.2
			food_vel=Vector3(food_vel.x*0.5+tilt.x*0.25,speed,food_vel.z*0.5+0.055)
			food_spin=PI/(2.0*speed/G) * (1.03+clampf((-tilt.y-0.62),0.0,0.38)*0.18)
			initial_face=posmod(roundi(food_angle/PI),2)
			events.append("flip")
	else:
		food_vel.y-=G*dt
		food+=food_vel*dt
		food_angle+=food_spin*dt
		food_spin*=exp(-0.035*dt)
		rel=Vector2(food.x-pan_offset.x,food.z-pan_offset.y)
		surface_y=0.11+tan(pan_angle.y)*rel.y-tan(pan_angle.x)*rel.x
		if food_vel.y<0.0 and food.y<=surface_y:
			var landed_face := posmod(roundi(food_angle/PI),2)
			var flat := absf(cos(food_angle))>0.86
			if rel.length()<=PAN_RADIUS-FOOD_RADIUS*PAN_CATCH_FACTOR and flat:
				airborne=false
				food.y=surface_y
				food_vel=Vector3.ZERO
				food_angle=roundf(food_angle/PI)*PI
				cooldown=0.16
				if landed_face!=initial_face:
					flip_count+=1
					score=float(flip_count)
					events.append("catch")
				else: events.append("bump")
			else:
				end_run(false,"miss")
		danger=clampf(rel.length()/(PAN_RADIUS-FOOD_RADIUS),0,1)

func tick_tower(dt: float, tilt: Vector2) -> void:
	# Coupled damped pendulum chain: positions are horizontal offsets relative to the layer below.
	# Height increases the wind leverage and instability; 2-axis control acts through the base.
	var difficulty := 1.0+float(tower_count-2)*0.075
	var wind := Vector2(sin(elapsed*1.8+wave_phase)*0.52+sin(elapsed*3.1)*0.14,cos(elapsed*1.22)*0.30)*difficulty*TOWER_WIND_SCALE
	for i in tower_count:
		var lower := tower_offsets[i-1] if i>0 else Vector2.ZERO
		var upper := tower_offsets[i+1] if i<tower_count-1 else tower_offsets[i]
		var local_wind := wind*(1.0+float(i)*0.075)
		var control := tilt*(4.5/(1.0+float(i)*0.10))
		# Gravity destabilises, muscular restoring torque and coupling damp the chain.
		var accel := tower_offsets[i]*(0.65+float(i)*0.11)-tower_offsets[i]*2.4+(lower+upper-2*tower_offsets[i])*4.4+local_wind+control
		tower_vels[i]+=(accel-tower_vels[i]*2.3)*dt
		tower_offsets[i]+=tower_vels[i]*dt
		tower_offsets[i]=tower_offsets[i].limit_length(1.6)
	var cumulative := Vector2.ZERO
	tower_com=Vector2.ZERO
	var stretch := 0.0
	for i in tower_count:
		cumulative+=tower_offsets[i]
		tower_com+=(cumulative-tower_offsets[i]*0.5)/float(tower_count)
		stretch=maxf(stretch,tower_offsets[i].length())
	var support := 0.95
	danger=clampf(maxf(tower_com.length()/support,stretch/0.88),0,1)
	fall_timer=fall_timer+dt if tower_com.length()>support or stretch>0.88 else maxf(0,fall_timer-dt*2.0)
	if fall_timer>0.25:
		end_run(false,"collapse")
		return
	if int(elapsed/3.0)+2>tower_count and tower_count<MAX_TOWER:
		tower_offsets.append(tower_offsets[-1]*0.58)
		tower_vels.append(tower_vels[-1]*0.58)
		tower_count+=1
		events.append("stack")
	score=float(tower_count)

func drain_events() -> Array[String]:
	var result := events.duplicate()
	events.clear()
	return result
