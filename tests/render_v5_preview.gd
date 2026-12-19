extends SceneTree
# Renders the TILTOTIL!! v5 feedback-upgrade preview set to TILT_RENDER_DIR:
# glass critter facing, glass tip-over / upside-down gush, frameless 3D tilt
# arrows in green / yellow / red, maze cliff zones + widened-room centre hole.
const Catalog=preload("res://scripts/catalog.gd")
const Settings=preload("res://scripts/settings.gd")
const MazePilot=preload("res://tests/maze_pilot.gd")
const Guide=preload("res://scripts/guide_arrow_3d.gd")
var output:String
var captured:=0
var app:Node
const NEUTRAL:=Vector3(0,0,-9.8)
const CFG:="user://test-render-v5.cfg"
const DT:=1.0/60.0

func _initialize()->void: call_deferred("run")

func capture(name:String)->bool:
	RenderingServer.render_loop_enabled=true
	await process_frame; await process_frame; await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	if im==null or im.is_empty(): return false
	var err:=im.save_png(output.path_join(name+".png"))
	print("RENDER ",name," ",im.get_size()," err=",err)
	if err==OK: captured+=1
	RenderingServer.render_loop_enabled=false
	return err==OK

func prepare()->void:
	for i in 60: app.motion.feed(NEUTRAL,NEUTRAL,Vector3.ZERO,DT)
	app.set_ready(true)

func begin_game(game:Dictionary,size:Vector2i):
	root.size=size
	app.home(); await process_frame
	app.select_game(game); await process_frame
	prepare(); app.start_game(); await process_frame

func game_by_id(id:String)->Dictionary:
	for g in Catalog.GAMES:
		if g.id==id: return g
	return {}

