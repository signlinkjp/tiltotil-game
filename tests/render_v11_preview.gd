extends SceneTree
const Catalog=preload("res://scripts/catalog.gd")
const Settings=preload("res://scripts/settings.gd")
const ProStore=preload("res://scripts/pro_store.gd")
const Pose=preload("res://scripts/versus_pose.gd")
const Proto=preload("res://scripts/versus_protocol.gd")
const Transport=preload("res://scripts/versus_transport.gd")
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
	if im.get_width()<100 or im.get_height()<100:return false
	var colors:Dictionary={}
	for y in range(0,im.get_height(),13):
		for x in range(0,im.get_width(),13):colors[im.get_pixel(x,y).to_html(false)]=true
	if colors.size()<20:push_error("Unusable image "+name);return false
	print("RENDER ",name," ",im.get_size()," sampled_colors=",colors.size());frames+=1
	return true

func run()->void:
	if DisplayServer.get_name()=="headless":
		push_error("REAL DISPLAY REQUIRED; headless dummy is not screenshot evidence")
		quit(2);return
	print("DISPLAY ",DisplayServer.get_name()," / ",RenderingServer.get_video_adapter_name())
	output=OS.get_environment("TILT_RENDER_DIR")
	if output.is_empty():output="user://v11_preview"
	DirAccess.make_dir_recursive_absolute(output)
	root.size=Vector2i(540,960)
	app=load("res://main.tscn").instantiate();root.add_child(app)
	app.set_physics_process(false)
	app.set_process(false)
	app.settings=Settings.new("user://test-render-v11.cfg")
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
		# The real game HUD builds the inset via Main.start_game, not a hand-positioned mock.
		app.home();await process_frame
		var broker=Transport.LoopbackBroker.new()
		var a=Proto.new("render-a");var b=Proto.new("render-b")
		var at=broker.transport("render-a");var bt=broker.transport("render-b")
		a.attach_and_host("ABC234",at);b.attach_and_join(Proto.parse_payload(Proto.encode_payload("ABC234")),bt)
		pump(a,b,at,bt);a.select_game(spec.id,201);pump(a,b,at,bt)
		a.set_ready(true);b.set_ready(true);pump(a,b,at,bt);pump(a,b,at,bt,3.2)
		app.versus.session=a;app.versus.transport=at
		app.select_game(spec);app.versus_active=true
		for i in 70:app.motion.feed(Vector3(0,-9.8,0),Vector3(0,-9.8,0),Vector3.ZERO,DT)
		app.orientation_wait=0.0;app.set_ready(true);app.start_game();await process_frame
		if app.stage==null or app.opponent_view==null:push_error("Integrated inset missing "+spec.id);quit(1);return
		var mirror=Stage.new();root.add_child(mirror);mirror.setup(spec,"low",201);mirror.set_active(true)
		for i in 24:mirror.advance(DT,Vector2(-0.35,0.1));app.stage.advance(DT,Vector2(0.35,-0.1))
		mirror.visible=false;mirror.camera.current=false;app.stage.camera.current=true
		b.send_pose(Pose.capture(mirror));a.send_pose(Pose.capture(app.stage));pump(a,b,at,bt)
		app.opponent_view.update_remote(a,0.1,"接続待ち","通信待ち","同期中","終了")
		app.stage.set_guide_options(false,true);app.stage.set_guide_language("ja")
		app.stage.set_guide_state(Vector2.RIGHT if spec.id=="log" else Vector2.DOWN,1,Vector2.ZERO,"run")
		for i in 15:app.stage.guide3d.advance(DT)
		await process_frame
		var bounds:Rect2=app.opponent_view.get_global_rect()
		if not root.get_visible_rect().grow(2.0).encloses(bounds):push_error("Inset outside screen "+spec.id+" "+str(bounds));quit(1);return
		if spec.id=="maze":
			var goal_pixel:Vector2=app.stage.camera.unproject_position(app.stage.goal)
			print("MAZE GOAL ",goal_pixel," inset ",bounds)
			if bounds.grow(8.0).has_point(goal_pixel):push_error("Maze goal covered by opponent HUD");quit(1);return
			var arrow_center:Vector2=app.stage.camera.unproject_position(app.stage.guide3d.arrow_root.global_position)
			print("MAZE GUIDE CENTER ",arrow_center)
			if arrow_center.y>root.get_visible_rect().size.y*0.85:push_error("Maze guide center too low");quit(1);return
		if not await capture("20-"+spec.id+"-opponent-3d"):quit(1);return
		var inset_image:Image=app.opponent_view.viewport.get_texture().get_image()
		if inset_image==null or inset_image.is_empty():push_error("Empty opponent target "+spec.id);quit(1);return
		if inset_image.save_png(output.path_join("30-"+spec.id+"-opponent-target.png"))!=OK:quit(1);return
		frames+=1
		mirror.free();a.leave();b.leave()
		app.versus.session=null;app.versus.transport=null;app.versus_active=false
		app.home();await process_frame
	app.sound.shutdown_audio()
	app.free()
	print("RENDER RESULT ",frames," screenshots")
	quit(0)

func pump(a,b,at,bt,dt:float=0.0)->void:
	for i in 3:at.poll(0.0);bt.poll(0.0)
	a.tick(dt);b.tick(dt)
	at.poll(0.0);bt.poll(0.0)
