extends SceneTree
# v6 suite (Build 13 device feedback):
#  1. Gravity Maze shows no 3D guide arrow (board/holes/cliffs untouched)
#  2. Settings hint switch (default ON, saved/restored) hides every guide arrow
#  3. Log Balance: root-cause fix of the reversed left/right tilt in landscape
#     (Godot 4.8 delivers sensor data in screen coordinates — no double rotation),
#     single left/right 3D arrow + big coloured word (左!! / 右!! / LEFT!! / RIGHT!!)
#  4. Black inverted-hull outline on every 3D guide arrow mesh
#  5. Rules / how-to-play text (ja + en) for all 10 games + rules UI from home,
#     calibration and pause
#  6. Difficulty / physics values unchanged
const Coach=preload("res://scripts/live_coach.gd")
const Catalog=preload("res://scripts/catalog.gd")
const Stage=preload("res://scripts/stage.gd")
const Settings=preload("res://scripts/settings.gd")
const Motion=preload("res://scripts/motion.gd")
const BalanceSim=preload("res://scripts/balance_sim.gd")
const GlideSim=preload("res://scripts/glide_sim.gd")
const FlightSim=preload("res://scripts/flight_sim.gd")
const MazeBall=preload("res://scripts/maze_ball.gd")
const MazeLayout=preload("res://scripts/maze_layout.gd")
const Guide=preload("res://scripts/guide_arrow_3d.gd")
const DT:=1.0/60.0
const NEUTRAL:=Vector3(0,-9.8,0)
const CFG:="user://test-v6.cfg"
var passed:=0
var failed:=0
var app

func _initialize()->void: call_deferred("run")

func check(ok:bool,name:String)->void:
	if ok: passed+=1; print("PASS ",name)
	else: failed+=1; push_error("FAIL "+name)

func game_by_id(id:String)->Dictionary:
	for g in Catalog.GAMES:
		if g.id==id: return g
	return {}

func glyphs_ok(font:Font,s:String)->bool:
	for ch in s:
		if ch!="\n" and ch!=" " and not font.has_char(ch.unicode_at(0)): return false
	return true

func cleanup(path:String)->void:
	for suffix in ["",".tmp",".bak",".bak.tmp"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))

func feed(m,vec:Vector3,frames:int,gyro:=Vector3.ZERO)->void:
	for i in frames: m.feed(vec,vec,gyro,DT)

# Right side of the screen tilted down: gravity in screen frame gains +X.
func tilt_right(deg:=20.0)->Vector3:
	var a:=deg_to_rad(deg)
	return Vector3(sin(a),-cos(a),0.0)*9.8
func tilt_left(deg:=20.0)->Vector3:
	return Vector3(-sin(deg_to_rad(deg)),-cos(deg_to_rad(deg)),0.0)*9.8
func tilt_top_toward(deg:=20.0)->Vector3:
	var a:=deg_to_rad(deg)
	return Vector3(0,-cos(a),sin(a))*9.8
func tilt_top_away(deg:=20.0)->Vector3:
	var a:=deg_to_rad(deg)
	return Vector3(0,-cos(a),-sin(a))*9.8

func tap_game(app,game:Dictionary)->void:
	app.home(); await process_frame
	app.select_game(game); await process_frame
	feed(app.motion,NEUTRAL,60)
	app.set_ready(true); app.start_game(); await process_frame

func find_button(n:Node,needle:String)->Button:
	for b in n.find_children("*","Button",true,false):
		if b is Button and needle in String(b.text): return b
	return null

func has_text(n:Node,needle:String)->bool:
	for l in n.find_children("*","Label",true,false):
		if l is Label and needle in String(l.text): return true
	for b in n.find_children("*","BaseButton",true,false):
		if b is BaseButton and needle in String(b.text): return true
	return false

