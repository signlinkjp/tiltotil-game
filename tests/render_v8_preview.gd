extends SceneTree
# Renders the TILTOTIL!! v8 preview set to TILT_RENDER_DIR:
#  - rich home (portrait / landscape) + 12-language home examples
#  - new glass & outline 3D arrows (green / yellow / red, log word per language)
#  - 3 vetted maze courses with pit + cliff on the canonical path
#  - clear result celebration, PRO modal, versus lobby/host/result
const Catalog=preload("res://scripts/catalog.gd")
const Settings=preload("res://scripts/settings.gd")
const ProStore=preload("res://scripts/pro_store.gd")
const Protocol=preload("res://scripts/versus_protocol.gd")
const Transport=preload("res://scripts/versus_transport.gd")
const MazeLayout=preload("res://scripts/maze_layout.gd")
const DT:=1.0/60.0
const NEUTRAL:=Vector3(0,-9.8,0)
const CFG:="user://test-render-v8.cfg"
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

func start_play(game_id:String, land:bool)->void:
	root.size=Vector2i(960,540) if land else Vector2i(540,960)
	await process_frame
	app.select_game(game_by_id(game_id)); await process_frame
	feed(app.motion,NEUTRAL,70)
	app.orientation_wait=0.0
	app.set_ready(true)
	app._physics_process(DT)
	await process_frame
	app.start_game(); await process_frame
	app.stage.set_active(true)
	app.stage.set_guide_options(false,true)

