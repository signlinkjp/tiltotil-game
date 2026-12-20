extends SceneTree
# v9 suite (Build 17 feedback):
#  - in-play stability meter (separate from the time bar): unit behaviour,
#    Log Balance + every needed game, layout (portrait / landscape / xlarge),
#    12-language labels without tofu
#  - Bird Flight: bird-only gyro input profile + stronger flight response
#  - iOS share sheet bridge (UIActivityViewController via TiltotilStoreKit.swift)
#    and the clipboard + toast fallback on desktop
const Catalog=preload("res://scripts/catalog.gd")
const I18n=preload("res://scripts/i18n.gd")
const Settings=preload("res://scripts/settings.gd")
const ProStore=preload("res://scripts/pro_store.gd")
const StabilityMeter=preload("res://scripts/stability_meter.gd")
const ShareBridge=preload("res://scripts/share_bridge.gd")
const Motion=preload("res://scripts/motion.gd")
const FlightSim=preload("res://scripts/flight_sim.gd")
const DT:=1.0/60.0
const NEUTRAL:=Vector3(0,0,-9.8)
const CFG:="user://test-v9.cfg"
const SHARE_DIR:="user://test-v9-share"
const COPY_APP_MSG:="Share text copied (paste into X, LINE, etc.)"
const OPENING_MSG:="Opening the share sheet…"
var passed:=0
var failed:=0
var app

func _initialize()->void: call_deferred("run")

func check(ok:bool,name:String)->void:
	if ok: passed+=1; print("PASS ",name)
	else: failed+=1; push_error("FAIL "+name)

func cleanup(path:String)->void:
	for suffix in ["",".tmp",".bak",".bak.tmp"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))

func reset_dir(dir:String)->void:
	var abs_dir:=ProjectSettings.globalize_path(dir)
	if DirAccess.dir_exists_absolute(abs_dir):
		for name in DirAccess.get_files_at(abs_dir):
			DirAccess.remove_absolute(abs_dir.path_join(name))
		DirAccess.remove_absolute(abs_dir)
	cleanup(dir)

func write_ready(dir:String,text:String="{\"protocol\":1,\"native\":\"storekit2\"}\n")->void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var f:=FileAccess.open(dir.path_join("ready.json"),FileAccess.WRITE)
	f.store_string(text)
	f.close()

func append_events(dir:String,file_name:String,text:String)->void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var path:=dir.path_join(file_name)
	var old:=""
	if FileAccess.file_exists(path): old=FileAccess.get_file_as_string(path)
	var f:=FileAccess.open(path,FileAccess.WRITE)
	f.store_string(old+text)
	f.close()

func request_files(dir:String)->Array:
	var abs_dir:=ProjectSettings.globalize_path(dir)
	var out:Array=[]
	if not DirAccess.dir_exists_absolute(abs_dir): return out
	for name in DirAccess.get_files_at(abs_dir):
		if String(name).begins_with("share_req_") and String(name).ends_with(".json"): out.append(String(name))
	out.sort()
	return out

func last_share_request(dir:String)->Dictionary:
	var files:=request_files(dir)
	if files.is_empty(): return {}
	var parsed:Variant=JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(String(files[files.size()-1]))))
	return parsed if parsed is Dictionary else {}

func game_by_id(id:String)->Dictionary:
	for g in Catalog.GAMES:
		if g.id==id: return g
	return {}

func feed(m,vec:Vector3,frames:int)->void:
	for i in frames: m.feed(vec,vec,Vector3.ZERO,DT)

func inside(rect:Rect2,bounds:Rect2)->bool:
	return bounds.grow(1.5).encloses(rect)

func tree_glyphs_ok(font:Font,n:Node)->bool:
	if n is Label or n is BaseButton:
		if not I18n.glyphs_ok(font,String(n.get("text"))): return false
	for c in n.get_children():
		if not tree_glyphs_ok(font,c): return false
	return true

func start_play(game:Dictionary)->void:
	root.size=Vector2i(960,540) if game.land else Vector2i(540,960)
	app.home(); await process_frame
	app.select_game(game); await process_frame
	feed(app.motion,NEUTRAL,70)
	app.orientation_wait=0.0; app.set_ready(true); app._physics_process(DT)
	await process_frame
	app.start_game(); await process_frame; await process_frame

