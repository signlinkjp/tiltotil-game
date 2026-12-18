extends SceneTree
const Sim=preload("res://scripts/flight_sim.gd")
const Stage=preload("res://scripts/stage.gd")
const Catalog=preload("res://scripts/catalog.gd")
const Sound=preload("res://scripts/sound.gd")
const Pilot=preload("res://tests/flight_pilot.gd")
const DT:=1.0/60.0
var passed:=0
var failed:=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,name:String)->void:
	if ok:passed+=1;print("PASS ",name)
	else:failed+=1;push_error("FAIL "+name)
func make(id:String,seed_value:int=123)->Sim:
	var s:=Sim.new();s.setup(id,seed_value);return s
func go(s:Sim,n:int,t:Vector2)->void:
	for i in n:s.step(DT,t)
func game(id:String)->Dictionary:
	for g in Catalog.GAMES:
		if g.id==id:return g
	return {}
func nodes(n:Node)->int:
	var c:=1
	for ch in n.get_children():c+=nodes(ch)
	return c
func run()->void:
	for id in ["bird","space","sky"]:
		var a:=make(id);var b:=make(id);var c:=make(id,456)
		check(a.course==b.course and a.phase==b.phase and a.course!=c.course,id+" deterministic seeded course")
		check(a.course.size()>=8,id+" generated complete course")
		go(a,72,Vector2(0.15,0.12))
		for i in 36:b.step(DT*2,Vector2(0.15,0.12))
		check(a.pos.distance_to(b.pos)<0.0001 and a.vel.distance_to(b.vel)<0.0001,id+" 30/60 Hz fixed-step equivalence")
		var l:=make(id);var r:=make(id)
		go(l,65,Vector2(-0.45,0));go(r,65,Vector2(0.45,0))
		check(l.pos.x<r.pos.x-0.5 and l.bank>0 and r.bank<0,id+" signed tilt and rolling posture")
		check(l.vel.x<0 and r.vel.x>0,id+" inertia affects lateral velocity")
		var f:=make(id);var q:=make(id)
		go(f,80,Vector2(0,0.6));go(q,80,Vector2(0,-0.6))
		check(f.pos.y<q.pos.y-0.2,id+" forward tilt lowers flight altitude")
		check(f.pitch!=q.pitch,id+" pitch follows tilt")
		var recover:=make(id);go(recover,30,Vector2(0.6,0))
		var before:=recover.pos.x
		go(recover,5,Vector2.ZERO)
		check(recover.pos.x>before,id+" motion continues after releasing tilt")
		var bad:=make(id);go(bad,1000,Vector2(1,0))
		check(bad.terminal and not bad.won,id+" excessive sustained tilt fails")
		var time:=bad.elapsed;var p:=bad.pos;var score:=bad.score
		go(bad,150,Vector2(-1,0))
		check(bad.elapsed==time and bad.pos==p and bad.score==score,id+" terminal physics and score frozen")
		check(bad.drain_events().has("space_hit" if id=="space" else "flight_crash") and bad.drain_events().is_empty(),id+" failure cue once")
		var bad_raw:=make(id);bad_raw.step(DT,Vector2(NAN,INF))
		check(bad_raw.pos.is_finite() and bad_raw.vel.is_finite(),id+" nonfinite sensor input sanitized")
		var good:=make(id);var all_events:Array[String]=[]
		for i in 2100:
			good.step(DT,Pilot.pilot(good))
			all_events.append_array(good.drain_events())
			if good.terminal:break
		check(good.terminal and good.won,id+" tilt-only reference pilot wins")
		if id=="bird":
			check(good.count>=8 and good.score==good.count and good.reached>=good.count,"bird ring scoring throughout 35 s")
			check(all_events.has("air_ring") and all_events.has("success"),"bird earned ring and success cues")
			check(good.elapsed>=34.99,"bird 35s survival")
			check(good.lift>0 and good.drag>0 and good.wing_phase>0,"bird dynamic lift and drag, wings")
			check(good.ground_height(35,20)>good.ground_height(good.center(20),20)+15,"bird physical canyon walls")
			var hit:=make(id);hit.pos.y=hit.ground_height(hit.pos.x,hit.pos.z)+0.2
			hit.step(DT,Vector2.ZERO)
			check(hit.terminal and hit.terminal_reason=="terrain","bird actual terrain collision")
		elif id=="space":
			check(good.score>1000 and good.reached>15 and good.elapsed>=34.99,"space avoids asteroids, distance survives 35s")
			check(good.drag==0 and good.lift==0,"space no aerodynamic force in vacuum")
			var hit:=make(id)
			hit.course=[{"p":Vector3(0,0,12),"radius":3.0,"kind":"asteroid","spin":0.2}]
			go(hit,80,Vector2.ZERO)
			check(hit.terminal and hit.terminal_reason=="asteroid","space asteroid collision")
			var swept:=make(id)
			swept.course=[{"p":Vector3(0,0,12),"radius":3.0,"kind":"asteroid","spin":0.2}]
			swept.cross_gates(Vector3(0,0,1),Vector3(0,0,22))
			check(swept.terminal,"space swept high-speed sphere collision")
			var near:=make(id)
			near.course=[{"p":Vector3(5.1,0,12),"radius":3.0,"kind":"asteroid","spin":0.2}]
			near.cross_gates(Vector3(0,0,0),Vector3(0,0,20))
			check(not near.terminal and near.reached==1 and near.near_misses==1,"space near-miss without collision")
			near.cross_gates(Vector3(0,0,20),Vector3(0,0,40))
			check(near.reached==1 and near.drain_events()==["near_miss"],"space asteroid event consumed once")
		else:
			check(good.chute and good.chute_open>=0.99 and good.terminal_reason=="landed" and good.landing_error<5,"sky automatic parachute and landing accuracy")
			check(good.count==good.course.size() and good.score==good.count,"sky all descent rings passed")
			check(all_events.has("chute") and all_events.has("landing"),"sky deployment and landing cues")
			check(good.elapsed<35 and good.pos.y==0 and absf(good.vel.y)<11.5,"sky controlled fictional descent speed and time")
			var wrong:=make(id);go(wrong,2100,Vector2(0,-1))
			check(wrong.terminal and wrong.terminal_reason=="missed_landing" and not wrong.won,"sky missed landing fails")
			var drop:=make(id);go(drop,360,Vector2.ZERO)
			var high:=absf(drop.vel.y)
			for i in 2100:
				drop.step(DT,Vector2.ZERO)
				if drop.chute_open>=1.0 and drop.pos.y<35:break
			check(drop.chute and absf(drop.vel.y)<high*0.55,"sky chute increases drag and reduces fall rate")
		if id!="space":
			var gate:=make(id)
			var p0:=Vector3(0,26,10) if id=="bird" else Vector3(1,450,3)
			gate.course=[{"p":p0,"radius":4.0,"kind":"ring"}]
			var p1:=p0+Vector3(0,0,-5) if id=="bird" else p0+Vector3(0,5,0)
			var p2:=p0+Vector3(0,0,5) if id=="bird" else p0+Vector3(0,-5,0)
			gate.cross_gates(p1,p2)
			check(gate.count==1 and gate.reached==1 and gate.drain_events()==["air_ring"],id+" interpolated ring passage")
			gate.cross_gates(p1,p2)
			check(gate.count==1 and gate.drain_events().is_empty(),id+" cannot rescore ring")
			var miss:=make(id);miss.course=[{"p":p0,"radius":4.0,"kind":"ring"}]
			miss.cross_gates(p1+Vector3(6,0,0),p2+Vector3(6,0,0))
			check(miss.count==0 and miss.missed==1 and not miss.terminal and miss.drain_events()==["ring_miss"],id+" missed ring not scored")
		var finite:=true
		for seed_value in range(5):
			var v:=make(id,seed_value)
			var rand:=RandomNumberGenerator.new();rand.seed=seed_value
			for i in 2300:
				v.step(DT,Vector2(rand.randf_range(-1,1),rand.randf_range(-1,1)))
				if not v.pos.is_finite() or not v.vel.is_finite() or not is_finite(v.score) or v.elapsed>35.01 or v.speed>60.0:
					finite=false;break
				if v.terminal:break
		check(finite,id+" finite values through five random-input seeds")
	# Real stage hierarchy, state and render assets, not device GPU claims.
	for id in ["bird","space","sky"]:
		var st:=Stage.new();root.add_child(st);st.setup(game(id),"low",123);st.set_active(true)
		var v:=st.flight_visual
		var original:=nodes(st)
		check(v.segments==16 and v.particles.size()==14 and v.markers.size()==9,id+" low quality bounded pools")
		check(v.rig.get_child_count()>=5 and v.meshes.size()<12,id+" original detailed rig, shared mesh resources")
		var old_cam:=st.camera.position
		for i in 120:st.advance(DT,Pilot.pilot(st.flight_sim))
		check(nodes(st)==original,id+" scene node count constant during flight")
		check(v.pose_updates>100 and v.surface_updates>100 and v.rig.position.is_finite(),id+" pose and world synchronized")
		check(v.mats.has("sun_orb"),id+" sun decor present")
		if id=="space": check(v.mats.has("far_planet") and v.mats.has("planet_ring"),"space far planet and gilded ring")
		if id=="sky": check(v.mats.has("landing_glow"),"sky landing light pillar decor")
		check(st.camera.position.distance_to(old_cam)>0.03,id+" following camera responds")
		if id=="bird":
			check(v.wings.size()==2 and v.tips.size()==2 and v.terrain_mat.shader.resource_path.ends_with("canyon_flight.gdshader"),"bird articulated wings and terrain")
			check(is_equal_approx(float(v.terrain_mat.get_shader_parameter("progress")),st.flight_sim.pos.z),"bird shader heightfield aligned to physics")
		elif id=="space":
			check(v.starfield.multimesh.instance_count==65 and v.engines.size()==2 and is_instance_valid(v.planet_ring),"space instanced stars and twin engines and ringed planet")
			check(v.backdrop.material_override is ShaderMaterial,"space procedural star/nebula backdrop")
		else:
			check(v.ropes.size()==8 and not v.canopy.visible and v.arms.size()==2 and v.legs.size()==2,"sky diver joints and packed canopy")
			st.flight_sim.chute=true;st.flight_sim.chute_open=1.0
			v.update(st.flight_sim,0)
			check(v.canopy.visible and v.ropes[0].visible and v.ropes[-1].scale.y>1,"sky deployed canopy and dynamic suspension lines")
		st.set_active(false);var poses:=v.pose_updates;v.update(st.flight_sim,DT)
		check(v.pose_updates==poses,id+" visual updates pause")
		st.set_active(true)
		st.flight_sim.end_run(false,"test")
		st.advance(DT,Vector2.ZERO)
		check(v.crashed and not st.done,id+" crash animation before result")
		for i in 75:st.advance(DT,Vector2.ZERO)
		check(st.done and not st.success and v.crash_clock>=1.15,id+" delayed failure result")
		root.remove_child(st);st.free();await process_frame
		var hi:=Stage.new();root.add_child(hi);hi.setup(game(id),"high",123);hi.set_active(true)
		check(hi.flight_visual.segments==40 and hi.flight_visual.particles.size()==36,id+" high detail selected")
		if id=="bird":check(hi.flight_visual.terrain.mesh.subdivide_width==112,"bird higher tessellation")
		if id=="space":check(hi.flight_visual.starfield.multimesh.instance_count==220,"space higher star density")
		for i in 2100:
			hi.flight_sim.step(DT,Pilot.pilot(hi.flight_sim))
			if hi.flight_sim.terminal:break
		# Stage must sync terminal outcome even if solver becomes terminal first.
		hi.advance(DT,Vector2.ZERO)
		check(hi.done and hi.success and hi.score>0,id+" stage success outcome after physics")
		root.remove_child(hi);hi.free();await process_frame
	var snd:=Sound.new();root.add_child(snd)
	for key in ["wingbeat","thruster","air_ring","ring_miss","chute","landing","flight_crash","space_hit"]:
		var wav:=snd.make_game_sound(key)
		check(wav.data.size()>3000 and wav.mix_rate==16000,key+" unique generated cue")
	for id in ["bird","sky","space"]:
		var wav:=snd.make_flight_loop(id)
		check(wav.data.size()==64000 and wav.loop_mode==AudioStreamWAV.LOOP_FORWARD and wav.loop_end==32000,id+" seamless two-second environmental loop")
	snd.game_cue("air_ring",{"sfx":false,"vibration":false})
	snd.update_flight_bed("bird",18,false,{"sfx":false,"sfx_volume":1.0})
	check(snd.cues.is_empty() and snd.flight_loops.is_empty() and not snd.flight_bed.playing,"flight SFX disabled respects Settings")
	snd.update_flight_bed("space",30,false,{"sfx":true,"sfx_volume":0.4})
	check(snd.flight_loops.size()==1 and snd.flight_bed.playing,"flight loop lazy cache and playback")
	snd.stop_flight_bed()
	check(not snd.flight_bed.playing and snd.bed_kind=="","flight audio stops on pause/exit")
	await create_timer(0.25).timeout
	snd.free();await process_frame
	await create_timer(0.2).timeout
	print("RESULT ",passed," passed / ",failed," failed")
	quit(0 if failed==0 else 1)
