extends SceneTree
# Run in a fresh minimal project with an explicit exported PCK path.
func _initialize()->void:call_deferred("run")
func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1:push_error("Specify a PCK path");quit(2);return
	var ok:=ProjectSettings.load_resource_pack(args[0])
	var scene:=load("res://main.tscn") if ok else null
	var font:=load("res://assets/fonts/TiltUIJP.otf") if ok else null
	var license:=FileAccess.file_exists("res://assets/fonts/OFL.txt")
	var omitted:=not FileAccess.file_exists("res://tests/test_all.gd") and not FileAccess.file_exists("res://docs/DEVICE-CHECKLIST-ja.md") and not FileAccess.file_exists("res://tools/device_preflight.py")
	var thumbs:=0
	for id in ["log","glass","pan","tower","surf","ski","bird","space","sky","maze"]:
		if ResourceLoader.exists("res://assets/game_previews/"+id+".webp"):thumbs+=1
	print("PACK_CHECK mounted=",ok," scene=",scene!=null," font=",font!=null," license=",license," docs_tests_tools_excluded=",omitted," previews=",thumbs)
	var coach:=load("res://scripts/live_coach.gd") if ok else null
	var hd:=load("res://assets/textures/hd/bark.png") as Texture2D if ok else null
	var normal:=load("res://assets/textures/hd/bark_normal.png") as Texture2D if ok else null
	var art_ok:=hd!=null and normal!=null and hd.get_width()==512 and normal.get_width()==512
	print("PACK_PREMIUM coach=",coach!=null," hd_maps=",art_ok)
	if not (ok and scene!=null and font!=null and license and omitted and thumbs==10 and coach!=null and art_ok):quit(1);return
	var app=scene.instantiate()
	root.add_child(app)
	await process_frame
	var boot_ok:bool=app.screen=="home" and is_instance_valid(app.root) and app.theme.default_font.has_char("傾".unicode_at(0))
	print("PACK_BOOT home=",boot_ok)
	app.set_physics_process(false)
	app.settings.values.quality="high";app.settings.values.bgm=false;app.settings.values.sfx=false
	app.sound.set_suspended(true,app.settings.values)
	var catalog=load("res://scripts/catalog.gd")
	var stages_ok:=true
	for game in catalog.GAMES:
		app.select_game(game)
		for i in 65:app.motion.feed(Vector3(0,0,-9.8),Vector3(0,0,-9.8),Vector3.ZERO,1.0/60)
		app.set_ready(true);app.start_game()
		var play_ok:bool=app.screen=="play" and app.stage!=null and app.guide.coach_mode and not app.guide.text_label.text.is_empty() and app.active_quality=="high"
		print("PACK_PLAY ",game.id," high/live=",play_ok)
		stages_ok=stages_ok and play_ok
		app.home();await process_frame
	await create_timer(0.35).timeout
	app.queue_free()
	await process_frame
	await create_timer(0.35).timeout
	print("PACK_STOP graceful=true")
	quit(0 if boot_ok and stages_ok else 1)
