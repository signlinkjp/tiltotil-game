extends SceneTree
# v5 feedback-upgrade suite:
#  1. glass carry: much stricter spill + tip-over ("upside down") gush on wild/abrupt tilt
#  2. animals face their running direction (glass critters, ski wildlife)
#  3. in-play guidance: frameless 3D arrow only, green / yellow / red by state
#  4. gravity maze: wall-less cliff zones are visibly cliffs (no red guardrail)
#  5. gravity maze: widened-room round hole in the centre
#  6. gravity maze: user-confirmed Safari tuner values + maze-only input profile
const Coach=preload("res://scripts/live_coach.gd")
const Catalog=preload("res://scripts/catalog.gd")
const Stage=preload("res://scripts/stage.gd")
const BalanceSim=preload("res://scripts/balance_sim.gd")
const GlideSim=preload("res://scripts/glide_sim.gd")
const MazeLayout=preload("res://scripts/maze_layout.gd")
const MazeVisual=preload("res://scripts/maze_visual.gd")
const MazeBall=preload("res://scripts/maze_ball.gd")
const Motion=preload("res://scripts/motion.gd")
const Guide=preload("res://scripts/guide_arrow_3d.gd")
const DT:=1.0/60.0
const NEUTRAL:=Vector3(0,0,-9.8)
var passed:=0
var failed:=0

func _initialize()->void: call_deferred("run")

func check(ok:bool,name:String)->void:
	if ok: passed+=1; print("PASS ",name)
	else: failed+=1; push_error("FAIL "+name)

func game_by_id(id:String)->Dictionary:
	for g in Catalog.GAMES:
		if g.id==id: return g
	return {}

func nodes(n:Node)->int:
	var c:=1
	for ch in n.get_children(): c+=nodes(ch)
	return c

func mesh_count(n:Node)->int:
	var c:=1 if n is MeshInstance3D else 0
	for ch in n.get_children(): c+=mesh_count(ch)
	return c

func new_stage(id:String,quality:="low",seed_value:int=123)->Stage:
	var st:=Stage.new(); root.add_child(st)
	st.setup(game_by_id(id),quality,seed_value); st.set_active(true)
	return st

func free_stage(st:Stage)->void:
	st.set_active(false); root.remove_child(st); st.free(); await process_frame

func glass_sim_run(tilt_fn:Callable,frames:int,course:Array=[])->BalanceSim:
	var s:=BalanceSim.new(); s.setup("glass",123)
	if not course.is_empty(): s.course=course
	var acc:=0.0
	for i in frames:
		var t:Vector2=tilt_fn.call(s,i)
		acc+=DT
		while acc>=BalanceSim.STEP-0.0000001 and not s.terminal:
			acc-=BalanceSim.STEP
			s.tick_glass(BalanceSim.STEP,t)
		if s.terminal: break
	return s

