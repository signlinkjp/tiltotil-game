extends SceneTree
# Renders the TILTOTIL!! v2 quality-pass preview set (home split, settings,
# calibration and every game with its in-play tilt guide) to TILT_RENDER_DIR.
const Catalog=preload("res://scripts/catalog.gd")
const Settings=preload("res://scripts/settings.gd")
var output:String
var captured:=0
var app:Node
const NEUTRAL:=Vector3(0,0,-9.8)
const CFG:="user://test-render-v2.cfg"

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

func scroll_home(ratio:float)->void:
	var sc:ScrollContainer=app.active_scroll
	var max_v:=sc.get_v_scroll_bar().max_value-sc.get_v_scroll_bar().page
	sc.scroll_vertical=int(max_v*ratio)

func prepare()->void:
	for i in 60: app.motion.feed(NEUTRAL,NEUTRAL,Vector3.ZERO,1.0/60.0)
	app.set_ready(true)

func run()->void:
	output=OS.get_environment("TILT_RENDER_DIR")
	if output.is_empty():output="user://v2_preview"
	DirAccess.make_dir_recursive_absolute(output)
	root.size=Vector2i(540,960)
	app=load("res://main.tscn").instantiate();root.add_child(app)
	app.set_physics_process(false)
	app.settings=Settings.new(CFG)
	app.settings.values.bgm=false;app.settings.values.sfx=false;app.settings.values.vibration=false
	app.settings.values.quality="high";app.settings.values.language="ja"
	app.sound.apply_values(app.settings.values)
	app.home();await process_frame
	if not await capture("01-home-portrait-games-ja"):quit(1);return
	scroll_home(0.53);await process_frame
	if not await capture("02-home-landscape-games-ja"):quit(1);return
	scroll_home(1.0);await process_frame
	if not await capture("03-home-bottom-ja"):quit(1);return
	app.open_settings();await process_frame
	if not await capture("04-settings-top-ja"):quit(1);return
	var ssc:ScrollContainer=app.active_scroll
	ssc.scroll_vertical=int(ssc.get_v_scroll_bar().max_value);await process_frame
	if not await capture("05-settings-bottom-ja"):quit(1);return
	app.settings.values.language="en";app.home();await process_frame
	if not await capture("06-home-en"):quit(1);return
	app.open_settings();await process_frame
	if not await capture("07-settings-en"):quit(1);return
	app.home();app.settings.values.language="ja";await process_frame
	# Calibration examples for both orientations.
	root.size=Vector2i(960,540);app.select_game(Catalog.GAMES[0]);await process_frame
	if not await capture("08-calibrate-log-landscape"):quit(1);return
	root.size=Vector2i(540,960);app.select_game(Catalog.GAMES[2]);await process_frame
	if not await capture("09-calibrate-glass-portrait"):quit(1);return
	app.home();await process_frame
	# Every game in play, with the live tilt guide and game HUD.
	var idx:=10
	for g in Catalog.GAMES:
		root.size=Vector2i(960,540) if g.land else Vector2i(540,960)
		app.select_game(g);await process_frame
		prepare();app.start_game()
		if app.screen!="play":push_error("Unable to enter play "+g.id);quit(1);return
		for i in 48:
			var t:=Vector2(sin(float(i)*0.11)*0.28,cos(float(i)*0.09)*0.2)
			app.stage.advance(1.0/60.0,t)
			if g.id=="maze":await physics_frame
		app.guide.set_tilt(Vector2(0.32,-0.12))
		app.update_hud()
		if not await capture("%02d-game-%s" % [idx,g.id]):quit(1);return
		idx+=1
		if g.id=="maze":
			app.stage.score=912.0
			app.stage.finish(true)
			for i in 60:app.stage.advance(1.0/60.0,Vector2.ZERO)
			app.show_result();await process_frame
			if not await capture("%02d-result-maze" % idx):quit(1);return
			idx+=1
		app.home();await process_frame
	root.size=Vector2i(540,960)
	app.sound.shutdown_audio();app.queue_free();await process_frame
	OS.delay_msec(350);await process_frame
	for suffix in ["",".tmp",".bak",".bak.tmp"]:DirAccess.remove_absolute(ProjectSettings.globalize_path(CFG+suffix))
	print("RENDER_RESULT ",captured," images")
	quit()
