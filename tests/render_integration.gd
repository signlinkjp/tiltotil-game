extends SceneTree
const Catalog=preload("res://scripts/catalog.gd")
const Settings=preload("res://scripts/settings.gd")
var output: String
var captured:=0
var app: Node
const NEUTRAL:=Vector3(0,0,-9.8)
func _initialize()->void: call_deferred("run")
func capture(name:String)->bool:
	RenderingServer.render_loop_enabled=true
	await process_frame;await process_frame;await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	if im==null or im.is_empty():return false
	var err:=im.save_png(output.path_join(name+".png"))
	var draws:=int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var polys:=int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	print("RENDER ",name," ",im.get_size()," err=",err," 3d_disabled=",root.disable_3d," draw_calls=",draws," primitives=",polys)
	if err==OK:captured+=1
	RenderingServer.render_loop_enabled=false
	return err==OK
func scroll_to_bottom()->void:
	for child in app.root.get_children():
		if child is MarginContainer:
			for sc in child.get_children():
				if sc is ScrollContainer:sc.scroll_vertical=int(sc.get_v_scroll_bar().max_value)
func prepare()->void:
	for i in 60: app.motion.feed(NEUTRAL,NEUTRAL,Vector3.ZERO,1.0/60)
	app.set_ready(true)
func run()->void:
	output=OS.get_environment("TILT_RENDER_DIR")
	if output.is_empty():output="user://integration_render"
	DirAccess.make_dir_recursive_absolute(output)
	root.size=Vector2i(540,960)
	app=load("res://main.tscn").instantiate()
	root.add_child(app)
	app.set_physics_process(false)
	app.settings=Settings.new("user://test-render-No001F.cfg")
	app.settings.values.bgm=false
	app.settings.values.sfx=false
	app.settings.values.vibration=false
	app.settings.values.quality="low"
	app.settings.values.language="ja"
	app.sound.apply_values(app.settings.values)
	app.home()
	if not await capture("01-home-ja"):quit(1);return
	scroll_to_bottom()
	if not await capture("02-home-bottom-ja"):quit(1);return
	app.open_settings()
	if not await capture("03-t-set-ja"):quit(1);return
	scroll_to_bottom()
	if not await capture("04-t-set-records-ja"):quit(1);return
	app.settings.values.language="en"
	app.home()
	if not await capture("05-home-en"):quit(1);return
	app.open_settings()
	if not await capture("06-t-set-en"):quit(1);return
	app.settings.values.language="ja"
	for g in Catalog.GAMES:
		root.size=Vector2i(960,540) if g.land else Vector2i(540,960)
		app.select_game(g)
		await process_frame
		if g.id=="log":
			if not await capture("07-calibration-landscape"):quit(1);return
		if g.id=="maze":
			root.size=Vector2i(540,1150)
			if not await capture("08-calibration-tall"):quit(1);return
		prepare()
		app.start_game()
		if app.screen!="play":push_error("Unable to enter play");quit(1);return
		for i in 60:
			app.stage.advance(1.0/60,Vector2(0.08,-0.08))
			if g.id=="maze":await physics_frame
		app.update_hud()
		if not await capture("game-"+g.id):quit(1);return
		if g.id=="maze":
			app.pause_game()
			if not await capture("09-pause-tall"):quit(1);return
			app.open_calibration(true);prepare();app.start_game()
			app.stage.finish(true);app.show_result()
			if not await capture("10-result-tall"):quit(1);return
		app.home()
		await process_frame
	root.size=Vector2i(540,960)
	app.queue_free()
	await process_frame
	OS.delay_msec(300)
	await process_frame
	for suffix in ["",".bak",".tmp",".bak.tmp"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test-render-No001F.cfg"+suffix))
	print("RENDER_RESULT ",captured," images")
	quit()
