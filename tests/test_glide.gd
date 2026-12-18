extends SceneTree
const Sim=preload("res://scripts/glide_sim.gd")
const Stage=preload("res://scripts/stage.gd")
const Catalog=preload("res://scripts/catalog.gd")
const Sound=preload("res://scripts/sound.gd")
const DT:=1.0/60.0
var passed:=0
var failed:=0
var last_off:=0.0
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
	if ok:passed+=1;print("PASS ",label)
	else:failed+=1;push_error("FAIL "+label)
func make(id:String,seed:int=123)->Sim:
	var s:=Sim.new();s.setup(id,seed);return s
func go(s:Sim,n:int,t:Vector2)->void:
	for i in n:s.step(DT,t)
func pilot(s:Sim)->Vector2:
	# Verification-only lane planner: stays near the course centre while picking a
	# lateral offset (relative to the course centre line) that avoids static
	# obstacles and the moving v4 hazards (shark, shadow-to-turtle, side-crossing
	# alpine animals) at the moment the rider will reach them. Hazards further
	# ahead carry a lighter penalty so the pilot commits to a free side early.
	var now:=s.course_center(s.s)
	var desired:=clampf(s.course_center(s.s+7.0)-now,-4.0,4.0)
	var cur_off:=s.x-now
	var best:=clampf(cur_off,-4.0,4.0)
	var best_cost:=1.0e9
	var speed_est:=maxf(8.0,s.speed)
	var off:= -4.2
	while off<=4.21:
		var tx:float=now+off
		# Strong hysteresis: once a free lane is chosen the pilot keeps it instead
		# of dithering between two equally safe sides.
		var cost:=0.4*absf(off-desired)+1.5*absf(off-cur_off)
		if s.kind=="surf":
			if tx<s.wave_crest(s.s+4.0,s.elapsed)+2.15 or tx>now+3.95: cost+=500.0
			if s.course_index<s.course.size():
				for k in range(s.course_index,mini(s.course.size(),s.course_index+3)):
					var o:Dictionary=s.course[k]
					var d:float=float(o.s)-s.s
					if d<56.0 and d>-2.0:
						var rel:float=float(o.x)-s.course_center(float(o.s))
						if absf(off-rel)<float(o.radius)+1.05: cost+=500.0 if d<38.0 else 8.0
			if s.shark_active and s.shark_s>s.s-5.0 and s.shark_s-s.s<40.0:
				if absf(off-s.shark_lane)<2.1: cost+=500.0
			if (s.turtle_phase=="shadow" or s.turtle_phase=="up") and s.turtle_s>s.s-1.0 and s.turtle_s-s.s<52.0:
				var trel:float=s.turtle_x-s.course_center(s.turtle_s)
				if absf(off-trel)<2.4: cost+=500.0
		else:
			if absf(off)>4.25: cost+=500.0
			if s.course_index<s.course.size():
				for k in range(s.course_index,mini(s.course.size(),s.course_index+3)):
					var o:Dictionary=s.course[k]
					var d:float=float(o.s)-s.s
					if d<50.0 and d>-2.0:
						var rel:float=float(o.x)-s.course_center(float(o.s))
						if absf(off-rel)<float(o.radius)+1.05: cost+=500.0 if d<34.0 else 18.0
			for c in s.crossings:
				var cs:=float(c.s)
				if cs-s.s>56.0 or cs-s.s<-2.0: continue
				var state:=int(c.state)
				if state==2: continue
				var t_arr:float=0.0
				if state==1:
					t_arr=float(c.t)+maxf(0.0,(cs-s.s)/speed_est)
				else:
					if s.s>=cs-30.0: continue
					# State 0 starts running when the rider reaches cs-30; forecast
					# where it will be when the rider reaches cs.
					t_arr=maxf(0.0,30.0/speed_est)
				var rel_animal:float=float(c.side)*(7.2-float(c.speed)*t_arr)
				# The animal sweeps toward -side; stay on the side it has already
				# passed (behind it) so its motion never chases the rider down.
				var hit:bool
				if float(c.side)>0.0: hit=off<=rel_animal+2.0
				else: hit=off>=rel_animal-2.0
				if hit: cost+=500.0 if cs-s.s<34.0 else 18.0
		if cost<best_cost:
			best_cost=cost
			best=off
		off+=0.3
	var target:=now+best
	last_off=best
	return Vector2(clampf((target-s.x)*0.42-s.heading*0.46,-0.80,0.80),0.12)
func count_nodes(n:Node)->int:
	var c:=1
	for ch in n.get_children():c+=count_nodes(ch)
	return c
func data(id:String)->Dictionary:
	for g in Catalog.GAMES:
		if g.id==id:return g
	return {}