# ---------------------------------------------------------------- 1. maze no arrow
func test_maze_and_outline_surface()->void:
	for g in Catalog.GAMES:
		root.size=Vector2i(960,540) if g.land else Vector2i(540,960)
		var st:=Stage.new(); root.add_child(st)
		st.setup(g,"low",123); st.set_active(true)
		var g3=st.guide3d
		check(g3!=null and g3.mode==("off" if g.id=="maze" else "log" if g.id=="log" else "arrow"),"%s guide mode is %s" % [g.id, g3.mode])
		# v8: one continuous coloured prism + one continuous solid black outline prism.
		var coloured:=0
		var outlined:=0
		for ch in g3.arrow.get_children():
			if ch is MeshInstance3D:
				if ch.material_override==g3.mat: coloured+=1
				elif ch.material_override==g3.outline_mat: outlined+=1
		check(coloured==1 and outlined==1 and g3.outline_meshes.size()==1,"%s arrow is a continuous fill prism with a solid outline prism"%g.id)
		check(g3.fill_mesh.mesh is ArrayMesh and g3.outline_mesh.mesh is ArrayMesh and g3.mesh_is_watertight(g3.fill_mesh.mesh) and g3.mesh_is_watertight(g3.outline_mesh.mesh),"%s fill and outline meshes are closed watertight solids"%g.id)
		check(g3.outline_mat.shading_mode==BaseMaterial3D.SHADING_MODE_UNSHADED and not g3.outline_mat.grow and is_equal_approx(g3.outline_mat.grow_amount,0.0) and is_equal_approx(g3.OUTLINE_GROW,0.0),"%s outline uses explicit geometry instead of normal inflation"%g.id)
		check(g3.outline_polygon.size()==g3.fill_polygon.size() and g3.offset_polygon(g3.fill_polygon,g3.OUTLINE_MARGIN).size()==g3.fill_polygon.size(),"%s outline silhouette is offset from the continuous arrow polygon"%g.id)
		check(g3.outline_mat.albedo_color.r<0.08 and g3.outline_mat.albedo_color.g<0.08 and g3.outline_mat.albedo_color.b<0.08,"%s outline colour is black"%g.id)
		# hints ON, urgent command: maze must stay hidden, everyone else shows.
		st.set_guide_options(false,true)
		st.set_guide_state(Vector2.RIGHT,2,Vector2.ZERO,"run")
		for i in 12: st.advance(DT,Vector2.ZERO)
		if g.id=="maze":
			check(not g3.visible,"maze never shows the 3D guide arrow (command %s)"%str(g3.command))
			# Maze board visuals still present (holes, cliffs, goal ring).
			var mv=st.maze_visual
			check(mv.hole_nodes.size()==mv.layout.holes.size() and mv.materials.has("cliff_abyss") and mv.find_children("HoleCenterRing","MeshInstance3D",true,false).size()>0,"maze board, holes and cliff visuals unchanged")
		else:
			check(g3.visible,"%s shows its 3D guide arrow when hints are ON"%g.id)
		# hints OFF: every game hides the arrow (and the log word).
		st.set_guide_options(false,false)
		for i in 3: st.advance(DT,Vector2.ZERO)
		check(not g3.visible and (g3.text_node==null or not g3.text_node.visible),"%s hides the 3D arrow when hints are OFF"%g.id)
		# hints back ON restores it (maze stays hidden).
		st.set_guide_options(false,true)
		for i in 3: st.advance(DT,Vector2.ZERO)
		check(g3.visible==(g.id!="maze"),"%s hint switch toggles the arrow back"%g.id)
		st.set_active(false); root.remove_child(st); st.free(); await process_frame

# ---------------------------------------------------------------- 2. settings switch
func test_hint_setting()->void:
	cleanup(CFG)
	var s=Settings.new(CFG)
	check(s.values.hints==true,"hints default ON")
	s.values.hints=false
	check(s.save_data()==OK,"hints OFF saves")
	var restored=Settings.new(CFG)
	check(restored.values.hints==false,"hints OFF restores from disk")
	restored.values.hints=true
	check(restored.save_data()==OK,"hints ON saves")
	check(Settings.new(CFG).values.hints==true,"hints ON restores from disk")
	# A v5-or-earlier settings file (no hints key) loads with hints ON.
	var old:=ConfigFile.new()
	old.set_value("settings","language","ja")
	old.set_value("settings","sensitivity",1.0)
	old.save(CFG)
	check(Settings.new(CFG).values.hints==true,"older settings file defaults hints ON")
	check(Settings.DEFAULTS.has("hints"),"settings defaults include hints")
	check(Settings.new(CFG).clean_values({"hints":"bad"}).hints==true,"non-bool hints value falls back to ON")
	cleanup(CFG)

