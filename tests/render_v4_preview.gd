extends SceneTree
# Renders the TILTOTIL!! v4 gameplay-punchup preview set to TILT_RENDER_DIR:
# pause/stop button + pause menu, glass critters + real spill, ski ramp jump +
# crossing animals, solid non-see-through pan, maze holes + wall-less zones,
# log giant 3D guide arrows, surf shark + shadow-to-turtle.
const Catalog=preload("res://scripts/catalog.gd")
const Settings=preload("res://scripts/settings.gd")
const MazePilot=preload("res://tests/maze_pilot.gd")
var output:String
var captured:=0
var app:Node
const NEUTRAL:=Vector3(0,0,-9.8)
const CFG:="user://test-render-v4.cfg"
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
	if output.is_empty(): output="user://v4_preview"
	DirAccess.make_dir_recursive_absolute(output)
	root.size=Vector2i(960,540)
	app=load("res://main.tscn").instantiate(); root.add_child(app)
	app.set_physics_process(false)
	app.settings=Settings.new(CFG)
	app.settings.values.bgm=false; app.settings.values.sfx=false; app.settings.values.vibration=false
	app.settings.values.quality="high"; app.settings.values.language="ja"
	app.sound.apply_values(app.settings.values)

	# ---------------- 1) pause/stop button + pause menu (landscape log) --------
	await begin_game(game_by_id("log"),Vector2i(960,540))
	var lsim=app.stage.balance_sim
	for i in 70:
		app.stage.advance(DT,Vector2(-lsim.player.x*1.4-lsim.player_vel.x*0.5-lsim.log_roll*0.6,-lsim.player.y-lsim.player_vel.y*0.3).limit_length(1))
	lsim.player=Vector2(0.52,0); lsim.player_vel=Vector2(0.1,0); lsim.log_roll=0.18; lsim.elapsed=8.0
	app.stage.balance_visual.update(lsim,0.0)
	app.live_coach.reset(); app.update_hud()
	if not await capture("01-pause-button-log-landscape"): quit(1); return
	app.pause_game(); await process_frame; await process_frame
	if not await capture("02-pause-menu-landscape"): quit(1); return
	app.home(); await process_frame

	# ---------------- 7) log giant 3D arrows (calm + danger) -------------------
	await begin_game(game_by_id("log"),Vector2i(960,540))
	lsim=app.stage.balance_sim
	for i in 90:
		app.stage.advance(DT,Vector2(-lsim.player.x*1.4-lsim.player_vel.x*0.5-lsim.log_roll*0.6,-lsim.player.y-lsim.player_vel.y*0.3).limit_length(1))
	lsim.player=Vector2(-0.46,0.05); lsim.player_vel=Vector2.ZERO; lsim.log_roll=-0.12; lsim.elapsed=9.0
	app.stage.balance_visual.update(lsim,DT)
	app.live_coach.reset(); app.update_hud()
	if not await capture("50-log-3d-arrow-calm-landscape"): quit(1); return
	lsim.player=Vector2(0.76,0.10); lsim.player_vel=Vector2(0.12,0); lsim.log_roll=0.30; lsim.elapsed=12.0
	lsim.danger=0.92
	app.stage.balance_visual.update(lsim,DT)
	app.live_coach.reset(); app.update_hud()
	if not await capture("51-log-3d-arrow-danger-landscape"): quit(1); return
	app.home(); await process_frame

	# ---------------- 3) glass: critters crossing + real water spill ----------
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
				if absf(cx)<3.2: active_mid=true
		if active_mid and gsim.distance>26.0:
			critter_shot=true
			break
	app.live_coach.reset(); app.update_hud()
	if not await capture("10-glass-critter-crossing-portrait"): quit(1); return
	# Now tilt hard: the water really sloshes over the rim and sprays droplets.
	var best_spill:=0.0
	for i in 70:
		app.stage.advance(DT,Vector2(0.94,0.08))
		best_spill=maxf(best_spill,gsim.spill)
		if gsim.spill>0.55 and i>8 and gsim.slosh.length()>0.55: break
		if gsim.terminal: break
	app.live_coach.reset(); app.update_hud()
	if not await capture("11-glass-water-spill-portrait"): quit(1); return
	print("GLASS critter_shot=",critter_shot," water=",gsim.water," slosh=",gsim.slosh.length()," spill=",gsim.spill," best_spill=",best_spill)
	app.home(); await process_frame

	# ---------------- 4) ski: ramp jump with snow spray + crossing animals -----
	await begin_game(game_by_id("ski"),Vector2i(540,960))
	var ssim=app.stage.glide_sim
	var sv=app.stage.glide_visual
	var ramp:Dictionary=ssim.ramps[0]
	var rx:=float(ramp.x)
	var r_s:=float(ramp.s)
	# Place the skier just before the first ramp and ride straight onto it.
	ssim.s=r_s-11.0
	ssim.x=rx-0.4
	ssim.y=ssim.height_at(ssim.x,ssim.s)+ssim.clearance()
	ssim.vy=ssim.tangent_y(0.0)*ssim.speed
	ssim.heading=0.0
	# Bring a crossing animal (fox) onto the piste beside the ramp for the shot.
	ssim.crossings.clear()
	ssim.crossings.append({"s":r_s+5.0,"kind":"fox","side":1.0,"speed":6.4,"state":1,"t":1.05,"x":0.0,"passed":false})
	var jumped:=false
	for i in 90:
		var steer:=Vector2(clampf((rx-ssim.x)*0.6-ssim.heading*0.4,-0.5,0.5),0.25)
		app.stage.advance(DT,steer)
		if ssim.jumps>=1 and ssim.air and ssim.ground_gap()>1.5:
			jumped=true
			break
	app.live_coach.reset(); app.update_hud()
	if not await capture("20-ski-ramp-jump-portrait"): quit(1); return
	print("SKI jumped=",jumped," jumps=",ssim.jumps," gap=",ssim.ground_gap()," s=",ssim.s)
	# Land, then show a deer crossing the piste ahead while skiing on the snow.
	for i in 160:
		app.stage.advance(DT,Vector2(clampf((ssim.course_center(ssim.s+8.0)+1.2-ssim.x)*0.4-ssim.heading*0.3,-0.4,0.4),0.22))
		if not ssim.air and ssim.s>r_s+18.0 and not ssim.terminal: break
	if ssim.crossings.size()>0:
		ssim.crossings[0].state=1
		ssim.crossings[0].kind="deer"
		ssim.crossings[0].s=ssim.s+7.5
		ssim.crossings[0].t=1.02
		ssim.crossings[0].speed=6.2
		ssim.crossings[0].side=1.0
		ssim.crossings[0].x=ssim.course_center(ssim.s+7.5)+(7.2-6.2*1.02)
		ssim.crossings[0].passed=false
	app.stage.advance(DT,Vector2(0.0,0.15))
	app.live_coach.reset(); app.update_hud()
	if not await capture("21-ski-animal-crossing-portrait"): quit(1); return
	app.home(); await process_frame

	# ---------------- 5) pan: solid pan, normal + extreme tilt ----------------
	await begin_game(game_by_id("pan"),Vector2i(540,960))
	var psim=app.stage.balance_sim
	for i in 50:
		app.stage.advance(DT,Vector2(sin(i*0.12)*0.22,0.05))
	app.live_coach.reset(); app.update_hud()
	if not await capture("30-pan-normal-portrait"): quit(1); return
	psim.food=Vector3(0.0,0.11,0.0)
	psim.food_vel=Vector3.ZERO
	for i in 26:
		app.stage.advance(DT,Vector2(0.86,0.52))
	app.live_coach.reset(); app.update_hud()
	if not await capture("31-pan-tilted-solid-portrait"): quit(1); return
	app.home(); await process_frame

	# ---------------- 6) maze: holes + wall-less zones + hole fall ------------
	await begin_game(game_by_id("maze"),Vector2i(540,960))
	var mv=app.stage.maze_visual
	var pilot:=MazePilot.new()
	for i in 96:
		app.stage.advance(DT,pilot.input_for(app.stage.ball,mv.layout))
		await physics_frame
	app.live_coach.reset(); app.update_hud()
	if not await capture("40-maze-holes-nowall-portrait"): quit(1); return
	print("MAZE holes=",mv.layout.holes.size()," zones=",mv.layout.no_wall_zones.size())
	# Drop the ball into the first hole and catch it mid-fall.
	var hole:Dictionary=mv.layout.holes[0]
	mv.ball.position=Vector3(hole.pos.x,0.323,hole.pos.z)
	mv.ball.linear_velocity=Vector3.ZERO
	app.stage.advance(DT,Vector2.ZERO)
	for i in 22:
		app.stage.advance(DT,Vector2.ZERO)
		await physics_frame
	app.live_coach.reset(); app.update_hud()
	if not await capture("41-maze-hole-fall-portrait"): quit(1); return
	app.home(); await process_frame

	# ---------------- 8) surf: shark + shadow-to-turtle -----------------------
	await begin_game(game_by_id("surf"),Vector2i(960,540))
	var fsim=app.stage.glide_sim
	var fv=app.stage.glide_visual
	fsim.course.clear()
	fsim.next_shark_t=0.0
	fsim.next_turtle_t=999.0
	var shark_ok:=false
	for i in 120:
		if fsim.shark_active:
			fsim.x=fsim.course_center(fsim.s)-2.75
			fsim.heading=0.0
		else:
			fsim.x=fsim.course_center(fsim.s)
		app.stage.advance(DT,Vector2.ZERO)
		if fsim.shark_active and (fsim.s-fsim.shark_s)>-7.5 and fv.shark_rig.visible:
			shark_ok=true
			break
	app.live_coach.reset(); app.update_hud()
	if not await capture("60-surf-shark-landscape"): quit(1); return
	print("SURF shark_ok=",shark_ok," shark_s-s=",fsim.shark_s-fsim.s)
	app.home(); await process_frame

	await begin_game(game_by_id("surf"),Vector2i(960,540))
	fsim=app.stage.glide_sim
	fv=app.stage.glide_visual
	fsim.course.clear()
	fsim.next_shark_t=999.0
	fsim.next_turtle_t=0.0
	# Phase 1: deep round shadow spreading on the water (mid-lane for a clear view).
	for i in 120:
		fsim.x=fsim.course_center(fsim.s)+2.65
		fsim.heading=0.0
		app.stage.advance(DT,Vector2.ZERO)
		if fsim.turtle_phase=="shadow":
			fsim.turtle_x=fsim.course_center(fsim.turtle_s)-0.4
		if fsim.turtle_phase=="shadow" and fsim.turtle_t>=1.0: break
	app.live_coach.reset(); app.update_hud()
	if not await capture("61-surf-turtle-shadow-landscape"): quit(1); return
	print("SURF shadow phase=",fsim.turtle_phase," t=",fsim.turtle_t," scale=",fv.shadow_disc.scale.x," alpha=",fv.shadow_mat.albedo_color.a)
	# Phase 2: turtle surfaces with splash, then close-up as the rider approaches.
	for i in 140:
		fsim.x=fsim.course_center(fsim.s)+2.65
		fsim.heading=0.0
		app.stage.advance(DT,Vector2.ZERO)
		if fsim.turtle_phase=="up" and (fsim.turtle_s-fsim.s)<8.5 and fsim.turtle_t>0.2: break
	app.live_coach.reset(); app.update_hud()
	if not await capture("62-surf-turtle-surfaced-landscape"): quit(1); return
	print("SURF turtle phase=",fsim.turtle_phase," t=",fsim.turtle_t," rig_visible=",fv.turtle_rig.visible)

	app.sound.shutdown_audio(); app.queue_free(); await process_frame
	OS.delay_msec(350); await process_frame
	for suffix in ["",".tmp",".bak",".bak.tmp"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(CFG+suffix))
	print("RENDER_RESULT ",captured," images")
	quit()