func run()->void:
	output=OS.get_environment("TILT_RENDER_DIR")
	if output.is_empty(): output="user://v5_preview"
	DirAccess.make_dir_recursive_absolute(output)
	root.size=Vector2i(960,540)
	app=load("res://main.tscn").instantiate(); root.add_child(app)
	app.set_physics_process(false)
	app.settings=Settings.new(CFG)
	app.settings.values.bgm=false; app.settings.values.sfx=false; app.settings.values.vibration=false
	app.settings.values.quality="high"; app.settings.values.language="ja"
	app.sound.apply_values(app.settings.values)

	# ---------------- 1) glass: critter facing (correct direction) ------------
	await begin_game(game_by_id("glass"),Vector2i(540,960))
	var gsim=app.stage.balance_sim
	var gv=app.stage.balance_visual
	var critter_shot:=false
	for i in 900:
		var target:=0.0
		if gsim.course_index<gsim.course.size():
			var o:Dictionary=gsim.course[gsim.course_index]
			if float(o.distance)-gsim.distance<12: target=-2.0 if float(o.x)>=0 else 2.0
		app.stage.advance(DT,Vector2(clampf((target-gsim.player.x)*0.4-gsim.player_vel.x*0.1,-0.65,0.65),0))
		var active_mid:=false
		for c in gv.critters:
			if bool(c.active):
				var cx:=float(c.root.position.x)
				if absf(cx)<3.0 and absf(cx)>1.6: active_mid=true
		if active_mid:
			critter_shot=true
			break
	app.live_coach.reset(); app.update_hud()
	if not await capture("10-glass-critter-facing-portrait"): quit(1); return
	for c in gv.critters:
		if bool(c.active):
			var facing:Vector3=c.root.global_transform.basis.z.normalized()
			var dir:float=float(c.dir)
			var move:=Vector3(-dir,0,0)
			print("CRITTER kind=",c.kind," dir=",dir," facing=",facing," dot_move=",facing.dot(move))
	print("GLASS critter_shot=",critter_shot," water=",gsim.water)
	app.home(); await process_frame

	# ---------------- 2) glass: tip-over -> upside down -> gush ----------------
	await begin_game(game_by_id("glass"),Vector2i(540,960))
	gsim=app.stage.balance_sim
	gv=app.stage.balance_visual
	var tipped_at:=-1
	for i in 120:
		app.stage.advance(DT,Vector2(0.97,0.10))
		if gsim.glass_tipped:
			if tipped_at<0: tipped_at=i
			if gsim.glass_tip>=0.55:
				break
		if gsim.terminal: break
	app.live_coach.reset(); app.update_hud()
	if not await capture("11-glass-tip-over-portrait"): quit(1); return
	print("GLASS tip1 tipped_at=",tipped_at," tip=",gsim.glass_tip," water=",gsim.water," dir=",gsim.glass_tip_dir," rot=",gv.glass_root.rotation," pos=",gv.glass_root.position)
	for i in 40:
		app.stage.advance(DT,Vector2(0.97,0.10))
		if gsim.glass_tip>=0.98 and gsim.water<40.0: break
		if gsim.terminal: break
	app.live_coach.reset(); app.update_hud()
	if not await capture("12-glass-upside-down-gush-portrait"): quit(1); return
	var gush_live:=0
	for q in gv.gush:
		if float(q.life)>0.0: gush_live+=1
	print("GLASS tip2 tip=",gsim.glass_tip," water=",gsim.water," terminal=",gsim.terminal," gush_live=",gush_live)
	app.home(); await process_frame

	# ---------------- 3) ski: crossing animal facing ---------------------------
	await begin_game(game_by_id("ski"),Vector2i(540,960))
	var ssim=app.stage.glide_sim
	var sv=app.stage.glide_visual
	for i in 400:
		var st:=Vector2(clampf((ssim.course_center(ssim.s+8.0)-ssim.x)*0.4-ssim.heading*0.3,-0.4,0.4),0.20)
		app.stage.advance(DT,st)
		var any_on:=false
		for c in ssim.crossings:
			if int(c.state)==1 and absf(float(c.s)-ssim.s)<16.0 and absf(ssim.s-float(c.s))>2.0: any_on=true
		if any_on and not ssim.terminal: break
	app.live_coach.reset(); app.update_hud()
	if not await capture("20-ski-animal-facing-portrait"): quit(1); return
	for rig in sv.wild_rigs:
		if rig.root.visible:
			var facing:Vector3=rig.root.global_transform.basis.z.normalized()
			var side:=0.0
			for c in ssim.crossings:
				if int(c.state)==1 and String(c.kind)==String(rig.kind) and absf(float(c.s)-ssim.s)<20.0:
					side=float(c.side)
			# side=+1 runs toward -X, side=-1 toward +X
			var move:=Vector3(-side,0,0)
			print("WILD kind=",rig.kind," side=",side," facing=",facing," dot_move=",facing.dot(move))
	app.home(); await process_frame

	# ---------------- 4) frameless 3D arrow: green / yellow / red (tower) ------
	await begin_game(game_by_id("tower"),Vector2i(540,960))
	var tsim=app.stage.balance_sim
	var tstates:=[
		["30-arrow-green-tower-portrait",Vector2(-0.45,0),Vector2(-0.25,0),Vector2(-0.10,0),0.40,8.0],
		["31-arrow-yellow-tower-portrait",Vector2(-0.55,0),Vector2(-0.30,0),Vector2(-0.15,0),0.75,12.0],
		["32-arrow-red-tower-portrait",Vector2(-0.80,0),Vector2(-0.50,0),Vector2(-0.20,0),0.92,16.0],
	]
	for sdef in tstates:
		tsim.tower_com=sdef[1]; tsim.tower_offsets.fill(Vector2.ZERO); tsim.tower_vels.fill(Vector2.ZERO)
		tsim.tower_offsets[0]=sdef[2]; tsim.tower_vels[0]=sdef[3]; tsim.danger=float(sdef[4]); tsim.elapsed=float(sdef[5])
		tsim.terminal=false
		app.stage.balance_visual.update(tsim,0.0)
		app.live_coach.reset(); app.update_hud()
		for i in 24: app.stage.guide3d.advance(DT)
		app.update_hud()
		for i in 2: app.stage.guide3d.advance(DT)
		var g3=app.stage.guide3d
		print("ARROW ",sdef[0]," level=",g3.level," col=",g3.mat.albedo_color," angle=",g3.arrow.rotation.z," scale=",g3.base_scale," visible=",g3.visible)
		if not await capture(String(sdef[0])): quit(1); return
	# calm hold (zero command, stable green emblem) on tower
	tsim.tower_com=Vector2.ZERO; tsim.tower_offsets.fill(Vector2.ZERO); tsim.tower_vels.fill(Vector2.ZERO); tsim.danger=0.0; tsim.elapsed=20.0
	app.stage.balance_visual.update(tsim,0.0); app.live_coach.reset(); app.update_hud()
	for i in 40: app.stage.guide3d.advance(DT)
	app.update_hud()
	if not await capture("33-arrow-green-steady-tower-portrait"): quit(1); return
	app.home(); await process_frame

	# landscape log: frameless arrow in play (yellow/danger)
	await begin_game(game_by_id("log"),Vector2i(960,540))
	var lsim=app.stage.balance_sim
	for i in 90:
		app.stage.advance(DT,Vector2(-lsim.player.x*1.4-lsim.player_vel.x*0.5-lsim.log_roll*0.6,-lsim.player.y-lsim.player_vel.y*0.3).limit_length(1))
	lsim.player=Vector2(-0.46,0.05); lsim.player_vel=Vector2.ZERO; lsim.log_roll=-0.12; lsim.elapsed=9.0; lsim.danger=0.3
	app.stage.balance_visual.update(lsim,DT); app.live_coach.reset(); app.update_hud()
	for i in 24: app.stage.guide3d.advance(DT)
	app.update_hud()
	if not await capture("34-arrow-green-log-landscape"): quit(1); return
	lsim.player=Vector2(0.76,0.10); lsim.player_vel=Vector2(0.12,0); lsim.log_roll=0.30; lsim.elapsed=12.0; lsim.danger=0.92
	app.stage.balance_visual.update(lsim,DT); app.live_coach.reset(); app.update_hud()
	for i in 24: app.stage.guide3d.advance(DT)
	app.update_hud()
	if not await capture("35-arrow-red-log-landscape"): quit(1); return
	app.home(); await process_frame

	# ---------------- 5) maze: cliff zones + widened-room centre hole -----------
	await begin_game(game_by_id("maze"),Vector2i(540,960))
	var mv=app.stage.maze_visual
	var layout=mv.layout
	print("MAZE seed=",layout.seed_value," path=",layout.path.size()," room=",layout.room," holes=",layout.holes.size()," zones=",layout.no_wall_zones," center_holes=",layout.holes.filter(func(h): return bool(h.get("center",false))).size())
	for h in layout.holes: print("  HOLE cell=",h.cell," pos=",h.pos," center=",h.get("center",false))
	app.stage.advance(DT,Vector2.ZERO)
	app.live_coach.reset(); app.update_hud()
	if not await capture("40-maze-room-hole-cliff-portrait"): quit(1); return
	# Drop the ball into the widened-room centre hole and catch it mid-fall.
	var chole:Dictionary={}
	for h in layout.holes:
		if bool(h.get("center",false)): chole=h; break
	if not chole.is_empty():
		mv.ball.position=Vector3(chole.pos.x,0.323,chole.pos.z); mv.ball.linear_velocity=Vector3.ZERO
		# A direct node teleport alone can be reverted by the server in windowed runs.
		PhysicsServer3D.body_set_state(mv.ball.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,Transform3D(Basis(),Vector3(chole.pos.x,0.323,chole.pos.z)))
		PhysicsServer3D.body_set_state(mv.ball.get_rid(),PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY,Vector3.ZERO)
		app.stage.advance(DT,Vector2.ZERO)
		for i in 16:
			app.stage.advance(DT,Vector2.ZERO); await physics_frame
		app.live_coach.reset(); app.update_hud()
		if not await capture("41-maze-center-hole-fall-portrait"): quit(1); return
		print("MAZE center fall kind=",mv.fall_kind," falling=",mv.falling," ball=",mv.ball.position)
	app.home(); await process_frame

	app.sound.shutdown_audio(); app.queue_free(); await process_frame
	OS.delay_msec(350); await process_frame
	for suffix in ["",".tmp",".bak",".bak.tmp"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(CFG+suffix))
	print("RENDER_RESULT ",captured," images")
	quit()
