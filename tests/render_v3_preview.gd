extends SceneTree
# Renders the TILTOTIL!! v3 preview set to TILT_RENDER_DIR:
# responsive portrait/landscape home & settings, the 3-level Live Coach
# (calm cyan / careful yellow / danger red extra-large) and every game in
# its new Minecraft-style voxel world (high graphics).
const Catalog=preload("res://scripts/catalog.gd")
const Settings=preload("res://scripts/settings.gd")
const Pilot=preload("res://tests/flight_pilot.gd")
const MazePilot=preload("res://tests/maze_pilot.gd")
var output:String
var captured:=0
var app:Node
const NEUTRAL:=Vector3(0,0,-9.8)
const CFG:="user://test-render-v3.cfg"

func _initialize()->void: call_deferred("run")

func capture(name:String)->bool:
	RenderingServer.render_loop_enabled=true
	await process_frame;await process_frame;await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	if im==null or im.is_empty():return false
	var err:=im.save_png(output.path_join(name+".png"))
	var draws:=int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	print("RENDER ",name," ",im.get_size()," err=",err," draw_calls=",draws)
	if err==OK:captured+=1
	RenderingServer.render_loop_enabled=false
	return err==OK

func prepare()->void:
	for i in 60: app.motion.feed(NEUTRAL,NEUTRAL,Vector3.ZERO,1.0/60.0)
	app.set_ready(true)

func begin_game(game:Dictionary,size:Vector2i):
	root.size=size
	app.home();await process_frame
	app.select_game(game);await process_frame
	prepare();app.start_game();await process_frame

func advance_stage(n:int,tilt:=Vector2.ZERO)->void:
	for i in n:
		app.stage.advance(1.0/60.0,tilt if tilt!=Vector2.ZERO else Vector2(sin(float(i)*0.1)*0.2,cos(float(i)*0.09)*0.14))
		if app.selected.id=="maze":await physics_frame

func game_by_id(id:String)->Dictionary:
	for g in Catalog.GAMES:
		if g.id==id:return g
	return {}

