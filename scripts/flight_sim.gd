extends RefCounted
# Coordinates are x (lateral), y (altitude), s (forward metres).
# Each genre has its own dynamics; normalized tilt is the only control.
const STEP:=1.0/120.0
const DURATION:=35.0
const G:=9.81
const BIRD_WIDTH:=23.0
const SPACE_WIDTH:=24.0
const SKY_START:=510.0
const CHUTE_HEIGHT:=112.0
const BIRD_RING_RADIUS:=3.95
# v9 bird feel (Build 17: "gyro reaction feels weak, hard to steer"). At the
# old settings a comfortable partial tilt (t=0.4) reached only ~1.8 m/s sideways
# after 1 s and climbed only ~0.85 m/s after 0.8 s, and banking cost up to half
# the lift. Banking and climbing now answer much faster and keep their energy.
const BIRD_BANK_MAX:=1.05        # was 0.85 rad
const BIRD_PITCH_MAX:=0.58       # was 0.44 rad
const BIRD_BANK_RESPONSE:=8.0    # was 4.8
const BIRD_PITCH_RESPONSE:=6.5   # was 3.8
const BIRD_TURN_G:=1.15          # was 0.95 (banked lift turned sideways)
const BIRD_SIDE_DAMP:=0.80       # was 1.05
const BIRD_VX_CAP:=11.0          # was 9.0
const BIRD_LIFT_SLOPE:=3.4       # was 2.4
const BIRD_LIFT_MAX:=1.9         # was 1.58
const BIRD_VY_DAMP:=0.50         # was 0.55
const BIRD_PITCH_SPEED:=8.0      # was 6.5
const BIRD_BANK_LIFT_LOSS:=0.22  # was cos(bank): banking lost up to ~50% lift
const SKY_RING_RADIUS:=7.15
const ASTEROID_SCALE:=1.06
const LANDING_RADIUS:=14.1
var kind: String
var rng:=RandomNumberGenerator.new()
var phase:=0.0
var elapsed:=0.0
var accumulator:=0.0
var pos:=Vector3.ZERO
var vel:=Vector3.ZERO
var bank:=0.0
var pitch:=0.0
var yaw:=0.0
var speed:=0.0
var drag:=0.0
var lift:=0.0
var wind:=Vector2.ZERO
var flap:=0.0
var wing_phase:=0.0
var danger:=0.0
var edge_timer:=0.0
var cue_timer:=0.0
var chute:=false
var chute_open:=0.0
var landing_target:=Vector2.ZERO
var landing_error:=0.0
var count:=0
var score:=0.0
var reached:=0
var missed:=0
var near_misses:=0
var terminal:=false
var won:=false
var terminal_reason:=""
var last_tilt:=Vector2.ZERO
var course:Array[Dictionary]=[]
var course_index:=0
var events:Array[String]=[]

func setup(id:String,seed_value:int)->void:
	kind=id
	rng.seed=seed_value
	phase=rng.randf_range(-0.32,0.32)
	match kind:
		"bird":
			pos=Vector3(0,26,0);vel=Vector3(0,0,17)
			var d:=54.0
			while d<1100:
				var target:=Vector3(center(d)+rng.randf_range(-6,6),27+4*sin(d*0.017+phase)+rng.randf_range(-2.5,2.5),d)
				course.append({"p":target,"radius":BIRD_RING_RADIUS,"kind":"ring"})
				d+=rng.randf_range(34,42)
		"space":
			pos=Vector3.ZERO;vel=Vector3(0,0,30)
			var d:=58.0
			while d<1650:
				var target:=Vector3(rng.randf_range(-16,16),rng.randf_range(-12,12),d)
				if course.is_empty():target=Vector3(-9,3,d)
				course.append({"p":target,"radius":rng.randf_range(2.0,4.0)*ASTEROID_SCALE,"kind":"asteroid","spin":rng.randf_range(-0.8,0.8)})
				d+=rng.randf_range(50,65)
		"sky":
			pos=Vector3(0,SKY_START,0);vel=Vector3(0,-13,7.0)
			var h:=448.0
			while h>135:
				var f:=(SKY_START-h)/SKY_START
				# Rings are horizontal gates; a broad forward lane approximates natural glide.
				var target:=Vector3(8*sin(f*7.0+phase)+rng.randf_range(-2.0,2.0),h,(SKY_START-h)*0.40+rng.randf_range(-2,2))
				course.append({"p":target,"radius":SKY_RING_RADIUS,"kind":"ring"})
				h-=43
			landing_target=Vector2(7*sin(7+phase),216+rng.randf_range(-4,4))
	speed=vel.length()

func center(s:float)->float:
	return 6.4*sin(s*0.010+phase)+3.0*sin(s*0.023)

