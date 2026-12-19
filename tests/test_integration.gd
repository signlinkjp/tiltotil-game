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
func only_pause_button(n:Node)->bool:
	var pause_count:=0
	for b in n.find_children("*","BaseButton",true,false):
		if b is Button and b.name=="PauseButton" and not b.disabled: pause_count+=1
		else: return false
	if not n.find_children("*","Slider",true,false).is_empty(): return false
	if not n.find_children("*","TouchScreenButton",true,false).is_empty(): return false
	return pause_count==1
func _capture_node_ids(n:Node)->int:
	var count:=1
	for child in n.get_children():count+=_capture_node_ids(child)
	return count
func _texts(n:Node,out:Array)->void:
	if n is Label or n is BaseButton:
		var t: String = String(n.get("text"))
		if not t.is_empty(): out.append(t)
	for c in n.get_children(): _texts(c,out)
func _has_text(n:Node,needle:String)->bool:
	var all:Array=[]
	_texts(n,all)
	for t in all:
		if needle in String(t): return true
	return false
func _row_text(n:Node)->String:
	var all:Array=[]
	_texts(n,all)
	return " | ".join(PackedStringArray(all))
func _glyphs_ok(font:Font,n:Node)->bool:
	if n is Label or n is BaseButton:
		var txt:String=String(n.get("text"))
		for ch in txt:
			if ch=="\n": continue
			if not font.has_char(ch.unicode_at(0)):
				return false
	for c in n.get_children():
		if not _glyphs_ok(font,c): return false
	return true
func _drag(viewport:Node,from:Vector2,dy:float,index:int)->void:
	var t:=InputEventScreenTouch.new()
	t.index=index;t.position=from;t.pressed=true
	viewport.push_input(t)
	for i in 10:
		var d:=InputEventScreenDrag.new()
		d.index=index;d.position=from-Vector2(0,dy/10.0*(i+1));d.relative=Vector2(0,-dy/10.0)
		viewport.push_input(d)
	var up:=InputEventScreenTouch.new()
	up.index=index;up.position=from-Vector2(0,dy);up.pressed=false
	viewport.push_input(up)
func _tap(viewport:Node,at:Vector2,index:int)->void:
	var t:=InputEventScreenTouch.new()
	t.index=index;t.position=at;t.pressed=true
	viewport.push_input(t)
	var up:=InputEventScreenTouch.new()
	up.index=index;up.position=at;up.pressed=false
	viewport.push_input(up)
