extends SceneTree
const Layout=preload("res://scripts/maze_layout.gd")
const Ball=preload("res://scripts/maze_ball.gd")
const Visual=preload("res://scripts/maze_visual.gd")
const Stage=preload("res://scripts/stage.gd")
const Catalog=preload("res://scripts/catalog.gd")
const Pilot=preload("res://tests/maze_pilot.gd")
const Sound=preload("res://scripts/sound.gd")
const DT:=1.0/60.0
var passed:=0
var failed:=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
	if ok:passed+=1;print("PASS ",label)
	else:failed+=1;push_error("FAIL "+label)
func make(seed_value:int)->Layout:
	var l:=Layout.new();l.setup(seed_value);return l
func stage(seed_value:int,quality:="low")->Stage:
	var st:=Stage.new();root.add_child(st);st.setup(Catalog.GAMES[9],quality,seed_value);st.set_active(true);return st
func nodes(n:Node)->int:
	var c:=1
	for ch in n.get_children():c+=nodes(ch)
	return c
func step(st:Stage,tilt:Vector2,n:int)->void:
	for i in n:
		st.advance(DT,tilt)
		await physics_frame
func covered(l:Layout,p:Vector3)->bool:
	for run in l.wall_runs:
		var c:Vector3=run.p;var s:Vector3=run.size
		if absf(p.x-c.x)<s.x*0.5+0.001 and absf(p.z-c.z)<s.z*0.5+0.001:return true
	return false
func destroy(st:Stage)->void:
	root.remove_child(st);st.free();await process_frame
