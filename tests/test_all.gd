extends SceneTree
const Motion = preload("res://scripts/motion.gd")
const Catalog = preload("res://scripts/catalog.gd")
const Stage = preload("res://scripts/stage.gd")
const Settings = preload("res://scripts/settings.gd")
var passed := 0
var failed := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, name: String) -> void:
	if condition:
		passed+=1
		print("PASS ",name)
	else:
		failed+=1
		push_error("FAIL "+name)

func feed_n(m,gravity: Vector3,acc: Vector3,gyro: Vector3,frames: int) -> void:
	for i in frames: m.feed(gravity,acc,gyro,1.0/60.0)

func no_buttons(n: Node) -> bool:
	if n is BaseButton or n is Slider or n is TouchScreenButton: return false
	for c in n.get_children():
		if not no_buttons(c): return false
	return true

# v4: the only in-play control is the always-available pause/stop button.
func only_pause_button(n: Node) -> bool:
	var pause_count := 0
	for b in n.find_children("*", "BaseButton", true, false):
		if b is Button and b.name == "PauseButton" and not b.disabled: pause_count += 1
		else: return false
	if not n.find_children("*", "Slider", true, false).is_empty(): return false
	if not n.find_children("*", "TouchScreenButton", true, false).is_empty(): return false
	return pause_count == 1