# ---------------------------------------------------------------- 1. glass v5
func test_glass_v5()->void:
	check(BalanceSim.GLASS_FULL_DEPTH>0.96 and BalanceSim.GLASS_FULL_DEPTH<=1.15,"v5 glass is filled closer to the rim")
	check(BalanceSim.GLASS_OVERFLOW_RATE>60.0 and BalanceSim.GLASS_SPRING>46.0,"v5 spill rate and slosh spring raised")
	check(BalanceSim.GLASS_TIP_SLOSH>0.0 and BalanceSim.GLASS_TIP_TILT<1.0 and BalanceSim.GLASS_TIP_HOLD>0.0,"v5 glass tip-over thresholds exist")
	var neutral:=glass_sim_run(func(s,i): return Vector2.ZERO, 120)
	check(not neutral.terminal and is_equal_approx(neutral.water,100.0),"v5 glass neutral still holds every drop")
	var mild:=glass_sim_run(func(s,i): return Vector2(0.35,0.0), 180)
	check(not mild.glass_tipped and mild.water>94.0,"v5 gentle tilt (0.35) does not tip the glass")
	var mid:=glass_sim_run(func(s,i): return Vector2(0.55,0.0), 120)
	check(not mid.glass_tipped and mid.water<95.5,"v5 moderate tilt (0.55) starts spilling early")
	check("spill" in mid.events or mid.spill>0.1,"v5 moderate tilt fires the spill cue")
	var strong:=glass_sim_run(func(s,i): return Vector2(0.75,0.0), 150)
	check(strong.glass_tipped and "glass_flip" in strong.events,"v5 strong tilt knocks the glass over")
	check(strong.water<25.0 or strong.terminal,"v5 knocked-over glass dumps the water in one gush")
	check(strong.glass_tip_dir.x>0.8,"v5 glass falls toward the tilt direction")
	var full:=glass_sim_run(func(s,i): return Vector2(1.0,0.0), 2100)
	check(full.glass_tipped and full.terminal and full.terminal_reason=="empty" and full.water==0.0,"v5 full tilt: glass flips upside down and empties the run")
	check(full.elapsed<1.6,"v5 full tilt spills everything within ~1.5 s (was ~35 s)")
	check("glass_flip" in full.events,"v5 flip cue emitted")
	var rev:=glass_sim_run(func(s,i): return Vector2(0.85 if (i/14)%2==0 else -0.85,0.0), 300)
	check(rev.glass_tipped and rev.terminal,"v5 abrupt left/right reversals flip the glass")
	var saw:=glass_sim_run(func(s,i): return Vector2(0.85 if (i/14)%2==0 else -0.85,0.0), 15)
	check(saw.glass_tip>=0.0 and saw.glass_tip<=1.0,"v5 tip progress stays normalised")
	# gentle lane-steering bot still completes the 35 s course
	var course:Array=[]
	var d:=13.0
	for i in 20:
		course.append({"distance":d,"x":float(((i+(i%3))%3)-1)*2.2,"width":0.96,"kind":"bump" if i%4==2 else "crate"})
		d+=9.6
	var good:=BalanceSim.new(); good.setup("glass",123)
	for i in 2100:
		var target:=0.0
		if good.course_index<good.course.size():
			var o:Dictionary=good.course[good.course_index]
			if float(o.distance)-good.distance<12: target=-2.0 if float(o.x)>=0 else 2.0
		good.step(DT,Vector2(clampf((target-good.player.x)*0.4-good.player_vel.x*0.1,-0.65,0.65),0))
		if good.terminal: break
	check(not good.terminal and good.water>=85.0 and good.distance>140.0,"v5 careful lane steering still finishes with most water")
	# Visual: glass root lives on the tray, tips upside down and gushes pooled droplets.
	root.size=Vector2i(540,960)
	var st:=new_stage("glass","low",123)
	var sim:BalanceSim=st.balance_sim
	var vis=st.balance_visual
	check(vis.glass_root!=null and vis.glass_root.is_ancestor_of(vis.liquid) and vis.glass_root.is_ancestor_of(vis.glass_shell),"v5 glass shell and liquid share a pivot root")
	var before_nodes:=nodes(st)
	var tipped_frame:=-1
	for i in 120:
		st.advance(DT,Vector2(0.97,0.1)); await physics_frame
		if sim.glass_tipped and sim.glass_tip>0.9: tipped_frame=i; break
	check(sim.glass_tipped and tipped_frame>=0,"v5 visual: hard tilt reaches the overturned pose")
	check(vis.glass_root.rotation.length()>2.6 and vis.glass_root.position.y>1.0,"v5 visual: glass is turned upside down and lifted over the tray")
	var live_gush:=0
	for q in vis.gush:
		if float(q.life)>0.0: live_gush+=1
	check(vis.gush.size()>=12 and live_gush>0,"v5 visual: upside-down gush throws pooled droplets")
	check(vis.gush.size()==(26 if st.quality=="high" else 18 if st.quality=="medium" else 12),"v5 gush pool is fixed per quality")
	check(nodes(st)==before_nodes,"v5 tip-over keeps a fixed node count")
	await free_stage(st)

