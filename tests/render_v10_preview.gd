extends SceneTree
# Renders the TILTOTIL!! v10 preview set to TILT_RENDER_DIR:
#  - home with all 10 stages free (no lock icons) in ja / en / ko / th
#  - PRO purchase modal describing Room Mode (QR versus) + all 10 stages free
#  - a formerly PRO-locked stage (bird) opening calibration without purchase
#  - settings PRO card (unowned)
#  - owned: home Room Mode entry, lobby, host QR room, QR read/join screen, rules
const Catalog=preload("res://scripts/catalog.gd")
const Settings=preload("res://scripts/settings.gd")
const ProStore=preload("res://scripts/pro_store.gd")
const Protocol=preload("res://scripts/versus_protocol.gd")
const Transport=preload("res://scripts/versus_transport.gd")
const CFG:="user://test-render-v10.cfg"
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

func scroll_to(node:Node, offset:int=170)->void:
	if node==null or app.active_scroll==null: return
	var cur:int=app.active_scroll.scroll_vertical
	var target:int=cur+int(node.get_global_rect().position.y-app.active_scroll.get_global_rect().position.y)-offset
	app.active_scroll.scroll_vertical=maxi(0,target)

func find_label(n:Node,needle:String)->Label:
	for l in n.find_children("*","Label",true,false):
		if l is Label and needle in String(l.text): return l
	return null

func find_button(n:Node,needle:String)->Button:
	for b in n.find_children("*","Button",true,false):
		if b is Button and needle in String(b.text): return b
	return null

func run()->void:
	output=OS.get_environment("TILT_RENDER_DIR")
	if output.is_empty(): output="user://v10_preview"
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

	# ---------------- free mode: home -----------------------------------------
	app.home(); await process_frame; await process_frame
	if not await capture("01-home-all-free-top-portrait-ja"): quit(1); return
	var ski_btn=find_button(app.root,"雪山スキー")
	scroll_to(ski_btn,150)
	await process_frame; await process_frame
	if not await capture("02-home-all-free-ski-cards-portrait-ja"): quit(1); return
	root.size=Vector2i(960,540); app.home(); await process_frame; await process_frame
	if not await capture("03-home-all-free-landscape-ja"): quit(1); return
	root.size=Vector2i(540,960)
	for lang in ["en","ko","zh-Hans","th"]:
		app.settings.values.language=lang
		app.home(); await process_frame; await process_frame
		if not await capture("04-home-all-free-portrait-"+lang): quit(1); return
	app.settings.values.language="ja"; app.home(); await process_frame

	# ---------------- PRO purchase modal (Room Mode) --------------------------
	app.open_pro_modal("home"); await process_frame; await process_frame
	if not await capture("10-pro-modal-room-mode-portrait-ja"): quit(1); return
	app.settings.values.language="en"; app.open_pro_modal("home"); await process_frame; await process_frame
	if not await capture("11-pro-modal-room-mode-portrait-en"): quit(1); return
	app.settings.values.language="ja"
	app.pro_store.purchase(); app.pro_notice_text="PROを購入しました。ルームモード（QRコード対戦）が解放されました！"
	app._build_pro_modal(); await process_frame; await process_frame
	if not await capture("12-pro-modal-owned-room-mode-portrait-ja"): quit(1); return
	app.close_pro_modal(); await process_frame

	# ---------------- formerly PRO-locked stage opens free --------------------
	app.select_game(game_by_id("bird")); await process_frame; await process_frame
	if not await capture("13-bird-calibration-without-pro-portrait-ja"): quit(1); return
	app.home(); await process_frame

	# ---------------- settings PRO card (unowned) ------------------------------
	app.settings.values.pro_owned=false; app.pro_store.state=ProStore.S_IDLE
	app.open_settings("home"); await process_frame; await process_frame
	scroll_to(app.root.find_child("ProPurchaseButton",true,false),220)
	await process_frame; await process_frame
	if not await capture("14-settings-pro-room-mode-portrait-ja"): quit(1); return

	# ---------------- owned: home + Room Mode lobby ----------------------------
	app.settings.values.pro_owned=true; app.pro_store.state=ProStore.S_OWNED
	root.size=Vector2i(540,960); app.home(); await process_frame; await process_frame
	if not await capture("20-home-owned-room-mode-portrait-ja"): quit(1); return
	app.open_versus_lobby(); await process_frame; await process_frame
	if not await capture("21-room-mode-lobby-portrait-ja"): quit(1); return
	root.size=Vector2i(960,540); app.open_versus_lobby(); await process_frame; await process_frame
	if not await capture("22-room-mode-lobby-landscape-ja"): quit(1); return
	app.settings.values.language="en"
	root.size=Vector2i(540,960); app.open_versus_lobby(); await process_frame; await process_frame
	if not await capture("23-room-mode-lobby-portrait-en"): quit(1); return
	app.settings.values.language="ja"

	# ---------------- host QR room + QR read / join ----------------------------
	var broker=Transport.LoopbackBroker.new()
	app.versus.use_loopback=true
	app.versus.broker=broker
	app.versus.open_lobby(); app.versus.create_room("qr"); await process_frame; await process_frame
	if not await capture("24-room-mode-host-qr-portrait-ja"): quit(1); return
	app.versus.open_join("qr", Protocol.encode_payload(app.versus.room_code)); await process_frame; await process_frame
	if not await capture("25-room-mode-qr-join-portrait-ja"): quit(1); return

	# ---------------- versus rules (v10 wording) -------------------------------
	app.open_versus_rules("index"); await process_frame; await process_frame
	if not await capture("26-versus-rules-portrait-ja"): quit(1); return

	app.sound.shutdown_audio(); app.queue_free(); await process_frame
	OS.delay_msec(350); await process_frame
	for suffix in ["",".tmp",".bak",".bak.tmp"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(CFG+suffix))
	print("RENDER_RESULT ",captured," images")
	quit()