# ================================================================ 1. stability meter unit
func test_meter_unit()->void:
	var m=StabilityMeter.new()
	root.add_child(m)
	m.setup(Color("#75b7a0"), 15, 17, 13)
	m.set_labels("安定メーター", ["安全","注意","危険"])
	m.size=Vector2(360,64)
	check(m.level==0 and m.current_text()=="安全","meter starts in the safe state")
	var events:Array=[]
	m.level_changed.connect(func(l:int): events.append(l))
	m.set_danger(0.30)
	check(m.level==0 and events.is_empty(),"low danger stays green/safe")
	m.set_danger(0.70)
	check(m.level==1 and m.current_text()=="注意" and events==[1],"caution threshold (0.68) switches to yellow 注意")
	m.set_danger(0.90)
	check(m.level==2 and m.current_text()=="危険" and events==[1,2],"danger threshold (0.86) switches to red 危険")
	m.set_danger(0.95)
	check(events==[1,2],"same level does not re-emit level_changed")
	check(is_equal_approx(m.gauge.target,0.95) and m.gauge.level==2,"needle target follows danger")
	var before:float=m.gauge.shown
	for i in 6: m.gauge._process(0.03)
	check(m.gauge.shown>before and m.gauge.shown<=0.95+0.0001 and m.needle()==m.gauge.shown,"needle eases toward danger and stays in range")
	m.set_danger(NAN)
	check(m.level==0 and is_equal_approx(m.danger,0.0),"non-finite danger guarded")
	m.set_danger(0.9); m.reset()
	check(m.level==0 and m.current_text()=="安全" and m.gauge.target==0.0,"reset returns to safe")
	m.set_thresholds(0.60,0.80); m.set_danger(0.65)
	check(m.level==1,"custom thresholds apply")
	check(m.find_children("*","Button",true,false).is_empty() and not (m is ProgressBar),"meter is neither an interactive button nor a ProgressBar")
	check(m.gauge.bar_height>=10.0 and m.gauge.warn_at==0.60 and m.gauge.red_at==0.80,"gauge zone thresholds follow set_thresholds")
	m.queue_free()

