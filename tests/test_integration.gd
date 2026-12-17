extends SceneTree
const Motion=preload("res://scripts/motion.gd")
const Settings=preload("res://scripts/settings.gd")
const Catalog=preload("res://scripts/catalog.gd")
const Quality=preload("res://scripts/quality_policy.gd")
const UI=preload("res://scripts/ui_policy.gd")
const Sound=preload("res://scripts/sound.gd")
var passed:=0
var failed:=0
const NEUTRAL:=Vector3(0,0,-9.8)
const TILT:=Vector3(4.9,0,-8.49)
const ZERO:=Vector3.ZERO
const FILE:="user://test-No001F.cfg"

func _initialize()->void: call_deferred("run")
func check(ok:bool,name:String)->void:
	if ok: passed+=1;print("PASS ",name)
	else: failed+=1;push_error("FAIL "+name)
func feed(m,gravity:Vector3,acc:Vector3,gyro:Vector3,n:int,dt:=1.0/60.0)->void:
	for i in n: m.feed(gravity,acc,gyro,dt)
func cleanup(path:String)->void:
	for suffix in ["",".tmp",".bak",".bak.tmp"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
func observe(q,dt:float,n:int)->void:
	for i in n:q.observe(dt)
func no_buttons(n:Node)->bool:
	if n is BaseButton or n is Slider or n is TouchScreenButton:return false
	for child in n.get_children():
		if not no_buttons(child):return false
	return true
func _capture_node_ids(n:Node)->int:
	var count:=1
	for child in n.get_children():count+=_capture_node_ids(child)
	return count

func run()->void:
	var m:=Motion.new()
	feed(m,NEUTRAL,NEUTRAL,ZERO,60)
	feed(m,TILT,TILT,ZERO,60)
	check(m.output.x>0.8,"sensor tilt established")
	m.feed(ZERO,ZERO,ZERO,1.0/60)
	check(m.output==Vector2.ZERO and m.healthy and m.calibrated,"single missing sample zeroes input before grace expires")
	feed(m,ZERO,ZERO,ZERO,24)
	check(not m.healthy and not m.calibrated and m.progress()==0,"sustained loss requires fresh calibration")
	feed(m,NEUTRAL,NEUTRAL,ZERO,25)
	check(not m.calibrated and m.output==Vector2.ZERO,"sensor restore cannot bypass calibration")
	feed(m,NEUTRAL,NEUTRAL,ZERO,25)
	check(m.calibrated,"fresh stable samples allow calibration")
	m.reset()
	feed(m,NEUTRAL,NEUTRAL,ZERO,30)
	m.feed(ZERO,ZERO,ZERO,1.0/60)
	feed(m,NEUTRAL,NEUTRAL,ZERO,30)
	check(not m.calibrated,"brief calibration interruption resets stable window")
	m.reset()
	feed(m,ZERO,NEUTRAL,ZERO,55)
	check(m.source=="accelerometer" and m.calibrated,"acceleration fallback source")
	feed(m,NEUTRAL,TILT,ZERO,60)
	check(m.source=="gravity" and m.output.length()<0.02,"OS gravity preferred over disturbed acceleration")
	m.sensitivity=NAN
	check(m.feed(TILT,NEUTRAL,ZERO,1.0/60).is_finite(),"nonfinite sensitivity guarded")
	check(m.feed(TILT,NEUTRAL,ZERO,NAN)==Vector2.ZERO,"invalid delta cannot emit stale/nonfinite tilt")
	m.reset()
	feed(m,Vector3(NAN,0,0),Vector3(INF,0,0),ZERO,60)
	check(not m.calibrated and not m.healthy,"nonfinite sensor vectors rejected")
	feed(m,NEUTRAL,NEUTRAL,ZERO,25,0.033)
	check(m.calibrated,"time-weighted calibration at 30 Hz")

	cleanup(FILE)
	var s:=Settings.new(FILE)
	s.values.bgm_volume=4.0;s.values.sfx_volume=-0.5;s.values.sensitivity=NAN
	s.values.language="xx";s.values.quality="invalid";s.values.bgm="false"
	check(s.save_data()==OK,"sanitized config written")
	check(s.values.bgm_volume==1.0 and s.values.sfx_volume==0.0 and s.values.sensitivity==1.0 and s.values.language=="ja" and s.values.quality=="auto" and s.values.bgm==true,"invalid types and nonfinite values restored")
	for game in Catalog.GAMES:check(s.record(game.id,5.0),game.id+" record persisted")
	s.values.language="en"
	check(s.save_data()==OK and FileAccess.file_exists(FILE+".bak"),"previous valid file backed up")
	var restore:=Settings.new(FILE)
	check(restore.records.size()==10 and restore.values.language=="en","all ten records restored")
	var f:=FileAccess.open(FILE,FileAccess.WRITE)
	f.store_string("");f.close()
	restore.load_data()
	check(restore.recovered and restore.last_error==ERR_FILE_CORRUPT and restore.records.size()==10,"empty/truncated primary recovered from valid backup")
	check(restore.save_data()==OK and not restore.recovered and Settings.new(FILE).records.size()==10,"recovered config promoted")
	var obstruction:=FILE+".tmp"
	check(DirAccess.make_dir_absolute(ProjectSettings.globalize_path(obstruction))==OK,"temporary write fault injected")
	check(not restore.record("log",9.0) and restore.last_error!=OK and restore.records.log==5.0,"failed new record rolls back memory")
	check(Settings.new(FILE).records.log==5.0,"failed promotion preserves existing disk record")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(obstruction))
	cleanup(FILE)

	var q:=Quality.new()
	check(q.begin("maze","auto")=="low","auto conservative cold start")
	observe(q,1.0/60,200);q.finish()
	check(q.begin("maze","auto")=="low","short run cannot promote")
	observe(q,1.0/60,650);q.finish()
	check(q.begin("maze","auto")=="low","single good run cannot promote")
	observe(q,1.0/60,650);q.finish()
	check(q.begin("maze","auto")=="medium","two stable runs promote following run only")
	observe(q,1.0/25,260)
	check(q.chosen=="medium","live quality never switches")
	q.finish()
	check(q.begin("maze","auto")=="low","slow run lowers next run")
	check(q.begin("bird","auto")=="low","quality independent per game")
	check(q.begin("maze","high")=="high","explicit High honored")
	observe(q,0.05,300);q.finish()
	check(q.begin("maze","medium")=="medium","explicit Medium honored")
	check(q.begin("maze","low")=="low","explicit Low honored")
	check(UI.safe_insets(Rect2i(0,90,1080,2070),Rect2i(0,0,1080,2160),Vector2(540,1080))==Vector4i(24,69,24,24),"portrait notch scaled")
	check(UI.safe_insets(Rect2i(150,40,1800,1000),Rect2i(100,40,1900,1000),Vector2(950,500))==Vector4i(49,24,49,24),"landscape notch and nonzero origin")
	check(UI.safe_insets(Rect2i(),Rect2i(0,0,1080,2160),Vector2(540,1080))==Vector4i(24,24,24,24),"invalid safe rect uses fallback")
	check(UI.safe_insets(Rect2i(0,0,540,1080),Rect2i(0,0,2160,1080),Vector2(1080,540))==Vector4i(24,24,24,24),"old orientation rect rejected")
	check(UI.format_score("water",87.0)=="87%" and UI.format_score("distance",9.2)=="9.2 m" and UI.format_score("time",12.3)=="12.3 s","unit-aware score")
	var v:=Settings.DEFAULTS.duplicate()
	v.bgm=false;v.vibration=true
	var snd:=Sound.new();root.add_child(snd);snd.apply_values(v)
	snd.prepare_game("maze",v)
	check(snd.cues.size()==3 and snd.flight_loops.size()==1,"selected-game audio prewarmed")
	snd.dispatch_events(["maze_tap","maze_clear","maze_hit"],v)
	check(snd.last_key=="maze_clear" and snd.effect_count==1 and snd.haptic_count==1,"highest priority cue and single haptic")
	snd.dispatch_events(["maze_clear","maze_hit"],v)
	check(snd.effect_count==1 and snd.haptic_count==1,"same-frame repeat deduplicated")
	snd.update_maze_bed(2.0,v)
	check(snd.flight_bed.playing,"maze bed starts")
	v.sfx=false;snd.apply_values(v)
	check(not snd.effect.playing and not snd.flight_bed.playing,"SFX off stops transient and environmental loop")
	v.sfx=true;v.bgm=true;snd.apply_values(v)
	snd.set_suspended(true,v)
	snd.game_cue("success",v)
	snd.update_flight_bed("bird",10,false,v)
	check(snd.bgm.stream_paused and not snd.flight_bed.playing and snd.effect_count==1,"suspended audio cannot emit cues or start bed")
	snd.set_suspended(false,v)
	check(not snd.bgm.stream_paused,"BGM resumes independently")
	v.bgm=false;v.sfx=false;v.vibration=false;snd.apply_values(v)
	snd.queue_free()
	await create_timer(0.3).timeout

	cleanup(FILE)
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	app.set_physics_process(false)
	app.settings=Settings.new(FILE)
	app.settings.values.bgm=false
	app.settings.values.sfx=false
	app.settings.values.vibration=false
	app.save_settings()
	app.home()
	check(root.disable_3d,"3D render disabled in home")
	check(app.theme.default_font.has_char("傾".unicode_at(0)) and app.theme.default_font.has_char("A".unicode_at(0)),"bundled Japanese and English glyphs")
	for game in Catalog.GAMES:
		app.select_game(game)
		check(root.disable_3d and app.screen=="calibrate",game.id+" calibration no 3D rendering")
		app.set_ready(true);app.start_game()
		check(app.screen=="calibrate",game.id+" UI readiness alone cannot start")
		feed(app.motion,NEUTRAL,NEUTRAL,ZERO,60);app.set_ready(true)
		app.start_game()
		var old=app.stage
		check(app.screen=="play" and not root.disable_3d and old.visible and old.camera.current and no_buttons(app.root),game.id+" active 3D and no gameplay buttons")
		for i in 30:old.advance(1.0/60.0,Vector2(0.15,-0.12))
		var before:float=old.time
		var score:float=old.score
		app._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		check(app.screen=="pause" and root.disable_3d and not old.visible and not app.focused,game.id+" background freezes rendering/game")
		app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
		app._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		check(not app.focused,game.id+" resume event alone cannot restore focus")
		app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
		app.open_calibration(true)
		feed(app.motion,NEUTRAL,NEUTRAL,ZERO,60);app.set_ready(true);app.start_game()
		check(app.stage==old and app.stage.time==before and app.stage.score==score and old.visible and not root.disable_3d,game.id+" resume preserves session")
		old.finish(true);app.show_result()
		check(root.disable_3d and not old.visible and app.screen=="result",game.id+" result releases 3D drawing")
		app.home();await process_frame
		check(not is_instance_valid(old) and app.stage==null,game.id+" world freed on return")
	# No persistent scene accumulation after ten complete start/pause/resume/end cycles.
	check(_capture_node_ids(app)<85,"home node count stays bounded")
	app.queue_free()
	await process_frame;await create_timer(0.3).timeout
	cleanup(FILE)
	print("RESULT ",passed," passed / ",failed," failed")
	quit(0 if failed==0 else 1)
