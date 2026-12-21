extends SceneTree
# Renders the TILTOTIL!! v7 preview set to TILT_RENDER_DIR:
#  - opening screen
#  - home with FREE / PRO badges + lock icons (locked + owned)
#  - PRO purchase modal (¥200 one-time)
#  - 2-player versus lobby (QR / room), host QR waiting, join code input
#  - host game selection (10 games), ready screen, countdown calibration
#  - in-play versus HUD bar, versus result screen
#  - settings: text size / effects / PRO / contact; text size Large; privacy policy
const Catalog=preload("res://scripts/catalog.gd")
const Settings=preload("res://scripts/settings.gd")
const ProStore=preload("res://scripts/pro_store.gd")
const Protocol=preload("res://scripts/versus_protocol.gd")
const Transport=preload("res://scripts/versus_transport.gd")
const DT:=1.0/60.0
const NEUTRAL:=Vector3(0,-9.8,0)
const CFG:="user://test-render-v7.cfg"
var output:String
var captured:=0
var app:Node

func _initialize()->void: call_deferred("run")

func capture(name:String)->bool:
	RenderingServer.render_loop_enabled=true
	await process_frame; await process_frame; await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	if im==null or im.is_empty(): return false
	var err:=im.save_png(output.path_join(name+".png"))
	print("RENDER ",name," ",im.get_size()," err=",err)
	if err==OK: captured+=1
	RenderingServer.render_loop_enabled=false
	return err==OK

func game_by_id(id:String)->Dictionary:
	for g in Catalog.GAMES:
		if g.id==id: return g
	return {}

func feed(m,vec:Vector3,frames:int)->void:
	for i in frames: m.feed(vec,vec,Vector3.ZERO,DT)

func scroll_to(node:Node, offset:int=170)->void:
	if node==null or app.active_scroll==null: return
	var cur:int=app.active_scroll.scroll_vertical
	var target:int=cur+int(node.get_global_rect().position.y-app.active_scroll.get_global_rect().position.y)-offset
	app.active_scroll.scroll_vertical=maxi(0,target)

func find_label(n:Node,needle:String)->Label:
	for l in n.find_children("*","Label",true,false):
		if l is Label and needle in String(l.text): return l
	return null