func _first_card(scroll:ScrollContainer,prefix:String)->Button:
	for c in scroll.get_child(0).get_children():
		if c is Button and String(c.text).begins_with(prefix): return c
	return null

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
	check(q.begin("maze","auto")=="high","auto premium cold start")
	observe(q,1.0/60,200);q.finish()
	check(q.begin("maze","auto")=="high","short run cannot demote")
	observe(q,0.04,260);q.finish()
	check(q.begin("maze","auto")=="low","severely slow run falls back on next run")
	observe(q,1.0/60,650);q.finish()
	check(q.begin("maze","auto")=="low","single good run cannot promote")
	observe(q,1.0/60,650);q.finish()
	check(q.begin("maze","auto")=="medium","two stable runs promote following run only")
	observe(q,1.0/25,260)
	check(q.chosen=="medium","live quality never switches")
	q.finish()
	check(q.begin("maze","auto")=="low","slow run lowers next run")
	check(q.begin("bird","auto")=="high","quality independent per game")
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
	check(snd.cues.size()==4 and snd.flight_loops.size()==1,"selected-game audio prewarmed")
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
	var bgm_wav: AudioStreamWAV = snd.song
	check(bgm_wav != null and bgm_wav.loop_mode==AudioStreamWAV.LOOP_FORWARD and bgm_wav.loop_end*2==bgm_wav.data.size(),"BGM is a seamless 16-bit loop")
	check(bgm_wav.mix_rate>=16000 and bgm_wav.loop_end>=128000,"BGM arrangement is a full multi-bar loop")
	var bgm_peak:=0
	var bgm_energy:=0.0
	var bgm_crossings:=0
	var bgm_prev:=0
	for i in bgm_wav.loop_end:
		var s16:=bgm_wav.data.decode_s16(i*2)
		bgm_peak=maxi(bgm_peak,absi(s16))
		bgm_energy+=float(s16)*float(s16)
		if (s16>=0)!=(bgm_prev>=0): bgm_crossings+=1
		bgm_prev=s16
	var bgm_rms:=sqrt(bgm_energy/float(bgm_wav.loop_end))/32767.0
	check(bgm_peak>20000 and bgm_rms>0.08 and bgm_rms<0.55,"BGM mastered to a healthy, rich level")
	check(bgm_crossings>800,"BGM contains melody and arpeggio content")
	var seam_delta:=absi(bgm_wav.data.decode_s16(0)-bgm_wav.data.decode_s16((bgm_wav.loop_end-1)*2))
	var local_delta:=0
	for i in range(1,48):
		local_delta=maxi(local_delta,absi(bgm_wav.data.decode_s16(i*2)-bgm_wav.data.decode_s16((i-1)*2)))
		local_delta=maxi(local_delta,absi(bgm_wav.data.decode_s16((bgm_wav.loop_end-i)*2)-bgm_wav.data.decode_s16((bgm_wav.loop_end-i-1)*2)))
	check(seam_delta<=local_delta*2+800,"BGM loop seam is continuous")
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
		check(app.screen=="play" and not root.disable_3d and old.visible and old.camera.current and only_pause_button(app.root),game.id+" active 3D and only the pause button")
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
	# --- v2 quality pass: settings naming, home split, in-play guide, scroll drag ---
	root.size=Vector2i(540,960)
	app.home()
	await process_frame;await process_frame
	var font:Font=app.theme.default_font
	var home_texts:Array=[]
	_texts(app.root,home_texts)
	check(home_texts.has("設定"),"home settings button says 設定")
	var no_tset:=true
	for t in home_texts:
		if "T セット" in String(t) or "T Set" in String(t) or "Tセット" in String(t): no_tset=false
	check(no_tset,"no T Set wording remains on home")
	check(_glyphs_ok(font,app.root),"home Japanese glyphs all renderable")
	var rows:Array=[]
	var sc:ScrollContainer=app.active_scroll
	for child in sc.get_child(0).get_children(): rows.append(_row_text(child))
	var idx_p:=-1
	var idx_l:=-1
	for i in rows.size():
		if "縦画面で遊ぶゲーム" in rows[i]: idx_p=i
		if "横画面で遊ぶゲーム" in rows[i]: idx_l=i
	check(idx_p>=0 and idx_l>idx_p,"home has portrait section before landscape section")
	var order_ok:=true
	var tag_ok:=true
	for data in Catalog.GAMES:
		var found:=-1
		for i in rows.size():
			if String(data.ja) in rows[i] and "（" in rows[i]: found=i
		if found<0: order_ok=false
		elif data.land and found<idx_l: order_ok=false
		elif not data.land and (found<idx_p or found>idx_l): order_ok=false
		var tag:="（横画面）" if data.land else "（縦画面）"
		if found>=0 and not tag in rows[found]: tag_ok=false
	check(order_ok,"each game card sits in its portrait or landscape section")
	check(tag_ok,"each game card states its hold orientation")
	check(sc.vertical_scroll_mode!=ScrollContainer.SCROLL_MODE_DISABLED and sc.scroll_deadzone>=10,"home uses touch scroll view")
	var filters_ok:=true
	for child in sc.get_child(0).get_children():
		if child is Button and child.mouse_filter!=Control.MOUSE_FILTER_PASS: filters_ok=false
	check(filters_ok,"home cards pass drag events to the scroll view")
	# Drag that starts on a card scrolls the list and never opens that card.
	var glass_card:=_first_card(sc,"グラス運び")
	var card_pos:Vector2=glass_card.get_global_rect().get_center()
	_drag(root,card_pos,220.0,3)
	await process_frame;await process_frame
	check(sc.scroll_vertical>100,"dragging on a game card scrolls the home list")
	check(app.screen=="home","a scroll gesture on a card does not open it")
	# A drag that starts on a plain label also scrolls.
	var before_label_scroll:int=sc.scroll_vertical
	# Labels ignore the pointer, so the scroll view receives a drag anywhere.
	_drag(root,Vector2(270,180),180.0,4)
	await process_frame;await process_frame
	check(sc.scroll_vertical>before_label_scroll,"dragging over a label area also scrolls")
	# A clean tap after a drag still opens the card.
	sc.scroll_vertical=0
	await process_frame
	card_pos=_first_card(sc,"グラス運び").get_global_rect().get_center()
	_tap(root,card_pos,5)
	await process_frame;await process_frame
	check(app.screen=="calibrate" and String(app.selected.get("id",""))=="glass","clean tap after a drag still opens the card")
	# Settings page: 設定 title and drag over a toggle does not toggle it.
	app.open_settings()
	await process_frame
	check(_has_text(app.root,"設定") and not _has_text(app.root,"T セット"),"settings screen title is 設定")
	check(_glyphs_ok(font,app.root),"settings Japanese glyphs all renderable")
	var ssc:ScrollContainer=app.active_scroll
	var bgm_before: bool=app.settings.values.bgm
	var toggle_row:Control=null
	for c in ssc.get_child(0).get_children():
		if c is PanelContainer:
			for cb in c.find_children("*","CheckButton",true,false):
				toggle_row=cb
				break
		if toggle_row!=null: break
	check(toggle_row!=null,"settings shows toggle controls")
	if toggle_row!=null:
		var before_settings_scroll:int=ssc.scroll_vertical
		_drag(root,toggle_row.get_global_rect().get_center(),260.0,6)
		await process_frame;await process_frame
		check(ssc.scroll_vertical>before_settings_scroll,"dragging on a settings toggle scrolls the page")
		check(app.settings.values.bgm==bgm_before,"scroll gesture on a toggle does not change the setting")
	# English home & settings wording.
	app.settings.values.language="en"
	app.home()
	await process_frame
	check(_has_text(app.root,"Settings") and not _has_text(app.root,"T Set"),"home settings button says Settings in English")
	check(_has_text(app.root,"Play in portrait") and _has_text(app.root,"Play in landscape"),"home sections localized in English")
	check(_glyphs_ok(font,app.root),"home English glyphs all renderable")
	app.open_settings()
	await process_frame
	check(_has_text(app.root,"Settings") and not _has_text(app.root,"T Set"),"settings screen English title")
	check(_glyphs_ok(font,app.root),"settings English glyphs all renderable")
	app.settings.values.language="ja"
	# Per-game calibration preview, in-play guide, fixed HUD and steady horizon.
	app.home()
	await process_frame
	for data in Catalog.GAMES:
		app.select_game(data)
		await process_frame
		check(_has_text(app.root,"横画面のゲーム" if data.land else "縦画面のゲーム"),data.id+" calibration states hold orientation")
		check(_has_text(app.root,data.guide_ja),data.id+" calibration previews its tilt guide")
		check(_glyphs_ok(font,app.root),data.id+" calibration glyphs renderable")
		feed(app.motion,NEUTRAL,NEUTRAL,ZERO,60)
		app.set_ready(true)
		app.start_game()
		check(app.screen=="play" and only_pause_button(app.root),data.id+" play has only the pause button after guide overlay")
		if is_instance_valid(app.stage.guide3d): app.stage.guide3d.advance(1.0/60.0)
		if data.id=="maze":
			# v6: Gravity Maze shows no guide arrow at all.
			check(app.guide==null and is_instance_valid(app.stage.guide3d) and app.stage.guide3d.visible==(app.stage.guide3d.command.length()>0.08),data.id+" v10 maze follows actual cue")
		elif data.id=="log":
			# v6: Log Balance shows its left/right arrow only while a correction is needed.
			check(app.guide==null and is_instance_valid(app.stage.guide3d) and not app.stage.guide3d.visible,data.id+" v6 play: balanced log starts without an arrow")
		else:
			check(app.guide==null and is_instance_valid(app.stage.guide3d) and app.stage.guide3d.visible==(app.stage.guide3d.command.length()>0.08),data.id+" v10 play guidance is the frameless 3D arrow (no coach card)")
		check(_glyphs_ok(font,app.root),data.id+" play glyphs renderable")
		var hud_pos:Vector2=app.hud_card.get_global_rect().position
		var cam:Camera3D=app.stage.camera
		var roll_ok:=true
		for i in 24:
			app.stage.advance(1.0/60.0,Vector2(0.9 if i%2==0 else -0.9,0.6))
			if i==12: app.update_hud()
			if absf(cam.global_transform.basis.x.y)>0.002: roll_ok=false
		check(roll_ok,data.id+" camera horizon never rolls with tilt")
		check(app.hud_card.get_global_rect().position.distance_to(hud_pos)<0.5,data.id+" HUD card stays fixed while tilting")
		app.home()
		await process_frame
	# No persistent scene accumulation after ten complete start/pause/resume/end cycles.
	check(_capture_node_ids(app)<85,"home node count stays bounded")
	app.queue_free()
	await process_frame;await create_timer(0.3).timeout
	cleanup(FILE)
	print("RESULT ",passed," passed / ",failed," failed")
	quit(0 if failed==0 else 1)
