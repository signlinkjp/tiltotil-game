extends SceneTree
const Catalog=preload("res://scripts/catalog.gd")
const Settings=preload("res://scripts/settings.gd")
const ProStore=preload("res://scripts/pro_store.gd")
const Pose=preload("res://scripts/versus_pose.gd")
const View=preload("res://scripts/versus_view.gd")
const Stage=preload("res://scripts/stage.gd")
const DT:=1.0/60.0
var output:String
var app:Node
var frames:=0

func _initialize()->void:call_deferred("run")
func capture(name:String)->bool:
	await process_frame;await process_frame;await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	if im==null or im.is_empty():return false
	if im.save_png(output.path_join(name+".png"))!=OK:return false
	print("RENDER ",name," ",im.get_size());frames+=1
	return true

func run()->void:
	if DisplayServer.get_name()=="headless":
		push_error("REAL DISPLAY REQUIRED; headless dummy is not screenshot evidence")
		quit(2);return
	output=OS.get_environment("TILT_RENDER_DIR")
	if output.is_empty():output="user://v10_preview"
	DirAccess.make_dir_recursive_absolute(output)
	root.size=Vector2i(540,960)
	app=load("res://main.tscn").instantiate();root.add_child(app)
	app.set_physics_process(false)
	app.settings=Settings.new("user://test-render-v10.cfg")
	app.settings.values.pro_owned=true
	app.settings.values.language="ja"
	app.settings.values.quality="high"
	app.settings.values.bgm=false
	app.settings.values.sfx=false
	app.settings.values.vibration=false
	app.pro_store=ProStore.new(app.settings,ProStore.MockBackend.new())
	app.sound.apply_values(app.settings.values)
	app.home();await process_frame
	if not await capture("00-home-portrait"):quit(1);return
	root.size=Vector2i(960,540);app.home();await process_frame
	if not await capture("01-home-landscape"):quit(1);return
	for spec in Catalog.GAMES:
		app.home();await process_frame
		root.size=Vector2i(960,540) if spec.land else Vector2i(540,960)
		app.select_game(spec);await process_frame
		for i in 70:app.motion.feed(Vector3(0,-9.8,0),Vector3(0,-9.8,0),Vector3.ZERO,DT)
		app.orientation_wait=0.0;app.set_ready(true);app.start_game();await process_frame
		if app.stage==null:push_error("Could not start "+spec.id);quit(1);return
		for i in 6:app.stage.advance(DT,Vector2(0.15,0.1))
		app.stage.set_guide_options(false,true);app.stage.set_guide_language("ja")
		app.stage.set_guide_state(Vector2.RIGHT if spec.id=="log" else Vector2.DOWN,1,Vector2.ZERO,"run")
		for i in 15:app.stage.guide3d.advance(DT)
		if not await capture("10-"+spec.id+"-guide"):quit(1);return
		var panel=View.new()
		app.root.add_child(panel)
		panel.setup(spec,201,spec.land,"P2  相手")
		panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		panel.position=Vector2(root.get_visible_rect().size.x-240,135)
		var mirror=Stage.new();root.add_child(mirror);mirror.setup(spec,"low",201);mirror.set_active(true)
		for i in 24:mirror.advance(DT,Vector2(-0.35,0.1))
		mirror.visible=false;mirror.camera.current=false;app.stage.camera.current=true
		var simulated_peer=Peer.new()
		simulated_peer.opp_pose=Pose.capture(mirror)
		panel.update_remote(simulated_peer,0.1,"接続待ち","通信待ち","同期中","終了")
		if not await capture("20-"+spec.id+"-opponent-3d"):quit(1);return
		mirror.free();panel.free()
		app.clear_stage()
	app.sound.shutdown_audio()
	app.free()
	print("RENDER RESULT ",frames," screenshots")
	quit(0)

class Peer extends RefCounted:
	var opp_pose:Dictionary={}
	var opp_result:Dictionary={}
	var joined_ok:=true
	var opp_pose_age:=0.0
