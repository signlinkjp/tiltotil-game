extends SceneTree
const Sim=preload("res://scripts/balance_sim.gd")
const Stage=preload("res://scripts/stage.gd")
const Catalog=preload("res://scripts/catalog.gd")
const Sound=preload("res://scripts/sound.gd")
var passed:=0
var failed:=0
const DT:=1.0/60.0
func _initialize()->void:
	call_deferred("run")
func check(ok:bool,label_text:String)->void:
	if ok:
		passed+=1
		print("PASS ",label_text)
	else:
		failed+=1
		push_error("FAIL "+label_text)
func sim(id:String,seed:int=123)->Sim:
	var s:=Sim.new()
	s.setup(id,seed)
	return s
func go(s:Sim,n:int,tilt:Vector2)->void:
	for i in n: s.step(DT,tilt)
func play_log(s:Sim,n:int)->void:
	for i in n:
		var t:=Vector2(-s.player.x*1.4-s.player_vel.x*0.50-s.log_roll*0.6,-s.player.y-s.player_vel.y*0.3).limit_length(1)
		s.step(DT,t)
func play_glass(s:Sim,n:int)->void:
	for i in n:
		var target:=0.0
		if s.course_index<s.course.size():
			var o:=s.course[s.course_index]
			if float(o.distance)-s.distance<12: target=-2.0 if float(o.x)>=0 else 2.0
		s.step(DT,Vector2(clampf((target-s.player.x)*0.4-s.player_vel.x*0.1,-0.65,0.65),0))
func play_tower(s:Sim,n:int)->void:
	for i in n:
		var t:=(-s.tower_com*0.7-s.tower_offsets[0]*0.3-s.tower_vels[0]*0.2).limit_length(1)
		s.step(DT,t)
func find_game(id:String)->Dictionary:
	for g in Catalog.GAMES:
		if g.id==id: return g
	return {}
func mesh_count(n:Node)->int:
	var count:=1 if n is MeshInstance3D else 0
	for c in n.get_children(): count+=mesh_count(c)
	return count
func count_nodes(n:Node)->int:
	var count:=1
	for c in n.get_children(): count+=count_nodes(c)
	return count