# ================================================================ 2. bird input profile + physics
func test_bird_input_and_physics()->void:
	check(Motion.BIRD_TILT_LIMIT_DEG==13.0 and Motion.BIRD_TILT_LIMIT_DEG<Motion.TILT_LIMIT_DEG,"bird-only input profile uses a shallower full-scale tilt (13 deg vs 16)")
	var m=Motion.new()
	m.sensitivity=1.0
	m.set_bird_profile(true)
	check(m.tilt_limit_deg==13.0 and m.sensitivity_override<0.0,"bird profile keeps the player's sensitivity setting")
	for i in 70: m.feed(NEUTRAL,NEUTRAL,Vector3.ZERO,DT)
	check(m.calibrated,"bird profile calibrates")
	var a8:=deg_to_rad(8.0)
	var t8:=Vector3(sin(a8)*9.8,0,-cos(a8)*9.8)
	for i in 20: m.feed(t8,t8,Vector3.ZERO,DT)
	var bird_out: float = m.output.length()
	check(bird_out>0.55 and bird_out<0.75,"8 deg tilt gives ~0.62 response with the bird profile (was 0.50)")
	m.set_bird_profile(false); m.reset(); m.sensitivity=1.0
	for i in 70: m.feed(NEUTRAL,NEUTRAL,Vector3.ZERO,DT)
	for i in 20: m.feed(t8,t8,Vector3.ZERO,DT)
	check(m.tilt_limit_deg==Motion.TILT_LIMIT_DEG and absf(m.output.length()-0.5)<0.06,"shared profile keeps 8 deg = 0.5")
	m.set_maze_profile(true)
	check(m.tilt_limit_deg==Motion.MAZE_TILT_LIMIT_DEG and m.sensitivity_override==Motion.MAZE_SENSITIVITY,"maze profile unchanged (30 deg / 1.5)")
	m.set_bird_profile(true); m.set_maze_profile(false)
	check(m.tilt_limit_deg==13.0 and m.sensitivity_override<0.0,"profiles switch cleanly")
	m.set_bird_profile(false)
	check(m.tilt_limit_deg==Motion.TILT_LIMIT_DEG and m.sensitivity_override<0.0,"leaving bird restores the shared profile")
	# stronger, faster flight response (numbers measured against the Build 17 build)
	check(FlightSim.BIRD_BANK_MAX>=1.0 and FlightSim.BIRD_PITCH_MAX>=0.55,"v9 bird reaches steeper bank and pitch angles")
	var sim:=FlightSim.new(); sim.setup("bird",123)
	for i in 60: sim.step(DT,Vector2(0.4,0.0))
	check(sim.vel.x>=2.6 and sim.vel.x<=6.0,"bird lateral response at t=0.4 is much stronger after 1 s (%.2f m/s, was ~1.8)"%sim.vel.x)
	check(absf(sim.yaw)>=deg_to_rad(8.0),"bird heading turns visibly after 1 s")
	var climb:=FlightSim.new(); climb.setup("bird",123)
	var y0:=climb.pos.y
	for i in 48: climb.step(DT,Vector2(0.0,-0.4))
	check(climb.vel.y>=1.8 and climb.pos.y>y0+0.2,"bird climbs promptly at t.y=-0.4 after 0.8 s (%.2f m/s, was ~0.85)"%climb.vel.y)
	var dive:=FlightSim.new(); dive.setup("bird",123)
	for i in 48: dive.step(DT,Vector2(0.0,0.4))
	check(dive.vel.y<=-2.8,"bird dives promptly at t.y=+0.4 after 0.8 s (%.2f m/s)"%dive.vel.y)
	var neutral:=FlightSim.new(); neutral.setup("bird",123)
	var ny:=neutral.pos.y
	for i in 180: neutral.step(DT,Vector2.ZERO)
	check(not neutral.terminal and neutral.pos.y>ny-2.5,"neutral bird flight stays nearly level for 3 s")
	var held:=FlightSim.new(); held.setup("bird",123)
	for i in 60: held.step(DT,Vector2(1.0,0.0))
	check(absf(held.bank+FlightSim.BIRD_BANK_MAX)<0.06,"full right tilt reaches the full bank angle")
	check(held.lift>0.0 and held.drag>0.0 and held.wing_phase>0.0,"bird still flies with dynamic lift, drag and wing beat")

