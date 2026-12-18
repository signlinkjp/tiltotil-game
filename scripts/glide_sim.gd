extends RefCounted
# Shared deterministic sliding solver. World course coordinates: metres along
# forward distance s, lateral x, height y. 60 Hz input / 120 Hz substeps.
const STEP:=1.0/120.0
const GRAVITY:=9.81
const SURF_CRESTRANGE:=1.15
const SKI_WIDTH:=5.55
const MAX_DISTANCE:=940.0
const OBSTACLE_SCALE:=1.06
var kind: String
var elapsed:=0.0
var accumulator:=0.0
var s:=0.0
var x:=0.0
var y:=0.0
var vy:=0.0
var speed:=0.0
var heading:=0.0
var turn_rate:=0.0
var bank:=0.0
var pitch:=0.0
var air:=false
var air_time:=0.0
var landings:=0
var danger:=0.0
var edge_timer:=0.0
var turn_timer:=0.0
var phase:=0.0
var score:=0.0
var terminal:=false
var won:=false
var terminal_reason:=""
var last_tilt:=Vector2.ZERO
var events: Array[String]=[]
var course: Array[Dictionary]=[]
var course_index:=0
var cleared:=0
var near_misses:=0
var cue_cooldown:=0.0
var rng:=RandomNumberGenerator.new()

func setup(game_id: String, seed_value: int) -> void:
	kind=game_id
	rng.seed=seed_value
	phase=rng.randf_range(-0.25,0.25)
	speed=10.5 if kind=="surf" else 8.5
	x=0.15 if kind=="surf" else course_center(0.0)
	y=height_at(x,s)+clearance()
	vy=0.0 if kind=="surf" else tangent_y(0.0)*speed
	var at:=33.0
	while at<MAX_DISTANCE:
		var lane:=(0 if kind=="surf" else 2) if course.is_empty() else rng.randi_range(0,2)
		var lateral:= (float(lane)-1.0)*(2.25 if kind=="surf" else 3.15)
		var o_kind: String
		if kind=="surf":
			o_kind="buoy" if course.size()%3!=1 else "driftwood"
		else:
			o_kind="tree" if course.size()%3!=1 else "rock"
		var radius:=0.54 if o_kind in ["buoy","rock"] else 0.68 if o_kind=="tree" else 0.80
		var top:=0.88 if o_kind=="buoy" else 0.50 if o_kind=="rock" else 0.42 if o_kind=="driftwood" else 3.8
		course.append({"s":at,"x":course_center(at)+lateral,"radius":radius*OBSTACLE_SCALE,"top":top,"kind":o_kind})
		at+=rng.randf_range(18.0,24.5) if kind=="surf" else rng.randf_range(24.0,30.0)

func course_center(at: float) -> float:
	if kind=="surf": return 0.55*sin(at*0.026+phase)
	return 2.5*sin(at*0.019+phase)+0.85*sin(at*0.043)

func wave_crest(at: float, t: float) -> float:
	return -4.65+0.60*sin(at*0.075-t*1.1+phase)+0.25*cos(at*0.19+t*0.75)

func wave_amplitude(at: float, t: float) -> float:
	return 6.25+0.70*sin(at*0.043-t*0.63+phase)+0.32*cos(at*0.11+t*0.35)

func height_at(px:float, at:float, t:float=-1.0)->float:
	if t<0: t=elapsed
	if kind=="surf":
		var q:=(px-wave_crest(at,t))/2.75
		var wall:=wave_amplitude(at,t)*exp(-q*q)
		return 0.12+wall+0.16*sin(at*0.32-t*2.3+px*0.65)+0.07*cos(px*1.42+at*0.17+t*1.1)
	var rel:=px-course_center(at)
	var banks:=pow(maxf(0.0,absf(rel)-3.9),2)*0.052
	# Downhill slope, rolling terrain, recurring small ridges and cambered banks.
	var roller:=0.26*exp(-pow(sin((at-12.0)*PI/36.0)*3.8,2))
	return -at*0.205+0.70*sin(at*0.116)+0.21*sin(at*0.39+phase)+0.15*sin(px*0.62+at*0.11)+banks+roller

func slopes(px:float, at:float, t:float=-1.0)->Vector2:
	var h:=0.06
	return Vector2((height_at(px+h,at,t)-height_at(px-h,at,t))/(2*h),(height_at(px,at+h,t)-height_at(px,at-h,t))/(2*h))

func tangent_y(angle:float)->float:
	var d:=slopes(x,s)
	return d.x*sin(angle)+d.y*cos(angle)

func clearance()->float:
	return 0.105 if kind=="surf" else 0.085

func ground_gap()->float:
	return maxf(0.0,y-height_at(x,s)-clearance())

func normal_at(px:float,at:float,t:float=-1.0)->Vector3:
	var g:=slopes(px,at,t)
	return Vector3(-g.x,1.0,g.y).normalized()

func step(dt:float,raw:Vector2)->void:
	if terminal: return
	var tilt:=raw.limit_length(1.0) if raw.is_finite() else Vector2.ZERO
	accumulator+=clampf(dt,0,0.1)
	while accumulator>=STEP-0.0000001 and not terminal:
		accumulator=maxf(0,accumulator-STEP)
		elapsed+=STEP
		tick(STEP,tilt)
		last_tilt=tilt

func end_run(success:bool,reason:String)->void:
	if terminal: return
	terminal=true
	won=success
	terminal_reason=reason
	events.append("success" if success else "wipeout" if kind=="surf" else "ski_fall")