func run()->void:
	output=OS.get_environment("TILT_RENDER_DIR")
	if output.is_empty(): output="user://v7_preview"
	DirAccess.make_dir_recursive_absolute(output)
	for suffix in ["",".tmp",".bak",".bak.tmp"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(CFG+suffix))
	root.size=Vector2i(540,960)
	app=load("res://main.tscn").instantiate(); root.add_child(app)
	app.set_physics_process(false)
	var s=Settings.new(CFG)
	s.values.bgm=false; s.values.sfx=false; s.values.vibration=false
	s.values.quality="high"; s.values.language="ja"; s.values.pro_owned=false
	app.settings=s
	app.pro_store=ProStore.new(app.settings,ProStore.MockBackend.new())
	app.sound.apply_values(app.settings.values)
	await process_frame

	# ---------------- opening ------------------------------------------------
	app.show_opening(); await process_frame
	await create_timer(0.75).timeout
	if not await capture("00-opening-portrait-ja"): quit(1); return
	app.opening_finish(); await process_frame; await process_frame

	# ---------------- home (locked) -----------------------------------------
	root.size=Vector2i(540,960); app.home(); await process_frame; await process_frame
	if not await capture("01-home-pro-locked-portrait-ja"): quit(1); return
	# scroll to the landscape section so PRO-locked cards are visible
	var land_card=null
	for b in app.root.find_children("*","Button",true,false):
		if b is Button and String(b.text).begins_with("丸太バランス"): land_card=b
	scroll_to(land_card,148)
	await process_frame; await process_frame
	if not await capture("02-home-pro-locked-cards-portrait-ja"): quit(1); return
	root.size=Vector2i(960,540); app.home(); await process_frame; await process_frame
	if not await capture("03-home-pro-locked-landscape-ja"): quit(1); return

	# ---------------- PRO purchase modal ------------------------------------
	root.size=Vector2i(540,960); app.open_pro_modal("home"); await process_frame; await process_frame
	if not await capture("04-pro-modal-portrait-ja"): quit(1); return
	app.settings.values.language="en"; app.open_pro_modal("home"); await process_frame; await process_frame
	if not await capture("05-pro-modal-portrait-en"): quit(1); return
	app.settings.values.language="ja"
	# purchase success state
	app.pro_store.purchase(); app.pro_notice_text="PROを購入しました。ルームモード（QRコード対戦）が解放されました！"
	app._build_pro_modal(); await process_frame; await process_frame
	if not await capture("06-pro-modal-owned-portrait-ja"): quit(1); return
	app.close_pro_modal(); await process_frame

	# ---------------- home (PRO owned) --------------------------------------
	root.size=Vector2i(540,960); app.home(); await process_frame; await process_frame
	if not await capture("07-home-pro-owned-portrait-ja"): quit(1); return

	# ---------------- settings: new items -----------------------------------
	app.open_settings("home"); await process_frame; await process_frame
	scroll_to(find_label(app.root,"文字サイズ"),200)
	await process_frame; await process_frame
	if not await capture("10-settings-display-new-items-portrait-ja"): quit(1); return
	scroll_to(app.root.find_child("ContactButton",true,false),180)
	await process_frame; await process_frame
	if not await capture("11-settings-pro-contact-portrait-ja"): quit(1); return
	# text size Large
	app.settings.values.text_size="large"
	app.theme.default_font_size=app.fs(23)
	app.open_settings("home"); await process_frame; await process_frame
	if not await capture("12-settings-text-large-portrait-ja"): quit(1); return
	scroll_to(find_label(app.root,"文字サイズ"),200)
	await process_frame; await process_frame
	if not await capture("13-settings-text-large-display-portrait-ja"): quit(1); return
	app.settings.values.text_size="standard"; app.theme.default_font_size=app.fs(23)
	# privacy policy
	app.open_privacy("settings"); await process_frame; await process_frame
	if not await capture("14-privacy-portrait-ja"): quit(1); return
	app.home(); await process_frame

	# ---------------- versus lobby ------------------------------------------
	app.settings.values.pro_owned=true
	app.pro_store.state=ProStore.S_OWNED
	root.size=Vector2i(540,960); app.open_versus_lobby(); await process_frame; await process_frame
	if not await capture("20-versus-lobby-portrait-ja"): quit(1); return
	root.size=Vector2i(960,540); app.open_versus_lobby(); await process_frame; await process_frame
	if not await capture("21-versus-lobby-landscape-ja"): quit(1); return

	# host creates QR room (loopback broker; QR texture is the real encoder output)
	root.size=Vector2i(540,960)
	var broker=Transport.LoopbackBroker.new()
	app.versus.use_loopback=true
	app.versus.broker=broker
	app.versus.create_room("qr"); await process_frame; await process_frame
	if not await capture("22-versus-host-qr-portrait-ja"): quit(1); return

	# guest join screen (QR read / code input)
	app.versus.open_join("qr", Protocol.encode_payload(app.versus.room_code)); await process_frame; await process_frame
	if not await capture("23-versus-qr-join-portrait-ja"): quit(1); return
	app.versus.open_join("room",""); await process_frame; await process_frame
	if not await capture("24-versus-room-join-portrait-ja"): quit(1); return

	# guest joins via loopback -> host select screen (10 games)
	app.versus.open_lobby(); app.versus.create_room("qr"); await process_frame
	var guest=Protocol.new("guestRender")
	var gr=broker.transport("guestRender")
	guest.attach_and_join(app.versus.room_code,gr)
	var pump_ui:=func(dt:float):
		app.versus.poll(dt)
		gr.poll(0.0); guest.tick(dt); gr.poll(0.0); app.versus.poll(0.0)
	for i in 4: pump_ui.call(0.05)
	await process_frame; await process_frame
	if not await capture("25-versus-host-select-portrait-ja"): quit(1); return

	# host picks Glass Carry (portrait event) -> ready screen
	app.versus._on_host_pick("glass"); await process_frame
	pump_ui.call(0.05); await process_frame; await process_frame
	if not await capture("26-versus-ready-portrait-ja"): quit(1); return

	# guest ready, host ready -> countdown calibration
	guest.set_ready(true); pump_ui.call(0.05); await process_frame
	var ready_btn=app.root.find_child("VersusReadyButton",true,false)
	if ready_btn!=null: ready_btn.pressed.emit()
	await process_frame; await process_frame
	root.size=Vector2i(540,960)
	feed(app.motion,NEUTRAL,60)
	app.orientation_wait=0.0
	app.set_ready(true)
	app._physics_process(DT)
	await process_frame; await process_frame
	if not await capture("27-versus-countdown-calibration-portrait-ja"): quit(1); return
	# finish countdown -> play with versus bar
	for i in 14: pump_ui.call(0.3)
	await process_frame; await process_frame
	# opponent progress + local progress for a visible bar
	guest.set_self_progress(12.4,12.4,0.35,false,false,"playing")
	guest.tick(0.0); gr.poll(0.0); app.versus.poll(0.0); app.versus.poll(0.0)
	app.stage.time=8.1
	app.stage.score=52.0
	app.stage.balance_sim.water=52.0
	app.update_hud()
	await process_frame; await process_frame
	if not await capture("28-versus-hud-glass-portrait-ja"): quit(1); return
	# landscape event screenshot (Log Balance) via direct versus state
	app.home(); await process_frame
	root.size=Vector2i(960,540)
	app.select_game(game_by_id("log")); await process_frame
	feed(app.motion,NEUTRAL,60); app.set_ready(true)
	app.versus_active=true
	app.versus.session=Protocol.new("hostRenderLog")
	app.versus.session.phase="playing"
	app.versus.session.game_id="log"
	app.versus.session.opp_progress=Protocol.sanitize_progress({"score":14.2,"time":14.2,"frac":0.41,"done":false,"won":false,"state":"playing"})
	app.start_game(); await process_frame
	app.stage.time=9.6; app.stage.score=9.6; app.stage.balance_sim.elapsed=9.6
	app.update_hud()
	for i in 4: app.stage.guide3d.advance(DT)
	await process_frame; await process_frame
	if not await capture("29-versus-hud-log-landscape-ja"): quit(1); return
	# versus result screen (win)
	app.versus.session.self_result={"score":14.2,"won":true,"time":35.0}
	app.versus.session.opp_result={"score":9.6,"won":false,"time":9.6}
	app.versus.session.outcome="win"
	app.versus.session.phase="result"
	app.versus.last_award_record=false
	app.versus.show_result(); await process_frame; await process_frame
	if not await capture("30-versus-result-win-landscape-ja"): quit(1); return

	# versus rules page
	app.open_versus_rules("index"); await process_frame; await process_frame
	if not await capture("31-versus-rules-landscape-ja"): quit(1); return

	app.sound.shutdown_audio(); app.queue_free(); await process_frame
	OS.delay_msec(350); await process_frame
	for suffix in ["",".tmp",".bak",".bak.tmp"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(CFG+suffix))
	print("RENDER_RESULT ",captured," images")
	quit()
