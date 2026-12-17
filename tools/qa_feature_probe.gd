extends SceneTree
func _initialize()->void:call_deferred("run")
func run()->void:
	var expect:=OS.get_cmdline_user_args()[0]=="qa"
	var app=load("res://main.tscn").instantiate();root.add_child(app)
	await process_frame
	app.open_settings()
	var feature:=OS.has_feature("device_qa")
	var found:=false
	for child in app.root.find_children("*","Button",true,false):
		if "Device QA" in child.text or "実機検証（内部版）" in child.text:found=true
	var ok:bool=feature==expect and app.qa_enabled==expect and is_instance_valid(app.qa)==expect and found==expect
	print("PACK_FEATURE expected_qa=",expect," tag=",feature," diagnostics=",is_instance_valid(app.qa)," t_set_button=",found," pass=",ok)
	app.sound.shutdown_audio()
	await create_timer(0.35).timeout
	app.queue_free();await process_frame;await create_timer(0.35).timeout
	quit(0 if ok else 1)