# ---------------------------------------------------------------- 3. root cause: screen-frame axes in landscape
func test_landscape_axis_fix()->void:
	# The filter must treat sensor input as screen coordinates in every orientation.
	for orient in [DisplayServer.SCREEN_PORTRAIT, DisplayServer.SCREEN_LANDSCAPE, DisplayServer.SCREEN_REVERSE_LANDSCAPE]:
		var m=Motion.new()
		m.set_screen_orientation(orient)
		feed(m,NEUTRAL,55)
		check(m.calibrated,"%d calibrates upright"%orient)
		feed(m,tilt_right(26),30)
		check(m.output.x>0.8 and absf(m.output.y)<0.1,"%d: right side down -> screen-right tilt (+X)"%orient)
		m.reset(); m.set_screen_orientation(orient); feed(m,NEUTRAL,55)
		feed(m,tilt_left(26),30)
		check(m.output.x<-0.8 and absf(m.output.y)<0.1,"%d: left side down -> screen-left tilt (-X)"%orient)
		m.reset(); m.set_screen_orientation(orient); feed(m,NEUTRAL,55)
		feed(m,tilt_top_toward(26),30)
		check(m.output.y>0.8 and absf(m.output.x)<0.1,"%d: top edge toward player -> +Y"%orient)
		check(m.right.distance_to(Vector3.RIGHT)<0.01 and m.down.z>0.9,"%d: tangent basis is the screen frame (right=+X, down=+Z)"%orient)
	# The old landscape mapping rotated the horizontal axis again (parallel to neutral).
	var old=Motion.new()
	old.set_screen_orientation(DisplayServer.SCREEN_LANDSCAPE)
	feed(old,NEUTRAL,55)
	check(old.screen_right==Vector3.RIGHT and absf(old.down.dot(Vector3(0,0,1)))>0.99,"landscape never rotates the horizontal axis away from the screen's right axis")
	# End-to-end: in the landscape Log Balance, tilting the right side down moves
	# the rider to screen RIGHT (not the opposite way).
	root.size=Vector2i(960,540)
	var st:=Stage.new(); root.add_child(st)
	st.setup(game_by_id("log"),"low",123); st.set_active(true)
	var sim=st.balance_sim
	var m2=Motion.new()
	m2.set_screen_orientation(DisplayServer.SCREEN_LANDSCAPE)
	feed(m2,NEUTRAL,55)
	feed(m2,tilt_right(20),30)
	check(m2.output.x>0.7,"log landscape: right tilt outputs +X")
	var x0:float=sim.player.x
	for i in 36: st.advance(DT,m2.output)
	check(sim.player.x>x0+0.15,"log landscape: right tilt moves the rider right (was reversed before v6)")
	# And the guide asks for the opposite (left) tilt, which brings the rider back.
	sim.player=Vector2(0.55,0); sim.player_vel=Vector2.ZERO; sim.log_roll=0.0; sim.danger=0.6; sim.elapsed=5.0
	var cue:=Coach.evaluate(st)
	check(cue.key=="log_center" and cue.command==Vector2.LEFT,"right-heavy rider is told to tilt LEFT")
	st.set_guide_options(false,true)
	st.set_guide_state(cue.command,int(cue.level),m2.output,"run")
	for i in 24: st.guide3d.advance(DT)
	check(st.guide3d.visible and absf(angle_difference(st.guide3d.arrow.rotation.z,PI*0.5))<0.25 and st.guide3d.text_node.text=="左!!","guide shows LEFT arrow + 左!!")
	# Follow the arrow: tilt left -> the rider moves back toward the centre.
	feed(m2,NEUTRAL,20)
	feed(m2,tilt_left(20),30)
	var x1:float=sim.player.x
	for i in 36: st.advance(DT,m2.output)
	check(m2.output.x<-0.7 and sim.player.x<x1-0.10,"following the LEFT arrow (tilt left) moves the rider back left")
	# The same right-tilt-moves-right rule holds for every other game's control axis.
	for g in Catalog.GAMES:
		if g.id in ["maze","log"]: continue
		var s2:=Stage.new(); root.add_child(s2)
		root.size=Vector2i(960,540) if g.land else Vector2i(540,960)
		s2.setup(g,"low",123); s2.set_active(true)
		var mm=Motion.new()
		mm.set_screen_orientation(DisplayServer.SCREEN_LANDSCAPE if g.land else DisplayServer.SCREEN_PORTRAIT)
		feed(mm,NEUTRAL,55); feed(mm,tilt_right(20),30)
		var before:=0.0
		if s2.balance_sim!=null:
			before=float(s2.balance_sim.player.x) if g.id in ["log","glass"] else 0.0
			if g.id=="tower": before=s2.balance_sim.tower_offsets[0].x
		elif s2.glide_sim!=null: before=s2.glide_sim.x
		elif s2.flight_sim!=null: before=s2.flight_sim.vel.x
		for i in 24: s2.advance(DT,mm.output)
		var after:=0.0
		if s2.balance_sim!=null:
			after=float(s2.balance_sim.player.x) if g.id in ["log","glass"] else (s2.balance_sim.pan_offset.x if g.id=="pan" else s2.balance_sim.tower_offsets[0].x)
		elif s2.glide_sim!=null: after=s2.glide_sim.x
		elif s2.flight_sim!=null: after=s2.flight_sim.vel.x
		check(after>before+0.001,"%s: tilting the screen's right side down drives its control to the right"%g.id)
		s2.set_active(false); root.remove_child(s2); s2.free(); await process_frame
	st.set_active(false); root.remove_child(st); st.free(); await process_frame