func run()->void:
	var a:=make(123);var b:=make(123);var c:=make(42)
	check(a.openings==b.openings and a.path==b.path and a.wall_runs==b.wall_runs,"maze same seed deterministic geometry")
	check(a.openings!=c.openings,"different seed changes maze")
	check(a.path.front()==Layout.START and a.path.back()==Layout.GOAL,"start and goal fixed")
	check(Layout.CELL-Layout.WALL>Layout.RADIUS*2+0.55,"sufficient physical corridor width")
	check(a.cell_at(a.center(Layout.START))==Layout.START and a.cell_at(a.center(Layout.GOAL))==Layout.GOAL,"grid/world inverse")
	check(a.shortest(Vector2i(-1,0),Layout.GOAL).is_empty(),"invalid route query safe")
	var connected:=true
	var reciprocal:=true
	var edges_closed:=true
	var routes_bounded:=true
	var path_valid:=true
	var geometry_exact:=true
	var merged:=true
	var signatures:={}
	var max_path:=0
	var max_runs:=0
	for seed_value in range(200):
		var l:=make(seed_value)
		signatures[str(l.openings)]=true
		max_path=maxi(max_path,l.path.size());max_runs=maxi(max_runs,l.wall_runs.size())
		if l.path.size()<12 or l.path.size()>20:routes_bounded=false
		if l.wall_runs.size()>40:merged=false
		for y in Layout.ROWS:
			for x in Layout.COLS:
				var cell:=Vector2i(x,y)
				if l.shortest(Layout.START,cell).is_empty():connected=false
				for d in 4:
					var next:Vector2i=cell+Layout.DIRS[d]
					var opened:=l.is_open(cell,d)
					if l.valid(next):
						if opened!=l.is_open(next,(d+2)%4):reciprocal=false
					elif opened:edges_closed=false
					var mid:=l.center(cell)+Vector3(Layout.DIRS[d].x,0,Layout.DIRS[d].y)*(Layout.CELL*0.5)
					# v4 no-wall boundary zones have no collision hull; every other edge follows the openings.
					if (covered(l,mid)==opened)!=l.boundary_zone_for(cell,d):geometry_exact=false
		for i in range(1,l.path.size()):
			var delta:=l.path[i]-l.path[i-1]
			var dir:=Layout.DIRS.find(delta)
			if dir<0 or not l.is_open(l.path[i-1],dir):path_valid=false
	check(connected,"200 seeds every cell reachable")
	check(reciprocal,"200 seeds reciprocal maze connections")
	check(edges_closed,"200 seeds no open outer boundary")
	check(routes_bounded,"200 seeds shortest path bounded to 12–20 cells")
	check(path_valid,"200 seeds path only uses open adjacent edges")
	check(geometry_exact,"200 seeds collision wall runs match all edge midpoints")
	check(merged,"200 seeds merged wall runs bounded")
	check(signatures.size()>190,"200 seeds yield high maze variety")
	print("METRIC layout seeds 200, unique ",signatures.size(),", longest shortest path cells ",max_path,", max merged wall runs ",max_runs)
	root.size=Vector2i(540,960)
	await process_frame
	var st:=stage(123)
	var v:=st.maze_visual;var native_ball:=v.ball
	check(st.ball==native_ball and st.ball is RigidBody3D and native_ball.get_child(0) is CollisionShape3D,"native sphere and stage alias")
	check(native_ball.get_child(0).shape is SphereShape3D and is_equal_approx(native_ball.get_child(0).shape.radius,Layout.RADIUS),"native sphere collision radius")
	check(native_ball.continuous_cd and native_ball.contact_monitor and native_ball.max_contacts_reported>=8,"CCD and contact monitoring")
	check(native_ball.physics_material_override.friction>0.5 and native_ball.physics_material_override.bounce>0,"real friction and restitution")
	check(v.floor_body is StaticBody3D and v.floor_body.get_child_count()==1,"native floor")
	check(v.walls_body.get_child_count()==v.layout.wall_runs.size(),"single static wall body with merged hulls")
	check(v.wall_multimesh.multimesh.instance_count==v.layout.wall_runs.size() and v.cap_multimesh.multimesh.instance_count==v.layout.wall_runs.size(),"wall and cap batch draw instances")
	check(v.wall_multimesh.material_override is ShaderMaterial and v.ball_mesh.material_override is ShaderMaterial,"wood and steel procedural shaders")
	check(v.backdrop!=null and v.backdrop.material_override is ShaderMaterial and v.materials.has("goal_halo"),"studio backdrop and goal halo decor")
	check(v.beads.size()==10 and v.ball_mesh.mesh.radial_segments==20,"low quality particle and sphere budgets")
	check(st.camera.projection==Camera3D.PROJECTION_ORTHOGONAL and st.camera.keep_aspect==Camera3D.KEEP_HEIGHT,"fixed orthographic camera")
	var start:=st.ball.position
	var camera_position:=st.camera.position
	var node_count:=nodes(st)
	await step(st,Vector2.ZERO,30)
	check(st.ball.position.distance_to(start)<0.02 and native_ball.grounded,"neutral ball stays stationary and grounded")
	var p0:=st.ball.position
	await step(st,Vector2(-0.8,0),14)
	check(st.ball.position.x<p0.x-0.04 and native_ball.drive.x<0,"left tilt applies lateral gravity")
	check(native_ball.rolling_speed>0.05 and native_ball.angular_velocity.length()>0.05,"native translation and angular rolling")
	check(absf(native_ball.angular_velocity.length()*Layout.RADIUS-native_ball.rolling_speed)<0.9,"rolling angular and linear speeds consistent")
	check(native_ball.drive.y>0,"effective normal gravity component")
	var before:=native_ball.position
	await step(st,Vector2.ZERO,5)
	check(native_ball.position.x<before.x,"inertia persists after input release")
	# Fresh round isolates the high-energy wall test from the preceding gentle
	# acceleration and coast test. The impact must be engine-generated.
	await destroy(st)
	st=stage(123)
	v=st.maze_visual;native_ball=v.ball
	camera_position=st.camera.position;node_count=nodes(st)
	var ev:Array[String]=[]
	var max_speed:=0.0
	for i in 140:
		st.advance(DT,Vector2(-1,0));await physics_frame
		ev.append_array(st.drain_events())
		max_speed=maxf(max_speed,native_ball.rolling_speed)
	check(native_ball.position.x>=-Layout.WIDTH*0.5+Layout.RADIUS-0.20,"native wall prevents tunneling")
	check(native_ball.total_impacts>0 and ev.has("maze_hit"),"native wall contact produces impact cue")
	check(ev.size()<9,"persistent wall contact rate-limited")
	check(v.impact_bursts>=1 and v.last_hit_strength>0,"native contact drives pooled sparks")
	check(max_speed<=Ball.MAX_SPEED+0.20,"bounded ball speed")
	check(nodes(st)==node_count and v.pose_updates>=100,"stable scene node count and pose updates")
	check(st.camera.position==camera_position,"camera stays fixed while rolling")
	var paused:=st.ball.position
	st.set_active(false)
	for i in 30:await physics_frame
	check(st.ball.freeze and st.ball.position.distance_to(paused)<0.00001,"pause freezes actual rigid body")
	st.set_active(true)
	await step(st,Vector2(1,0),45)
	check(not st.ball.freeze and st.ball.position.x>paused.x+0.25,"resume restores actual controls")
	native_ball.set_tilt(Vector2(NAN,INF))
	check(native_ball.requested_tilt==Vector2.ZERO,"nonfinite sensor input sanitized")
	st.ball.position=st.goal+Vector3(0,0.5,0);st.advance(DT,Vector2.ZERO)
	check(not st.done,"goal rejects elevated ball")
	st.ball.position=st.goal;st.advance(DT,Vector2.ZERO)
	check(st.done and st.success and st.score>0,"goal succeeds with original score formula")
	check(st.ball.freeze and st.maze_visual.clearing and not st.result_ready(),"clear freezes ball and delays result for visible animation")
	check(st.drain_events().has("maze_clear") and st.drain_events().is_empty(),"clear cue emitted once")
	var clear_score:=st.score;var clear_time:=st.time
	for i in 20:st.advance(DT,Vector2.ZERO)
	check(v.clear_ring.visible and v.clear_elapsed>0.3 and not st.result_ready(),"clear expanding ring animation")
	for i in 40:st.advance(DT,Vector2.ZERO)
	check(st.result_ready() and not v.clear_ring.visible,"clear animation ends and result ready")
	check(st.score==clear_score and st.time==clear_time and nodes(st)==node_count,"terminal score and node count remain fixed")
	st.set_active(true)
	check(st.ball.freeze,"completed round cannot accidentally unfreeze")
	await destroy(st)
	st=stage(7)
	st.time=34.999
	st.advance(DT,Vector2.ZERO)
	check(st.done and not st.success and st.time==35 and st.score==0 and st.result_ready(),"35-second timeout unchanged")
	await destroy(st)
	# Real native physics complete runs. This test controller is only in tests.
	var all_won:=true
	var all_safe:=true
	var min_time:=100.0
	var max_time:=0.0
	var scores_ok:=true
	for seed_value in [0,1,2,3,4,5,6,7,8,9,42,123]:
		st=stage(seed_value)
		var pilot:=Pilot.new()
		for i in 2100:
			st.advance(DT,pilot.input_for(st.ball,st.maze_visual.layout))
			await physics_frame
			var p:=st.ball.position
			if not p.is_finite() or not st.ball.linear_velocity.is_finite() or absf(p.x)>Layout.WIDTH*0.5 or absf(p.z)>Layout.DEPTH*0.5 or p.y<0:
				all_safe=false
			if st.done:break
		if not st.success:all_won=false
		if st.success and not is_equal_approx(st.score,1000.0-st.time*12.0):scores_ok=false
		min_time=minf(min_time,st.time);max_time=maxf(max_time,st.time)
		print("RUN seed ",seed_value," cells ",st.maze_visual.layout.path.size()," seconds %.3f"%st.time," won ",st.success)
		await destroy(st)
	check(all_won,"12 native physics reference-pilot mazes clear within 35 seconds")
	check(all_safe,"12 runs finite and contained inside native walls")
	check(scores_ok,"12 runs original speed-based score formula")
	print("METRIC 12 pilot times %.3f–%.3f s"%[min_time,max_time])
	var fast:=stage(123)
	fast.ball.linear_velocity=Vector3(-40,0,0)
	await step(fast,Vector2(-1,0),30)
	check(fast.ball.position.x>=-Layout.WIDTH*0.5+Layout.RADIUS-0.20 and fast.ball.position.is_finite(),"CCD + speed cap contain high injected velocity")
	await destroy(fast)
	var hi:=stage(123,"high")
	check(hi.maze_visual.beads.size()==24 and hi.maze_visual.ball_mesh.mesh.radial_segments==56,"high quality mesh and particle budget")
	var med:=stage(123,"medium")
	check(med.maze_visual.beads.size()==16 and med.maze_visual.ball_mesh.mesh.radial_segments==28,"medium quality mesh and particle budget")
	await destroy(med)
	# Camera frames entire physical board at phone aspect. Resize is applied live.
	for size in [Vector2i(540,960),Vector2i(540,1150),Vector2i(720,1280),Vector2i(960,600)]:
		root.size=size;await process_frame;hi.resize_maze_camera()
		var fit:=true
		var logical:=root.get_visible_rect().size
		for x in [-1,1]:
			for z in [-1,1]:
				var p:=hi.camera.unproject_position(Vector3(x*(Layout.WIDTH*0.5+0.44),0,z*(Layout.DEPTH*0.5+0.44)))
				if p.x<1 or p.y<1 or p.x>logical.x-1 or p.y>logical.y-1:fit=false
		check(fit,"all board corners visible at "+str(size))
	await destroy(hi)
	var snd:=Sound.new();root.add_child(snd)
	for key in ["maze_tap","maze_hit","maze_clear"]:
		var wav:=snd.make_game_sound(key)
		check(wav.data.size()>3000 and wav.mix_rate==16000,key+" original audio cue")
	var loop:=snd.make_flight_loop("maze")
	check(loop.data.size()==64000 and loop.loop_mode==AudioStreamWAV.LOOP_FORWARD,"maze generated rolling loop")
	snd.update_maze_bed(2.0,{"sfx":false,"sfx_volume":1.0})
	snd.game_cue("maze_hit",{"sfx":false,"vibration":false})
	check(snd.flight_loops.is_empty() and snd.cues.is_empty() and not snd.flight_bed.playing,"Settings disables maze audio/haptic requests")
	snd.update_maze_bed(2.0,{"sfx":true,"sfx_volume":0.5})
	check(snd.flight_loops.has("maze") and snd.flight_bed.playing,"rolling sound lazy generated and started")
	snd.update_maze_bed(0.01,{"sfx":true,"sfx_volume":0.5})
	check(not snd.flight_bed.playing and snd.bed_kind=="","rolling sound stops at rest")
	# Allow the real audio server to retire the stopped playback.
	OS.delay_msec(300)
	for i in 6:await process_frame
	snd.free();await process_frame
	OS.delay_msec(200)
	for i in 6:await process_frame
	print("RESULT ",passed," passed / ",failed," failed")
	quit(0 if failed==0 else 1)
