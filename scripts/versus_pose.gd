extends RefCounted
# JSON-only, bounded visual snapshot. Never inject remote tilt or run remote physics.
const FIELDS := {
 "log":["elapsed","player","player_vel","log_roll","log_spin","log_omega","log_heave","log_pitch","danger","visual_clock","terminal","won"],
 "glass":["elapsed","player","player_vel","water","slosh","spill","distance","tray_angle","glass_tipped","glass_tip","glass_tip_dir","danger","terminal","won"],
 "pan":["elapsed","food","food_angle","airborne","armed","pan_angle","pan_offset","danger","visual_clock","terminal","won"],
 "tower":["elapsed","tower_count","tower_offsets","tower_pose","danger","terminal","won"],
 "surf":["elapsed","s","x","y","speed","heading","bank","pitch","air","last_tilt","course_index","shark_active","shark_s","shark_x","turtle_phase","turtle_s","turtle_x","turtle_t","visual_clock","terminal","won"],
 "ski":["elapsed","s","x","y","speed","heading","bank","pitch","air","last_tilt","course_index","crossings","visual_clock","terminal","won"],
 "bird":["elapsed","pos","vel","bank","pitch","yaw","speed","flap","wing_phase","last_tilt","course_index","visual_clock","terminal","won"],
 "space":["elapsed","pos","vel","bank","pitch","yaw","speed","last_tilt","course_index","visual_clock","terminal","won"],
 "sky":["elapsed","pos","vel","bank","pitch","yaw","speed","chute","chute_open","last_tilt","course_index","visual_clock","terminal","won"],
}
static func source(st:Node) -> Object:
	if st.balance_sim!=null:return st.balance_sim
	if st.glide_sim!=null:return st.glide_sim
	return st.flight_sim

static func encode(v:Variant)->Variant:
	if v is Vector2:return [v.x,v.y]
	if v is Vector3:return [v.x,v.y,v.z]
	if v is Array:
		var out:Array=[]
		for item in v:out.append(encode(item))
		return out
	return v

static func capture(st:Node)->Dictionary:
	var d:Dictionary={}
	if st.id=="maze":
		d={"position":encode(st.ball.position),"rotation":encode(st.ball.rotation),"falling":st.maze_visual.falling,"clearing":st.maze_visual.clearing}
	else:
		var sim:=source(st)
		for k in FIELDS.get(st.id,[]):
			if k=="tower_pose":
				var poses:Array=[]
				for rig in st.balance_visual.rigs:
					var node:Node3D=rig.root
					poses.append([encode(st.balance_visual.to_local(node.global_position)),encode(node.global_rotation)])
				d[k]=poses
			elif k=="visual_clock":
				d[k]=st.balance_visual.end_clock if st.balance_visual!=null else st.glide_visual.crash_clock if st.glide_visual!=null else st.flight_visual.crash_clock
			elif k=="crossings":
				var crossings:Array=[]
				for c in sim.crossings:crossings.append([c.state,c.x,c.t])
				d[k]=crossings
			else:d[k]=encode(sim.get(k))
	return d

static func number(v:Variant,lo:float,hi:float)->bool:
	return (v is float or v is int) and is_finite(float(v)) and float(v)>=lo and float(v)<=hi

static func vec(v:Variant,n:int,bound:float=2000.0)->bool:
	if not v is Array or v.size()!=n:return false
	for x in v:
		if not number(x,-bound,bound):return false
	return true

