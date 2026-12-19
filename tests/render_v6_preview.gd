extends SceneTree
# Renders the TILTOTIL!! v6 preview set to TILT_RENDER_DIR:
#  - Log Balance single left/right arrow + big coloured word with black outline
#  - every game's outlined 3D arrow (green / yellow / red stages)
#  - Gravity Maze with NO guide arrow (board unchanged)
#  - Settings hint switch ON/OFF (portrait + landscape) and hints-OFF play
#  - Rules / how-to-play pages (home index, per-game page, calibration card)
const Catalog=preload("res://scripts/catalog.gd")
const Settings=preload("res://scripts/settings.gd")
const Guide=preload("res://scripts/guide_arrow_3d.gd")
var output:String
var captured:=0
var app:Node
const NEUTRAL:=Vector3(0,-9.8,0)
const CFG:="user://test-render-v6.cfg"
const DT:=1.0/60.0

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

func prepare()->void:
	for i in 60: app.motion.feed(NEUTRAL,NEUTRAL,Vector3.ZERO,DT)
	app.set_ready(true)

func begin_game(game:Dictionary,size:Vector2i)->void:
	root.size=size
	app.home(); await process_frame; await process_frame
	app.select_game(game); await process_frame
	prepare(); app.start_game(); await process_frame

func game_by_id(id:String)->Dictionary:
	for g in Catalog.GAMES:
		if g.id==id: return g
	return {}

func settle_guide(frames:int=26)->void:
	app.live_coach.reset(); app.update_hud()
	for i in frames: app.stage.guide3d.advance(DT)
	app.update_hud()
	for i in 2: app.stage.guide3d.advance(DT)

func shoot_guide(id:String,size:Vector2i,name:String,mutate:Callable)->bool:
	await begin_game(game_by_id(id),size)
	mutate.call(app.stage)
	settle_guide()
	var g3=app.stage.guide3d
	print("SHOT ",name," mode=",g3.mode," visible=",g3.visible," level=",g3.level," col=",g3.mat.albedo_color," rotz=",g3.arrow.rotation.z," text=",g3.text_node.text if is_instance_valid(g3.text_node) else "-")
	return await capture(name)

