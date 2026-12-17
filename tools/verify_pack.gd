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
	if not (ok and scene!=null and font!=null and license and omitted and thumbs==10):quit(1);return
	var app=scene.instantiate()
	root.add_child(app)
	await process_frame
	var boot_ok:bool=app.screen=="home" and is_instance_valid(app.root) and app.theme.default_font.has_char("傾".unicode_at(0))
	print("PACK_BOOT home=",boot_ok)
	app.sound.set_suspended(true,app.settings.values)
	await create_timer(0.35).timeout
	app.queue_free()
	await process_frame
	await create_timer(0.35).timeout
	print("PACK_STOP graceful=true")
	quit(0 if boot_ok else 1)