func ground_height(x:float,s:float)->float:
	var rel:=absf(x-center(s))
	var hills:=3.1+1.1*sin(s*0.032)+0.9*sin(x*0.12+s*0.017)
	var rise:=1.0-exp(-maxf(0.0,rel-11.0)/13.0)
	var wall:=rise*(30.0+5.5*sin(s*0.025+rel*0.10)+3.0*cos(s*0.055-rel*0.21))
	return hills+wall

func altitude()->float:
	return pos.y-ground_height(pos.x,pos.z) if kind=="bird" else pos.y if kind=="sky" else 0.0

func step(dt:float,raw:Vector2)->void:
	if terminal:return
	var t:=raw.limit_length(1.0) if raw.is_finite() else Vector2.ZERO
	accumulator+=clampf(dt,0.0,0.1)
	while accumulator>=STEP-0.0000001 and not terminal:
		accumulator=maxf(0.0,accumulator-STEP)
		elapsed+=STEP
		tick(STEP,t)
		last_tilt=t
		if not terminal and elapsed+0.00001>=DURATION:
			end_run(kind!="sky","time" if kind!="sky" else "not_landed")

func end_run(success:bool,reason:String)->void:
	if terminal:return
	terminal=true;won=success;terminal_reason=reason
	events.append("landing" if success and kind=="sky" else "success" if success else "flight_crash" if kind!="space" else "space_hit")

func tick(dt:float,t:Vector2)->void:
	var old:=pos
	cue_timer=maxf(0.0,cue_timer-dt)
	match kind:
		"bird":bird_tick(dt,t)
		"space":space_tick(dt,t)
		"sky":sky_tick(dt,t)
	speed=vel.length()
	if kind=="space":score=pos.z
	if not terminal:cross_gates(old,pos)
	if kind=="sky" and not terminal and pos.y<=0.0:
		pos.y=0.0
		landing_error=Vector2(pos.x,pos.z).distance_to(landing_target)
		end_run(chute_open>=0.9 and landing_error<=LANDING_RADIUS and absf(vel.y)<11.5,"landed" if chute_open>=0.9 and landing_error<=LANDING_RADIUS and absf(vel.y)<11.5 else "missed_landing")
	if not pos.is_finite() or not vel.is_finite():
		end_run(false,"invalid")

func bird_tick(dt:float,t:Vector2)->void:
	# Arcade aerodynamic forces: dynamic-pressure lift, gravity, drag,
	# controlled flapping power, coordinated banking and air-relative wind.
	bank=lerpf(bank,-t.x*BIRD_BANK_MAX,1.0-exp(-BIRD_BANK_RESPONSE*dt))
	pitch=lerpf(pitch,-t.y*BIRD_PITCH_MAX,1.0-exp(-BIRD_PITCH_RESPONSE*dt))
	wind=Vector2(1.15*sin(elapsed*0.84+phase),0.5*cos(pos.z*0.038))
	var airspeed:=maxf(7.0,Vector2(vel.z,vel.y).length())
	flap=lerpf(flap,clampf(0.38+maxf(-t.y,0.0)*0.62+maxf(0.0,15.0-airspeed)*0.08,0.12,1),1-exp(-4*dt))
	wing_phase=fmod(wing_phase+dt*(4.5+flap*7.2),TAU)
	var angle:=pitch-atan2(vel.y,maxf(vel.z,1.0))
	var lift_coeff:=clampf(0.59+angle*BIRD_LIFT_SLOPE,0.05,BIRD_LIFT_MAX)
	lift=0.041*airspeed*airspeed*lift_coeff+flap*0.65
	drag=0.0105*airspeed*airspeed*(1.0+absf(bank)*0.35+absf(angle)*0.55)
	var thrust:=3.0+flap*3.5
	var banked_lift:=lift*(1.0-BIRD_BANK_LIFT_LOSS*absf(sin(bank)))
	var vy_acc:=banked_lift-G+wind.y-vel.y*BIRD_VY_DAMP
	var vx_acc:=-sin(bank)*G*BIRD_TURN_G-(vel.x-wind.x)*BIRD_SIDE_DAMP
	var vz_acc:=thrust-drag-pitch*BIRD_PITCH_SPEED
	vel+=Vector3(vx_acc,vy_acc,vz_acc)*dt
	vel=Vector3(clampf(vel.x,-BIRD_VX_CAP,BIRD_VX_CAP),clampf(vel.y,-8.5,7.5),clampf(vel.z,9,27))
	yaw=atan2(vel.x,vel.z)
	pos+=vel*dt
	var gap:=altitude()
	var rel:=absf(pos.x-center(pos.z))
	danger=maxf(clampf((rel-18.0)/5.0,0,1),clampf((5.0-gap)/4.0,0,1))
	if rel>BIRD_WIDTH or pos.y>47.0:edge_timer+=dt
	else:edge_timer=maxf(0.0,edge_timer-dt*2)
	if gap<1.0:end_run(false,"terrain")
	elif edge_timer>0.55:end_run(false,"canyon_edge")
	if flap>0.8 and cue_timer<=0:
		events.append("wingbeat");cue_timer=0.85