func run()->void:
	for id in ["surf","ski"]:
		var a:=make(id)
		var b:=make(id)
		var c:=make(id,456)
		check(a.course==b.course and a.phase==b.phase and a.course!=c.course,id+" seeded course reproducibility")
		check(a.course.size()>20 and float(a.course[-1].s)>900,id+" full-length course")
		var spaced:=true
		for j in range(1,a.course.size()):
			if float(a.course[j].s)-float(a.course[j-1].s)<18:spaced=false
		check(spaced,id+" obstacle recovery spacing")
		check(absf(a.normal_at(a.x,12).length()-1)<0.00001,id+" normalized terrain normal")
		check(a.height_at(a.x,0)!=a.height_at(a.x,10),id+" longitudinal terrain variation")
		go(a,48,Vector2(0.1,0.2))
		for i in 24:b.step(DT*2,Vector2(0.1,0.2))
		check(is_equal_approx(a.s,b.s) and is_equal_approx(a.y,b.y) and is_equal_approx(a.x,b.x),id+" stable fixed steps at 30/60 Hz")
		var l:=make(id);var r:=make(id)
		go(l,36,Vector2(-0.45,0));go(r,36,Vector2(0.45,0))
		check(l.x<r.x-1.0 and l.heading<0 and r.heading>0,id+" signed tilt carving")
		check(l.bank>0 and r.bank<0,id+" lean follows tilt")
		var f:=make(id);var q:=make(id)
		go(f,100,Vector2(0,1));go(q,100,Vector2(0,-1))
		check(f.speed>q.speed+2 and f.s>q.s,id+" forward acceleration and back braking")
		var bad:=make(id);go(bad,240,Vector2(1,0))
		check(bad.terminal and bad.terminal_reason==("trough" if id=="surf" else "off_piste"),id+" excessive right tilt fails")
		var old_score:=bad.score;var old_t:=bad.elapsed;var old_x:=bad.x
		go(bad,120,Vector2(-1,0))
		check(old_score==bad.score and old_t==bad.elapsed and bad.x==old_x,id+" terminal score and state frozen")
		check(bad.drain_events().has("wipeout" if id=="surf" else "ski_fall") and bad.drain_events().is_empty(),id+" terminal cue emitted once")
		var hit:=make(id)
		hit.course=[{"s":2.0,"x":hit.x,"radius":0.65,"top":3.8,"kind":"test"}]
		go(hit,40,Vector2.ZERO)
		check(hit.terminal and hit.terminal_reason=="obstacle",id+" collision with obstacle")
		var pass_by:=make(id)
		pass_by.course=[{"s":2.0,"x":pass_by.x+1.45,"radius":0.53,"top":1.0,"kind":"test"}]
		go(pass_by,40,Vector2.ZERO)
		check(not pass_by.terminal and pass_by.cleared==1 and pass_by.course_index==1,id+" safe passing clears obstacle once")
		check(pass_by.near_misses==1 and pass_by.drain_events().has("near_miss"),id+" close pass feedback")
		go(pass_by,20,Vector2.ZERO)
		check(pass_by.cleared==1 and pass_by.drain_events().is_empty(),id+" no duplicate passed obstacle cue")
		var swept:=make(id)
		swept.course=[{"s":2.0,"x":swept.x,"radius":0.54,"top":4.0,"kind":"test"}]
		var oy:=swept.y
		swept.s=4.0
		swept.check_obstacles(swept.x,0.0,oy)
		check(swept.terminal,id+" swept collision through obstacle")
		var good:=make(id);var peak:=0.0;var all_events:Array[String]=[]
		for i in 2100:
			good.step(DT,pilot(good))
			peak=maxf(peak,good.ground_gap())
			all_events.append_array(good.drain_events())
		check(not good.terminal and good.elapsed>=34.99 and good.score>300,id+" corrective tilt can finish 35 seconds")
		check(good.cleared>10 and good.score==good.s,id+" distance scoring and course progress")
		if id=="ski":
			check(peak>0.13 and good.landings>0,"ski natural ballistic jump and contact recovery")
			check(all_events.has("ski_air") and all_events.has("ski_land"),"ski air and landing events")
		else:
			check(peak<0.00001,"surf fin remains on moving surface")
			var lip:=make(id);go(lip,240,Vector2(-1,0))
			check(lip.terminal and lip.terminal_reason=="lip","surf wave-crest wipeout")
			check(absf(lip.height_at(-4,8,0)-lip.height_at(-4,8,2))>0.01,"surf time-varying wave")
		var finite:=true
		for seed_value in range(5):
			var z:=make(id,seed_value)
			var rng:=RandomNumberGenerator.new();rng.seed=seed_value
			for i in 2100:
				z.step(DT,Vector2(rng.randf_range(-1,1),rng.randf_range(-1,1)))
				if not Vector3(z.x,z.y,z.s).is_finite() or not is_finite(z.speed) or not is_finite(z.score) or z.speed>22.001 or z.speed<3.799:
					finite=false;break
				if z.terminal:break
		check(finite,id+" finite speed/position across five random seeds")
	var rock:=make("ski")
	rock.course=[{"s":2.0,"x":rock.x,"radius":0.54,"top":0.50,"kind":"rock"}]
	rock.s=4.0;rock.y=rock.height_at(rock.x,4)+3.0
	rock.check_obstacles(rock.x,0.0,rock.y)
	check(not rock.terminal and rock.cleared==1,"ski airborne clearance over low rock")
	var tree:=make("ski")
	tree.course=[{"s":2.0,"x":tree.x,"radius":0.54,"top":3.8,"kind":"tree"}]
	tree.s=4.0;tree.y=tree.height_at(tree.x,4)+3.0
	tree.check_obstacles(tree.x,0.0,tree.y)
	check(tree.terminal,"ski cannot clear tall tree at same jump height")
	var ski:=make("ski")
	check(ski.height_at(0,60)<ski.height_at(0,0)-10,"ski descends actual course grade")
	check(ski.height_at(ski.course_center(18)+7,18)>ski.height_at(ski.course_center(18),18),"ski raised off-piste banks")
	for id in ["surf","ski"]:
		var s:=Stage.new();root.add_child(s);s.setup(data(id),"low",123);s.set_active(true)
		var v:=s.glide_visual
		var before:=count_nodes(s)
		check(v.segments==16 and v.terrain.mesh.subdivide_width==44 and v.spray.size()==18,id+" bounded low quality geometry")
		check(v.markers.size()==9 and v.trail.size()==26 and v.limbs.size()==2,id+" pooled trail and obstacles, articulated rider")
		check(v.terrain_mat.shader!=null and v.terrain_mat.shader.resource_path.ends_with("ocean_glide.gdshader" if id=="surf" else "snow_glide.gdshader"),id+" dedicated heightfield shader")
		var old_cam:=s.camera.position
		for i in 120:s.advance(DT,pilot(s.glide_sim))
		check(count_nodes(s)==before and v.meshes.size()<10,id+" fixed node count and shared meshes")
		check(v.surface_updates>100 and v.pose_updates>100 and v.frame_node.position.is_finite(),id+" stage terrain and rider animation advance")
		check(v.mats.has("sun_orb") and v.mats.has("cloud_puff"),id+" sky sun and cloud decor")
		if id=="ski": check(v.mats.has("chalet_wood"),"ski alpine chalet decor")
		if id=="surf": check(v.mats.has("islandsand") and v.mats.has("boat_sail"),"surf islands beach and sailboat decor")
		check(is_equal_approx(float(v.terrain_mat.get_shader_parameter("progress")),s.glide_sim.s),id+" GPU terrain progress aligned with physics")
		check(s.camera.position.distance_to(old_cam)>0.04,id+" following camera responds to travel")
		s.glide_sim.end_run(false,"test_failure")
		s.advance(DT,Vector2.ZERO)
		check(v.crashed and not s.done,id+" visible crash before result")
		for i in 75:s.advance(DT,Vector2.ZERO)
		check(s.done and not s.success and v.crash_clock>=1.15,id+" crash animation then failure result")
		root.remove_child(s);s.free();await process_frame
		var hi:=Stage.new();root.add_child(hi);hi.setup(data(id),"high",123);hi.set_active(true)
		check(hi.glide_visual.terrain.mesh.subdivide_width==96 and hi.glide_visual.spray.size()==40,id+" high quality detail scales")
		# Advance authoritative physics directly and then sync through the stage.
		for i in 2099:hi.glide_sim.step(DT,pilot(hi.glide_sim))
		hi.advance(DT,pilot(hi.glide_sim))
		check(hi.done and hi.success and hi.score>300 and hi.glide_sim.won,id+" 35-second stage success and score")
		check(hi.drain_events().has("success") and hi.drain_events().is_empty(),id+" success event drain")
		root.remove_child(hi);hi.free();await process_frame
	var snd:=Sound.new();root.add_child(snd)
	for key in ["surf_carve","ski_carve","ski_air","ski_land","near_miss","wipeout","ski_fall"]:
		var wav:=snd.make_game_sound(key)
		check(wav.data.size()>3000 and wav.mix_rate==16000,key+" original audio cue")
	snd.game_cue("ski_air",{"sfx":false,"vibration":false})
	check(snd.cues.is_empty(),"glide audio settings gate")
	snd.free();await process_frame
	print("RESULT ",passed," passed / ",failed," failed")
	quit(0 if failed==0 else 1)