# ---------------------------------------------------------------- 2. animal facing
func test_animal_facing()->void:
	var st:=new_stage("glass","low",123)
	var v=st.balance_visual
	var seen:=0
	var facing_ok:=true
	var worst:=1.0
	for i in 720:
		var b:BalanceSim=st.balance_sim
		var target:=0.0
		if b.course_index<b.course.size():
			var o:Dictionary=b.course[b.course_index]
			if float(o.distance)-b.distance<12: target=-2.0 if float(o.x)>=0 else 2.0
		st.advance(DT,Vector2(clampf((target-b.player.x)*0.4-b.player_vel.x*0.1,-0.65,0.65),0))
		for c in v.critters:
			if not bool(c.active): continue
			var facing:Vector3=(c.root.global_transform.basis * Vector3(0,0,1)).normalized()
			var move:=Vector3(-float(c.dir),0.0,0.0)
			var dot:=facing.dot(move)
			worst=minf(worst,dot)
			if dot<0.9: facing_ok=false
			seen+=1
		if st.done: break
	check(seen>30,"v5 glass critters animate during play")
	check(facing_ok and worst>0.9,"v5 glass critters always face their running direction (worst dot %.3f)"%worst)
	await free_stage(st)
	# Ski wildlife: model forward (+Z) vs travel direction.
	var st2:=new_stage("ski","low",123)
	var gsim:GlideSim=st2.glide_sim
	var gv=st2.glide_visual
	var wild_seen:=0
	var wild_ok:=true
	var wild_worst:=1.0
	for i in 1800:
		st2.advance(DT,Vector2(clampf((gsim.course_center(gsim.s+8.0)-gsim.x)*0.4-gsim.heading*0.3,-0.4,0.4),0.15))
		for rig in gv.wild_rigs:
			if not rig.root.visible: continue
			var found:Dictionary={}
			for c in gsim.crossings:
				if int(c.state)==1 and String(c.kind)==String(rig.kind): found=c; break
			if found.is_empty(): continue
			var facing:Vector3=(rig.root.global_transform.basis * Vector3(0,0,1)).normalized()
			var move:=Vector3(-float(found.side),0.0,0.0)
			var dot2:=facing.dot(move)
			wild_worst=minf(wild_worst,dot2)
			if dot2<0.9: wild_ok=false
			wild_seen+=1
		if gsim.terminal or gsim.s>160.0: break
	check(wild_seen>10,"v5 ski wildlife crosses the piste during play")
	check(wild_ok and wild_worst>0.9,"v5 ski wildlife faces its running direction (worst dot %.3f)"%wild_worst)
	await free_stage(st2)