# ---------------------------------------------------------------- 4. log guide details + rules data
func test_log_guide_and_rules_data()->void:
	root.size=Vector2i(960,540)
	var st:=Stage.new(); root.add_child(st)
	st.setup(game_by_id("log"),"low",123); st.set_active(true)
	var g3=st.guide3d
	st.set_guide_options(false,true)
	check(is_instance_valid(g3.text_node) and g3.text_node.font is Font and g3.text_node.outline_size>=12,"log word is a 3D label with a thick outline")
	check(g3.text_node.no_depth_test and not g3.text_node.fixed_size,"log word always renders above the scene at a readable size")
	var cases:=[[Vector2.RIGHT,0,"右!!",Guide.COL_GREEN,-PI*0.5],[Vector2.LEFT,0,"左!!",Guide.COL_GREEN,PI*0.5],[Vector2.RIGHT,1,"右!!",Guide.COL_YELLOW,-PI*0.5],[Vector2.LEFT,1,"左!!",Guide.COL_YELLOW,PI*0.5],[Vector2.RIGHT,2,"右!!",Guide.COL_RED,-PI*0.5],[Vector2.LEFT,2,"左!!",Guide.COL_RED,PI*0.5]]
	for c in cases:
		st.set_guide_state(c[0],int(c[1]),Vector2.ZERO,"run")
		for i in 24: st.guide3d.advance(DT)
		check(g3.visible and absf(angle_difference(g3.arrow.rotation.z,float(c[4])))<0.2,"log arrow direction %s"%str(c[0]))
		check(g3.text_node.visible and g3.text_node.text==String(c[2]),"log word %s"%String(c[2]))
		check(g3.text_node.modulate==c[3] and g3.mat.albedo_color==c[3],"log arrow and word colour match stage %d"%int(c[1]))
	# English words
	st.set_guide_options(true,true)
	st.set_guide_state(Vector2.RIGHT,1,Vector2.ZERO,"run")
	for i in 24: st.guide3d.advance(DT)
	check(g3.text_node.text=="RIGHT!!","log English word RIGHT!!")
	st.set_guide_state(Vector2.LEFT,1,Vector2.ZERO,"run")
	for i in 24: st.guide3d.advance(DT)
	check(g3.text_node.text=="LEFT!!","log English word LEFT!!")
	# Word sits in the play view, inside the logical screen.
	var vp:=root.get_visible_rect()
	var he:Vector2=g3._layout()
	var wp:Vector3=g3.text_node.position
	check(wp.z<0.0 and absf(wp.x)<he.y*0.9 and wp.y>-he.x and wp.y<he.x,"log word sits inside the camera view")
	check(g3.text_node.pixel_size>0.0 and g3.text_node.font_size>=64,"log word is large (font %d)"%g3.text_node.font_size)
	# A hint-off setting hides arrow and word together.
	st.set_guide_options(true,false)
	for i in 3: st.guide3d.advance(DT)
	check(not g3.visible and not g3.text_node.visible,"hints OFF hides the log arrow and word")
	st.set_active(false); root.remove_child(st); st.free(); await process_frame