func run()->void:
	var log_a:=sim("log")
	go(log_a,60,Vector2.ZERO)
	check(absf(log_a.log_roll)>0.01 and absf(log_a.log_heave)>0.01,"log wave torque and heave move")
	var log_right:=sim("log")
	go(log_right,18,Vector2(0.65,0))
	check(log_right.player.x>0.05 and log_right.player_vel.x>0,"log right tilt shifts centre of mass")
	var log_back:=sim("log")
	go(log_back,45,Vector2(0,0.75))
	check(log_back.player.y>0.3,"log longitudinal tilt moves feet")
	var log_bad:=sim("log")
	go(log_bad,180,Vector2(1,0))
	check(log_bad.terminal and log_bad.terminal_reason=="fall","log overbalance triggers fall")
	var lx:=log_bad.player
	var ts:=log_bad.elapsed
	go(log_bad,100,Vector2(-1,0))
	check(log_bad.player==lx and log_bad.elapsed==ts,"log terminal state does not continue scoring")
	var log_good:=sim("log")
	play_log(log_good,2100)
	check(not log_good.terminal and log_good.elapsed>=34.99,"log corrective controller can survive full 35s")
	var log_repeat:=sim("log")
	play_log(log_repeat,2100)
	check(log_good.player==log_repeat.player and log_good.score==log_repeat.score,"log seed and fixed steps reproducible")
	var log_a2:=sim("log")
	var log_b2:=sim("log")
	go(log_a2,90,Vector2(0.1,-0.1))
	for i in 45: log_b2.step(2*DT,Vector2(0.1,-0.1))
	check(log_a2.player.distance_to(log_b2.player)<0.00001,"substeps stable at 30/60 Hz")
	var glass:=sim("glass")
	go(glass,60,Vector2.ZERO)
	check(is_equal_approx(glass.water,100.0) and glass.distance>4.9,"glass level holds water in neutral motion")
	go(glass,18,Vector2(0.95,0.9))
	check(glass.slosh.length()>0.05 and glass.player.x>0.1,"glass slosh driven by lateral/longitudinal acceleration")
	var glass_over:=sim("glass")
	glass_over.slosh=Vector2(1.7,0)
	glass_over.slosh_vel=Vector2.ZERO
	go(glass_over,3,Vector2.ZERO)
	check(glass_over.water<100 and glass_over.spill>0,"liquid above rim spills")
	var glass_hit:=sim("glass")
	glass_hit.course=[{"distance":1.0,"x":0.0,"width":0.9,"kind":"crate"}]
	go(glass_hit,60,Vector2.ZERO)
	check(glass_hit.water<=91 and glass_hit.course_index==1,"glass impact penalty once per crossed obstacle")
	check("impact" in glass_hit.drain_events() and glass_hit.drain_events().is_empty(),"glass impact cue consumed once")
	var glass_wall:=sim("glass")
	go(glass_wall,2100,Vector2(1,0))
	check(glass_wall.water<95 and absf(glass_wall.player.x)<=2.901,"glass edge cannot bypass course without penalty")
	var glass_good:=sim("glass")
	play_glass(glass_good,2100)
	# v5: the glass spills far more easily; a smooth lane-steering run still finishes with most water.
	check(not glass_good.terminal and glass_good.water>=85 and glass_good.distance>=170,"glass lane steering completes course with most water (v5 stricter spill)")
	var glass_empty:=sim("glass")
	glass_empty.water=0.01
	glass_empty.slosh=Vector2(2.5,0)
	glass_empty.course=[{"distance":0.01,"x":0.0,"width":0.9,"kind":"crate"}]
	go(glass_empty,5,Vector2.ZERO)
	check(glass_empty.terminal and glass_empty.water==0.0,"glass failure when empty clamps at zero")
	var pan:=sim("pan")
	go(pan,30,Vector2.ZERO)
	check(not pan.airborne and pan.flip_count==0,"pan neutral cannot launch")
	go(pan,1,Vector2(0,-0.8))
	check(pan.airborne and pan.food_vel.y>0,"pan forward tilt crossing launches")
	go(pan,18,Vector2.ZERO)
	check(pan.food.y>0.6 and pan.food_angle>0.25,"pan gravity trajectory and angular momentum")
	go(pan,90,Vector2.ZERO)
	check(not pan.airborne and pan.flip_count==1 and not pan.terminal,"pan opposite face valid landing counts")
	var first_face:=roundi(pan.food_angle/PI)
	go(pan,1,Vector2(0,-0.8))
	go(pan,100,Vector2.ZERO)
	check(pan.flip_count==2 and posmod(roundi(pan.food_angle/PI),2)!=posmod(first_face,2),"pan successive flips alternate the cooked face")
	var held:=sim("pan")
	go(held,180,Vector2(0,-0.83))
	check(held.flip_count<=1 and not held.armed,"pan held tilt does not repeatedly launch")
	var miss:=sim("pan")
	go(miss,1,Vector2(0,-0.8))
	miss.food_vel.x=4.0
	go(miss,120,Vector2.ZERO)
	check(miss.terminal and miss.terminal_reason=="miss" and miss.flip_count==0,"pan off-centre landing misses")
	var edge:=sim("pan")
	go(edge,240,Vector2(1,0))
	check(edge.terminal and edge.terminal_reason=="slide","pan excessive tilt slides food out")
	var tower:=sim("tower")
	go(tower,185,Vector2.ZERO)
	check(tower.tower_count==3 and tower.tower_offsets.size()==3 and tower.tower_vels.size()==3,"tower adds one articulated layer")
	go(tower,40,Vector2(0,0.5))
	check(absf(tower.tower_offsets[0].y)>0.001,"tower uses longitudinal tilt")
	check(tower.tower_offsets[0].distance_to(tower.tower_offsets[2])>0.005,"tower layers sway independently")
	var t_bad:=sim("tower")
	go(t_bad,240,Vector2(1,0))
	check(t_bad.terminal and t_bad.terminal_reason=="collapse","tower centre-of-mass failure")
	var t_good:=sim("tower")
	play_tower(t_good,2100)
	check(not t_good.terminal and t_good.tower_count>=13,"tower correction can stack throughout 35s")
	# Bounded numerical properties with varied finite samples, repeated seeds.
	for id in ["log","glass","pan","tower"]:
		var stable:=true
		for seed in range(5):
			var s:=sim(id,seed)
			var rr:=RandomNumberGenerator.new()
			rr.seed=seed
			for i in 2500:
				s.step(DT,Vector2(rr.randf_range(-1,1),rr.randf_range(-1,1)))
				if not s.player.is_finite() or not s.food.is_finite() or not s.tower_com.is_finite() or not s.slosh.is_finite() or not is_finite(s.score) or s.water<0 or s.water>100.00001:
					stable=false
					break
				if s.terminal: break
		check(stable,id+" 5-seed random-input numerics")
	# Renderable node and mesh tests: no GPU assumptions.
	for id in ["log","glass","pan","tower"]:
		var s:=Stage.new()
		root.add_child(s)
		s.setup(find_game(id),"low",123)
		s.set_active(true)
		var v:=s.balance_visual
		var before:=count_nodes(s)
		check(mesh_count(s)>=25,id+" detailed 3D mesh model")
		check(v.segments==16 and v.particles.size()==10,id+" low quality bounded assets")
		for i in 120: s.advance(DT,Vector2.ZERO)
		check(is_instance_valid(v) and v.mesh_cache.size()<15,id+" reusable mesh resources")
		if id=="glass":
			check(v.glass_shell.mesh is ArrayMesh and v.liquid.mesh.get_surface_count()==1 and v.glass_shell.material_override.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA,"glass hollow transparent shell and generated liquid mesh")
			var aabb:=v.liquid.mesh.get_aabb()
			s.balance_sim.slosh=Vector2(0.9,0.1)
			v.update(s.balance_sim,0)
			check(v.liquid.mesh.get_aabb().size.y>aabb.size.y and v.liquid_updates>=2,"glass rendered mesh deforms with slosh")
		if id=="log":
			check(v.river_material.shader!=null and v.rider.arms.size()==2 and v.rider.legs.size()==2,"log flowing surface and articulated rider")
			check(is_finite(v.rotor.rotation.z),"log model rotation finite")
			var sun_decor:=false
			for key in v.mat_cache: if String(key).begins_with("sundisc") or String(key).begins_with("sunhalo"): sun_decor=true
			check(v.mat_cache.has("lantern") and v.mat_cache.has("bridge") and sun_decor,"log riverbank lanterns, bridge and sun decor")
		if id=="glass":
			check(v.mat_cache.has("lamppost") and v.mat_cache.has("bench") and v.mat_cache.has("cloud_soft"),"glass park lamps, benches and clouds")
		if id=="pan":
			check(v.mesh_cache.has("pan") and v.mesh_cache.has("cake_edge") and v.food.get_child_count()>=3,"pan curved lathe and two pancake faces")
			check(v.mat_cache.has("stove_body") and v.mat_cache.has("win_sky") and s.find_children("*","OmniLight3D",true,false).size()>=1,"pan kitchen stove, window and warm light")
		if id=="tower":
			check(v.mat_cache.has("crowd0") and v.mat_cache.has("balloon0") and v.mat_cache.has("stage_ring"),"tower stadium crowd, balloons and stage")
		if id=="tower":
			check(v.rigs.size()==s.balance_sim.tower_count,"tower one rig per layer")
			s.balance_sim.end_run(false,"collapse")
			s.advance(DT,Vector2.ZERO)
			check(v.collapsed_bodies.size()==v.rigs.size() and v.collapsed_bodies[0].get_child_count()>=2 and not v.collapsed_bodies[0].freeze,"tower collapse creates moving Godot rigid bodies")
			var old:Vector3=v.collapsed_bodies[-1].position
			for i in 35: await physics_frame
			check(v.collapsed_bodies[-1].position.distance_to(old)>0.05,"tower collapse advances actual native physics")
			s.set_active(false)
			check(v.collapsed_bodies[0].freeze,"tower collapse freezes on pause")
			s.set_active(true)
			check(not v.collapsed_bodies[0].freeze,"tower collapse resumes")
			for i in 75: s.advance(DT,Vector2.ZERO)
			check(s.done and not s.success,"tower shows outcome only after collapse window")
		else:
			check(count_nodes(s)==before,id+" fixed scene node count after 120 ticks")
		s.set_active(false)
		root.remove_child(s)
		s.free()
		await process_frame
	# Validate sound stream generation and settings gate (without activating vibration).
	var snd:=Sound.new()
	root.add_child(snd)
	for key in ["flip","catch","stack","splash","spill","bump","impact","collapse","success"]:
		var wav:=snd.make_game_sound(key)
		check(wav.data.size()>3000 and wav.mix_rate==16000,key+" generated cue")
	snd.game_cue("catch",{"sfx":false,"vibration":false})
	check(snd.cues.is_empty(),"game sound respects disabled SFX")
	snd.free()
	await process_frame
	print("RESULT ",passed," passed / ",failed," failed")
	quit(0 if failed==0 else 1)