# ---------------------------------------------------------------- 3. frameless 3D arrow
func test_guide_arrow()->void:
	check(Guide.COL_GREEN.g>0.7 and Guide.COL_GREEN.r<0.4 and Guide.COL_GREEN.b<0.5,"v5 arrow stable colour is green")
	check(Guide.COL_YELLOW.r>0.9 and Guide.COL_YELLOW.g>0.7 and Guide.COL_YELLOW.b<0.3,"v5 arrow warning colour is yellow")
	check(Guide.COL_RED.r>0.9 and Guide.COL_RED.g<0.35 and Guide.COL_RED.b<0.35,"v5 arrow danger colour is red")
	for g in Catalog.GAMES:
		root.size=Vector2i(960,540) if g.land else Vector2i(540,960)
		var st:=new_stage(g.id,"low",123)
		var g3=st.guide3d
		check(g3!=null and g3.get_parent()==st.camera,"%s arrow floats as a camera-space 3D node"%g.id)
		check(mesh_count(g3)>=2 and not (g3.arrow.get_child(0) is Control),"%s arrow is real 3D geometry"%g.id)
		check(g3.outline_meshes.size()>=1 and g3.outline_meshes[0].material_override==g3.outline_mat and g3.outline_meshes[0].material_override.shading_mode==BaseMaterial3D.SHADING_MODE_UNSHADED and not g3.outline_mat.grow and is_equal_approx(g3.outline_mat.grow_amount,0.0),"%s arrow carries a solid black outline layer (v8: explicit geometry, no normal growth)"%g.id)
		if g.id=="maze":
			# v6: Gravity Maze never shows the guide arrow.
			st.set_guide_state(Vector2.RIGHT,2,Vector2.ZERO,"run")
			for i in 20: st.advance(DT,Vector2.ZERO)
			check(not g3.visible and g3.mode=="off","maze never shows the 3D guide arrow even with a command")
			await free_stage(st)
			continue
		if g.id=="log":
			# v6: Log Balance is a single left/right arrow + big coloured word.
			st.set_guide_state(Vector2.RIGHT,0,Vector2.ZERO,"run")
			for i in 20: st.advance(DT,Vector2.ZERO)
			check(g3.visible and g3.level==0 and g3.mat.albedo_color==Guide.COL_GREEN and g3.text_node.text=="右!!" and g3.text_node.modulate==Guide.COL_GREEN,"log arrow green with 右!! for a right tilt")
			check(absf(angle_difference(g3.arrow.rotation.z,-PI*0.5))<0.2,"log arrow points right for a right tilt")
			st.set_guide_state(Vector2.LEFT,1,Vector2.ZERO,"run")
			for i in 20: st.advance(DT,Vector2.ZERO)
			check(g3.visible and g3.level==1 and g3.mat.albedo_color==Guide.COL_YELLOW and g3.text_node.text=="左!!" and g3.text_node.modulate==Guide.COL_YELLOW,"log arrow yellow with 左!! for a left tilt")
			check(absf(angle_difference(g3.arrow.rotation.z,PI*0.5))<0.2,"log arrow points left for a left tilt")
			st.set_guide_state(Vector2(0,1),2,Vector2.ZERO,"run")
			for i in 20: st.advance(DT,Vector2.ZERO)
			check(not g3.visible and not g3.text_node.visible,"log guide ignores fore/aft-only commands")
			st.set_guide_state(Vector2.RIGHT,2,Vector2.ZERO,"end")
			for i in 2: st.advance(DT,Vector2.ZERO)
			check(not g3.visible and not g3.text_node.visible,"log arrow hides when the cue phase is end")
			await free_stage(st)
			continue
		st.set_guide_state(Vector2.RIGHT,0,Vector2.ZERO,"run")
		for i in 20: st.advance(DT,Vector2.ZERO)
		check(g3.visible and g3.level==0 and g3.mat.albedo_color==Guide.COL_GREEN and g3.mat.emission==Guide.COL_GREEN,"%s arrow green when stable"%g.id)
		var he:Vector2=g3._layout()
		check(g3.base_scale>he.x*0.25 and g3.base_scale<he.x*0.85,"%s arrow is large (scale %.2f vs half-height %.2f)"%[g.id,g3.base_scale,he.x])
		check(absf(angle_difference(g3.arrow.rotation.z,-PI*0.5))<0.2,"%s arrow points right for a right tilt"%g.id)
		st.set_guide_state(Vector2.LEFT,1,Vector2.ZERO,"run")
		for i in 20: st.advance(DT,Vector2.ZERO)
		check(g3.level==1 and g3.mat.albedo_color==Guide.COL_YELLOW,"%s arrow yellow on warning"%g.id)
		check(absf(angle_difference(g3.arrow.rotation.z,PI*0.5))<0.2,"%s arrow points left for a left tilt"%g.id)
		st.set_guide_state(Vector2(0,1),2,Vector2.ZERO,"run")
		for i in 20: st.advance(DT,Vector2.ZERO)
		check(g3.level==2 and g3.mat.albedo_color==Guide.COL_RED,"%s arrow red on danger"%g.id)
		check(absf(angle_difference(g3.arrow.rotation.z,0.0))<0.2,"%s arrow points up for a forward tilt"%g.id)
		check(g3.base_scale>he.x*0.30,"%s danger arrow grows"%g.id)
		st.set_guide_state(Vector2(0,-1),0,Vector2.ZERO,"run")
		for i in 20: st.advance(DT,Vector2.ZERO)
		check(absf(angle_difference(g3.arrow.rotation.z,PI))<0.2,"%s arrow points down for a back tilt"%g.id)
		# phase end hides the arrow
		st.set_guide_state(Vector2.RIGHT,2,Vector2.ZERO,"end")
		st.advance(DT,Vector2.ZERO)
		check(not g3.visible,"%s arrow hides when the cue phase is end"%g.id)
		# no direction command: level 0 slowly turns (steady emblem); danger with actual tilt points back against it
		st.set_guide_state(Vector2.ZERO,0,Vector2.ZERO,"run")
		for i in 10: st.advance(DT,Vector2.ZERO)
		var a0:float=g3.arrow.rotation.z
		for i in 20: st.advance(DT,Vector2.ZERO)
		check(g3.visible and absf(angle_difference(g3.arrow.rotation.z,a0))>0.05,"%s steady green arrow slowly turns"%g.id)
		st.set_guide_state(Vector2.ZERO,1,Vector2(1.0,0.0),"run")
		for i in 25: st.advance(DT,Vector2.ZERO)
		check(absf(angle_difference(g3.arrow.rotation.z,PI*0.5))<0.3,"%s warning without command points back against the current tilt"%g.id)
		await free_stage(st)
	# Default physical mapping: a real cue drives the arrow through main.update_hud (no card).
	root.size=Vector2i(540,960)
	var app=load("res://main.tscn").instantiate(); root.add_child(app)
	app.set_physics_process(false)
	var Settings=preload("res://scripts/settings.gd")
	app.settings=Settings.new("user://test-v5.cfg")
	app.settings.values.bgm=false; app.settings.values.sfx=false; app.settings.values.vibration=false
	app.settings.values.quality="high"; app.settings.values.language="ja"
	app.sound.apply_values(app.settings.values)
	await process_frame
	app.home(); await process_frame
	app.select_game(game_by_id("tower")); await process_frame
	for i in 65: app.motion.feed(Vector3(0,0,-9.8),Vector3(0,0,-9.8),Vector3.ZERO,DT)
	app.set_ready(true); app.start_game(); await process_frame
	var ts:BalanceSim=app.stage.balance_sim
	ts.tower_com=Vector2(-0.8,0); ts.tower_offsets.fill(Vector2.ZERO); ts.tower_vels.fill(Vector2.ZERO)
	ts.tower_offsets[0]=Vector2(-0.5,0); ts.tower_vels[0]=Vector2(-0.2,0); ts.danger=0.92; ts.elapsed=16.0; ts.terminal=false
	app.stage.balance_visual.update(ts,0.0)
	app.live_coach.reset(); app.update_hud()
	for i in 10: app.stage.guide3d.advance(DT)
	app.update_hud()
	var ag=app.stage.guide3d
	check(app.guide==null and ag.visible and ag.level==2 and ag.mat.albedo_color==Guide.COL_RED,"v5 app play: live coach drives the red 3D arrow with no framed card")
	check(ag.command==Vector2.RIGHT and absf(angle_difference(ag.arrow.rotation.z,-PI*0.5))<0.3,"v5 app play: arrow direction follows the live coach command")
	app.motion.invert_x=true
	app.update_hud()
	check(ag.command==Vector2.LEFT,"v5 app play: physical inversion flips the arrow command")
	app.motion.invert_x=false
	# v5 maze tuning: the tuned input profile applies only while the gravity
	# maze is selected; glass carry and the other eight keep the shared filter.
	app.select_game(game_by_id("maze")); await process_frame
	check(app.motion.tilt_limit_deg==Motion.MAZE_TILT_LIMIT_DEG and app.motion.sensitivity_override==Motion.MAZE_SENSITIVITY,"v5 app: maze selection activates the tuned input profile (30 deg / 1.5)")
	app.select_game(game_by_id("glass")); await process_frame
	check(app.motion.tilt_limit_deg==Motion.TILT_LIMIT_DEG and app.motion.sensitivity_override<0.0 and app.motion.sensitivity==app.settings.values.sensitivity,"v5 app: glass carry keeps shared 16 deg profile and player sensitivity")
	app.home(); await process_frame
	app.sound.shutdown_audio(); app.queue_free(); await process_frame
	await create_timer(0.3).timeout
	for suffix in ["",".tmp",".bak",".bak.tmp"]: DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test-v5.cfg"+suffix))

