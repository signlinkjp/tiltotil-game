extends Node
const Catalog = preload("res://scripts/catalog.gd")
const Motion = preload("res://scripts/motion.gd")
const Settings = preload("res://scripts/settings.gd")
const Stage = preload("res://scripts/stage.gd")
const Sound = preload("res://scripts/sound.gd")
const Quality = preload("res://scripts/quality_policy.gd")
const UI = preload("res://scripts/ui_policy.gd")
const Axis = preload("res://scripts/motion_axis.gd")
const DeviceReport = preload("res://scripts/device_report.gd")
var settings = Settings.new()
var motion = Motion.new()
var sound: Node
var ui: CanvasLayer
var root: Control
var stage: Node3D
var selected: Dictionary
var screen := "home"
var status: Label
var meter: ProgressBar
var hud: Label
var hud_detail: Label
var quality_policy=Quality.new()
var active_quality: String="low"
var app_active:=true
var window_focused:=true
var save_notice: Label
var settings_dirty:=false
var settings_save_wait:=0.0
var start_ready := false
var focused := true
var orientation_wait := 0.0
var pending_resume := false
var desktop := not OS.has_feature("mobile")
var theme: Theme
var session_counter := 0
var qa_enabled:=OS.has_feature("device_qa")
var qa:DeviceReport
var qa_axis=Axis.new()
var qa_land:=false
var qa_status:Label
var qa_meter:ProgressBar
var qa_message:Label
var qa_source:=""
var qa_prepared:=false
var qa_saved:=false
var frame_tick_us:=0
var hud_wait:=0.0
var monitor_wait:=0.0
var shutting_down:=false
var audio_sfx_before:=0
var audio_haptic_before:=0


func _ready() -> void:
	sound = Sound.new()
	add_child(sound)
	sound.apply_values(settings.values)
	ui = CanvasLayer.new()
	add_child(ui)
	make_theme()
	if desktop:get_tree().auto_accept_quit=false
	if qa_enabled: configure_qa()
	get_viewport().size_changed.connect(refresh_safe_area)
	home()

func tr2(ja: String,en: String) -> String:
	return en if settings.values.language=="en" else ja

func style(color: Color, border_color := Color.TRANSPARENT, radius := 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.set_border_width_all(1)
	s.border_color = border_color
	s.content_margin_left = 18
	s.content_margin_right = 18
	s.content_margin_top = 12
	s.content_margin_bottom = 12
	return s

func make_theme() -> void:
	theme = Theme.new()
	theme.default_font_size = 23
	theme.default_font=preload("res://assets/fonts/TiltUIJP.otf")
	theme.set_color("font_color","Label",Color("#edf3f7"))
	theme.set_color("font_color","Button",Color("#f2f7f8"))
	theme.set_color("font_color","CheckButton",Color("#edf3f7"))
	theme.set_stylebox("normal","Button",style(Color("#17354b"),Color("#36556a")))
	theme.set_stylebox("hover","Button",style(Color("#214961"),Color("#78b7cf")))
	theme.set_stylebox("pressed","Button",style(Color("#32706f"),Color("#8adbc9")))
	theme.set_stylebox("disabled","Button",style(Color("#25313b")))
	theme.set_stylebox("focus","Button",style(Color("#17354b"),Color("#91eed6")))
	theme.set_color("font_disabled_color","Button",Color("#82909b"))
	theme.set_constant("separation","VBoxContainer",12)
	theme.set_constant("separation","HBoxContainer",12)

func orient(land: bool) -> void:
	# Preserve legible logical text scale in both locked orientations.
	get_window().content_scale_size=Vector2i(960,540) if land else Vector2i(540,960)
	if not desktop:
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_LANDSCAPE if land else DisplayServer.SCREEN_PORTRAIT)
	orientation_wait = 0.65

func set_frame_budget() -> void:
	if not desktop: Engine.max_fps=60 if screen in ["calibrate","play","qa_axis"] else 30