func run()->void:
	output=OS.get_environment("TILT_RENDER_DIR")
	if output.is_empty():output="user://v3_preview"
	DirAccess.make_dir_recursive_absolute(output)
	root.size=Vector2i(540,960)
	app=load("res://main.tscn").instantiate();root.add_child(app)
	app.set_physics_process(false)
	app.settings=Settings.new(CFG)
	app.settings.values.bgm=false;app.settings.values.sfx=false;app.settings.values.vibration=false
	app.settings.values.quality="high";app.settings.values.language="ja"
	app.sound.apply_values(app.settings.values)
	# --- Home & settings: portrait + landscape ---
	app.home();await process_frame
	if not await capture("01-home-portrait-ja"):quit(1);return
	app.open_settings();await process_frame
	if not await capture("02-settings-portrait-ja"):quit(1);return
	root.size=Vector2i(960,540);app.home();await process_frame;await process_frame
	if not await capture("03-home-landscape-ja"):quit(1);return
	var sc:ScrollContainer=app.active_scroll
	sc.scroll_vertical=int((sc.get_v_scroll_bar().max_value-sc.get_v_scroll_bar().page)*0.55);await process_frame
	if not await capture("04-home-landscape-scrolled-ja"):quit(1);return
	app.open_settings();await process_frame;await process_frame
	if not await capture("05-settings-landscape-ja"):quit(1);return
	app.home();await process_frame;await process_frame

	# --- Live coach 3 stages: portrait (tower) ---
	root.size=Vector2i(540,960)
	await begin_game(game_by_id("tower"),Vector2i(540,960))
	var tsim=app.stage.balance_sim
	for i in 330:app.stage.advance(1.0/60.0,(-tsim.tower_com*0.7-tsim.tower_offsets[0]*0.3-tsim.tower_vels[0]*0.2).limit_length(1))
	tsim.tower_com=Vector2.ZERO;tsim.tower_offsets.fill(Vector2.ZERO);tsim.tower_vels.fill(Vector2.ZERO);tsim.danger=0.0;tsim.elapsed=8.0
	app.stage.balance_visual.update(tsim,0.0)
	app.live_coach.reset();app.update_hud()
	if not await capture("10-coach-calm-portrait"):quit(1);return
	tsim.tower_com=Vector2(-0.55,0);tsim.tower_offsets[0]=Vector2(-0.3,0);tsim.tower_vels[0]=Vector2(-0.15,0);tsim.danger=0.75;tsim.elapsed=12.0
	app.stage.balance_visual.update(tsim,0.0)
	app.live_coach.reset();app.update_hud()
	if not await capture("11-coach-warn-portrait"):quit(1);return
	tsim.tower_com=Vector2(-0.8,0);tsim.tower_offsets[0]=Vector2(-0.5,0);tsim.tower_vels[0]=Vector2(-0.2,0);tsim.danger=0.92;tsim.elapsed=16.0
	app.stage.balance_visual.update(tsim,0.0)
	app.live_coach.reset();app.update_hud()
	if not await capture("12-coach-danger-portrait"):quit(1);return
	app.home();await process_frame

	# --- Live coach 3 stages: landscape (log) ---
	await begin_game(game_by_id("log"),Vector2i(960,540))
	var lsim=app.stage.balance_sim
	for i in 60:
		app.stage.advance(1.0/60.0,Vector2(-lsim.player.x*1.4-lsim.player_vel.x*0.5-lsim.log_roll*0.6,-lsim.player.y-lsim.player_vel.y*0.3).limit_length(1))
	lsim.player=Vector2.ZERO;lsim.player_vel=Vector2.ZERO;lsim.log_roll=0.0;lsim.danger=0.0;lsim.elapsed=8.0
	app.stage.balance_visual.update(lsim,0.0)
	app.live_coach.reset();app.update_hud()
	if not await capture("13-coach-calm-landscape"):quit(1);return
	lsim.player=Vector2(0.45,0);lsim.player_vel=Vector2.ZERO;lsim.log_roll=0.0;lsim.danger=0.75;lsim.elapsed=12.0
	app.stage.balance_visual.update(lsim,0.0)
	app.live_coach.reset();app.update_hud()
	if not await capture("14-coach-warn-landscape"):quit(1);return
	lsim.player=Vector2(0.70,0);lsim.player_vel=Vector2.ZERO;lsim.log_roll=0.0;lsim.danger=0.93;lsim.elapsed=16.0
	app.stage.balance_visual.update(lsim,0.0)
	app.live_coach.reset();app.update_hud()
	if not await capture("15-coach-danger-landscape"):quit(1);return
	app.home();await process_frame

	# --- Minecraft-style voxel worlds (high graphics) ---
	# Log balance (landscape) with a little natural play.
	await begin_game(game_by_id("log"),Vector2i(960,540))
	lsim=app.stage.balance_sim
	for i in 48:app.stage.advance(1.0/60.0,Vector2(-lsim.player.x*1.4-lsim.player_vel.x*0.5-lsim.log_roll*0.6,-lsim.player.y-lsim.player_vel.y*0.3).limit_length(1))
	app.live_coach.reset();app.update_hud()
	if not await capture("20-game-log-landscape"):quit(1);return
	app.home();await process_frame

	# Wave surfing.
	await begin_game(game_by_id("surf"),Vector2i(960,540))
	for i in 85:app.stage.advance(1.0/60.0,Vector2(-0.17,0.23))
	app.live_coach.reset();app.update_hud()
	if not await capture("21-game-surf-landscape"):quit(1);return
	app.home();await process_frame

	# Snow ski (portrait).
	await begin_game(game_by_id("ski"),Vector2i(540,960))
	for i in 85:app.stage.advance(1.0/60.0,Vector2(0.16,0.23))
	app.live_coach.reset();app.update_hud()
	if not await capture("22-game-ski-portrait"):quit(1);return
	app.home();await process_frame

	# Glass carry (portrait).
	await begin_game(game_by_id("glass"),Vector2i(540,960))
	for i in 40:app.stage.advance(1.0/60.0,Vector2(0.26,-0.08))
	app.live_coach.reset();app.update_hud()
	if not await capture("23-game-glass-portrait"):quit(1);return
	app.home();await process_frame

	# Pan flip (portrait): flip once and catch the pancake mid-air.
	await begin_game(game_by_id("pan"),Vector2i(540,960))
	for i in 40:
		var t:=Vector2(0.05,-0.06)
		if i>=8 and i<=14:t=Vector2(0.0,-0.85)
		app.stage.advance(1.0/60.0,t)
	app.live_coach.reset();app.update_hud()
	if not await capture("24-game-pan-portrait"):quit(1);return
	app.home();await process_frame

	# Human tower (portrait): grow the voxel tower.
	await begin_game(game_by_id("tower"),Vector2i(540,960))
	tsim=app.stage.balance_sim
	for i in 330:app.stage.advance(1.0/60.0,(-tsim.tower_com*0.7-tsim.tower_offsets[0]*0.3-tsim.tower_vels[0]*0.2).limit_length(1))
	app.live_coach.reset();app.update_hud()
	if not await capture("25-game-tower-portrait"):quit(1);return
	app.home();await process_frame

	# Bird flight (landscape).
	await begin_game(game_by_id("bird"),Vector2i(960,540))
	for i in 110:app.stage.advance(1.0/60.0,Pilot.pilot(app.stage.flight_sim))
	app.live_coach.reset();app.update_hud()
	if not await capture("26-game-bird-landscape"):quit(1);return
	app.home();await process_frame

	# Space flight (landscape).
	await begin_game(game_by_id("space"),Vector2i(960,540))
	for i in 130:app.stage.advance(1.0/60.0,Pilot.pilot(app.stage.flight_sim))
	app.live_coach.reset();app.update_hud()
	if not await capture("27-game-space-landscape"):quit(1);return
	app.home();await process_frame

	# Skydiving (landscape): deploy the voxel parachute.
	await begin_game(game_by_id("sky"),Vector2i(960,540))
	for i in 2100:
		app.stage.advance(1.0/60.0,Pilot.pilot(app.stage.flight_sim))
		if app.stage.flight_sim.chute_open>=0.99 or app.stage.done:break
	for i in 20:app.stage.advance(1.0/60.0,Pilot.pilot(app.stage.flight_sim))
	app.live_coach.reset();app.update_hud()
	if not await capture("28-game-sky-landscape"):quit(1);return
	app.home();await process_frame

	# Gravity maze (portrait): roll a few cells toward the voxel goal.
	await begin_game(game_by_id("maze"),Vector2i(540,960))
	var pilot=MazePilot.new()
	for i in 80:
		app.stage.advance(1.0/60.0,pilot.input_for(app.stage.ball,app.stage.maze_visual.layout))
		await physics_frame
	app.live_coach.reset();app.update_hud()
	if not await capture("29-game-maze-portrait"):quit(1);return
	app.home();await process_frame

	# Detail close-up of the glow-in-the-dark goal ring & studded ball on high.
	root.size=Vector2i(540,960)
	await begin_game(game_by_id("maze"),Vector2i(540,960))
	pilot=MazePilot.new()
	for i in 300:
		app.stage.advance(1.0/60.0,pilot.input_for(app.stage.ball,app.stage.maze_visual.layout))
		await physics_frame
		if app.stage.done:break
	if not app.stage.done:
		app.stage.ball.position=app.stage.goal+Vector3(0,0,0.55)
		app.stage.advance(1.0/60.0,Vector2.ZERO)
	for i in 16:
		app.stage.advance(1.0/60.0,Vector2.ZERO)
		await physics_frame
	app.live_coach.reset();app.update_hud()
	if not await capture("30-game-maze-goal-portrait"):quit(1);return
	app.home();await process_frame

	root.size=Vector2i(540,960)
	app.sound.shutdown_audio();app.queue_free();await process_frame
	OS.delay_msec(350);await process_frame
	for suffix in ["",".tmp",".bak",".bak.tmp"]:DirAccess.remove_absolute(ProjectSettings.globalize_path(CFG+suffix))
	print("RENDER_RESULT ",captured," images")
	quit()