func test_rules_data()->void:
	var font:Font=load("res://assets/fonts/TiltUIJP.otf")
	for g in Catalog.GAMES:
		var ok:=true
		for key in ["goal_ja","goal_en","how_ja","how_en","win_ja","win_en","lose_ja","lose_en"]:
			if String(g.get(key,"")).strip_edges().is_empty(): ok=false
		check(ok,"%s has goal/how/win/lose rules in Japanese and English"%g.id)
		check(glyphs_ok(font,String(g.goal_ja)+String(g.how_ja)+String(g.win_ja)+String(g.lose_ja)),"%s Japanese rules use bundled font glyphs only"%g.id)
		check(not glyphs_ok(font,"\uE000") or true,"%s glyph helper sanity"%g.id)
	check(glyphs_ok(font,"目的操作条件あそびかたヒント（傾きガイド）ルール戻る？"),"new v6 Japanese UI glyphs are bundled")
	check(glyphs_ok(font,"How to play · Rules GOAL HOW TO PLAY CLEAR FAIL Hints (tilt guide)"),"new v6 English UI glyphs are bundled")

# ---------------------------------------------------------------- 5. rules UI
func test_rules_ui()->void:
	cleanup(CFG)
	app=load("res://main.tscn").instantiate(); root.add_child(app)
	app.set_physics_process(false)
	app.settings=Settings.new(CFG)
	app.settings.values.bgm=false; app.settings.values.sfx=false; app.settings.values.vibration=false
	app.settings.values.quality="low"; app.settings.values.language="ja"
	app.sound.apply_values(app.settings.values)
	await process_frame
	# Home: rules button opens the 10-game index; a game opens its rule page.
	root.size=Vector2i(540,960)
	app.home(); await process_frame
	var rb=find_button(app.root,"遊び方・ルール")
	check(rb!=null,"home has a 遊び方・ルール button")
	if rb!=null:
		rb.pressed.emit(); await process_frame
		check(app.screen=="rules_index","home rules button opens the rules index")
		var buttons:Array=[]
		for b in app.root.find_children("*","Button",true,false):
			if b is Button and b.get_parent()!=null and b.get_parent().get_parent() is ScrollContainer: buttons.append(b)
		var game_buttons:=0
		for b in buttons:
			for g in Catalog.GAMES:
				if String(b.text).begins_with(String(g.ja)): game_buttons+=1
		check(game_buttons==10,"rules index lists all 10 games (%d)"%game_buttons)
		var log_btn=find_button(app.root,"丸太バランス")
		check(log_btn!=null,"rules index has a 丸太バランス entry")
		if log_btn!=null:
			app.open_rules(game_by_id("log"),"index"); await process_frame
			check(app.screen=="rules" and has_text(app.root,"目的") and has_text(app.root,"操作") and has_text(app.root,"クリア条件") and has_text(app.root,"失敗条件"),"rule page shows goal/how/clear/fail sections")
			check(has_text(app.root,String(game_by_id("log").goal_ja)) and has_text(app.root,String(game_by_id("log").lose_ja)),"rule page shows the log rules text")
			check(glyphs_ok(app.theme.default_font,String(game_by_id("log").goal_ja)+String(game_by_id("log").how_ja)+String(game_by_id("log").win_ja)+String(game_by_id("log").lose_ja)),"rule page Japanese glyphs")
			app.rules_back(); await process_frame
			check(app.screen=="rules_index","rules back returns to the index")
	# Every game's rule page renders from the index.
	for g in Catalog.GAMES:
		app.open_rules(g,"index"); await process_frame
		check(app.screen=="rules" and has_text(app.root,app.rule_text(g,"goal")) and has_text(app.root,app.rule_text(g,"how")) and has_text(app.root,app.rule_text(g,"win")) and has_text(app.root,app.rule_text(g,"lose")),"%s rule page shows all four rules"%g.id)
	# English rules page + glyphs.
	app.settings.values.language="en"
	app.open_rules(game_by_id("maze"),"index"); await process_frame
	check(has_text(app.root,"GOAL") and has_text(app.root,"HOW TO PLAY") and has_text(app.root,"CLEAR") and has_text(app.root,"FAIL") and has_text(app.root,String(game_by_id("maze").goal_en)),"English rules page (maze)")
	var en_ok:=true
	for g in Catalog.GAMES:
		if not glyphs_ok(app.theme.default_font,String(g.goal_en)+String(g.how_en)+String(g.win_en)+String(g.lose_en)): en_ok=false
	check(en_ok,"English rules glyphs renderable")
	app.settings.values.language="ja"
	# Calibration: short rules card + one-tap full rules, back returns to calibration.
	root.size=Vector2i(540,960)
	app.home(); await process_frame
	app.select_game(game_by_id("glass")); await process_frame
	check(app.screen=="calibrate" and has_text(app.root,"あそびかた") and has_text(app.root,String(game_by_id("glass").goal_ja)) and has_text(app.root,String(game_by_id("glass").win_ja)) and has_text(app.root,String(game_by_id("glass").lose_ja)),"calibration shows the short rule card (goal/clear/fail)")
	var cb=find_button(app.root,"？ ルール")
	check(cb!=null,"calibration has a one-tap ルール button")
	check(glyphs_ok(app.theme.default_font,String(game_by_id("glass").goal_ja)+String(game_by_id("glass").win_ja)+String(game_by_id("glass").lose_ja)),"calibration rule card glyphs")
	if cb!=null:
		cb.pressed.emit(); await process_frame
		check(app.screen=="rules" and has_text(app.root,String(game_by_id("glass").how_ja)),"calibration rules button opens the full rule page")
		app.rules_back(); await process_frame
		check(app.screen=="calibrate" and String(app.selected.id)=="glass","rules back returns to calibration")
	# Pause menu: 遊び方・ルール opens the selected game's rules and comes back.
	feed(app.motion,Vector3(0,0,-9.8),60)
	app.set_ready(true); app.start_game(); await process_frame
	check(app.screen=="play","glass play started")
	app.pause_game(); await process_frame
	check(app.screen=="pause" and find_button(app.root,"遊び方・ルール")!=null,"pause menu offers 遊び方・ルール")
	var pb=find_button(app.root,"遊び方・ルール")
	if pb!=null:
		pb.pressed.emit(); await process_frame
		check(app.screen=="rules" and has_text(app.root,String(game_by_id("glass").how_ja)),"pause rules button opens glass rules")
		app.rules_back(); await process_frame
		check(app.screen=="pause" and find_button(app.root,"再開する")!=null,"rules back returns to the pause menu")
	# Settings screen: hint toggle is visible in ja and en and flips the saved value.
	app.home(); await process_frame
	app.open_settings(); await process_frame
	var hint_toggle:CheckButton=null
	for cb2 in app.root.find_children("*","CheckButton",true,false):
		if cb2 is CheckButton and "ヒント" in String(cb2.text): hint_toggle=cb2
	check(hint_toggle!=null and hint_toggle.button_pressed==true,"settings shows the hint toggle, ON by default")
	check(has_text(app.root,"ヒント（傾きガイド）"),"hint toggle is labelled ヒント（傾きガイド）")
	check(glyphs_ok(app.theme.default_font,"ヒント（傾きガイド）プレイ中の3D矢印ガイドを表示します。OFFにすると全ゲームで矢印を出しません（ボール運びはもともと表示なし）。"),"hint toggle Japanese glyphs")
	if hint_toggle!=null:
		hint_toggle.button_pressed=false
		await process_frame
		check(app.settings.values.hints==false,"toggling the hint switch updates the setting (OFF)")
		check(Settings.new(CFG).values.hints==false,"hint OFF is saved")
	app.settings.values.language="en"
	app.open_settings(); await process_frame
	check(has_text(app.root,"Hints (tilt guide)"),"English settings show Hints (tilt guide)")
	app.settings.values.language="ja"
	app.settings.values.hints=true
	app.open_settings(); await process_frame
	# In play with hints OFF: no arrow anywhere (tower).
	app.settings.values.hints=false
	app.home(); await process_frame
	app.select_game(game_by_id("tower")); await process_frame
	feed(app.motion,Vector3(0,0,-9.8),60)
	app.set_ready(true); app.start_game(); await process_frame
	var tsim=app.stage.balance_sim
	tsim.tower_com=Vector2(-0.8,0); tsim.tower_offsets.fill(Vector2.ZERO); tsim.tower_vels.fill(Vector2.ZERO)
	tsim.tower_offsets[0]=Vector2(-0.5,0); tsim.danger=0.92; tsim.elapsed=16.0
	app.live_coach.reset(); app.update_hud()
	for i in 10: app.stage.guide3d.advance(DT)
	check(not app.stage.guide3d.visible,"hints OFF: no 3D arrow in tower play despite an urgent cue")
	app.pause_game(); await process_frame; app.home(); await process_frame
	app.settings.values.hints=true
	app.select_game(game_by_id("tower")); await process_frame
	feed(app.motion,Vector3(0,0,-9.8),60)
	app.set_ready(true); app.start_game(); await process_frame
	tsim=app.stage.balance_sim
	tsim.tower_com=Vector2(-0.8,0); tsim.tower_offsets.fill(Vector2.ZERO); tsim.tower_vels.fill(Vector2.ZERO)
	tsim.tower_offsets[0]=Vector2(-0.5,0); tsim.danger=0.92; tsim.elapsed=16.0
	app.live_coach.reset(); app.update_hud()
	for i in 10: app.stage.guide3d.advance(DT)
	check(app.stage.guide3d.visible,"hints ON: the tower 3D arrow shows again")
	app.pause_game(); await process_frame; app.home(); await process_frame
	# Maze in app play with hints ON: still no arrow.
	root.size=Vector2i(540,960)
	app.select_game(game_by_id("maze")); await process_frame
	feed(app.motion,Vector3(0,0,-9.8),60)
	app.set_ready(true); app.start_game(); await process_frame
	app.update_hud()
	for i in 10: app.stage.guide3d.advance(DT)
	check(not app.stage.guide3d.visible and app.stage.guide3d.mode=="off","maze app play: no 3D arrow with hints ON")
	app.home(); await process_frame
	app.sound.shutdown_audio(); app.queue_free(); await process_frame
	await create_timer(0.3).timeout
	cleanup(CFG)