# ================================================================ 3. meter in each game
func test_meter_in_games()->void:
	app.settings.values.language="ja"; app.settings.values.text_size="standard"
	var meter_games:=0
	for game in Catalog.GAMES:
		await start_play(game)
		var meter=app.stability_meter
		if game.id=="maze":
			check(meter==null and app.root.find_child("StabilityMeter",true,false)==null,"maze has no stability meter (no balance state)")
			app.pause_game(); await process_frame
			continue
		meter_games+=1
		check(meter!=null and is_instance_valid(meter) and meter.name=="StabilityMeter",game.id+" play shows the stability meter")
		if meter==null:
			app.pause_game(); await process_frame
			continue
		check(not (meter is ProgressBar) and meter!=app.time_bar,game.id+" stability meter is separate from the time bar")
		check(meter.title_label.text=="安定メーター" and meter.current_text()=="安全",game.id+" meter has a clear Japanese title and safe state")
		var full:Rect2=root.get_visible_rect()
		var mr:Rect2=meter.get_global_rect()
		var hr:Rect2=app.hud_card.get_global_rect()
		var pause_btn=app.root.find_child("PauseButton",true,false) as Control
		var pr:Rect2=pause_btn.get_global_rect()
		check(inside(mr,full),game.id+" meter inside the logical screen")
		check(not mr.intersects(hr),game.id+" meter does not overlap the HUD time card")
		check(not mr.intersects(pr),game.id+" meter is clear of the pause button")
		check(mr.size.x>200 and mr.size.y>=40,game.id+" meter has a readable size")
		check(meter.gauge.size.x>=120,game.id+" gauge bar has a usable width")
		if game.land:
			check(absf(mr.position.y-hr.position.y)<6.0 and mr.position.x>=hr.end.x-1.0,game.id+" landscape meter sits beside the HUD at the same top line")
		else:
			check(mr.position.y>=hr.end.y-1.0 and absf(mr.position.x-hr.position.x)<4.0,game.id+" portrait meter sits underneath the HUD")
		match game.id:
			"log":
				app.stage.balance_sim.player=Vector2(0.80,0); app.stage.balance_sim.danger=0.93
				app.update_hud(); check(meter.level==2 and meter.current_text()=="危険","log meter turns red near the log edge")
				app.stage.balance_sim.player=Vector2(0.50,0); app.stage.balance_sim.danger=0.77
				app.update_hud(); check(meter.level==1 and meter.current_text()=="注意","log meter turns yellow in caution")
			"glass":
				var b=app.stage.balance_sim; b.slosh=Vector2(1.25,0); b.danger=clampf(b.rim_excess()/0.26,0.0,1.0)
				app.update_hud(); check(meter.level==2,"glass meter turns red from a big slosh")
			"tower":
				app.stage.balance_sim.danger=0.74; app.update_hud(); check(meter.level==1,"tower meter tracks sway danger")
			"pan":
				app.stage.balance_sim.food=Vector3(0.46,0.11,0.28); app.stage.balance_sim.danger=0.75; app.update_hud()
				check(meter.level==1,"pan meter tracks food near the edge")
			"surf","ski":
				app.stage.glide_sim.danger=0.90; app.update_hud(); check(meter.level==2,game.id+" meter tracks the glide danger")
			"bird":
				app.stage.flight_sim.danger=0.90; app.update_hud(); check(meter.level==2,"bird meter tracks canyon/ground danger")
			"space":
				app.stage.flight_sim.danger=0.75; app.update_hud(); check(meter.level==1,"space meter tracks sector danger")
			"sky":
				var f=app.stage.flight_sim
				f.chute=true; f.pos=Vector3(f.landing_target.x+25.0,58.0,f.landing_target.y); f.danger=0.0
				app.update_hud(); check(meter.level==2,"sky meter turns red when far from the landing zone")
				f.pos=Vector3(f.landing_target.x,58.0,f.landing_target.y); app.update_hud()
				check(meter.level==0,"sky meter returns safe over the landing zone")
		# Extra-large text layout
		app.pause_game(); await process_frame
		app.settings.values.text_size="xlarge"
		await start_play(game)
		var m2=app.stability_meter
		var mr2:Rect2=m2.get_global_rect(); var hr2:Rect2=app.hud_card.get_global_rect()
		var full2:Rect2=root.get_visible_rect()
		check(inside(mr2,full2) and inside(hr2,full2),game.id+" xlarge text keeps HUD and meter inside the screen")
		check(not mr2.intersects(hr2),game.id+" xlarge text keeps meter clear of the HUD card")
		var pause2=app.root.find_child("PauseButton",true,false) as Control
		check(not mr2.intersects(pause2.get_global_rect()),game.id+" xlarge text keeps meter clear of the pause button")
		if game.land:
			root.size=Vector2i(1220,540); await process_frame; await process_frame
			check(inside(m2.get_global_rect(),root.get_visible_rect()) and not m2.get_global_rect().intersects(app.hud_card.get_global_rect()),game.id+" wide landscape keeps the meter visible")
			root.size=Vector2i(960,540); await process_frame
		else:
			root.size=Vector2i(540,1150); await process_frame; await process_frame
			check(inside(m2.get_global_rect(),root.get_visible_rect()) and not m2.get_global_rect().intersects(app.hud_card.get_global_rect()),game.id+" tall portrait keeps the meter visible")
			root.size=Vector2i(540,960); await process_frame
		app.settings.values.text_size="standard"
		app.pause_game(); await process_frame
	check(meter_games==9,"stability meter is active in 9 of 10 games (all except the gravity maze)")
	# 12-language labels, tofu-free
	var all_ok:=true
	for code in I18n.LANGS:
		for pair in [["安定メーター","Stability"],["安全","Safe"],["注意","Caution"],["危険","Danger"]]:
			var t=I18n.t(String(pair[0]),String(pair[1]),code)
			if t.strip_edges()=="" or not I18n.glyphs_ok(app.theme.default_font,t): all_ok=false
		if not I18n.glyphs_ok(app.theme.default_font,I18n.t("共有シートを開いています…",OPENING_MSG,code)): all_ok=false
	check(all_ok,"stability meter labels and share notice exist with renderable glyphs in all 12 languages")
	check(I18n.t("安定メーター","Stability","es")=="Estabilidad" and I18n.t("安全","Safe","ko")=="안전" and I18n.t("危険","Danger","th")=="อันตราย","meter label translations samples (es / ko / th)")
	# Play HUD in Thai has no tofu and shows the localised state
	app.settings.values.language="th"; app.settings.values.text_size="standard"
	await start_play(game_by_id("glass"))
	check(tree_glyphs_ok(app.theme.default_font,app.root),"Thai play HUD (incl. stability meter) has no missing glyphs")
	check(app.stability_meter.current_text()==I18n.t("安全","Safe","th"),"Thai stability state label is localised")
	app.settings.values.language="ja"
	app.pause_game(); await process_frame

