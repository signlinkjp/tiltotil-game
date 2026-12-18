extends SceneTree
const Axis=preload("res://scripts/motion_axis.gd")
const Motion=preload("res://scripts/motion.gd")
const Report=preload("res://scripts/device_report.gd")
const Settings=preload("res://scripts/settings.gd")
const Quality=preload("res://scripts/quality_policy.gd")
const Catalog=preload("res://scripts/catalog.gd")
var passed:=0
var failed:=0
const NEUTRAL:=Vector3(0,0,-9.8)
const ZERO:=Vector3.ZERO
const CFG:="user://test-No001G.cfg"
const JSON_PATH:="user://test-No001G.json"
func _initialize()->void:call_deferred("run")
func check(ok:bool,name:String)->void:
	if ok:passed+=1;print("PASS ",name)
	else:failed+=1;push_error("FAIL "+name)
func clean(path:String)->void:
	for suffix in ["",".tmp",".bak",".bak.tmp"]:DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
func original_for(mode:int,want:Vector2)->Vector2:
	for x in [-1.0,0.0,1.0]:
		for y in [-1.0,0.0,1.0]:
			var v:=Vector2(x,y)
			if Axis.transform(v,mode).is_equal_approx(want):return v*0.8
	return Vector2.ZERO
func no_buttons(n:Node)->bool:
	if n is BaseButton or n is Slider or n is TouchScreenButton:return false
	for c in n.get_children():
		if not no_buttons(c):return false
	return true
func only_pause_button(n:Node)->bool:
	var pause_count:=0
	for b in n.find_children("*","BaseButton",true,false):
		if b is Button and b.name=="PauseButton" and not b.disabled: pause_count+=1
		else: return false
	if not n.find_children("*","Slider",true,false).is_empty(): return false
	if not n.find_children("*","TouchScreenButton",true,false).is_empty(): return false
	return pause_count==1
func feed(m,g:Vector3,n:int)->void:
	for i in n:m.feed(g,g,ZERO,1.0/60.0)