func run()->void:
	output=OS.get_environment("TILT_RENDER_DIR")
	if output.is_empty(): output="user://v6_preview"
	DirAccess.make_dir_recursive_absolute(output)
	root.size=Vector2i(540,960)
	app=load("res://main.tscn").instantiate(); root.add_child(app)
	app.set_physics_process(false)
	app.settings=Settings.new(CFG)
	app.settings.values.bgm=false; app.settings.values.sfx=false; app.settings.values.vibration=false
	app.settings.values.quality="high"; app.settings.values.language="ja"
	app.sound.apply_values(app.settings.values)
	await process_frame

	# ---------------- home / settings / rules UI --------------------------------
	root.size=Vector2i(540,960)
	app.home(); await process_frame; await process_frame
	if not await capture("01-home-portrait-ja"): quit(1); return
	root.size=Vector2i(960,540); app.home(); await process_frame; await process_frame
	if not await capture("01b-home-landscape-ja"): quit(1); return
	root.size=Vector2i(540,960); app.home(); await process_frame; await process_frame

	app.open_settings(); await process_frame; await process_frame
	# scroll to the control card (hint switch)
	var toggle:CheckButton=null
	for cb in app.root.find_children("*","CheckButton",true,false):
		if cb is CheckButton and "ヒント" in String(cb.text): toggle=cb
	if toggle!=null and app.active_scroll!=null:
		app.active_scroll.scroll_vertical=int(toggle.get_global_rect().position.y-app.active_scroll.get_global_rect().position.y-260)
		await process_frame; await process_frame
	if not await capture("02-settings-hints-portrait-ja"): quit(1); return
	if toggle!=null:
		toggle.button_pressed=false
		await process_frame; await process_frame
		if not await capture("02b-settings-hints-off-portrait-ja"): quit(1); return
		toggle.button_pressed=true
		await process_frame

	root.size=Vector2i(960,540); await process_frame; await process_frame
	app.open_settings(); await process_frame; await process_frame
	var ltoggle:CheckButton=null
	for cb in app.root.find_children("*","CheckButton",true,false):
		if cb is CheckButton and "ヒント" in String(cb.text): ltoggle=cb
	if ltoggle!=null and app.active_scroll!=null:
		app.active_scroll.scroll_vertical=int(ltoggle.get_global_rect().position.y-app.active_scroll.get_global_rect().position.y-210)
		await process_frame; await process_frame
	if not await capture("03-settings-hints-landscape-ja"): quit(1); return

	root.size=Vector2i(540,960); app.home(); await process_frame; await process_frame
	app.open_rules_index(); await process_frame; await process_frame
	if not await capture("04-rules-index-portrait-ja"): quit(1); return

	root.size=Vector2i(960,540); app.open_rules_index(); await process_frame; await process_frame
	app.open_rules(game_by_id("log"),"index"); await process_frame; await process_frame
	if not await capture("05-rules-log-landscape-ja"): quit(1); return

	root.size=Vector2i(540,960); app.open_rules(game_by_id("maze"),"index"); await process_frame; await process_frame
	if not await capture("06-rules-maze-portrait-ja"): quit(1); return

	app.settings.values.language="en"
	root.size=Vector2i(960,540); app.open_rules(game_by_id("log"),"index"); await process_frame; await process_frame
	if not await capture("07-rules-log-landscape-en"): quit(1); return
	app.settings.values.language="ja"
	app.open_rules_index(); await process_frame

	# calibration: short rule card + one-tap rules button
	root.size=Vector2i(960,540); app.home(); await process_frame; await process_frame
	app.select_game(game_by_id("log")); await process_frame; await process_frame
	if not await capture("08-calibrate-log-rules-landscape-ja"): quit(1); return
	root.size=Vector2i(540,960); app.home(); await process_frame; await process_frame
	app.select_game(game_by_id("glass")); await process_frame; await process_frame
	if not await capture("09-calibrate-glass-rules-portrait-ja"): quit(1); return

	# pause menu with the rules entry
	await begin_game(game_by_id("log"),Vector2i(960,540))
	app.pause_game(); await process_frame; await process_frame
	if not await capture("10-pause-menu-landscape-ja"): quit(1); return
	app.home(); await process_frame

	# ---------------- Log Balance: single left/right arrow + coloured word ------
	await begin_game(game_by_id("log"),Vector2i(960,540))
	var lsim=app.stage.balance_sim
	var log_states:=[
		["11-log-arrow-right-red-landscape", -0.72, 0.92, 16.0],
		["12-log-arrow-left-yellow-landscape", 0.45, 0.75, 12.0],
		["13-log-arrow-left-green-landscape", 0.25, 0.30, 8.0],
		["14-log-arrow-right-green-landscape", -0.25, 0.30, 9.0],
	]
	for sd in log_states:
		lsim.player=Vector2(float(sd[1]),0.0); lsim.player_vel=Vector2.ZERO; lsim.log_roll=0.0
		lsim.danger=float(sd[2]); lsim.elapsed=float(sd[3]); lsim.terminal=false
		app.stage.balance_visual.update(lsim,0.0)
		settle_guide()
		var g3=app.stage.guide3d
		print("LOG ",sd[0]," cmd=",g3.command," level=",g3.level," col=",g3.mat.albedo_color," rotz=",g3.arrow.rotation.z," text=",g3.text_node.text," vis=",g3.visible)
		if not await capture(String(sd[0])): quit(1); return
	# English word
	app.settings.values.language="en"
	lsim.player=Vector2(-0.72,0.0); lsim.player_vel=Vector2.ZERO; lsim.log_roll=0.0; lsim.danger=0.92; lsim.elapsed=16.0
	app.stage.balance_visual.update(lsim,0.0)
	settle_guide()
	print("LOG en text=",app.stage.guide3d.text_node.text)
	if not await capture("15-log-arrow-right-red-landscape-en"): quit(1); return
	app.settings.values.language="ja"
	# Hints OFF: no arrow, no word
	app.settings.values.hints=false
	lsim.player=Vector2(-0.72,0.0); lsim.danger=0.92; lsim.elapsed=16.0
	app.stage.balance_visual.update(lsim,0.0)
	settle_guide()
	print("LOG hints-off visible=",app.stage.guide3d.visible," text_vis=",app.stage.guide3d.text_node.visible)
	if not await capture("16-log-hints-off-landscape"): quit(1); return
	app.settings.values.hints=true
	app.home(); await process_frame

	# ---------------- Gravity Maze: no arrow at all -------------------------------
	await begin_game(game_by_id("maze"),Vector2i(540,960))
	app.stage.advance(DT,Vector2.ZERO)
	settle_guide(10)
	print("MAZE mode=",app.stage.guide3d.mode," visible=",app.stage.guide3d.visible," hint_on=",app.settings.values.hints)
	if not await capture("20-maze-no-arrow-portrait"): quit(1); return
	app.home(); await process_frame

	# ---------------- outlined 3D arrows in the other games ---------------------
	var shots:=[
		["30-arrow-tower-red-portrait","tower",Vector2i(540,960),func(st):
			var sim=st.balance_sim
			sim.tower_com=Vector2(-0.8,0); sim.tower_offsets.fill(Vector2.ZERO); sim.tower_vels.fill(Vector2.ZERO)
			sim.tower_offsets[0]=Vector2(-0.5,0); sim.tower_vels[0]=Vector2(-0.2,0); sim.danger=0.92; sim.elapsed=16.0; sim.terminal=false],
		["31-arrow-glass-yellow-portrait","glass",Vector2i(540,960),func(st):
			var sim=st.balance_sim
			sim.distance=10.0; sim.player.x=float(sim.course[0].x)-0.9; sim.player_vel=Vector2.ZERO; sim.danger=0.30; sim.elapsed=10.0; sim.terminal=false],
		["32-arrow-ski-yellow-portrait","ski",Vector2i(540,960),func(st):
			var sim=st.glide_sim
			sim.x=sim.course_center(sim.s)+4.5; sim.elapsed=10.0; sim.terminal=false],
		["33-arrow-pan-red-portrait","pan",Vector2i(540,960),func(st):
			var sim=st.balance_sim
			sim.airborne=true; sim.food=Vector3(sim.pan_offset.x+1.2,0.6,sim.pan_offset.y+0.6); sim.elapsed=10.0; sim.terminal=false],
		["34-arrow-surf-yellow-landscape","surf",Vector2i(960,540),func(st):
			var sim=st.glide_sim
			sim.x=sim.wave_crest(sim.s,sim.elapsed)+1.4; sim.elapsed=10.0; sim.terminal=false],
		["35-arrow-bird-yellow-landscape","bird",Vector2i(960,540),func(st):
			var sim=st.flight_sim
			sim.pos.y=sim.ground_height(sim.pos.x,sim.pos.z)+4.0; sim.elapsed=10.0; sim.terminal=false],
		["36-arrow-space-yellow-landscape","space",Vector2i(960,540),func(st):
			var sim=st.flight_sim
			sim.course[0].p=Vector3(1,0,sim.pos.z+40.0); sim.elapsed=10.0; sim.terminal=false],
		["37-arrow-sky-yellow-landscape","sky",Vector2i(960,540),func(st):
			var sim=st.flight_sim
			sim.chute=true; sim.pos=Vector3(sim.landing_target.x-12,55,sim.landing_target.y-20); sim.elapsed=20.0; sim.terminal=false],
	]
	for s in shots:
		if not await shoot_guide(String(s[1]),s[2],String(s[0]),s[3]): quit(1); return

	# ---------------- hints OFF in play -----------------------------------------
	app.settings.values.hints=false
	if not await shoot_guide("tower",Vector2i(540,960),"40-hints-off-tower-portrait",func(st):
		var sim=st.balance_sim
		sim.tower_com=Vector2(-0.8,0); sim.tower_offsets.fill(Vector2.ZERO); sim.tower_vels.fill(Vector2.ZERO)
		sim.tower_offsets[0]=Vector2(-0.5,0); sim.danger=0.92; sim.elapsed=16.0; sim.terminal=false):
		quit(1); return
	app.settings.values.hints=true
	app.home(); await process_frame

	app.sound.shutdown_audio(); app.queue_free(); await process_frame
	OS.delay_msec(350); await process_frame
	for suffix in ["",".tmp",".bak",".bak.tmp"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(CFG+suffix))
	print("RENDER_RESULT ",captured," images")
	quit()