func run() -> void:
	var neutral := Vector3(0,0,-9.8)
	var tilted := Vector3(4.9,0,-8.49)
	var zero := Vector3.ZERO
	var m=Motion.new()
	feed_n(m,zero,zero,zero,90)
	check(not m.calibrated and not m.healthy,"no sensor cannot start")
	feed_n(m,neutral,neutral,Vector3(0.5,0,0),90)
	check(not m.calibrated,"moving device cannot calibrate")
	feed_n(m,neutral,neutral,zero,55)
	check(m.calibrated and m.healthy and m.output.length()<0.01,"neutral calibrates")
	feed_n(m,tilted,tilted,Vector3(0,0.8,0),45)
	check(m.output.x>0.8 and m.output.length()<=1.0,"right tilt bounded")
	feed_n(m,Vector3(-4.9,0,-8.49),zero,zero,60)
	check(m.output.x < -0.8,"left tilt")
	feed_n(m,neutral,neutral,zero,100)
	check(m.output.length()<0.02,"returns to neutral")
	feed_n(m,Vector3(0,-4.9,-8.49),zero,zero,60)
	check(m.output.y>0.8,"forward tilt")
	m.invert_y=true
	feed_n(m,Vector3(0,-4.9,-8.49),zero,zero,60)
	check(m.output.y < -0.8,"invert vertical axis")
	m.invert_x=true
	feed_n(m,tilted,zero,zero,60)
	check(m.output.x < -0.8,"invert horizontal axis")
	feed_n(m,zero,zero,zero,25)
	check(not m.healthy and m.output==Vector2.ZERO,"dropout stops control")
	m.reset()
	feed_n(m,zero,neutral,zero,60)
	check(m.calibrated,"accelerometer fallback")
	m.invert_x=false
	m.sensitivity=0.6
	feed_n(m,zero,Vector3(1.37,0,-9.7),zero,180)
	var low: float=m.output.x
	m.sensitivity=1.5
	feed_n(m,zero,Vector3(1.37,0,-9.7),zero,120)
	check(low>0.22 and m.output.x>low+0.15,"sensitivity levels")
	m.reset()
	m.invert_y=false
	feed_n(m,Vector3(0,-9.8,0),zero,zero,60)
	feed_n(m,Vector3(0,-8.49,4.9),zero,zero,60)
	check(m.output.y>0.8,"upright neutral has forward/back tangent")
	m.reset()
	feed_n(m,neutral,neutral,zero,20)
	feed_n(m,zero,zero,zero,30)
	feed_n(m,neutral,neutral,zero,30)
	check(not m.calibrated,"dropout restarts calibration window")
	# Response tuning: crisp rise, no jitter, deadzone hysteresis, orientation axes.
	var spike := Vector3(4.9,0,-8.49)
	m.reset()
	feed_n(m,neutral,neutral,zero,55)
	check(m.calibrated and m.output.length()<0.01,"calibration ready for response test")
	var rise_frames := 0
	for i in 30:
		m.feed(spike,spike,zero,1.0/60.0)
		if rise_frames==0 and m.output.length()>=0.8: rise_frames=i+1
	check(rise_frames>0 and rise_frames<=14,"tilt reaches 80 percent within 14 frames")
	check(m.output.x>0.9 and m.output.length()<=1.0001,"full tilt saturates smoothly")
	var settled: Vector2 = m.output
	var drift: float = 0.0
	for i in 60:
		m.feed(spike,spike,zero,1.0/60.0)
		drift=maxf(drift,m.output.distance_to(settled))
	check(drift<0.02 and m.output.length()<=1.0001,"steady tilt holds without jitter or overshoot")
	m.reset()
	feed_n(m,neutral,neutral,zero,55)
	feed_n(m,Vector3(0.055,0,-9.8),zero,zero,60)
	check(m.in_deadzone and m.output==Vector2.ZERO,"tiny hand tremor stays in deadzone")
	m.reset()
	feed_n(m,neutral,neutral,zero,55)
	feed_n(m,Vector3(1.7,0,-9.65),zero,zero,60)
	check(not m.in_deadzone and m.output.x>0.3,"clear tilt leaves deadzone")
	feed_n(m,Vector3(0.06,0,-9.8),zero,zero,90)
	check(not m.in_deadzone and m.output.length()>0.005,"hysteresis keeps gentle correction active")
	feed_n(m,neutral,neutral,zero,120)
	check(m.in_deadzone and m.output.length()<0.002,"returning to neutral re-enters deadzone")
	m.reset()
	# v6: Godot 4.8 delivers gravity/accelerometer in SCREEN coordinates (x = screen
	# right, y = screen up, z = out of screen) for every orientation on iOS and
	# Android, so the filter must not rotate the axes again. Upright neutral is
	# (0,-1,0); tilting the screen's right side down is +X in every orientation.
	var upright := Vector3(0,-9.8,0)
	for orient in [DisplayServer.SCREEN_PORTRAIT, DisplayServer.SCREEN_LANDSCAPE, DisplayServer.SCREEN_REVERSE_LANDSCAPE]:
		m.reset()
		m.set_screen_orientation(orient)
		feed_n(m,upright,zero,zero,55)
		check(m.calibrated,"v6 screen-frame calibration (%d)"%orient)
		feed_n(m,Vector3(4.9,-8.49,0),zero,zero,45)
		check(m.output.x>0.8 and absf(m.output.y)<0.1,"v6 right-side-down tilt -> screen +X in every orientation (%d)"%orient)
		m.reset()
		m.set_screen_orientation(orient)
		feed_n(m,upright,zero,zero,55)
		feed_n(m,Vector3(-4.9,-8.49,0),zero,zero,45)
		check(m.output.x<-0.8 and absf(m.output.y)<0.1,"v6 left-side-down tilt -> screen -X in every orientation (%d)"%orient)
		m.reset()
		m.set_screen_orientation(orient)
		feed_n(m,upright,zero,zero,55)
		feed_n(m,Vector3(0,-8.49,4.9),zero,zero,45)
		check(m.output.y>0.8 and absf(m.output.x)<0.1,"v6 top-edge toward player -> screen +Y in every orientation (%d)"%orient)
		m.reset()
		m.set_screen_orientation(orient)
		feed_n(m,upright,zero,zero,55)
		feed_n(m,Vector3(0,-8.49,-4.9),zero,zero,45)
		check(m.output.y<-0.8 and absf(m.output.x)<0.1,"v6 top-edge away -> screen -Y in every orientation (%d)"%orient)
		check(m.screen_right==Vector3.RIGHT,"v6 horizontal axis is the screen's own right axis (%d)"%orient)
	m.reset()
	m.set_screen_orientation(DisplayServer.SCREEN_PORTRAIT)
	feed_n(m,upright,zero,zero,55)
	feed_n(m,Vector3(4.9,-8.49,0),zero,zero,45)
	check(m.output.x>0.8 and absf(m.output.y)<0.1,"portrait axes unchanged")
	check(Catalog.GAMES.size()==10,"all ten catalog games")
	var font: Font = load("res://assets/fonts/TiltUIJP.otf")
	var guide_ok := true
	var guide_glyphs := true
	for data in Catalog.GAMES:
		if String(data.get("guide_ja","")).is_empty() or String(data.get("guide_en","")).is_empty(): guide_ok=false
		if not String(data.get("axes","")) in ["x","y","xy"]: guide_ok=false
		for ch in String(data.get("guide_ja","")):
			if not font.has_char(ch.unicode_at(0)): guide_glyphs=false
	check(guide_ok,"every game has a tilt guide and arrow axes")
	check(guide_glyphs,"guide Japanese uses bundled font glyphs only")
	var ids={}
	for data in Catalog.GAMES: ids[data.id]=true
	check(ids.size()==10,"unique game identifiers")
	var path := "user://test-No001A.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var prefs=Settings.new(path)
	prefs.values.sensitivity=1.5
	prefs.values.bgm=false
	check(prefs.save_data()==OK,"settings write")
	check(prefs.record("log",8.0) and not prefs.record("log",2.0),"personal best monotonic")
	var restored=Settings.new(path)
	check(restored.values.sensitivity==1.5 and not restored.values.bgm and restored.records.log==8.0,"settings and score roundtrip")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	for data in Catalog.GAMES:
		var s=Stage.new()
		root.add_child(s)
		s.setup(data,"low",123)
		s.set_active(true)
		for i in 90: s.advance(1.0/60.0,Vector2(sin(i*0.075)*0.25,cos(i*0.08)*0.25))
		check(s.time>1.0 and is_finite(s.score) and s.camera.current and s.world.get_child_count()>0,data.id+" 3D world, physics step, camera")
		if data.id=="maze":
			check(s.ball is RigidBody3D and s.ball.get_child(0) is CollisionShape3D,"maze native rigid body and collision shape")
			s.ball.position=s.goal
			s.advance(1.0/60.0,Vector2.ZERO)
			check(s.done and s.success and s.score>0,"maze goal")
		if data.id=="pan":
			s.last_tilt=Vector2.ZERO
			s.advance(1.0/60.0,Vector2(0,-0.8))
			for i in 90: s.advance(1.0/60.0,Vector2.ZERO)
			check(s.count>=1,"pan tilt-only launch and catch")
		s.set_active(false)
		root.remove_child(s)
		s.free()
		await process_frame
	# Full UI state transition via actual nodes, no production simulation control.
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.settings.path="user://test-ui-No001A.cfg"
	app.settings.values.bgm=false
	app.save_settings()
	check(app.screen=="opening" or app.screen=="home","opening shows on boot (v7 T-set)")
	app.home()
	await process_frame
	check(app.screen=="home","home boots")
	app.open_settings()
	await process_frame
	check(app.screen=="settings","Settings opens")
	app.home()
	for data in Catalog.GAMES:
		app.select_game(data)
		await process_frame
		check(app.screen=="calibrate" and not app.start_ready,data.id+" gated calibration")
		app.start_game()
		check(app.screen=="calibrate",data.id+" blocks premature start")
		feed_n(app.motion,neutral,neutral,zero,60)
		app.set_ready(true)
		app.start_game()
		check(app.screen=="play" and only_pause_button(app.root),data.id+" play has only the pause/stop button")
		app.pause_game()
		check(app.screen=="pause",data.id+" pause")
		app.open_calibration(true)
		feed_n(app.motion,neutral,neutral,zero,60)
		app.set_ready(true)
		var old_stage=app.stage
		app.start_game()
		check(app.stage==old_stage and app.screen=="play",data.id+" resume preserves stage")
		app.stage.finish(true)
		app.show_result()
		check(app.screen=="result",data.id+" result")
		app.home()
		await process_frame
	# Exercise actual physics ticks for the maze and assert motion is applied.
	var s=Stage.new()
	root.add_child(s)
	s.setup(Catalog.GAMES[9],"low",123)
	s.set_active(true)
	var before: Vector3=s.ball.position
	for i in 70:
		s.advance(1.0/60.0,Vector2(0.8,0))
		await physics_frame
	check(s.ball.position.x>before.x+0.15,"maze physics body actually rolls")
	s.set_active(false)
	s.queue_free()
	app.queue_free()
	await process_frame
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test-ui-No001A.cfg"))
	print("RESULT ",passed," passed / ",failed," failed")
	quit(0 if failed==0 else 1)