func run()->void:
	for mode in 8:
		var poses:Array=[]
		for want in Axis.EXPECTED:poses.append(original_for(mode,want))
		var fit:=Axis.fit(poses)
		check(fit.get("ok",false) and fit.get("mode",-1)==mode,"axis fit permutation "+str(mode))
		for i in 4:
			check(Axis.transform(poses[i],mode).normalized().is_equal_approx(Axis.EXPECTED[i]),"corrected physical direction "+str(mode)+"/"+str(i))
	check(not Axis.fit([Vector2.RIGHT,Vector2.RIGHT,Vector2.DOWN,Vector2.UP]).ok,"opposite pose rejection")
	check(not Axis.fit([Vector2(0.1,0),Vector2.LEFT,Vector2.DOWN,Vector2.UP]).ok,"weak pose rejection")
	check(not Axis.fit([Vector2(0.6,0.6),Vector2(-0.6,-0.6),Vector2(-0.6,0.6),Vector2(0.6,-0.6)]).ok,"ambiguous diagonal rejection")
	check(not Axis.fit([Vector2(INF,0),Vector2.LEFT,Vector2.DOWN,Vector2.UP]).ok,"nonfinite pose rejection")
	check(Axis.transform(Vector2.RIGHT,9)==Vector2.ZERO,"invalid mode fail closed")
	var capture:=Axis.new()
	for i in 70:capture.feed(Vector2.RIGHT,true,1.0/60.0)
	check(capture.poses.is_empty() and capture.waiting_neutral,"cannot skip neutral")
	for want in Axis.EXPECTED:
		for i in 30:capture.feed(Vector2.ZERO,true,1.0/60.0)
		for i in 45:capture.feed(original_for(5,want),true,1.0/60.0)
	check(capture.finished and capture.result.get("mode",-1)==5,"complete automatic four pose capture")
	capture.reset()
	for i in 35:capture.feed(Vector2.ZERO,true,1.0/60.0)
	for i in 25:capture.feed(Vector2.RIGHT,true,1.0/60.0)
	capture.feed(Vector2.RIGHT,false,1.0/60.0)
	for i in 25:capture.feed(Vector2.RIGHT,true,1.0/60.0)
	check(capture.poses.is_empty(),"missing sensor resets capture hold")
	capture.reset()
	capture.feed(Vector2.ZERO,true,91.0)
	check(capture.finished and not capture.result.ok and capture.result.reason=="timeout","axis test timeout bounded")

	var m:=Motion.new()
	m.axis_mode=4
	feed(m,NEUTRAL,60);feed(m,Vector3(4.9,0,-8.49),70)
	check(m.output.y>0.8 and absf(m.output.x)<0.1,"motion applies selected axis mapping to output")
	m.invert_y=true
	feed(m,Vector3(4.9,0,-8.49),80)
	check(m.output.y < -0.8,"user inversion applied after measured axis mapping")
	m.reset()
	check(m.axis_mode==4 and m.output==Vector2.ZERO,"motion reset retains mapping and clears tilt")

	clean(CFG);clean(JSON_PATH)
	var s:=Settings.new(CFG)
	s.values.axis_portrait=3;s.values.axis_landscape=5
	check(s.save_data()==OK,"separate profile written")
	var restored:=Settings.new(CFG)
	check(restored.values.axis_portrait==3 and restored.values.axis_landscape==5,"separate orientation mappings persisted")
	restored.values.axis_portrait=8;restored.save_data()
	check(restored.values.axis_portrait==-1,"invalid profile rejected")
	var q:=Quality.new()
	q.begin("maze","auto")
	for i in 650:q.observe(1.0/60.0)
	q.observe(0.8);q.observe(0.9);q.finish()
	check(q.begin("maze","auto")=="low" and int(q.steady_runs.get("maze",0))==0,"long active stalls counted not dismissed")
	for i in 2:
		q.begin("maze","auto")
		for j in 650:q.observe(1.0/60.0)
		q.finish()
	check(q.begin("maze","auto")=="medium","promotion still needs two clean measured runs")

	var r:=Report.new(JSON_PATH)
	r.set_environment({"scope":"local_test","mobile":false})
	r.begin("maze","low",false,32.0,3)
	for i in 610:r.observe(1.0/60.0)
	r.monitor(1000,15,2000,0);r.monitor(800,18,1900,64)
	r.sensor("gravity");r.sensor("accelerometer");r.sensor("none")
	r.pause();r.count_audio(2,3)
	for i in 130:r.observe(1.0/60.0)
	check(r.finish("ended")==OK,"measured session saved")
	var run:Dictionary=r.runs[0]
	check(run.evidence=="measured" and run.average_fps>59 and run.average_fps<61 and run.p95_frame_ms_lower_bound_if_500==17,"duration FPS and percentile computed correctly")
	check(run.peak_engine_memory_bytes==1000 and run.peak_render_draw_calls==18 and run.peak_video_memory_bytes==64,"engine monitor maxima")
	check(run.gravity_ticks==1 and run.accel_ticks==1 and run.missing_ticks==1 and run.pauses==1,"sensor poll/source and pause counters")
	check(run.sfx_attempts==2 and run.haptic_attempts==3,"audio/haptic attempts not physical outputs")
	r.begin("log","medium",true,0,0)
	for i in 40:r.observe(1.0/60.0)
	r.finish("left")
	check(r.runs[1].evidence=="insufficient" and r.runs[1].average_fps==null,"short run marked insufficient, no invented frame rate")
	check(r.runs[1].peak_video_memory_bytes==null,"unsupported metric null")
	for i in 65:
		r.begin("bird","low",true,0,0);r.finish("left")
	check(r.runs.size()==60,"report bounded to 60 sessions")
	check(Report.new(JSON_PATH).runs.size()==60,"local report reload")
	r.begin("sky","low",true,0,0)
	r.tick(1000);r.tick(2000)
	r.pause()
	check(r.tick(100000000)==0.0,"background gap excluded")
	r.finish("left")
	clean(JSON_PATH)

	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	app.set_physics_process(false)
	app.settings=Settings.new(CFG)
	app.settings.values.bgm=false;app.settings.values.sfx=false;app.settings.values.vibration=false
	app.settings.values.axis_landscape=5
	app.save_settings()
	check(not app.qa_enabled and app.profile_for(true)==0,"normal product never applies unverified QA mapping")
	app.qa_enabled=true
	app.configure_qa(JSON_PATH)
	check(app.profile_for(true)==5 and app.profile_for(false)==0,"QA uses orientation-specific validated mapping")
	app.open_qa()
	check(app.screen=="qa" and root.disable_3d,"internal Settings diagnostics do not render 3D")
	app.open_axis_qa(true)
	var samples:Array=[]
	for want in Axis.EXPECTED:samples.append(original_for(6,want))
	app.qa_axis.poses=samples
	app.qa_axis.result=Axis.fit(samples)
	app.qa_axis.finished=true
	app.finalize_axis_qa()
	check(app.settings.values.axis_landscape==6 and app.qa.poses.size()==1 and app.qa.poses[0].fit.saved,"four-direction UI integration saves only successful mapping evidence")
	app.open_axis_qa(true)
	app.qa_axis.result={"ok":false,"reason":"ambiguous"};app.qa_axis.finished=true
	app.finalize_axis_qa()
	check(app.settings.values.axis_landscape==6 and not app.qa.poses.back().fit.ok,"failed check preserves prior mapping")
	for g in Catalog.GAMES:
		app.select_game(g)
		check(app.motion.axis_mode==(6 if g.land else 0),g.id+" calibrated orientation profile")
		feed(app.motion,NEUTRAL,60);app.set_ready(true);app.start_game()
		check(app.screen=="play" and only_pause_button(app.root),g.id+" QA gameplay is tilt plus only the pause button")
		for i in 610:app.qa.observe(1.0/60.0)
		app.pause_game()
		var before:int=app.qa.runs.size()
		app.open_calibration(true);feed(app.motion,NEUTRAL,60);app.set_ready(true);app.start_game()
		check(app.qa.runs.size()==before and app.qa.active.game==g.id,g.id+" resume joins same run")
		app.stage.finish(true);app.show_result()
		check(app.qa.runs.back().game==g.id and app.qa.runs.back().evidence=="measured" and app.qa.runs.back().pauses==1,g.id+" report from actual UI lifecycle (synthetic frame intervals)")
		app.home();await process_frame
	check(app.qa.runs.size()==10,"one session per game in QA report")
	app.sound.shutdown_audio()
	check(app.sound.suspended and not app.sound.bgm.playing and app.sound.bgm.stream==null,"graceful shutdown releases sound streams")
	app.queue_free();await process_frame;await create_timer(0.4).timeout
	clean(CFG);clean(JSON_PATH)
	print("RESULT ",passed," passed / ",failed," failed")
	quit(0 if failed==0 else 1)