func direction_matches(land:bool) -> bool:
	if desktop:return true
	var sz:=DisplayServer.window_get_size()
	return sz.x>0 and sz.y>0 and (sz.x>sz.y)==land

func orientation_matches() -> bool:
	return direction_matches(selected.land)

func clear_stage() -> void:
	if is_instance_valid(sound):sound.stop_flight_bed()
	if is_instance_valid(stage):
		stage.set_active(false)
		remove_child(stage)
		stage.queue_free()
	stage = null

func page(opaque: bool = true) -> void:
	set_frame_budget()
	get_viewport().disable_3d=opaque
	if is_instance_valid(root):
		ui.remove_child(root)
		root.queue_free()
	root = Control.new()
	root.theme = theme
	ui.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.resized.connect(refresh_safe_area)
	if opaque:
		var bg := ColorRect.new()
		bg.color = Color("#0b2131")
		root.add_child(bg)
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE

func apply_safe_margin(margin: MarginContainer) -> void:
	if not is_instance_valid(margin) or not is_instance_valid(root): return
	var inset:=Vector4i(24,24,24,24)
	if not desktop:
		var bounds:=Rect2i(DisplayServer.window_get_position(),DisplayServer.window_get_size())
		inset=UI.safe_insets(DisplayServer.get_display_safe_area(),bounds,root.size)
	for i in 4:
		margin.add_theme_constant_override("margin_"+["left","top","right","bottom"][i],inset[i])

func refresh_safe_area() -> void:
	if not is_instance_valid(root): return
	for child in root.get_children():
		if child is MarginContainer: apply_safe_margin(child)

func safe_margin() -> MarginContainer:
	var margin := MarginContainer.new()
	root.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	apply_safe_margin(margin)
	refresh_safe_area.call_deferred()
	return margin

func column(scroll: bool = true) -> VBoxContainer:
	var margin := safe_margin()
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if scroll:
		var sc := ScrollContainer.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		margin.add_child(sc)
		sc.add_child(v)
	else: margin.add_child(v)
	return v

func label(parent: Node, msg: String, px: int = 24, muted := false) -> Label:
	var l := Label.new()
	l.text = msg
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size",px)
	if muted: l.add_theme_color_override("font_color",Color("#a9c0cd"))
	parent.add_child(l)
	return l