# ---------------------------------------------------------------- 4+5. maze v5
func test_maze_v5()->void:
	var room_ok:=true
	var center_ok:=true
	var bounds_ok:=true
	var wall_ok:=true
	for seed_value in range(100):
		var l:=MazeLayout.new(); l.setup(seed_value)
		if l.room.is_empty(): room_ok=false
		if l.path.size()<12 or l.path.size()>20: bounds_ok=false
		if l.wall_runs.size()>40: wall_ok=false
		var cc:Vector2i=l.room.get("cell",Vector2i(-9,-9))
		var center_holes:=0
		for h in l.holes:
			if bool(h.get("center",false)):
				center_holes+=1
				if h.cell!=cc: center_ok=false
				if Vector2(h.pos.x-l.center(cc).x,h.pos.z-l.center(cc).z).length()>0.001: center_ok=false
				if float(h.radius)<=MazeLayout.HOLE_RADIUS: center_ok=false
				if h.cell==MazeLayout.START or h.cell==MazeLayout.GOAL: center_ok=false
				if absi(MazeLayout.START.x-h.cell.x)+absi(MazeLayout.START.y-h.cell.y)<=1: center_ok=false
		if center_holes!=1: center_ok=false
		# the room really is widened: both unused sides opened to neighbours
		var od:Array=l.room.get("open_dirs",[])
		if od.size()!=2: room_ok=false
		for dd in od:
			if not l.is_open(cc,int(dd)): room_ok=false
		# centre hole cell lies on the shortest path
		var on:=false
		for p in l.path:
			if p==cc: on=true
		if not on: center_ok=false
	check(room_ok,"v5 100 seeds: every maze has a widened room with two opened sides")
	check(center_ok,"v5 100 seeds: exactly one round hole sits at the widened room centre on the path")
	check(bounds_ok,"v5 100 seeds: shortest path stays bounded 12-20 cells")
	check(wall_ok,"v5 100 seeds: merged wall runs stay bounded")
	# centre hole triggers a real hole fall
	root.size=Vector2i(540,960)
	var st:=new_stage("maze","low",123)
	var mv=st.maze_visual
	var layout=mv.layout
	var chole:Dictionary={}
	for h in layout.holes:
		if bool(h.get("center",false)): chole=h; break
	mv.ball.position=Vector3(chole.pos.x,0.323,chole.pos.z); mv.ball.linear_velocity=Vector3.ZERO
	st.advance(DT,Vector2.ZERO)
	check(mv.falling and mv.fall_kind=="hole","v5 centre hole triggers a fall")
	check(st.drain_events().has("maze_fall"),"v5 centre hole emits the fall cue")
	await free_stage(st)
	# visuals: cliff zone without red guardrail + centre-hole warning ring
	var hi:=new_stage("maze","high",123)
	var v=hi.maze_visual
	check(v.hole_nodes.size()==v.layout.holes.size() and v.zone_nodes.size()==v.layout.no_wall_zones.size(),"v5 maze hole/zone visual counts unchanged")
	check(v.materials.has("cliff_abyss") and v.materials.has("cliff_deep") and v.materials.has("cliff_edge"),"v5 cliff zone has abyss and bright cut edge materials")
	check(v.materials.has("cliff_hazard_a") and v.materials.has("cliff_hazard_b") and v.materials.has("cliff_arrow"),"v5 cliff zone has floor hazard stripes and fall arrows")
	check(v.materials.has("hole_center_ring") and not v.materials.has("zone_stripe") and not v.materials.has("zone_post"),"v5 red guardrail materials are gone; centre hole ring added")
	var ring_found:=false
	for n in v.find_children("HoleCenterRing","MeshInstance3D",true,false):
		ring_found=true
	check(ring_found,"v5 centre hole warning ring node exists")
	# every zone node has visual children and none uses the old red stripe material
	var zone_ok:=true
	for zn in v.zone_nodes:
		var cnt:=0
		for ch in zn.get_children():
			cnt+=1
			if ch is MeshInstance3D and ch.material_override==v.materials.get("zone_stripe"): zone_ok=false
		if cnt<6: zone_ok=false
	check(zone_ok,"v5 cliff zones are built from abyss, edge, hazard stripes and arrows")
	await free_stage(hi)