# ================================================================ 4. share bridge unit
func test_share_bridge_unit()->void:
	reset_dir(SHARE_DIR)
	var bridge=ShareBridge.new()
	bridge.store_dir=SHARE_DIR
	root.add_child(bridge)
	await process_frame
	check(not bridge.native_ready(),"share bridge not ready without ready.json")
	check(bridge.present_text("hello")==ERR_UNAVAILABLE,"share returns ERR_UNAVAILABLE without the native helper")
	check(bridge.present_text("   ")==ERR_INVALID_PARAMETER,"blank share text rejected")
	write_ready(SHARE_DIR,"{\"protocol\":99}\n")
	check(not bridge.native_ready(),"share bridge rejects an unknown protocol")
	write_ready(SHARE_DIR)
	check(bridge.native_ready(),"share bridge ready once ready.json (protocol 1) exists")
	var events:Array=[]
	bridge.share_presented.connect(func(): events.append("presented"))
	bridge.share_closed.connect(func(): events.append("closed"))
	bridge.share_failed.connect(func(msg:String): events.append("failed:"+msg))
	check(bridge.present_text("TILTOTIL!! #TILTOTIL https://example.test")==OK,"present_text returns OK with the native helper")
	var files=request_files(SHARE_DIR)
	check(files.size()==1 and String(files[0]).begins_with("share_req_") and String(files[0]).ends_with(".json"),"share request is an atomic share_req_<seq>.json file")
	var req=last_share_request(SHARE_DIR)
	check(int(req.get("seq",0))==1 and String(req.get("text",""))=="TILTOTIL!! #TILTOTIL https://example.test","share request carries seq and the exact text")
	check(bridge.present_text("second")==OK and request_files(SHARE_DIR).size()==2,"each share gets its own sequence file")
	append_events(SHARE_DIR,"share_events.jsonl","{\"type\":\"share_presented\",\"seq\":2}\n")
	bridge.poll_now()
	check(events==["presented"],"share_presented event emits the signal")
	append_events(SHARE_DIR,"share_events.jsonl","{\"type\":\"share_closed\",\"seq\":2")
	bridge.poll_now()
	check(events==["presented"],"partial share event line waits for the rest")
	append_events(SHARE_DIR,"share_events.jsonl","}\n")
	bridge.poll_now()
	check(events==["presented","closed"],"completed share_closed event dispatches")
	append_events(SHARE_DIR,"share_events.jsonl","{\"type\":\"share_error\",\"seq\":1,\"message\":\"old\"}\n")
	bridge.poll_now()
	check(events.size()==2,"events for an older request sequence are ignored")
	append_events(SHARE_DIR,"share_events.jsonl","{\"type\":\"share_error\",\"seq\":2,\"message\":\"no_view_controller\"}\n")
	bridge.poll_now()
	check(events.size()==3 and events[2]=="failed:no_view_controller","share_error event emits share_failed with its message")
	bridge.queue_free()
	await process_frame