func tick(dt:float,tilt:Vector2)->void:
	var old_x:=x
	var old_s:=s
	var old_y:=y
	var prev_heading:=heading
	var terrain:=slopes(x,s)
	# Tilt-driven carving, with speed-dependent turn rate and heading damping.
	var max_turn:=0.58 if kind=="surf" else 0.52
	var target_heading:=tilt.x*max_turn
	var response:=3.9 if kind=="surf" else (3.5 if not air else 1.8)
	heading=lerpf(heading,target_heading,1.0-exp(-response*dt))
	turn_rate=(heading-prev_heading)/dt
	var tuck:=tilt.y
	var accel:float
	if kind=="surf":
		var crest_gap:=x-wave_crest(s,elapsed)
		var wave_push:=3.3+1.0*exp(-pow((crest_gap-2.5)/2.4,2))+0.38*sin(elapsed*1.7)
		accel=wave_push+tuck*2.5-0.012*speed*speed-1.5*absf(heading)
		speed=clampf(speed+accel*dt,4.2,18.5)
		# Gravity down the face is opposed by fin grip. Input still directly governs direction.
		var side_drift:=clampf(-terrain.x*0.43,-0.9,0.9)
		x+=(speed*sin(heading)+side_drift)*dt
	else:
		var downhill:=-(terrain.x*sin(heading)+terrain.y*cos(heading))
		var g_along:=GRAVITY*downhill/sqrt(1.0+downhill*downhill)
		var friction:=0.44+absf(heading)*1.05+maxf(0,-tuck)*2.6
		accel=g_along+1.15+tuck*1.45-friction-(0.0065 if tuck>0 else 0.0105)*speed*speed
		speed=clampf(speed+accel*dt,3.8,22.0)
		x+=speed*sin(heading)*dt
	s+=maxf(0.0,speed*cos(heading))*dt
	score=s
	bank=lerpf(bank,-tilt.x*(0.39 if kind=="surf" else 0.48),1.0-exp(-8.0*dt))
	pitch=lerpf(pitch,tilt.y*0.10,1.0-exp(-5.0*dt))
	cue_cooldown=maxf(0.0,cue_cooldown-dt)
	var floor_y:=height_at(x,s)+clearance()
	if kind=="surf":
		y=floor_y
		vy=(y-old_y)/dt
		var crest_dist:=x-wave_crest(s,elapsed)
		var open_edge:=course_center(s)+4.65
		var risk:=maxf(clampf((1.88-crest_dist)/1.05,0,1),clampf((x-(open_edge-0.85))/0.85,0,1))
		danger=risk
		if crest_dist<SURF_CRESTRANGE or x>open_edge:
			edge_timer+=dt
		else: edge_timer=maxf(0,edge_timer-dt*2.2)
		if edge_timer>0.43: end_run(false,"lip" if crest_dist<SURF_CRESTRANGE else "trough")
	else:
		# True ballistic height above a heightfield. Contact force cannot pull the skier
		# onto descending terrain; crests may naturally launch the skier.
		var free_y:=old_y+vy*dt-0.5*GRAVITY*dt*dt
		vy-=GRAVITY*dt
		var was_air:=air
		if free_y<=floor_y+0.000002:
			var impact:=maxf(0.0,(floor_y-free_y)/dt)
			y=floor_y
			vy=tangent_y(heading)*speed
			air=false
			if was_air and air_time>0.16:
				landings+=1
				events.append("ski_land")
				if impact>9.0:
					speed*=0.82
					events.append("impact")
			air_time=0
		else:
			y=free_y
			air=true
			air_time+=dt
			if air_time>=0.075 and air_time-dt<0.075 and cue_cooldown<=0.0:
				events.append("ski_air")
				cue_cooldown=0.6
		var off:=absf(x-course_center(s))
		danger=clampf((off-4.1)/1.45,0,1)
		if off>SKI_WIDTH:
			edge_timer+=dt
			speed=maxf(3.8,speed-dt*2.3)
		else: edge_timer=maxf(0.0,edge_timer-dt*2.4)
		if edge_timer>0.52: end_run(false,"off_piste")
	# Cue on a sustained carve, not every tick; no unbounded sound/event production.
	if absf(tilt.x)>0.48 and speed>7.2 and not air:
		turn_timer+=dt
		if turn_timer>0.22 and cue_cooldown<=0.0:
			events.append("surf_carve" if kind=="surf" else "ski_carve")
			cue_cooldown=0.95
			turn_timer=0.0
	else: turn_timer=0.0
	if not terminal: check_obstacles(old_x,old_s,old_y)
	# Keep pathological injected positions finite; terminal state freezes physics score.
	if not is_finite(x) or not is_finite(y) or not is_finite(s):
		end_run(false,"invalid")

func check_obstacles(old_x:float,old_s:float,old_y:float)->void:
	# Swept x/s test. Obstacle events consumed once, including high-speed crossings.
	while course_index<course.size():
		var o:=course[course_index]
		var os:=float(o.s)
		var ox:=float(o.x)
		var combined:=float(o.radius)+(0.43 if kind=="surf" else 0.40)
		if s<os-combined-0.9: break
		var a:=Vector2(old_x,old_s)
		var b:=Vector2(x,s)
		var ab:=b-a
		var k:=clampf((Vector2(ox,os)-a).dot(ab)/maxf(0.000001,ab.length_squared()),0,1)
		var d:float=(a+ab*k).distance_to(Vector2(ox,os))
		if d<=combined:
			var obstacle_y:=height_at(ox,os)+float(o.top)
			var contact_y:=lerpf(old_y,y,k)
			if kind=="surf" or contact_y<obstacle_y+0.20:
				end_run(false,"obstacle")
				return
		if s>=os+combined:
			var lateral:=absf(x-ox)
			if lateral<combined+0.75:
				near_misses+=1
				events.append("near_miss")
			cleared+=1
			course_index+=1
		else: break

func drain_events()->Array[String]:
	var result:=events.duplicate()
	events.clear()
	return result