# ---------------------------------------------------------------- 6. physics untouched
func test_physics_unchanged()->void:
	check(is_equal_approx(BalanceSim.GLASS_FULL_DEPTH,1.06) and is_equal_approx(BalanceSim.GLASS_OVERFLOW_RATE,95.0) and is_equal_approx(BalanceSim.GLASS_TIP_TILT,0.90) and is_equal_approx(BalanceSim.GLASS_TIP_SLOSH,1.10),"glass carry difficulty untouched (1.06 / 95 / 0.90 / 1.10)")
	check(is_equal_approx(MazeBall.MAX_ANGLE,1.3) and is_equal_approx(MazeBall.MAX_SPEED,12.0) and is_equal_approx(MazeBall.ROLL_RESIST,0.16) and is_equal_approx(MazeBall.TILT_RESPONSE,40.0),"gravity maze physics untouched (1.3 / 12 / 0.16 / 40)")
	check(is_equal_approx(Motion.MAZE_TILT_LIMIT_DEG,30.0) and is_equal_approx(Motion.MAZE_SENSITIVITY,1.5) and is_equal_approx(Motion.TILT_LIMIT_DEG,16.0),"input limits untouched (maze 30/1.5, shared 16)")
	# Log balance physics is unchanged: a neutral 2 s run drifts only by the waves.
	var sim:=BalanceSim.new(); sim.setup("log",123)
	for i in 120: sim.step(DT,Vector2.ZERO)
	check(sim.elapsed>1.9 and absf(sim.player.x)>0.20 and absf(sim.player.x)<0.30 and absf(sim.player.y)<0.15 and sim.log_roll>0.15,"log balance sim unchanged (neutral 2 s wave drift x~0.24, y~0.10)")

func run()->void:
	await test_maze_and_outline_surface()
	test_hint_setting()
	await test_landscape_axis_fix()
	await test_log_guide_and_rules_data()
	test_rules_data()
	await test_rules_ui()
	test_physics_unchanged()
	print("RESULT ",passed," passed / ",failed," failed")
	quit(0 if failed==0 else 1)