# ================================================================ 5. share flows in the app
func test_share_app_flow()->void:
	reset_dir(SHARE_DIR)
	root.size=Vector2i(540,960)
	app.settings.values.language="ja"; app.settings.values.text_size="standard"
	app.share_bridge.store_dir=SHARE_DIR
	app.home(); await process_frame
	var btn=app.root.find_child("HomeShareButton",true,false) as Button
	check(btn!=null,"home share button exists")
	btn.pressed.emit(); await process_frame; await process_frame
	check(app.last_copied.contains("TILTOTIL!!") and app.last_copied.contains(app.SHARE_URL) and app.last_copied.contains("#TILTOTIL"),"home share copies app text with URL and hashtag (desktop fallback)")
	check(request_files(SHARE_DIR).is_empty(),"no native share request without the Swift helper")
	var toast=app.root.find_child("ShareToast",true,false)
	check(toast!=null and toast.visible,"home share shows a visible toast")
	var tl=app.root.find_child("ShareToastLabel",true,false) as Label
	check(tl!=null and tl.text==I18n.t("シェア文をコピーしました（X・LINEなどに貼り付け）",COPY_APP_MSG,"ja"),"desktop fallback toast explains the copy")
	var notice=app.root.find_child("ShareNotice",true,false) as Label
	check(notice!=null and notice.visible and notice.text==tl.text,"ShareNotice label also shows the message")
	# settings share entry
	app.open_settings("home"); await process_frame; await process_frame
	var sbtn=app.root.find_child("SettingsShareButton",true,false) as Button
	check(sbtn!=null and sbtn.text=="シェア","settings offers a share entry")
	if sbtn!=null:
		sbtn.pressed.emit(); await process_frame; await process_frame
		check(app.last_copied.contains(app.SHARE_URL),"settings share copies the app text")
		var st=app.root.find_child("ShareToast",true,false)
		check(st!=null and st.visible,"settings share shows the toast")
	# iOS native bridge path (simulated through the JSON-file protocol)
	write_ready(SHARE_DIR)
	app.home(); await process_frame
	btn=app.root.find_child("HomeShareButton",true,false) as Button
	btn.pressed.emit(); await process_frame; await process_frame
	check(request_files(SHARE_DIR).size()==1,"home share writes share_req_<seq>.json when the Swift bridge is ready")
	var req=last_share_request(SHARE_DIR)
	check(String(req.get("text",""))==app.last_copied,"native share request carries the exact share text")
	check(app.last_copied.contains(app.SHARE_URL),"clipboard still receives the text as a fallback")
	tl=app.root.find_child("ShareToastLabel",true,false) as Label
	check(tl!=null and tl.text==I18n.t("共有シートを開いています…",OPENING_MSG,"ja"),"native path shows the opening-the-share-sheet notice")
	check(I18n.t("共有シートを開いています…",OPENING_MSG,"ja")=="共有シートを開いています…","opening notice Japanese text")
	append_events(SHARE_DIR,"share_events.jsonl","{\"type\":\"share_presented\",\"seq\":1}\n{\"type\":\"share_closed\",\"seq\":1}\n")
	app.share_bridge.poll_now(); await process_frame
	toast=app.root.find_child("ShareToast",true,false)
	notice=app.root.find_child("ShareNotice",true,false) as Label
	check(toast!=null and not toast.visible and notice!=null and not notice.visible,"share_closed event hides the toast and notice")
	btn.pressed.emit(); await process_frame; await process_frame
	check(request_files(SHARE_DIR).size()==2,"second share writes a new request")
	append_events(SHARE_DIR,"share_events.jsonl","{\"type\":\"share_error\",\"seq\":2,\"message\":\"no_view_controller\"}\n")
	app.share_bridge.poll_now(); await process_frame; await process_frame
	tl=app.root.find_child("ShareToastLabel",true,false) as Label
	check(tl!=null and tl.text==I18n.t("シェア文をコピーしました（X・LINEなどに貼り付け）",COPY_APP_MSG,"ja"),"share_error falls back to the copy notice")
	# result share
	app.select_game(game_by_id("glass")); await process_frame
	feed(app.motion,NEUTRAL,70); app.orientation_wait=0.0; app.set_ready(true); app._physics_process(DT)
	await process_frame
	app.start_game(); await process_frame
	app.stage.score=42.0; app.stage.success=true; app.stage.finish(true)
	app.show_result(); await process_frame; await process_frame
	var rbtn=app.root.find_child("ResultShareButton",true,false) as Button
	check(rbtn!=null,"result share button exists")
	if rbtn!=null:
		rbtn.pressed.emit(); await process_frame; await process_frame
		req=last_share_request(SHARE_DIR)
		check(request_files(SHARE_DIR).size()==3 and String(req.get("text","")).contains("TILTOTIL!!") and String(req.get("text","")).contains(app.SHARE_URL),"result share uses the native share sheet with score text")
		check(String(req.get("text","")).contains("42"),"result share text carries the score")
	# versus result uses the same share_text funnel
	var notice_text=app.share_text("TILTOTIL!! Versus test #TILTOTIL","コピーしました")
	check(notice_text==I18n.t("共有シートを開いています…",OPENING_MSG,"ja") and request_files(SHARE_DIR).size()==4,"versus result share funnel opens the native sheet too")
	# Swift helper source: UIActivityViewController on main thread + iPad popover anchor
	var swift=FileAccess.get_file_as_string("res://tools/ios_storekit/TiltotilStoreKit.swift")
	check(swift.contains("import UIKit") and swift.contains("UIActivityViewController") and swift.contains("popoverPresentationController") and swift.contains("DispatchQueue.main.async") and swift.contains("completionWithItemsHandler") and swift.contains("share_req_") and swift.contains("share_events.jsonl"),"Swift helper presents UIActivityViewController on the main thread with an iPad popover anchor")
	check(swift.contains("host.present(sheet, animated: true)"),"Swift helper presents the share sheet from the top view controller")
	check(swift.contains("topViewController()"),"Swift helper walks to the top view controller")
	var script=FileAccess.get_file_as_string("res://tools/ios-testflight.sh")
	check(script.contains("cp \"$STOREKIT_SWIFT\" \"$OUT/TILTOTIL/dummy.swift\""),"ios-testflight.sh embeds the Swift helper (share + StoreKit) into the iOS build")
	app.share_bridge.store_dir=ShareBridge.DEFAULT_DIR
	app.home(); await process_frame