func space_tick(dt:float,t:Vector2)->void:
	# Vacuum: no aerodynamic lift or air drag. Thrusters plus bounded
	# artificial stabilizers permit a short, readable arcade corridor.
	drag=0.0;lift=0.0
	var accel:=Vector3(t.x*17.0,-t.y*16.0,4.0+(30.0-vel.z)*0.52)
	accel.x-=vel.x*0.92
	accel.y-=vel.y*0.92
	vel+=accel*dt
	vel=Vector3(clampf(vel.x,-15,15),clampf(vel.y,-14,14),clampf(vel.z,22,38))
	pos+=vel*dt
	bank=lerpf(bank,-t.x*0.62,1.0-exp(-3.4*dt))
	pitch=lerpf(pitch,-t.y*0.37,1.0-exp(-3.4*dt))
	yaw=atan2(vel.x,vel.z)*0.8
	var rel:=maxf(absf(pos.x),absf(pos.y)*1.33)
	danger=clampf((rel-18.0)/6.0,0,1)
	if rel>SPACE_WIDTH:edge_timer+=dt
	else:edge_timer=maxf(0.0,edge_timer-2*dt)
	if edge_timer>0.60:end_run(false,"sector_edge")
	if t.length()>0.8 and cue_timer<=0:
		events.append("thruster");cue_timer=0.9

func sky_tick(dt:float,t:Vector2)->void:
	# Gravity and quadratic terminal drag; automatic safety chute is part
	# of this fictional game's fixed rules, not a real-world jump simulator.
	wind=Vector2(0.65*sin(elapsed*0.45+phase),0.32*cos(elapsed*0.38))
	if not chute and pos.y<=CHUTE_HEIGHT:
		chute=true;events.append("chute")
	if chute:chute_open=minf(1.0,chute_open+dt*1.5)
	var terminal_speed:=lerpf(22.0+t.y*2.5,8.3,chute_open)
	terminal_speed=maxf(6.5,terminal_speed)
	drag=G*pow(absf(vel.y)/terminal_speed,2)
	lift=0.0
	vel.y+=(-G+drag)*dt
	var horiz_target:=Vector2(t.x*(9.0 if not chute else 7.0),8.6+t.y*(5.2 if not chute else 4.5))+wind
	if chute:horiz_target.y=5.4+t.y*4.5+wind.y
	vel.x=lerpf(vel.x,horiz_target.x,1-exp(-1.45*dt))
	vel.z=lerpf(vel.z,horiz_target.y,1-exp(-1.45*dt))
	pos+=vel*dt
	bank=lerpf(bank,-t.x*0.52,1-exp(-4.1*dt))
	pitch=lerpf(pitch,t.y*0.32,1-exp(-3.8*dt))
	yaw=atan2(vel.x,maxf(vel.z,1))*0.65
	danger=clampf((absf(pos.x)-40)/15.0,0,1)
	if absf(pos.x)>65 or absf(pos.z)>400:edge_timer+=dt
	else:edge_timer=maxf(0.0,edge_timer-dt*2)
	if edge_timer>0.7:end_run(false,"drop_zone_edge")
	if pos.y<70 and chute:
		landing_error=Vector2(pos.x,pos.z).distance_to(landing_target)

func cross_gates(a:Vector3,b:Vector3)->void:
	if kind=="space":
		while course_index<course.size():
			var o:=course[course_index]
			var p:Vector3=o.p
			var radius:=float(o.radius)+0.95
			if b.z<p.z-radius-1.5:break
			var ab:=b-a
			var k:=clampf((p-a).dot(ab)/maxf(ab.length_squared(),0.000001),0,1)
			var d:=(a+ab*k).distance_to(p)
			if d<radius:
				end_run(false,"asteroid");return
			if b.z>=p.z+radius:
				if Vector2(b.x-p.x,b.y-p.y).length()<radius+3:
					near_misses+=1;events.append("near_miss")
				reached+=1;course_index+=1
			else:break
		return
	# Interpolate exact crossing plane; rings score once, a miss is not a crash.
	while course_index<course.size():
		var o:=course[course_index]
		var p:Vector3=o.p
		if (kind=="bird" and b.z<p.z) or (kind=="sky" and b.y>p.y):break
		var fraction:=clampf((p.z-a.z)/maxf(b.z-a.z,0.000001),0,1) if kind=="bird" else clampf((a.y-p.y)/maxf(a.y-b.y,0.000001),0,1)
		var hit:=a.lerp(b,fraction)
		var d:=Vector2(hit.x-p.x,hit.y-p.y).length() if kind=="bird" else Vector2(hit.x-p.x,hit.z-p.z).length()
		if d<=float(o.radius)-0.55:
			count+=1;score=float(count);events.append("air_ring")
		else:
			missed+=1;events.append("ring_miss")
		reached+=1;course_index+=1

func drain_events()->Array[String]:
	var out:=events.duplicate();events.clear();return out