static func validate(id:String, d:Variant)->bool:
	if not d is Dictionary:return false
	if id=="maze":
		return d.size()==4 and vec(d.get("position"),3,40.0) and vec(d.get("rotation"),3,PI+0.01) and d.get("falling") is bool and d.get("clearing") is bool
	var fields:Array=FIELDS.get(id,[])
	if fields.is_empty() or d.size()!=fields.size():return false
	for k in fields:
		if not d.has(k):return false
		var v:Variant=d[k]
		match k:
			"player","player_vel","slosh","tray_angle","glass_tip_dir","pan_angle","pan_offset","last_tilt":
				if not vec(v,2,20.0):return false
			"food","pos","vel":
				if not vec(v,3):return false
			"tower_count":
				if not number(v,2,14) or float(v)!=floorf(float(v)):return false
			"tower_pose":
				if not v is Array or v.size()!=int(d.get("tower_count",0)) or v.size()>14:return false
				for pair in v:
					if not pair is Array or pair.size()!=2 or not vec(pair[0],3,60.0) or not vec(pair[1],3,PI+0.01):return false
			"tower_offsets":
				if not v is Array or v.size()!=int(d.get("tower_count",0)) or v.size()>14:return false
				for offset in v:
					if not vec(offset,2,20.0):return false
			"terminal","won","glass_tipped","airborne","armed","air","shark_active","chute":
				if not v is bool:return false
			"turtle_phase":
				if not v is String or v not in ["none","shadow","up","dive"]:return false
			"visual_clock":
				if not number(v,0,3):return false
			"crossings":
				if not v is Array or v.size()>30:return false
				for row in v:
					if not row is Array or row.size()!=3 or not number(row[0],0,3) or not number(row[1],-80,80) or not number(row[2],0,35):return false
			"course_index":
				if not number(v,0,128) or float(v)!=floorf(float(v)):return false
			"elapsed":
				if not number(v,0,36):return false
			"water":
				if not number(v,0,100):return false
			"danger","glass_tip","chute_open":
				if not number(v,0,1.001):return false
			_:
				if not number(v,-2000,2000):return false
	return true

static func v2(a:Array)->Vector2:return Vector2(float(a[0]),float(a[1]))
static func v3(a:Array)->Vector3:return Vector3(float(a[0]),float(a[1]),float(a[2]))

# Interpolate continuous fields only. Discrete state is never invented.
static func apply(st:Node,d:Dictionary,alpha:float)->void:
	if st.id=="maze":
		st.ball.position=st.ball.position.lerp(v3(d.position),alpha)
		st.ball.rotation=Vector3(lerp_angle(st.ball.rotation.x,float(d.rotation[0]),alpha),lerp_angle(st.ball.rotation.y,float(d.rotation[1]),alpha),lerp_angle(st.ball.rotation.z,float(d.rotation[2]),alpha))
		st.maze_visual.update_shadow()
		return
	var sim:=source(st)
	for k in FIELDS[st.id]:
		if k in ["tower_pose","visual_clock","crossings"]:continue
		var prior:Variant=sim.get(k)
		var value:Variant=d[k]
		if prior is Vector2:sim.set(k,prior.lerp(v2(value),alpha))
		elif prior is Vector3:sim.set(k,prior.lerp(v3(value),alpha))
		elif k=="tower_offsets":
			var offsets:Array[Vector2]=[]
			for i in value.size():
				offsets.append(prior[i].lerp(v2(value[i]),alpha) if i<prior.size() else v2(value[i]))
			sim.set(k,offsets)
		elif k=="course_index":sim.set(k,clampi(int(value),0,sim.course.size()))
		elif prior is float:sim.set(k,lerpf(prior,float(value),alpha))
		elif prior is int:sim.set(k,int(value))
		else:sim.set(k,value)
	if st.balance_sim!=null:
		st.count=sim.tower_count
		if st.id=="tower":
			# Render real transmitted rig transforms, including collapse, without starting a second rigid-body simulation.
			var was_terminal:bool=sim.terminal
			sim.terminal=false
			if st.balance_visual.rigs.size()<=sim.tower_offsets.size():
				st.balance_visual.update(sim,0.0)
			for i in st.balance_visual.rigs.size():
				var rig:Node3D=st.balance_visual.rigs[i].root
				rig.visible=i<d.tower_pose.size()
				if rig.visible:
					rig.position=rig.position.lerp(v3(d.tower_pose[i][0]),alpha)
					rig.rotation=v3(d.tower_pose[i][1])
			sim.terminal=was_terminal
		else:
			if d.has("visual_clock"):
				st.balance_visual.terminal_started=sim.terminal and not sim.won
				st.balance_visual.end_clock=float(d.visual_clock)
			st.balance_visual.update(sim,0.0)
	elif st.glide_sim!=null:
		if st.id=="ski" and d.crossings.size()==sim.crossings.size():
			for i in sim.crossings.size():
				sim.crossings[i].state=int(d.crossings[i][0])
				sim.crossings[i].x=float(d.crossings[i][1])
				sim.crossings[i].t=float(d.crossings[i][2])
		st.glide_visual.crashed=sim.terminal and not sim.won
		st.glide_visual.crash_clock=float(d.visual_clock)
		st.glide_visual.update(sim,0.0)
	else:
		st.flight_visual.crashed=sim.terminal and not sim.won
		st.flight_visual.crash_clock=float(d.visual_clock)
		st.flight_visual.update(sim,0.0)
	st.update_camera(0.0)
