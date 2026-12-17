extends SceneTree
const Settings=preload("res://scripts/settings.gd")
const Axis=preload("res://scripts/motion_axis.gd")
var app:Node
var output:String
var captured:=0
const CFG:="user://test-render-No001G.cfg"
const QA:="user://test-render-No001G.json"
func _initialize()->void:call_deferred("run")
func capture(name:String)->bool:
	RenderingServer.render_loop_enabled=true
	await process_frame;await process_frame;await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	if im==null or im.is_empty():return false
	var result:=im.save_png(output.path_join(name+".png"))
	if result==OK:captured+=1
	print("QA_RENDER ",name," ",im.get_size()," err=",result," 3d_disabled=",root.disable_3d)
	RenderingServer.render_loop_enabled=false
	return result==OK
func run()->void:
	output=OS.get_environment("TILT_RENDER_DIR")
	if output.is_empty():output="user://qa_render"
	DirAccess.make_dir_recursive_absolute(output)
	root.size=Vector2i(540,960)
	app=load("res://main.tscn").instantiate();root.add_child(app)
	app.set_physics_process(false)
	app.settings=Settings.new(CFG)
	app.settings.values.bgm=false;app.settings.values.sfx=false;app.settings.values.vibration=false
	app.sound.apply_values(app.settings.values)
	app.qa_enabled=true
	app.configure_qa(QA)
	app.open_qa()
	if not await capture("qa-overview-portrait"):quit(1);return
	app.open_axis_qa(false)
	if not await capture("qa-axis-portrait-no-sensor"):quit(1);return
	root.size=Vector2i(960,540)
	app.open_axis_qa(true)
	if not await capture("qa-axis-landscape-no-sensor"):quit(1);return
	# Source-level UI rendering test: synthetic poses only, not physical device proof.
	app.qa_axis.poses=[Vector2(0.8,0),Vector2(-0.8,0),Vector2(0,0.8),Vector2(0,-0.8)]
	app.qa_axis.result=Axis.fit(app.qa_axis.poses)
	app.qa_axis.finished=true
	app.finalize_axis_qa()
	if not await capture("qa-axis-landscape-synthetic-result"):quit(1);return
	root.size=Vector2i(540,1150)
	app.open_qa()
	if not await capture("qa-overview-tall-synthetic-result"):quit(1);return
	app.sound.shutdown_audio();app.queue_free()
	await process_frame;OS.delay_msec(350);await process_frame
	for path in [CFG,QA]:
		for suffix in ["",".tmp",".bak",".bak.tmp"]:DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	print("QA_RENDER_RESULT ",captured," images")
	quit()