# ---------------------------------------------------------------- 6. maze tuned v5
func test_maze_tuned()->void:
	check(is_equal_approx(MazeBall.MAX_ANGLE,1.3) and is_equal_approx(MazeBall.MAX_SPEED,12.0) and is_equal_approx(MazeBall.ROLL_RESIST,0.16) and is_equal_approx(MazeBall.TILT_RESPONSE,40.0),"v5 tuned maze ball constants (MAX_ANGLE 1.3 / MAX_SPEED 12 / ROLL_RESIST 0.16 / TILT_RESPONSE 40)")
	root.size=Vector2i(540,960)
	var st:=new_stage("maze","low",123)
	var ball=st.maze_visual.ball
	check(is_equal_approx(ball.linear_damp,0.12) and is_equal_approx(ball.angular_damp,0.085),"v5 tuned maze damping (linear_damp 0.12 / angular_damp 0.085)")
	check(is_equal_approx(ball.physics_material_override.friction,1.2) and is_equal_approx(ball.physics_material_override.bounce,0.4),"v5 tuned maze ball material (friction 1.2 / bounce 0.4)")
	var floor_pm=st.maze_visual.floor_body.physics_material_override
	check(is_equal_approx(floor_pm.friction,1.2),"v5 tuned maze floor friction 1.2")
	var wall_pm=st.maze_visual.walls_body.physics_material_override
	# Godot adds both colliders' bounce: ball 0.4 + wall 0.0 = tuned wall restitution 0.4.
	check(is_equal_approx(wall_pm.bounce+ball.physics_material_override.bounce,0.4),"v5 tuned maze wall restitution combines to 0.4")
	await free_stage(st)
	# Maze-only input profile: TILT_LIMIT_DEG=30, sensitivity=1.5; other games unchanged.
	var m:=Motion.new()
	m.sensitivity=1.0
	for i in 70: m.feed(NEUTRAL,NEUTRAL,Vector3.ZERO,DT)
	var a16:=deg_to_rad(16.0)
	var tilt16:=Vector3(sin(a16)*9.8,0,-cos(a16)*9.8)
	for i in 20: m.feed(tilt16,tilt16,Vector3.ZERO,DT)
	check(m.output.length()>=0.95,"v5 default input profile unchanged (16 deg saturates with standard sensitivity)")
	m.set_maze_profile(true)
	m.reset()
	for i in 70: m.feed(NEUTRAL,NEUTRAL,Vector3.ZERO,DT)
	for i in 20: m.feed(tilt16,tilt16,Vector3.ZERO,DT)
	check(m.tilt_limit_deg==30.0 and m.sensitivity_override==1.5,"v5 maze input profile constants (TILT_LIMIT_DEG 30 / sensitivity 1.5)")
	check(absf(m.output.length()-(16.0/30.0)*1.5)<0.05,"v5 maze profile: 16 deg tilt gives 0.8 response (30 deg limit x 1.5)")
	var a20:=deg_to_rad(20.0)
	var tilt20:=Vector3(sin(a20)*9.8,0,-cos(a20)*9.8)
	for i in 20: m.feed(tilt20,tilt20,Vector3.ZERO,DT)
	check(m.output.length()>=0.95,"v5 maze profile: 20 deg tilt saturates")
	m.set_maze_profile(false)
	m.reset()
	for i in 70: m.feed(NEUTRAL,NEUTRAL,Vector3.ZERO,DT)
	for i in 20: m.feed(tilt16,tilt16,Vector3.ZERO,DT)
	check(m.tilt_limit_deg==Motion.TILT_LIMIT_DEG and m.sensitivity_override<0.0 and m.output.length()>=0.95,"v5 leaving maze restores shared input profile")

func run()->void:
	await test_glass_v5()
	await test_animal_facing()
	await test_guide_arrow()
	await test_maze_v5()
	await test_maze_tuned()
	print("RESULT ",passed," passed / ",failed," failed")
	quit(0 if failed==0 else 1)
