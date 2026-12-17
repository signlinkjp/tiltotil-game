extends SceneTree
func _initialize()->void:call_deferred("run")
func run()->void:
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await create_timer(0.25).timeout
	print("CLOSE_PROBE desktop=",app.desktop," home=",app.screen=="home")
	app._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await create_timer(0.1).timeout
	print("CLOSE_PROBE shutdown=",app.shutting_down," audio_stopped=",not app.sound.bgm.playing," released=",app.sound.bgm.stream==null)
	if not app.shutting_down or app.sound.bgm.playing or app.sound.bgm.stream!=null:quit(1)