func button(parent: Node, title: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = title
	b.custom_minimum_size.y = 62
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func home() -> void:
	finish_qa_run("left")
	flush_settings()
	screen="home"
	pending_resume=false
	clear_stage()
	motion.reset()
	orient(false)
	page()
	var v := column()
	var header := HBoxContainer.new()
	v.add_child(header)
	var title := label(header,"TILTOTIL!!",37)
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var t := button(header,"T セット" if settings.values.language=="ja" else "T Set",open_settings)
	t.size_flags_horizontal=Control.SIZE_SHRINK_END
	t.custom_minimum_size.x=126
	label(v,tr2("スマホが、そのままコントローラーになる。","Your phone is the controller."),21,true)
	var line := HSeparator.new()
	v.add_child(line)
	label(v,tr2("ゲームを選択","Choose a game"),24)
	for data in Catalog.GAMES:
		var b := Button.new()
		b.custom_minimum_size.y=104
		b.icon=load("res://assets/game_previews/"+data.id+".webp")
		b.expand_icon=true
		b.icon_alignment=HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_constant_override("icon_max_width",94)
		b.add_theme_constant_override("h_separation",14)
		b.alignment=HORIZONTAL_ALIGNMENT_LEFT
		b.text=(data.ja if settings.values.language=="ja" else data.en)+"\n"+(data.desc if settings.values.language=="ja" else data.de)
		b.add_theme_font_size_override("font_size",21)
		b.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		b.add_theme_color_override("font_color",Color(data.color).lightened(0.35))
		b.focus_mode=Control.FOCUS_NONE
		b.pressed.connect(select_game.bind(data))
		v.add_child(b)
	label(v,"1.0  /  "+tr2("動作検証版","Development build"),17,true)

func select_game(data: Dictionary) -> void:
	finish_qa_run("left")
	selected=data
	pending_resume=false
	open_calibration(false)

func open_calibration(resume: bool) -> void:
	pending_resume=resume
	screen="calibrate"
	start_ready=false
	if not resume:
		clear_stage()
	orient(selected.land)
	sound.prepare_game(selected.id,settings.values)
	motion.reset()
	motion.sensitivity=settings.values.sensitivity
	motion.invert_x=settings.values.invert_x
	motion.invert_y=settings.values.invert_y
	# Apply fitted axes only in the isolated device QA build. Product defaults remain unchanged.
	motion.axis_mode=profile_for(selected.land)
	page()
	var v := column()
	label(v,selected.ja if settings.values.language=="ja" else selected.en,35)
	label(v,selected.desc if settings.values.language=="ja" else selected.de,24,true)
	label(v,tr2("操作：スマホを前後左右に傾けるだけ。プレイ中のタップ操作はありません。","Control only by tilting the phone. No taps during play."),23)
	label(v,tr2("安全な場所で、スマホを楽に持ち、静止してください。","Hold the phone comfortably while staying still."),22,true)
	status=label(v,tr2("センサー準備中","Preparing sensors"),24)
	meter=ProgressBar.new()
	meter.custom_minimum_size.y=28
	meter.show_percentage=false
	v.add_child(meter)
	var go := button(v,tr2("タップして開始","Tap to start"),start_game)
	go.name="Start"
	go.disabled=true
	button(v,tr2("ゲーム選択へ","Game selection"),home)
	if desktop:
		status.text=tr2("実機のモーションセンサーが必要です。","A physical motion sensor is required.")

func set_ready(is_ready: bool) -> void:
	if start_ready==is_ready:return
	start_ready=is_ready
	var b := root.find_child("Start",true,false) as Button
	if b: b.disabled=not is_ready

func sample_motion(dt: float) -> void:
	# Godot/mobile sensor values, fed to the same pure filter tested off-device.
	motion.feed(Input.get_gravity(),Input.get_accelerometer(),Input.get_gyroscope(),dt)

func _process(dt: float) -> void:
	if shutting_down:return
	if settings_dirty:
		settings_save_wait-=dt
		if settings_save_wait<=0: flush_settings()
	if focused and screen=="play":
		var now:=Time.get_ticks_usec()
		var interval:=float(now-frame_tick_us)/1000000.0 if frame_tick_us>0 and now>frame_tick_us else 0.0
		frame_tick_us=now
		if not desktop and interval>0:quality_policy.observe(interval)
		if is_instance_valid(qa):
			qa.tick(now)
			monitor_wait+=maxf(0.0,interval)
			if monitor_wait>=0.5:
				monitor_wait=0.0
				qa.monitor(Performance.get_monitor(Performance.MEMORY_STATIC),Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
	else:frame_tick_us=0

func _physics_process(dt: float) -> void:
	if not focused or shutting_down: return
	if screen=="qa_axis":
		update_axis_qa(dt)
		return
	if screen=="calibrate":
		orientation_wait=maxf(0.0,orientation_wait-dt)
		if orientation_wait>0: return
		if not orientation_matches():
			status.text=tr2("指定の画面方向にしてください","Rotate to the requested screen orientation")
			motion.reset()
			meter.value=0
			set_ready(false)
			return
		sample_motion(dt)
		var msg:=tr2("基準位置 OK","Neutral position ready") if motion.calibrated and motion.healthy else (tr2("静止して調整中…","Hold still to calibrate…") if motion.healthy else tr2("センサーを検出できません","No motion sensor detected"))
		if status.text!=msg:status.text=msg
		meter.value=motion.progress()*100.0
		set_ready(motion.calibrated and motion.healthy)
	elif screen=="play":
		if not orientation_matches():
			pause_game()
			return
		sample_motion(dt)
		if is_instance_valid(qa):qa.sensor(motion.source)
		if not motion.healthy or not motion.calibrated:
			pause_game()
			return
		stage.advance(dt,motion.output)
		sound.dispatch_events(stage.drain_events(),settings.values)
		if stage.flight_sim!=null and not stage.flight_sim.terminal:
			var f=stage.flight_sim
			sound.update_flight_bed(f.kind,f.speed,f.chute,settings.values)
		elif stage.maze_visual!=null and not stage.done:
			sound.update_maze_bed(stage.maze_visual.ball.rolling_speed,settings.values)
		else:sound.stop_flight_bed()
		hud_wait-=dt
		if hud_wait<=0:
			hud_wait=0.10
			update_hud()
		if stage.result_ready(): show_result()

func start_game() -> void:
	if screen!="calibrate" or not start_ready or not focused or not motion.calibrated or not motion.healthy or not orientation_matches(): return
	screen="play"
	frame_tick_us=0
	hud_wait=0.0
	if not pending_resume:
		var started:=Time.get_ticks_usec()
		session_counter+=1
		stage=Stage.new()
		add_child(stage)
		active_quality=quality_policy.begin(selected.id,settings.values.quality)
		stage.setup(selected,active_quality,Time.get_ticks_msec()+session_counter)
		get_viewport().msaa_3d = Viewport.MSAA_2X if active_quality=="high" else Viewport.MSAA_DISABLED
		if is_instance_valid(qa):
			qa.begin(selected.id,active_quality,selected.land,float(Time.get_ticks_usec()-started)/1000.0,motion.axis_mode)
			audio_sfx_before=sound.effect_count
			audio_haptic_before=sound.haptic_count
			monitor_wait=0.0
	elif is_instance_valid(qa):qa.reset_clock()
	pending_resume=false
	stage.visible=true
	stage.camera.current=true
	stage.set_active(true)
	page(false)
	var margin := safe_margin()
	var v := VBoxContainer.new()
	margin.add_child(v)
	v.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel",style(Color(0.03,0.1,0.15,0.75),Color(0.5,0.7,0.75,0.3)))
	p.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	p.custom_minimum_size.x=280
	p.mouse_filter=Control.MOUSE_FILTER_IGNORE
	v.add_child(p)
	var stats:=VBoxContainer.new()
	stats.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stats.add_theme_constant_override("separation",3)
	p.add_child(stats)
	hud=label(stats,"",23)
	hud.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hud_detail=label(stats,"",19,true)
	hud_detail.mouse_filter=Control.MOUSE_FILTER_IGNORE
	update_hud()

func update_hud() -> void:
	if not is_instance_valid(hud) or not is_instance_valid(stage): return
	var metric: String=UI.format_score(selected.unit,stage.score,false)
	if selected.unit=="maze": metric=tr2("ゴールへ","Reach goal")
	var first:=metric+"   /   "+str(maxi(0,int(ceil(stage.DURATION-stage.time))))+"s"
	var detail:=""
	var feedback:String=stage.feedback_key()
	match feedback:
		"flight": detail=tr2("空中","In air")
		"ready": detail=tr2("返せる","Ready")
		"release": detail=tr2("水平に","Level")
		"risk": detail=tr2("バランス注意","Balance")
		"spill": detail=tr2("こぼれている","Spilling")
		"wave_edge": detail=tr2("波の端に注意","Wave edge")
		"piste_edge": detail=tr2("コース外注意","Piste edge")
		"air_edge": detail=tr2("飛行範囲注意","Flight boundary")
		"chute": detail=tr2("パラシュート","Parachute")
		"maze_clear": detail=tr2("クリア！","Complete!")
		"failed": detail=tr2("終了","Run ended")
	var extra:=""
	if stage.glide_sim!=null:
		extra="%.0f km/h"%(stage.glide_sim.speed*3.6)
	if stage.flight_sim!=null:
		var f=stage.flight_sim
		if selected.id=="space": extra="%.0f km/h"%(f.speed*3.6)
		else: extra=tr2("高度","Alt")+" %.0f m"%maxf(0,f.altitude())
	if not extra.is_empty(): detail+=("  ·  " if not detail.is_empty() else "")+extra
	if hud.text!=first: hud.text=first
	if hud_detail.text!=detail: hud_detail.text=detail
	hud_detail.visible=not detail.is_empty()

func hide_world() -> void:
	if is_instance_valid(stage):
		stage.set_active(false)
		stage.visible=false
		stage.camera.current=false

func pause_game() -> void:
	if screen!="play": return
	frame_tick_us=0
	if is_instance_valid(qa):qa.pause()
	sound.stop_flight_bed()
	hide_world()
	sound.stop_transient()
	motion.reset()
	screen="pause"
	page()
	var v := column()
	label(v,tr2("一時停止","Paused"),36)
	label(v,tr2("再開時は基準位置をもう一度調整します。","Recalibrate before resuming."),22,true)
	button(v,tr2("タップして再開","Tap to resume"),open_calibration.bind(true))
	button(v,tr2("ゲーム選択へ","Game selection"),home)

func update_focus() -> void:
	var now:=app_active and window_focused
	if focused==now: return
	focused=now
	if is_instance_valid(sound): sound.set_suspended(not focused,settings.values)
	if not focused:
		flush_settings()
		if screen=="play" and is_instance_valid(stage): pause_game()
		elif screen=="calibrate":
			motion.reset()
			set_ready(false)
		elif screen=="qa_axis":
			reset_axis_qa()
			qa_status.text=tr2("中断しました。静止して調整してください。","Interrupted. Hold still to recalibrate.")
	elif screen=="calibrate":
		orient(selected.land)
		motion.reset()
		set_ready(false)
	elif screen=="qa_axis":
		orient(qa_land)
		reset_axis_qa()
	refresh_safe_area.call_deferred()

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		window_focused=false
		update_focus()
	elif what==NOTIFICATION_APPLICATION_FOCUS_IN:
		window_focused=true
		update_focus()
	elif what==NOTIFICATION_APPLICATION_PAUSED:
		app_active=false
		update_focus()
	elif what==NOTIFICATION_APPLICATION_RESUMED:
		app_active=true
		update_focus()
	elif what==NOTIFICATION_WM_CLOSE_REQUEST and desktop and is_instance_valid(sound):
		shutdown()
	elif what==NOTIFICATION_WM_GO_BACK_REQUEST:
		if screen=="play": pause_game()
		elif screen!="home" and is_instance_valid(ui): home()

func show_result() -> void:
	finish_qa_run("success" if stage.success else "ended")
	sound.stop_flight_bed()
	quality_policy.finish()
	hide_world()
	screen="result"
	var score: float=stage.score
	# Carrying a glass ranks completed runs only; otherwise a deliberate early fail could rank.
	var eligible: bool = selected.id!="glass" or stage.success
	var wants_record: bool=eligible and score>float(settings.records.get(selected.id,0.0))
	var best: bool=settings.record(selected.id,score) if eligible else false
	sound.cue(settings.values)
	page()
	var v := column()
	label(v,tr2("クリア！","Complete!") if stage.success else tr2("チャレンジ終了","Run ended"),38)
	label(v,selected.ja if settings.values.language=="ja" else selected.en,27,true)
	label(v,tr2("記録","Score")+"   "+UI.format_score(selected.unit,score),35)
	if best: label(v,tr2("自己ベスト更新！","New personal best!"),25)
	if wants_record and not best and settings.last_error!=OK: label(v,tr2("記録を保存できませんでした。","Could not save the record."),20,true)
	label(v,tr2("最高記録","Best")+"   "+UI.format_score(selected.unit,float(settings.records.get(selected.id,0.0))),23,true)
	button(v,tr2("もう一度","Try again"),open_calibration.bind(false))
	button(v,tr2("ゲーム選択へ","Game selection"),home)

func flush_settings() -> void:
	if not settings_dirty: return
	settings_dirty=false
	var error: Error=settings.save_data()
	if is_instance_valid(save_notice):
		save_notice.text=tr2("設定を保存できませんでした。","Could not save settings.") if error!=OK else ""
		save_notice.visible=error!=OK

func save_settings() -> void:
	settings_dirty=true
	flush_settings()
	sound.apply_values(settings.values)

func queue_volume_save() -> void:
	settings_dirty=true
	settings_save_wait=0.30
	sound.apply_values(settings.values)

func toggle(v: VBoxContainer,key: String, title: String) -> void:
	var c := CheckButton.new()
	c.text=title
	c.button_pressed=settings.values[key]
	c.custom_minimum_size.y=52
	c.toggled.connect(func(value: bool): settings.values[key]=value; save_settings())
	v.add_child(c)

func choices(v: VBoxContainer,key: String,title: String,labels: Array,values: Array) -> void:
	label(v,title,21,true)
	var o := OptionButton.new()
	o.custom_minimum_size.y=56
	for l in labels: o.add_item(l)
	o.select(maxi(0,values.find(settings.values[key])))
	o.item_selected.connect(func(idx: int):
		settings.values[key]=values[idx]
		save_settings()
		if key=="language": open_settings()
	)
	v.add_child(o)

func volume(v: VBoxContainer,key: String,title: String) -> void:
	label(v,title,21,true)
	var slider := HSlider.new()
	slider.min_value=0.0
	slider.max_value=1.0
	slider.step=0.05
	slider.value=settings.values[key]
	slider.custom_minimum_size.y=44
	slider.value_changed.connect(func(value: float): settings.values[key]=value; queue_volume_save())
	v.add_child(slider)

func open_settings() -> void:
	flush_settings()
	screen="settings"
	page()
	var v:=column()
	label(v,"T セット" if settings.values.language=="ja" else "T Set",36)
	button(v,tr2("戻る","Back"),home)
	save_notice=label(v,tr2("前回の保存内容から復旧しました。","Recovered the previous saved data.") if settings.recovered else (tr2("設定の保存・読み込みを確認してください。","Please check settings storage.") if settings.last_error!=OK else ""),19,true)
	save_notice.visible=not save_notice.text.is_empty()
	toggle(v,"bgm","BGM")
	volume(v,"bgm_volume",tr2("BGM音量","Music volume"))
	toggle(v,"sfx",tr2("効果音","Sound effects"))
	volume(v,"sfx_volume",tr2("効果音量","Effects volume"))
	toggle(v,"vibration",tr2("振動","Vibration"))
	choices(v,"sensitivity",tr2("傾き感度","Tilt sensitivity"),[tr2("低","Low"),tr2("標準","Standard"),tr2("高","High")],[0.6,1.0,1.5])
	toggle(v,"invert_x",tr2("左右の操作方向を反転","Invert horizontal axis"))
	toggle(v,"invert_y",tr2("前後の操作方向を反転","Invert vertical axis"))
	choices(v,"quality",tr2("描画品質（次のゲームから）","Graphics (next run)"),[tr2("自動","Auto"),tr2("低","Low"),tr2("中","Medium"),tr2("高","High")],["auto","low","medium","high"])
	choices(v,"language",tr2("言語","Language"),["日本語","English"],["ja","en"])
	label(v,tr2("基準位置：各ゲーム開始時に自動調整。","Neutral position: automatically calibrated before each game."),20,true)
	label(v,tr2("描画自動：低から開始し、安定した場合のみ次のプレイで中へ。","Auto starts at Low and may use Medium on a later run."),20,true)
	label(v,tr2("最高記録（端末内）","Personal bests (local)"),27)
	for data in Catalog.GAMES:
		label(v,(data.ja if settings.values.language=="ja" else data.en)+"   "+UI.format_score(data.unit,float(settings.records.get(data.id,0.0))),20)
	if qa_enabled and is_instance_valid(qa):button(v,tr2("実機検証（内部版）","Device QA (internal)"),open_qa)
	label(v,"Tilt UI JP / Noto Sans CJK JP (SIL OFL 1.1)",16,true)
	button(v,tr2("ゲーム選択へ","Game selection"),home)

# Internal QA features: separate build ID and feature flag; no controls inside play.
func configure_qa(report_path:String=DeviceReport.PATH)->void:
	qa=DeviceReport.new(report_path)
	var win:=DisplayServer.window_get_size()
	qa.set_environment({"os":OS.get_name(),"os_version":OS.get_version(),"mobile":not desktop,"rendering_method":RenderingServer.get_current_rendering_method(),"gpu":RenderingServer.get_video_adapter_name(),"resolution":[win.x,win.y],"engine":Engine.get_version_info().get("string",""),"scope":"device_qa" if OS.has_feature("device_qa") else "local_test"})

func profile_for(land:bool)->int:
	if not qa_enabled:return 0
	var mode:int=settings.values.get("axis_landscape" if land else "axis_portrait",-1)
	return mode if Axis.valid_mode(mode) else 0

func finish_qa_run(outcome:String)->void:
	if not is_instance_valid(qa) or qa.active.is_empty():return
	qa.count_audio(sound.effect_count-audio_sfx_before,sound.haptic_count-audio_haptic_before)
	qa.finish(outcome)

func open_qa()->void:
	if not qa_enabled or not is_instance_valid(qa):return
	flush_settings()
	screen="qa"
	orient(false)
	page()
	var v:=column()
	label(v,tr2("実機検証（内部版）","Device QA (internal)"),34)
	label(v,tr2("安全な場所でスマホを持ち、縦横それぞれ四方向を確認します。結果は端末内だけに保存されます。","In a safe stationary position, check four tilts in each orientation. Reports stay on this device."),22,true)
	for item in [false,true]:
		var mode:int=settings.values.get("axis_landscape" if item else "axis_portrait",-1)
		var title:=tr2("横画面","Landscape") if item else tr2("縦画面","Portrait")
		label(v,title+"  "+(tr2("補正済み","Calibrated")+": "+str(mode) if Axis.valid_mode(mode) else tr2("未確認","Unverified")),22)
		button(v,title+" "+tr2("四方向確認","Check four directions"),open_axis_qa.bind(item))
	label(v,tr2("検証記録","QA runs")+": "+str(qa.runs.size())+" / "+str(DeviceReport.MAX_RUNS),24)
	for game in Catalog.GAMES:
		var n:=0
		var measured:=0
		for run in qa.runs:
			if run is Dictionary and run.get("game")==game.id:
				n+=1
				if run.get("evidence")=="measured":measured+=1
		label(v,(game.ja if settings.values.language=="ja" else game.en)+"  "+str(measured)+"/"+str(n),20,true)
	qa_message=label(v,tr2("保存先：端末内。共有はコピー操作後のみ。","Stored locally. Share only by copying the report."),19,true)
	if qa.last_error!=OK:qa_message.text=tr2("検証記録を保存できませんでした。","Could not save QA report.")
	button(v,tr2("検証記録をコピー","Copy QA report"),copy_qa)
	button(v,tr2("補正を元に戻す","Reset axis profiles"),reset_profiles)
	button(v,tr2("設定へ戻る","Back to T Set"),open_settings)

func copy_qa()->void:
	if not qa_enabled or not is_instance_valid(qa):return
	DisplayServer.clipboard_set(qa.json_text())
	if is_instance_valid(qa_message):qa_message.text=tr2("検証記録をクリップボードへ送信しました。","QA report sent to clipboard.")

func reset_profiles()->void:
	if not qa_enabled:return
	settings.values.axis_portrait=-1
	settings.values.axis_landscape=-1
	save_settings()
	open_qa()

func reset_axis_qa()->void:
	qa_axis.reset()
	qa_prepared=false
	qa_saved=false
	qa_source=""
	motion.reset()
	motion.axis_mode=0
	motion.sensitivity=1.0
	motion.invert_x=false
	motion.invert_y=false

func open_axis_qa(land:bool)->void:
	if not qa_enabled:return
	qa_land=land
	screen="qa_axis"
	orient(land)
	reset_axis_qa()
	page()
	var v:=column()
	label(v,tr2("傾きの四方向確認","Four-direction tilt check"),32)
	label(v,tr2("画面を上に向け、安定した姿勢からゆっくり傾けてください。各方向の後で元の姿勢に戻します。","Hold the screen upward and tilt gently from a stable pose. Return to neutral between each direction."),22,true)
	qa_status=label(v,tr2("基準位置に静止してください。","Hold still in neutral position."),26)
	qa_meter=ProgressBar.new()
	qa_meter.custom_minimum_size.y=30
	qa_meter.show_percentage=false
	v.add_child(qa_meter)
	button(v,tr2("もう一度確認する","Restart check"),open_axis_qa.bind(land))
	button(v,tr2("実機検証へ戻る","Back to device QA"),open_qa)
	if desktop:qa_status.text=tr2("実機のモーションセンサーが必要です。","A physical motion sensor is required.")

func update_axis_qa(dt:float)->void:
	if qa_saved:return
	orientation_wait=maxf(0.0,orientation_wait-dt)
	if orientation_wait>0:return
	if not direction_matches(qa_land):
		qa_status.text=tr2("指定の画面方向にしてください。","Rotate to the requested orientation.")
		reset_axis_qa()
		return
	sample_motion(dt)
	if not motion.healthy or not motion.calibrated:
		if qa_prepared:reset_axis_qa()
		qa_status.text=tr2("基準位置に静止してください。","Hold still in neutral position.") if motion.healthy else tr2("センサーを検出できません","No motion sensor detected")
		qa_meter.value=motion.progress()*100.0
		return
	if not qa_prepared:
		qa_prepared=true
		qa_source=motion.source
	# Do not mix sensor sources in a fitted profile.
	if qa_source!=motion.source:
		reset_axis_qa()
		qa_status.text=tr2("センサーが変わりました。静止して再調整します。","Sensor source changed. Recalibrating.")
		return
	qa_axis.feed(motion.output,true,dt)
	qa_meter.value=qa_axis.poses.size()*25.0
	if qa_axis.finished:
		finalize_axis_qa()
		return
	var directions_ja:=["右側を低く","左側を低く","画面の上側を低く","画面の下側を低く"]
	var directions_en:=["Lower right edge","Lower left edge","Lower top edge","Lower bottom edge"]
	qa_status.text=tr2("元の基準位置へ戻してください。","Return to neutral.") if qa_axis.waiting_neutral else (directions_en[qa_axis.poses.size()] if settings.values.language=="en" else directions_ja[qa_axis.poses.size()])+tr2("、その姿勢で静止。",". Hold steady.")

func finalize_axis_qa()->void:
	if qa_saved or not qa_axis.finished:return
	qa_saved=true
	var result:Dictionary=qa_axis.result.duplicate(true)
	if result.get("ok",false):
		var key:="axis_landscape" if qa_land else "axis_portrait"
		var previous:int=settings.values.get(key,-1)
		settings.values[key]=result.mode
		var error:Error=settings.save_data()
		if error!=OK:
			settings.values[key]=previous
			result["saved"]=false
			qa_status.text=tr2("補正の保存に失敗しました。","Could not save axis profile.")
		else:
			result["saved"]=true
			qa_status.text=tr2("四方向確認完了。補正を保存しました。","Four directions checked. Profile saved.")
	else:
		qa_status.text=tr2("確認できませんでした。元の設定は維持します。","Check inconclusive. Previous profile kept.")
	var err:Error=qa.axis_result(qa_land,qa_axis.poses,result,qa_source)
	if err!=OK:qa_status.text+="
"+tr2("検証記録を保存できませんでした。","Could not save QA report.")

func shutdown()->void:
	if shutting_down:return
	shutting_down=true
	finish_qa_run("closed")
	flush_settings()
	clear_stage()
	sound.shutdown_audio()
	# Give the audio mixer time to release its stream playback references.
	await get_tree().create_timer(0.35).timeout
	get_tree().quit()