# ================================================================ 6. bird profile in the app
func test_bird_app_profile()->void:
	app.settings.values.language="ja"; app.settings.values.text_size="standard"
	root.size=Vector2i(960,540)
	app.home(); await process_frame
	app.select_game(game_by_id("bird")); await process_frame
	check(app.motion.tilt_limit_deg==Motion.BIRD_TILT_LIMIT_DEG and app.motion.sensitivity_override<0.0,"app: bird selection activates the 13 deg bird input profile")
	feed(app.motion,NEUTRAL,70)
	var a8:=deg_to_rad(8.0)
	var t8:=Vector3(sin(a8)*9.8,0,-cos(a8)*9.8)
	for i in 20: app.motion.feed(t8,t8,Vector3.ZERO,DT)
	check(app.motion.output.length()>0.55,"app: an 8 deg phone tilt drives the bird input past 0.55")
	app.select_game(game_by_id("glass")); await process_frame
	check(app.motion.tilt_limit_deg==Motion.TILT_LIMIT_DEG and app.motion.sensitivity_override<0.0,"app: glass still uses the shared 16 deg profile")
	app.select_game(game_by_id("maze")); await process_frame
	check(app.motion.tilt_limit_deg==Motion.MAZE_TILT_LIMIT_DEG and app.motion.sensitivity_override==Motion.MAZE_SENSITIVITY,"app: maze still uses its tuned 30 deg profile")
	app.select_game(game_by_id("bird")); await process_frame
	check(app.motion.tilt_limit_deg==Motion.BIRD_TILT_LIMIT_DEG,"app: returning to bird re-applies its profile")
	app.home(); await process_frame
	check(app.motion.tilt_limit_deg==Motion.TILT_LIMIT_DEG and app.motion.sensitivity_override<0.0,"app: home restores the shared input profile")

func run()->void:
	await test_meter_unit()
	await test_bird_input_and_physics()
	app=load("res://main.tscn").instantiate()
	root.add_child(app)
	app.set_physics_process(false)
	app.settings=Settings.new(CFG)
	app.settings.values.bgm=false; app.settings.values.sfx=false; app.settings.values.vibration=false
	app.settings.values.quality="low"; app.settings.values.pro_owned=true
	app.pro_store=ProStore.new(app.settings,ProStore.MockBackend.new())
	app.sound.apply_values(app.settings.values)
	await process_frame
	await test_meter_in_games()
	await test_share_bridge_unit()
	await test_share_app_flow()
	await test_bird_app_profile()
	app.sound.shutdown_audio(); app.queue_free(); await process_frame
	await create_timer(0.3).timeout
	cleanup(CFG); reset_dir(SHARE_DIR)
	print("RESULT ",passed," passed / ",failed," failed")
	quit(0 if failed==0 else 1)
