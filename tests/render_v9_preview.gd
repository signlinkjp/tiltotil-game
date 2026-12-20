extends SceneTree
# Renders the TILTOTIL!! v9 preview set to TILT_RENDER_DIR:
#  - Log Balance (landscape): stability meter safe / caution / danger + log ring
#  - representative games with the stability meter (glass, tower, surf, ski, pan,
#    bird, space, sky) and the meter-free gravity maze
#  - large text size and several languages
#  - share notices / toast on home and result
const Catalog=preload("res://scripts/catalog.gd")
const Settings=preload("res://scripts/settings.gd")
const ProStore=preload("res://scripts/pro_store.gd")
const DT:=1.0/60.0
const NEUTRAL:=Vector3(0,-9.8,0)
const CFG:="user://test-render-v9.cfg"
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

func refresh()->void:
	app.live_coach.reset()
	app.update_hud()
	var st=app.stage
	if st.balance_visual!=null: st.balance_visual.update(st.balance_sim,0.0)
	elif st.glide_visual!=null: st.glide_visual.update(st.glide_sim,0.0)
	elif st.flight_visual!=null: st.flight_visual.update(st.flight_sim,0.0)
	app.update_hud()
	for i in 30:
		if is_instance_valid(st.guide3d): st.guide3d.advance(DT)
	await process_frame; await process_frame