func run()->void:
	output=OS.get_environment("TILT_RENDER_DIR")
	if output.is_empty(): output="user://v8_preview"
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

	# ---------------- rich home ---------------------------------------------
	root.size=Vector2i(540,960); app.home(); await process_frame; await process_frame
	if not await capture("01-home-rich-portrait-ja"): quit(1); return
	var land_card=null
	for b in app.root.find_children("*","Button",true,false):
		if b is Button and String(b.text).begins_with("丸太バランス"): land_card=b
	scroll_to(land_card,148)
	await process_frame; await process_frame
	if not await capture("02-home-cards-portrait-ja"): quit(1); return
	root.size=Vector2i(960,540); app.home(); await process_frame; await process_frame
	if not await capture("03-home-rich-landscape-ja"): quit(1); return

	# ---------------- calibration / pause ------------------------------------
	root.size=Vector2i(540,960)
	app.select_game(game_by_id("glass")); await process_frame
	feed(app.motion,NEUTRAL,70)
	app.orientation_wait=0.0; app.set_ready(true); app._physics_process(DT)
	await process_frame; await process_frame
	if not await capture("05-calibration-glass-portrait-ja"): quit(1); return
	app.pause_game(); await process_frame; await process_frame
	if not await capture("06-pause-portrait-ja"): quit(1); return

	# ---------------- glass play + outlined 3D arrow -------------------------
	await start_play("glass",false)
	app.stage.guide3d.set_state(Vector2.RIGHT,0,Vector2.ZERO,"run")
	for i in 30: app.stage.guide3d.advance(DT)
	await process_frame; await process_frame
	if not await capture("10-glass-arrow-green-portrait-ja"): quit(1); return
	app.stage.guide3d.set_state(Vector2.LEFT,1,Vector2.ZERO,"run")
	for i in 30: app.stage.guide3d.advance(DT)
	await process_frame; await process_frame
	if not await capture("11-glass-arrow-yellow-portrait-ja"): quit(1); return
	app.stage.guide3d.set_state(Vector2(0.4,0.9),2,Vector2.ZERO,"run")
	for i in 30: app.stage.guide3d.advance(DT)
	await process_frame; await process_frame
	if not await capture("12-glass-arrow-red-portrait-ja"): quit(1); return
	app.pause_game(); await process_frame

	# ---------------- log play: arrow + localized word -----------------------
	app.settings.values.language="ja"
	await start_play("log",true)
	app.stage.guide3d.set_state(Vector2.LEFT,2,Vector2.ZERO,"run")
	for i in 30: app.stage.guide3d.advance(DT)
	await process_frame; await process_frame
	if not await capture("15-log-arrow-word-ja-landscape"): quit(1); return
	app.settings.values.language="ko"
	app.stage.set_guide_language("ko")
	app.stage.set_guide_state(Vector2.RIGHT,1,Vector2.ZERO,"run")
	for i in 30: app.stage.guide3d.advance(DT)
	await process_frame; await process_frame
	if not await capture("16-log-arrow-word-ko-landscape"): quit(1); return
	app.settings.values.language="th"
	app.stage.set_guide_language("th")
	app.stage.set_guide_state(Vector2.LEFT,2,Vector2.ZERO,"run")
	for i in 30: app.stage.guide3d.advance(DT)
	await process_frame; await process_frame
	if not await capture("17-log-arrow-word-th-landscape"): quit(1); return
	app.pause_game(); await process_frame
	app.settings.values.language="ja"

	# ---------------- maze: vetted courses -----------------------------------
	var course_picks:=[[0,"course1"],[3,"course2"],[7,"course3"]]
	for pick in course_picks:
		var idx:int=pick[0]
		root.size=Vector2i(540,960); await process_frame
		app.select_game(game_by_id("maze")); await process_frame
		app.pending_maze_seed=MazeLayout.COURSE_SEEDS[idx]
		feed(app.motion,NEUTRAL,70)
		app.orientation_wait=0.0; app.set_ready(true); app._physics_process(DT)
		await process_frame
		app.start_game(); await process_frame; await process_frame
		app.stage.maze_visual.update(0.1)
		await process_frame; await process_frame
		if not await capture("20-maze-%s-portrait-ja"%String(pick[1])): quit(1); return
		app.pause_game(); await process_frame
		if idx==0: break
	# three distinct course thumbnails directly via Stage for clarity
	for idx in [0,2,5]:
		app.home(); await process_frame
		root.size=Vector2i(540,960); await process_frame
		app.select_game(game_by_id("maze")); await process_frame
		app.pending_maze_seed=MazeLayout.COURSE_SEEDS[idx]
		feed(app.motion,NEUTRAL,70)
		app.orientation_wait=0.0; app.set_ready(true); app._physics_process(DT)
		await process_frame
		app.start_game(); await process_frame; await process_frame
		app.stage.maze_visual.update(0.1)
		await process_frame; await process_frame
		if not await capture("21-maze-course%d-portrait-ja"%(idx+1)): quit(1); return
		app.pause_game(); await process_frame

	# ---------------- result celebration -------------------------------------
	root.size=Vector2i(540,960)
	app.select_game(game_by_id("maze")); await process_frame
	feed(app.motion,NEUTRAL,70); app.orientation_wait=0.0; app.set_ready(true); app._physics_process(DT)
	await process_frame
	app.start_game(); await process_frame
	app.stage.score=842.0; app.stage.time=13.1; app.stage.finish(true)
	app.show_result(); await process_frame; await process_frame
	if not await capture("30-result-clear-portrait-ja"): quit(1); return
	app.settings.values.language="es"
	app.show_result(); await process_frame; await process_frame
	if not await capture("31-result-clear-portrait-es"): quit(1); return
	app.settings.values.language="ja"

	# ---------------- PRO modal ----------------------------------------------
	root.size=Vector2i(540,960); app.open_pro_modal("home"); await process_frame; await process_frame
	if not await capture("40-pro-modal-portrait-ja"): quit(1); return
	app.settings.values.language="en"; app.open_pro_modal("home"); await process_frame; await process_frame
	if not await capture("41-pro-modal-portrait-en"): quit(1); return
	app.settings.values.language="ja"

	# ---------------- versus -------------------------------------------------
	app.settings.values.pro_owned=true
	app.pro_store.state=ProStore.S_OWNED
	app.open_pro_modal("home"); await process_frame; await process_frame
	if not await capture("42-pro-modal-owned-portrait-ja"): quit(1); return
	app.close_pro_modal(); await process_frame
	root.size=Vector2i(540,960); app.open_versus_lobby(); await process_frame; await process_frame
	if not await capture("50-versus-lobby-portrait-ja"): quit(1); return
	var broker=Transport.LoopbackBroker.new()
	app.versus.use_loopback=true
	app.versus.broker=broker
	app.versus.create_room("qr"); await process_frame; await process_frame
	if not await capture("51-versus-host-qr-portrait-ja"): quit(1); return
	# guest joins via loopback -> host game select (rich cards)
	var guest=Protocol.new("guestRender8")
	var gr=broker.transport("guestRender8")
	guest.attach_and_join(app.versus.room_code,gr)
	var pump_ui:=func(dt:float):
		app.versus.poll(dt)
		gr.poll(0.0); guest.tick(dt); gr.poll(0.0); app.versus.poll(0.0)
	for i in 4: pump_ui.call(0.05)
	await process_frame; await process_frame
	if not await capture("52-versus-host-select-portrait-ja"): quit(1); return
	app.versus._on_host_pick("glass"); await process_frame
	pump_ui.call(0.05); await process_frame; await process_frame
	if not await capture("53-versus-ready-portrait-ja"): quit(1); return
	# versus result (win) landscape
	guest.set_ready(true); pump_ui.call(0.05); await process_frame
	var ready_btn=app.root.find_child("VersusReadyButton",true,false)
	if ready_btn!=null: ready_btn.pressed.emit()
	await process_frame
	app.home(); await process_frame
	root.size=Vector2i(960,540)
	app.select_game(game_by_id("log")); await process_frame
	feed(app.motion,NEUTRAL,70); app.orientation_wait=0.0; app.set_ready(true)
	app.versus_active=true
	app.versus.session=Protocol.new("hostRenderLog8")
	app.versus.session.phase="playing"
	app.versus.session.game_id="log"
	app.versus.session.opp_progress=Protocol.sanitize_progress({"score":14.2,"time":14.2,"frac":0.41,"done":false,"won":false,"state":"playing"})
	app.start_game(); await process_frame
	app.stage.time=9.6; app.stage.score=9.6; app.stage.balance_sim.elapsed=9.6
	app.update_hud()
	app.stage.guide3d.set_state(Vector2.RIGHT,1,Vector2.ZERO,"run")
	for i in 20: app.stage.guide3d.advance(DT)
	await process_frame; await process_frame
	if not await capture("54-versus-hud-log-landscape-ja"): quit(1); return
	app.versus.session.self_result={"score":14.2,"won":true,"time":35.0}
	app.versus.session.opp_result={"score":9.6,"won":false,"time":9.6}
	app.versus.session.outcome="win"
	app.versus.session.phase="result"
	app.versus.last_award_record=false
	app.versus.show_result(); await process_frame; await process_frame
	if not await capture("55-versus-result-win-landscape-ja"): quit(1); return
	app.versus_active=false
	app.versus.session=null
	app.home(); await process_frame
	root.size=Vector2i(540,960); app.home(); await process_frame

	# ---------------- settings language picker -------------------------------
	root.size=Vector2i(540,960); app.open_settings("home"); await process_frame; await process_frame
	scroll_to(find_label(app.root,"言語"),200)
	await process_frame; await process_frame
	if not await capture("60-settings-language-portrait-ja"): quit(1); return

	# ---------------- 12 languages: home top ---------------------------------
	root.size=Vector2i(540,960)
	for code in ["ja","en","ko","zh-Hans","zh-Hant","es","fr","de","pt","vi","id","th"]:
		app.settings.values.language=code
		app.home(); await process_frame; await process_frame
		if not await capture("70-home-lang-%s"%code): quit(1); return
	# one full rules page in thai + korean to confirm long text wraps with glyphs
	for code in ["th","ko"]:
		app.settings.values.language=code
		app.open_rules(game_by_id("maze"),"index"); await process_frame; await process_frame
		if not await capture("71-rules-maze-%s"%code): quit(1); return
		app.open_rules_index(); await process_frame; await process_frame
		if not await capture("72-rules-index-%s"%code): quit(1); return
	app.settings.values.language="ja"
	app.home(); await process_frame

	app.sound.shutdown_audio(); app.queue_free(); await process_frame
	OS.delay_msec(350); await process_frame
	for suffix in ["",".tmp",".bak",".bak.tmp"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(CFG+suffix))
	print("RENDER_RESULT ",captured," images")
	quit()