func run()->void:
	output=OS.get_environment("TILT_RENDER_DIR")
	if output.is_empty(): output="user://v9_preview"
	DirAccess.make_dir_recursive_absolute(output)
	for suffix in ["",".tmp",".bak",".bak.tmp"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(CFG+suffix))
	root.size=Vector2i(540,960)
	app=load("res://main.tscn").instantiate(); root.add_child(app)
	app.set_physics_process(false)
	var s=Settings.new(CFG)
	s.values.bgm=false; s.values.sfx=false; s.values.vibration=false
	s.values.quality="high"; s.values.language="ja"; s.values.pro_owned=true
	app.settings=s
	app.pro_store=ProStore.new(app.settings,ProStore.MockBackend.new())
	app.sound.apply_values(app.settings.values)
	await process_frame

	# ---------------- Log Balance (landscape) --------------------------------
	# safe: untouched start (danger ~0.05)
	await start_play("log",true)
	refresh(); await process_frame
	if not await capture("10-log-safe-landscape-ja"): quit(1); return
	# caution: rider displaced to ~0.78 of the fall limit (danger 0.77)
	var bs=app.stage.balance_sim
	bs.player=Vector2(0.66,0.0); bs.player_vel=Vector2(0.1,0.0); bs.log_roll=0.22; bs.log_omega=0.1; bs.danger=0.77
	refresh()
	if not await capture("11-log-caution-landscape-ja"): quit(1); return
	# danger: rider near the edge (danger ~0.93)
	bs.player=Vector2(0.80,0.0); bs.player_vel=Vector2(0.45,0.0); bs.log_roll=0.42; bs.log_omega=0.3; bs.danger=0.93
	refresh()
	if not await capture("12-log-danger-landscape-ja"): quit(1); return
	app.pause_game(); await process_frame
	app.settings.values.language="en"
	await start_play("log",true)
	bs=app.stage.balance_sim
	bs.player=Vector2(0.80,0.0); bs.player_vel=Vector2(0.45,0.0); bs.log_roll=0.42; bs.log_omega=0.3; bs.danger=0.93
	refresh()
	if not await capture("13-log-danger-landscape-en"): quit(1); return
	app.pause_game(); await process_frame
	app.settings.values.language="th"
	await start_play("log",true)
	bs=app.stage.balance_sim
	bs.player=Vector2(0.80,0.0); bs.player_vel=Vector2(0.45,0.0); bs.log_roll=0.42; bs.log_omega=0.3; bs.danger=0.93
	refresh()
	if not await capture("14-log-danger-landscape-th"): quit(1); return
	app.settings.values.language="ja"
	app.pause_game(); await process_frame

	# ---------------- Glass Carry (portrait) ---------------------------------
	await start_play("glass",false)
	refresh()
	if not await capture("20-glass-safe-portrait-ja"): quit(1); return
	bs=app.stage.balance_sim
	bs.slosh=Vector2(0.80,0.05); bs.slosh_vel=Vector2.ZERO
	bs.danger=clampf(bs.rim_excess()/0.26,0.0,1.0)
	refresh()
	if not await capture("21-glass-caution-portrait-ja"): quit(1); return
	bs.slosh=Vector2(1.25,0.10)
	bs.danger=clampf(bs.rim_excess()/0.26,0.0,1.0)
	refresh()
	if not await capture("22-glass-danger-portrait-ja"): quit(1); return
	app.settings.values.text_size="xlarge"; app.home(); await process_frame
	await start_play("glass",false)
	bs=app.stage.balance_sim; bs.slosh=Vector2(1.25,0.10); bs.danger=clampf(bs.rim_excess()/0.26,0.0,1.0)
	refresh()
	if not await capture("23-glass-danger-portrait-xlarge-ja"): quit(1); return
	app.settings.values.text_size="standard"
	app.pause_game(); await process_frame
	app.settings.values.language="ko"
	await start_play("glass",false)
	bs=app.stage.balance_sim; bs.slosh=Vector2(1.25,0.10); bs.danger=clampf(bs.rim_excess()/0.26,0.0,1.0)
	refresh()
	if not await capture("24-glass-danger-portrait-ko"): quit(1); return
	app.settings.values.language="ja"
	app.pause_game(); await process_frame

	# ---------------- Tower (portrait) ---------------------------------------
	await start_play("tower",false)
	bs=app.stage.balance_sim
	bs.tower_offsets[0]=Vector2(-0.52,0.02); bs.tower_offsets[1]=Vector2(-0.2,0); bs.danger=0.76
	refresh()
	if not await capture("30-tower-caution-portrait-ja"): quit(1); return
	app.pause_game(); await process_frame

	# ---------------- Pan Flip (portrait) ------------------------------------
	await start_play("pan",false)
	bs=app.stage.balance_sim
	bs.food=Vector3(0.46,0.11,0.28)
	bs.danger=clampf(Vector2(bs.food.x-bs.pan_offset.x,bs.food.z-bs.pan_offset.y).length()/0.72,0.0,1.0)
	refresh()
	if not await capture("35-pan-caution-portrait-ja"): quit(1); return
	app.pause_game(); await process_frame

	# ---------------- Wave Surfing (landscape) -------------------------------
	await start_play("surf",true)
	refresh()
	if not await capture("40-surf-safe-landscape-ja"): quit(1); return
	app.stage.glide_sim.danger=0.90
	app.stage.glide_sim.x=app.stage.glide_sim.wave_crest(app.stage.glide_sim.s,app.stage.glide_sim.elapsed)+1.5
	refresh()
	if not await capture("41-surf-danger-landscape-ja"): quit(1); return
	app.pause_game(); await process_frame

	# ---------------- Snow Ski (portrait) ------------------------------------
	await start_play("ski",false)
	app.stage.glide_sim.x=app.stage.glide_sim.course_center(0)+4.1
	app.stage.glide_sim.danger=0.78
	refresh()
	if not await capture("45-ski-caution-portrait-ja"): quit(1); return
	app.pause_game(); await process_frame

	# ---------------- Bird Flight (landscape) --------------------------------
	await start_play("bird",true)
	# neutral flight a moment
	for i in 40: app.stage.advance(DT,Vector2.ZERO)
	refresh()
	if not await capture("50-bird-safe-landscape-ja"): quit(1); return
	# banking right and climbing: shows the faster v9 response pose
	for i in 36: app.stage.advance(DT,Vector2(0.55,-0.55))
	refresh()
	if not await capture("51-bird-bank-climb-landscape-ja"): quit(1); return
	app.stage.flight_sim.danger=0.9
	refresh()
	if not await capture("52-bird-danger-landscape-ja"): quit(1); return
	app.pause_game(); await process_frame

	# ---------------- Space Flight (landscape) -------------------------------
	await start_play("space",true)
	for i in 25: app.stage.advance(DT,Vector2.ZERO)
	app.stage.flight_sim.danger=0.78
	refresh()
	if not await capture("60-space-caution-landscape-ja"): quit(1); return
	app.pause_game(); await process_frame

	# ---------------- Skydiving (landscape) ----------------------------------
	await start_play("sky",true)
	for i in 20: app.stage.advance(DT,Vector2.ZERO)
	refresh()
	if not await capture("65-sky-safe-landscape-ja"): quit(1); return
	var f=app.stage.flight_sim
	f.chute=true; f.chute_open=1.0; f.pos=Vector3(f.landing_target.x+20.0,58.0,f.landing_target.y+4.0); f.vel=Vector3(0,-8,5)
	refresh()
	if not await capture("66-sky-caution-landscape-ja"): quit(1); return
	app.pause_game(); await process_frame

	# ---------------- Gravity Maze (portrait, no stability meter) ------------
	await start_play("maze",false)
	app.stage.maze_visual.update(0.1)
	refresh()
	if not await capture("70-maze-no-meter-portrait-ja"): quit(1); return
	app.pause_game(); await process_frame

	# ---------------- Share notice / toast -----------------------------------
	root.size=Vector2i(540,960); app.home(); await process_frame
	app.share_app()
	await process_frame; await process_frame
	if not await capture("80-home-share-toast-portrait-ja"): quit(1); return
	app.select_game(game_by_id("glass")); await process_frame
	feed(app.motion,NEUTRAL,70); app.orientation_wait=0.0; app.set_ready(true); app._physics_process(DT)
	await process_frame
	app.start_game(); await process_frame
	app.stage.score=42.0; app.stage.time=35.0; app.stage.finish(true)
	app.show_result(); await process_frame; await process_frame
	app.share_result(); await process_frame; await process_frame
	if not await capture("81-result-share-toast-portrait-ja"): quit(1); return

	app.sound.shutdown_audio(); app.queue_free(); await process_frame
	OS.delay_msec(350); await process_frame
	for suffix in ["",".tmp",".bak",".bak.tmp"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(CFG+suffix))
	print("RENDER_RESULT ",captured," images")
	quit()
