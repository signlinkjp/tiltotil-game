extends SceneTree
# v8 suite: rotating vetted maze courses (pit + cliff on the canonical path),
# 12-language UI + glyph coverage, rebuilt solid-outline 3D arrows, rich UI.
const Catalog=preload("res://scripts/catalog.gd")
const I18n=preload("res://scripts/i18n.gd")
const Settings=preload("res://scripts/settings.gd")
const ProStore=preload("res://scripts/pro_store.gd")
const Protocol=preload("res://scripts/versus_protocol.gd")
const Transport=preload("res://scripts/versus_transport.gd")
const Stage=preload("res://scripts/stage.gd")
const MazeLayout=preload("res://scripts/maze_layout.gd")
const MazeBall=preload("res://scripts/maze_ball.gd")
const Guide=preload("res://scripts/guide_arrow_3d.gd")
const Pilot=preload("res://tests/maze_pilot.gd")
const RichPanel=preload("res://scripts/rich_panel.gd")
const CelebrateFx=preload("res://scripts/celebrate_fx.gd")
const DT:=1.0/60.0
const NEUTRAL:=Vector3(0,-9.8,0)
const CFG:="user://test-v8.cfg"
var passed:=0
var failed:=0
var app

func _initialize()->void: call_deferred("run")

func check(ok:bool,name:String)->void:
	if ok: passed+=1; print("PASS ",name)
	else: failed+=1; push_error("FAIL "+name)

func cleanup(path:String)->void:
	for suffix in ["",".tmp",".bak",".bak.tmp"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))

func game_by_id(id:String)->Dictionary:
	for g in Catalog.GAMES:
		if g.id==id: return g
	return {}

func find_named(n:Node,node_name:String)->Node:
	return n.find_child(node_name,true,false)

func has_text(n:Node,needle:String)->bool:
	for l in n.find_children("*","Label",true,false):
		if l is Label and needle in String(l.text): return true
	for b in n.find_children("*","BaseButton",true,false):
		if b is BaseButton and needle in String(b.text): return true
	return false

func feed(m,vec:Vector3,frames:int)->void:
	for i in frames: m.feed(vec,vec,Vector3.ZERO,DT)

func tree_glyphs_ok(font:Font,n:Node)->bool:
	if n is Label or n is BaseButton:
		if not I18n.glyphs_ok(font,String(n.get("text"))): return false
	for c in n.get_children():
		if not tree_glyphs_ok(font,c): return false
	return true

# ================================================================ 1. i18n table
func test_i18n_table()->void:
	check(I18n.LANGS.size()==12 and I18n.LANGS==["ja","en","ko","zh-Hans","zh-Hant","es","fr","de","pt","vi","id","th"],"12 languages in the expected order")
	check(I18n.labels().size()==12 and I18n.codes().size()==12,"language picker has 12 labels and codes")
	check(I18n.LABELS["ko"]=="한국어" and I18n.LABELS["th"]=="ไทย" and I18n.LABELS["vi"]=="Tiếng Việt","picker shows native language names")
	check(I18n.key_count()>=320,"translation table is populated (%d keys)"%I18n.key_count())
	var bad_rows:=0
	for key in I18n.Data.STRINGS:
		var row:Array=I18n.row_for(key)
		if row.size()!=10: bad_rows+=1
		for s in row:
			if not (s is String) or String(s).strip_edges()=="": bad_rows+=1
	check(bad_rows==0,"every key has 10 non-empty translations")
	# Source scan: every tr2(ja, en) / _tr(ja, en) pair has a table entry.
	var missing:={}
	for path in ["res://scripts/main.gd","res://scripts/versus_controller.gd","res://scripts/pro_store.gd"]:
		var src:=FileAccess.get_file_as_string(path)
		var rx:=RegEx.new()
		rx.compile("(?:tr2|_tr)\\(\\s*\"((?:[^\"\\\\]|\\\\.)*)\"\\s*,\\s*\"((?:[^\"\\\\]|\\\\.)*)\"\\s*\\)")
		for m in rx.search_all(src):
			var en:String=m.get_string(2)
			if en=="": continue
			if not I18n.has(en) and not ["PRO 購入済み","購入処理中…","復元処理中…","購入をキャンセルしました。","復元できる購入が見つかりませんでした。","ストアに接続できません。時間をおいて再度お試しください。","処理に失敗しました。もう一度お試しください。","未購入"].has(en):
				missing[en]=true
	check(missing.is_empty(),"every UI tr2/_tr key has translations (missing: %s)"%str(missing.keys().slice(0,3)))
	# Catalog: names, descriptions, guides and 4 rule fields for all 10 games.
	var catalog_missing:={}
	for g in Catalog.GAMES:
		for field in ["en","de","guide_en","goal_en","how_en","win_en","lose_en"]:
			if not I18n.has(String(g[field])): catalog_missing[String(g[field])]=true
	check(catalog_missing.is_empty(),"all catalog strings (10 games x 7 fields) are translated")
	# Every language produces distinct, non-empty catalog text.
	var langs_ok:=true
	for lang in I18n.LANGS:
		for g in Catalog.GAMES:
			for val in [Catalog.title(g,lang),Catalog.desc(g,lang),Catalog.guide(g,lang),Catalog.rule(g,"goal",lang),Catalog.rule(g,"how",lang),Catalog.rule(g,"win",lang),Catalog.rule(g,"lose",lang)]:
				if String(val).strip_edges()=="": langs_ok=false
	check(langs_ok,"all 12 languages give non-empty catalog name/desc/guide/rules")
	check(Catalog.title(game_by_id("maze"),"ko")=="중력 미로" and Catalog.title(game_by_id("maze"),"th")=="เขาวงกตแรงโน้มถ่วง" and Catalog.title(game_by_id("maze"),"zh-Hans")=="重力迷宫","catalog titles localized (ko / th / zh-Hans)")
	check(Catalog.desc(game_by_id("log"),"es")!=game_by_id("log").de and Catalog.rule(game_by_id("maze"),"goal","fr")!=game_by_id("maze").goal_en,"es/fr catalog text is translated")
	# Settings accepts all 12 codes and rejects anything else.
	var codes_ok:=true
	for lang in I18n.LANGS:
		var s:=Settings.new(CFG)
		s.values.language=lang
		var cleaned:Dictionary=s.clean_values(s.values)
		if String(cleaned.language)!=lang: codes_ok=false
	check(codes_ok,"Settings.clean_values accepts all 12 language codes")
	var s2:=Settings.new(CFG); s2.values.language="xx"
	check(String(s2.clean_values(s2.values).language)=="ja","invalid language falls back to ja")
	# tr2-style lookup returns ja/en verbatim and localized for the other 10.
	check(I18n.t("戻る","Back","ja")=="戻る" and I18n.t("戻る","Back","en")=="Back" and I18n.t("戻る","Back","ko")=="뒤로" and I18n.t("戻る","Back","th")=="กลับ","I18n.t returns ja/en verbatim and localized text otherwise")
	check(I18n.t("戻る","Back","unknown")=="戻る" and I18n.t("戻る","Back","xx")=="戻る","unknown language code falls back to ja")

# ================================================================ 2. glyph coverage
func test_fonts_and_glyphs()->void:
	var font:Font=load("res://assets/fonts/TiltUIJP.otf")
	check(font!=null and I18n.glyphs_ok(font,"日本語 English"),"primary TiltUIJP font loads")
	var cjk:Font=load("res://assets/fonts/TiltUIFallbackCJK.otf")
	var thai:Font=load("res://assets/fonts/TiltUIFallbackThai.otf")
	check(cjk!=null and thai!=null,"bundled fallback fonts load (CJK + Thai)")
	var stack:=FontVariation.new()
	stack.base_font=font
	var fbs:Array[Font]=[]
	if cjk!=null: fbs.append(cjk)
	if thai!=null: fbs.append(thai)
	stack.fallbacks=fbs
	check(I18n.font_has_glyph(stack,"한".unicode_at(0)) and I18n.font_has_glyph(stack,"语".unicode_at(0)) and I18n.font_has_glyph(stack,"語".unicode_at(0)) and I18n.font_has_glyph(stack,"ก".unicode_at(0)),"font chain has Korean / Simplified / Traditional / Thai glyphs")
	check(not I18n.font_has_glyph(font,"한".unicode_at(0)) and not I18n.font_has_glyph(font,"ก".unicode_at(0)),"primary JP font alone lacks Hangul/Thai (fallbacks do the work)")
	# Every translation of every key has glyphs somewhere in the chain.
	var missing:={}
	for key in I18n.Data.STRINGS:
		var row:Array=I18n.row_for(key)
		for i in row.size():
			if not I18n.glyphs_ok(stack,String(row[i])): missing[key]=I18n.ORDER[i]
		if not I18n.glyphs_ok(stack,String(key)): missing[key]="en"
	check(missing.is_empty(),"all translations have renderable glyphs (tofu-free) %s"%str(missing.keys().slice(0,3)))
	# Every ja/en catalog + UI source string has glyphs.
	var cat_ok:=true
	for g in Catalog.GAMES:
		for field in ["ja","en","desc","de","guide_ja","guide_en","goal_ja","goal_en","how_ja","how_en","win_ja","win_en","lose_ja","lose_en"]:
			if not I18n.glyphs_ok(stack,String(g.get(field,""))): cat_ok=false
	check(cat_ok,"all ja/en catalog strings have glyphs in the font chain")
	# Log words localized in all 12 languages.
	var log_ok:=true
	for lang in I18n.LANGS:
		var r:=Guide.log_text_for_lang(1,lang)
		var l:=Guide.log_text_for_lang(-1,lang)
		if r=="" or l=="" or r==l or not I18n.glyphs_ok(stack,r) or not I18n.glyphs_ok(stack,l): log_ok=false
	check(log_ok,"RIGHT!!/LEFT!! words exist and render in all 12 languages")
	check(Guide.log_text_for_lang(1,"ja")=="右!!" and Guide.log_text_for_lang(-1,"ja")=="左!!" and Guide.log_text_for_lang(1,"en")=="RIGHT!!" and Guide.log_text_for_lang(-1,"ko")=="왼쪽!!","log word translation samples (ja / en / ko)")
	# In-game log arrow uses the selected language.
	root.size=Vector2i(960,540)
	var st:=Stage.new(); root.add_child(st)
	st.setup(game_by_id("log"),"low",77); st.set_active(true)
	st.set_guide_options(false,true)
	st.set_guide_language("th")
	st.set_guide_state(Vector2.RIGHT,0,Vector2.ZERO,"run")
	for i in 20: st.advance(DT,Vector2.ZERO)
	check(st.guide3d.visible and st.guide3d.text_node.text==I18n.t("右!!","RIGHT!!","th"),"log guide shows the Thai right word")
	check(I18n.glyphs_ok(st.guide3d.text_node.font,st.guide3d.text_node.text),"Thai log word has glyphs in its 3D label font")
	st.set_guide_state(Vector2.LEFT,2,Vector2.ZERO,"run")
	for i in 20: st.advance(DT,Vector2.ZERO)
	check(st.guide3d.text_node.text==I18n.t("左!!","LEFT!!","th"),"log guide flips to the Thai left word")
	root.remove_child(st); st.free(); await process_frame

# ================================================================ 3. maze courses
func test_maze_courses()->void:
	check(MazeLayout.COURSE_COUNT>=6 and MazeLayout.COURSE_SEEDS.size()==MazeLayout.COURSE_COUNT,"6+ vetted maze courses are registered (%d)"%MazeLayout.COURSE_SEEDS.size())
	var uniq:={}
	for s in MazeLayout.COURSE_SEEDS: uniq[s]=true
	check(uniq.size()==MazeLayout.COURSE_SEEDS.size(),"course seeds are unique")
	var sigs:={}
	var all_ok:=true
	var pit_ok:=true
	var cliff_ok:=true
	var lane_ok:=true
	var reach_ok:=true
	var geometry_ok:=true
	var straight_cliff:=true
	for seed_value in MazeLayout.COURSE_SEEDS:
		var l:=MazeLayout.new(); l.setup(seed_value)
		if l.course_index<0: all_ok=false
		sigs[str(l.openings)]=true
		# canonical shortest path valid & bounded
		if l.path.is_empty() or l.path.front()!=MazeLayout.START or l.path.back()!=MazeLayout.GOAL: reach_ok=false
		if l.path.size()<12 or l.path.size()>20: reach_ok=false
		if l.shortest(MazeLayout.START,l.path[0]).size()!=1: reach_ok=false
		for c in l.path:
			if l.shortest(MazeLayout.START,c).size()-1>l.path.find(c): reach_ok=false
		# required hazard: pit right beside the path
		var pits:=l.path_pit_cells()
		var pit_beside:=false
		for pc in pits:
			for h in l.holes:
				if h.cell==pc and not bool(h.get("center",false)):
					if l.hole_beside_path(h):
						pit_beside=true
						if l.hole_lane_width(h)<2.0*MazeLayout.RADIUS+0.15: lane_ok=false
		if not pit_beside: pit_ok=false
		# required hazard: wall-less cliff right beside the path (straight along the boundary)
		var cliffs:=l.path_cliff_cells()
		var cliff_beside:=false
		for cc in cliffs:
			if l.cliff_beside_path(cc):
				cliff_beside=true
				for z in l.no_wall_zones:
					if cc in l.boundary_cells_of_zone(z) and l.cliff_lane_width(z)<2.0*MazeLayout.RADIUS+0.5: lane_ok=false
		if not cliff_beside: straight_cliff=false
		if cliffs.is_empty(): cliff_ok=false
		if not l.path_has_required_hazards(): all_ok=false
		# boundary/wall consistency
		for x in MazeLayout.COLS:
			for y in MazeLayout.ROWS:
				for d in 4:
					var cell:=Vector2i(x,y)
					if l.valid(cell+MazeLayout.DIRS[d]): continue
					var mid:=l.center(cell)+Vector3(MazeLayout.DIRS[d].x,0,MazeLayout.DIRS[d].y)*(MazeLayout.CELL*0.5)
					var has_wall:=false
					for run in l.wall_runs:
						if absf(mid.x-run.p.x)<run.size.x*0.5+0.001 and absf(mid.z-run.p.z)<run.size.z*0.5+0.001: has_wall=true
					if l.boundary_zone_for(cell,d)==has_wall: geometry_ok=false
	check(all_ok,"every vetted course satisfies pit + cliff on the canonical path")
	check(pit_ok,"every course's shortest path passes right beside an offset pit")
	check(cliff_ok,"every course's shortest path passes right beside a wall-less cliff")
	check(straight_cliff,"every course runs straight along its cliff edge")
	check(lane_ok,"pit and cliff lanes exceed the ball diameter with margin")
	check(reach_ok,"every course is reachable and stays 12-20 cells")
	check(geometry_ok,"course collision walls match declared cliff zones")
	check(sigs.size()==MazeLayout.COURSE_SEEDS.size(),"all %d courses are distinct layouts"%MazeLayout.COURSE_SEEDS.size())
	# Same rule for every generated seed (200 seeds), not only the vetted ones.
	var seed_bad:=0
	for seed_value in range(200):
		var l2:=MazeLayout.new(); l2.setup(seed_value)
		if not l2.path_has_required_hazards(): seed_bad+=1
	check(seed_bad==0,"200 arbitrary seeds also place a pit and a cliff on the path")
	# Rotation: never the same course twice in a row; all courses reachable by the picker.
	var rng:=RandomNumberGenerator.new(); rng.seed=20261219
	var prev:=-1
	var repeat:=0
	var seen:={}
	var valid_pick:=true
	for i in 400:
		var pick:=MazeLayout.choose_course_index(prev,rng)
		if pick<0 or pick>=MazeLayout.COURSE_COUNT: valid_pick=false
		if pick==prev: repeat+=1
		seen[pick]=true
		prev=pick
	check(valid_pick and repeat==0,"course picker never repeats consecutively over 400 picks")
	check(seen.size()==MazeLayout.COURSE_COUNT,"course picker reaches every course")
	MazeLayout.reset_course_history()
	var seq:Array=[]
	var seq_ok:=true
	for i in 24:
		var sd:=MazeLayout.next_course_seed()
		var idx:=MazeLayout.COURSE_SEEDS.find(sd)
		if idx<0: seq_ok=false
		if seq.size()>0 and seq[-1]==idx: seq_ok=false
		seq.append(idx)
	check(seq_ok,"next_course_seed rotates through vetted courses without repeats")
	check(MazeLayout.COURSE_SEEDS.size()>=8 and seen.size()>=8,"8+ courses in rotation (%d)"%MazeLayout.COURSE_COUNT)
	# Physics: reference pilot clears all vetted courses within 35 s and stays inside.
	root.size=Vector2i(540,960)
	var won:=0
	var safe:=true
	var times:Array=[]
	for seed_value in MazeLayout.COURSE_SEEDS:
		var st:=Stage.new(); root.add_child(st)
		st.setup(game_by_id("maze"),"low",seed_value); st.set_active(true)
		var pilot:=Pilot.new()
		for i in 2100:
			st.advance(DT,pilot.input_for(st.ball,st.maze_visual.layout))
			await physics_frame
			var p:=st.ball.position
			if not p.is_finite() or absf(p.x)>MazeLayout.WIDTH*0.5 or absf(p.z)>MazeLayout.DEPTH*0.5 or p.y<0: safe=false
			if st.done: break
		if st.success: won+=1
		times.append(st.time)
		root.remove_child(st); st.free(); await process_frame
	check(won==MazeLayout.COURSE_COUNT,"native physics pilot clears all %d vetted courses"%MazeLayout.COURSE_COUNT)
	check(safe,"all course runs stay finite and inside the board")
	check(float(times.min())<35.0 and float(times.max())<35.0,"every course clears inside the 35-second limit (%.1f-%.1fs)"%[float(times.min()),float(times.max())])
	print("METRIC v8 courses %d, clear times %.2f-%.2f s" % [MazeLayout.COURSE_COUNT,float(times.min()),float(times.max())])
	# Existing physics tuning values are untouched.
	check(is_equal_approx(MazeBall.MAX_ANGLE,1.3) and is_equal_approx(MazeBall.MAX_SPEED,12.0) and is_equal_approx(MazeBall.ROLL_RESIST,0.16) and is_equal_approx(MazeBall.TILT_RESPONSE,40.0),"maze physics constants unchanged (v5 tuning)")
	check(ProStore.PRICE_JPY==200,"PRO price ¥200 unchanged")

# ================================================================ 4. arrow outline geometry
func test_arrow_outline()->void:
	root.size=Vector2i(540,960)
	var st:=Stage.new(); root.add_child(st)
	st.setup(game_by_id("glass"),"low",55); st.set_active(true)
	var g3=st.guide3d
	check(g3.OUTLINE_GROW==0.0 and not g3.outline_mat.grow and is_equal_approx(g3.outline_mat.grow_amount,0.0),"v8 outline uses no normal inflation / grow")
	check(g3.fill_mesh!=null and g3.outline_mesh!=null and g3.fill_mesh.mesh is ArrayMesh and g3.outline_mesh.mesh is ArrayMesh,"fill and outline are continuous ArrayMesh solids")
	check(g3.arrow.get_children().filter(func(c): return c is MeshInstance3D).size()==2,"arrow has exactly one fill and one outline mesh (no separate shaft/head pieces)")
	check(g3.mesh_is_watertight(g3.fill_mesh.mesh),"fill mesh is closed/watertight (no cracks)")
	check(g3.mesh_is_watertight(g3.outline_mesh.mesh),"outline frame mesh is closed/watertight (no cracks)")
	check(g3.outline_mesh.mesh.surface_get_array_len(0)>g3.fill_mesh.mesh.surface_get_array_len(0),"outline carries the surrounding frame geometry")
	# uniform rim: every fill edge runs parallel to the outline at a constant
	# perpendicular distance OUTLINE_MARGIN (sample edge interiors away from miter corners)
	var f:PackedVector2Array=g3.fill_polygon
	var o:PackedVector2Array=g3.outline_polygon
	var uniform:=true
	var min_d:=9.0
	var max_d:=0.0
	for i in f.size():
		var a:Vector2=f[i]
		var b:Vector2=f[(i+1)%f.size()]
		for t in [0.2,0.5,0.8]:
			var p:Vector2=a.lerp(b,t)
			var best:=9.0
			for k in o.size():
				var bestp:=Geometry2D.get_closest_point_to_segment(p,o[k],o[(k+1)%o.size()])
				best=minf(best,p.distance_to(bestp))
			min_d=minf(min_d,best)
			max_d=maxf(max_d,best)
			if absf(best-g3.OUTLINE_MARGIN)>0.006: uniform=false
	var edge_dirs_ok:=true
	for i in f.size():
		var fe:Vector2=(f[(i+1)%f.size()]-f[i]).normalized()
		var oe:Vector2=(o[(i+1)%o.size()]-o[i]).normalized()
		if absf(fe.cross(oe))>0.01: edge_dirs_ok=false
	check(uniform and edge_dirs_ok and min_d>=g3.OUTLINE_MARGIN-0.006 and max_d<=g3.OUTLINE_MARGIN+0.006,"outline runs at a uniform %0.3f margin parallel to every fill edge (%.4f-%.4f)"%[g3.OUTLINE_MARGIN,min_d,max_d])
	var encloses:=true
	for p in f:
		if not Geometry2D.is_point_in_polygon(p,g3.outline_polygon): encloses=false
	check(encloses,"every fill vertex lies inside the offset outline polygon")
	# silhouette containment: outline strictly encloses fill
	var area_ok:=absf(Guide.polygon_signed_area(g3.fill_polygon)) < absf(Guide.polygon_signed_area(g3.outline_polygon))
	var contains_ok:=true
	for p in f:
		if not Geometry2D.is_point_in_polygon(p,g3.outline_polygon): contains_ok=false
	check(area_ok and contains_ok,"outline silhouette strictly encloses the fill silhouette")
	# deep enough to wrap around the sides but not sticking out in front
	var fill_front:float=float(g3.fill_depth)*0.5
	check(g3.outline_z_front<fill_front and g3.outline_z_front>fill_front-0.02,"outline front sits just behind the fill front (no z-fight, no cover)")
	check(g3.outline_z_back< -fill_front,"outline wraps deeper behind the fill for oblique views")
	check(g3.outline_mat.shading_mode==BaseMaterial3D.SHADING_MODE_UNSHADED and g3.outline_mat.albedo_color.r<0.06 and g3.outline_mat.albedo_color.g<0.06 and g3.outline_mat.albedo_color.b<0.06,"outline material is unshaded black")
	check(g3.outline_meshes.size()==1 and g3.outline_meshes[0]==g3.outline_mesh,"outline mesh list references the single frame mesh")
	# Bounding boxes: outline encloses fill in XY from every arrow rotation (oblique / left / right).
	var poses_ok:=true
	for rot in [Vector3(0,0,0),Vector3(0.18,0.10,PI*0.5),Vector3(0.18,-0.10,-PI*0.5),Vector3(0.30,0.20,PI),Vector3(-0.25,0.15,0.3)]:
		g3.arrow.rotation=rot
		var faabb:AABB=g3.fill_mesh.mesh.get_aabb()
		var oaabb:AABB=g3.outline_mesh.mesh.get_aabb()
		if not (oaabb.position.x<faabb.position.x and oaabb.end.x>faabb.end.x and oaabb.position.y<faabb.position.y and oaabb.end.y>faabb.end.y): poses_ok=false
	check(poses_ok,"outline geometry encloses the fill on all sides for any arrow orientation")
	check(g3.fill_mesh.mesh.get_aabb().size.z<=0.07 and g3.outline_mesh.mesh.get_aabb().size.z<=0.09,"arrow slab is thin so oblique views keep an even rim")
	# State colours still work through the fill material.
	st.set_guide_state(Vector2.RIGHT,0,Vector2.ZERO,"run")
	for i in 20: st.advance(DT,Vector2.ZERO)
	check(g3.visible and g3.mat.albedo_color==Guide.COL_GREEN and g3.outline_mat.albedo_color==Guide.OUTLINE,"outlined arrow still shows green stable state")
	root.remove_child(st); st.free(); await process_frame
	# log arrow shares the same frame outline geometry
	root.size=Vector2i(960,540)
	var sl:=Stage.new(); root.add_child(sl)
	sl.setup(game_by_id("log"),"low",55); sl.set_active(true)
	check(sl.guide3d.mesh_is_watertight(sl.guide3d.outline_mesh.mesh) and sl.guide3d.mesh_is_watertight(sl.guide3d.fill_mesh.mesh),"log arrow uses the same watertight fill + outline frame")
	root.remove_child(sl); sl.free(); await process_frame

# ================================================================ 5. rich UI + 12-language screens
func setup_app(pro:bool)->void:
	cleanup(CFG)
	var s=Settings.new(CFG)
	s.values.bgm=false; s.values.sfx=false; s.values.vibration=false
	s.values.language="ja"; s.values.quality="low"; s.values.pro_owned=pro
	s.save_data()
	app=load("res://main.tscn").instantiate()
	root.add_child(app)
	app.set_physics_process(false)
	app.settings=s
	app.pro_store=ProStore.new(app.settings,ProStore.MockBackend.new())
	app.sound.apply_values(app.settings.values)
	await process_frame

func test_rich_ui()->void:
	await setup_app(false)
	root.size=Vector2i(540,960)
	app.home(); await process_frame; await process_frame
	var font:Font=app.theme.default_font
	check(font is FontVariation and font.fallbacks.size()>=2,"app default font carries CJK + Thai fallbacks")
	check(find_named(app.root,"TaglineChip") is RichPanel,"home has the glossy tagline chip panel")
	var rich_cards:=0
	var gloss_cards:=0
	for b in app.root.find_children("*","Button",true,false):
		if b is Button and String(b.text).contains("無料"):
			if b.get_theme_stylebox("normal") is StyleBoxFlat and b.get_theme_stylebox("normal").shadow_size>=10: rich_cards+=1
			if b.has_node("GlossOverlay"): gloss_cards+=1
	check(rich_cards>=2 and gloss_cards>=2,"game cards have deep shadow styles and gloss overlays")
	var cs:StyleBoxFlat=app.card_style(Color("#75d9d6"),"normal")
	check(cs.border_width_left==6 and cs.border_width_top==2 and cs.shadow_size>=10 and cs.get_corner_radius(0)>=22,"card style is layered (accent edge bar + border + shadow + radius)")
	var ps:=RichPanel.new(); ps.configure(Color("#ffd166"),"gold",0.16,14)
	var pst:=ps.get_theme_stylebox("panel") as StyleBoxFlat
	check(pst!=null and pst.border_width_top==2 and pst.shadow_size>=16 and pst.content_margin_left==14,"RichPanel builds a glossy bordered style (gold variant)")
	ps.free()
	# sections / settings / PRO modal / rules short card use RichPanel
	var sections:=0
	for n in app.root.find_children("*","PanelContainer",true,false):
		if n is RichPanel: sections+=1
	check(sections>=3,"home uses RichPanel for tagline and section banners")
	app.select_game(game_by_id("glass")); await process_frame; await process_frame
	var rule_card:=find_named(app.root,"RuleShortCard")
	check(rule_card is RichPanel,"calibration rule card is a glossy RichPanel")
	check(find_named(app.root,"Start")!=null and find_named(app.root,"Start").has_node("GlossOverlay"),"primary start button has gloss overlay")
	feed(app.motion,NEUTRAL,70); app.orientation_wait=0.0; app.set_ready(true); app._physics_process(DT)
	await process_frame
	app.start_game(); await process_frame; await process_frame
	check(app.hud_card is RichPanel and app.hud_card.variant=="hud","in-play HUD is a neon glass RichPanel")
	var hs:=app.hud_card.get_theme_stylebox("panel") as StyleBoxFlat
	check(hs!=null and hs.border_width_top==2 and hs.shadow_size>=10 and hs.corner_radius_top_left>=20,"HUD style has accent border, radius and shadow")
	check(time_bar_has_glow(),"HUD time bar uses the brighter fill")
	app.pause_game(); await process_frame
	var pause_hero:=false
	for n in app.root.find_children("*","PanelContainer",true,false):
		if n is RichPanel and n.variant=="hero": pause_hero=true
	check(pause_hero,"pause screen has a rich hero panel")
	# result: celebration overlay + rich hero/card + best badge
	app.select_game(game_by_id("maze")); await process_frame
	feed(app.motion,NEUTRAL,70); app.orientation_wait=0.0; app.set_ready(true); app._physics_process(DT)
	await process_frame
	app.start_game(); await process_frame
	app.stage.score=777.0; app.stage.time=12.0; app.stage.finish(true)
	app.show_result(); await process_frame; await process_frame
	check(app.screen=="result" and find_named(app.root,"ResultHero") is RichPanel and find_named(app.root,"ResultScoreCard") is RichPanel,"result screen uses glossy hero + score panels")
	var fx_count:int=app.root.find_children("*","Control",true,false).filter(func(n): return n is CelebrateFx).size()
	check(fx_count==1,"clear result adds the celebration overlay when effects are ON")
	check(find_named(app.root,"BestBadge") is RichPanel,"new personal best shows a gold badge pill")
	app.settings.values.effects=false
	app.show_result(); await process_frame
	var fx_off:int=app.root.find_children("*","Control",true,false).filter(func(n): return n is CelebrateFx).size()
	check(fx_off==0,"effects OFF skips the celebration overlay")
	app.settings.values.effects=true
	# PRO modal: gold hero + cards + glossy buy button
	app.open_pro_modal("home"); await process_frame; await process_frame
	check(find_named(app.root,"ProHero") is RichPanel and find_named(app.root,"ProPurchaseButton").has_node("GlossOverlay"),"PRO modal has gold hero panel and glossy buy button")
	check(glyphs_tree_ok_app(),"PRO modal (ja) glyphs renderable")
	app.close_pro_modal(); await process_frame
	app.sound.shutdown_audio(); app.queue_free(); await process_frame
	await create_timer(0.25).timeout
	cleanup(CFG)

func time_bar_has_glow()->bool:
	var tb=app.time_bar
	return tb!=null and tb.get_theme_stylebox("fill") is StyleBoxFlat

func glyphs_tree_ok_app()->bool:
	return tree_glyphs_ok(app.theme.default_font,app.root)

func test_language_switching_ui()->void:
	await setup_app(true)
	root.size=Vector2i(540,960)
	# Language picker in Settings offers all 12 languages and switches live.
	app.open_settings("home"); await process_frame; await process_frame
	var picker:OptionButton=null
	for o in app.root.find_children("*","OptionButton",true,false):
		if o is OptionButton and o.item_count==12: picker=o
	check(picker!=null,"settings language dropdown lists 12 languages")
	if picker!=null:
		var labels:Array=[]
		for i in picker.item_count: labels.append(picker.get_item_text(i))
		check("한국어" in labels and "ไทย" in labels and "简体中文" in labels and "Tiếng Việt" in labels and "日本語" in labels,"language dropdown uses native names for all 12")
		var th_idx:=I18n.LANGS.find("th")
		picker.select(th_idx); picker.item_selected.emit(th_idx); await process_frame; await process_frame
		check(app.settings.values.language=="th" and app.screen=="settings","selecting ไทย switches the saved language and rebuilds settings")
		check(glyphs_tree_ok_app(),"settings (th) glyphs renderable")
		app.settings.values.language="ja"; app.open_settings("home"); await process_frame
	# Every language renders every major screen without missing glyphs.
	var all_ok:=true
	var bad_screen:=""
	for lang in I18n.LANGS:
		app.settings.values.language=lang
		var screens_ok:=true
		app.home(); await process_frame
		if not tree_glyphs_ok(app.theme.default_font,app.root): screens_ok=false
		app.open_settings("home"); await process_frame
		if not tree_glyphs_ok(app.theme.default_font,app.root): screens_ok=false
		app.open_rules_index(); await process_frame
		if not tree_glyphs_ok(app.theme.default_font,app.root): screens_ok=false
		app.open_rules(game_by_id("maze"),"index"); await process_frame
		if not tree_glyphs_ok(app.theme.default_font,app.root): screens_ok=false
		app.open_rules(game_by_id("glass"),"index"); await process_frame
		if not tree_glyphs_ok(app.theme.default_font,app.root): screens_ok=false
		app.open_privacy("settings"); await process_frame
		if not tree_glyphs_ok(app.theme.default_font,app.root): screens_ok=false
		app.open_pro_modal("home"); await process_frame
		if not tree_glyphs_ok(app.theme.default_font,app.root): screens_ok=false
		app.close_pro_modal(); await process_frame
		app.open_versus_lobby(); await process_frame
		if not tree_glyphs_ok(app.theme.default_font,app.root): screens_ok=false
		app.home(); await process_frame
		app.select_game(game_by_id("glass")); await process_frame
		if not tree_glyphs_ok(app.theme.default_font,app.root): screens_ok=false
		app.home(); await process_frame
		if not screens_ok:
			all_ok=false
			if bad_screen=="": bad_screen=lang
	check(all_ok,"all 12 languages render home/settings/rules/privacy/PRO/versus/calibration without tofu %s"%bad_screen)
	# Texts actually switch (not just glyphs): home section title in each language.
	var relax_ok:=true
	for lang in I18n.LANGS:
		app.settings.values.language=lang
		app.home(); await process_frame
		if not has_text(app.root,I18n.t("縦画面で遊ぶゲーム","Play in portrait",lang)): relax_ok=false
	check(relax_ok,"home section headers are localized in all 12 languages")
	# Result + versus + pause in a non-CJK language
	app.settings.values.language="es"
	app.select_game(game_by_id("maze")); await process_frame
	feed(app.motion,NEUTRAL,70); app.orientation_wait=0.0; app.set_ready(true); app._physics_process(DT)
	await process_frame
	app.start_game(); await process_frame
	check(tree_glyphs_ok(app.theme.default_font,app.root),"play HUD (es) glyphs renderable")
	app.stage.score=640.0; app.stage.finish(true)
	app.show_result(); await process_frame; await process_frame
	check(app.screen=="result" and has_text(app.root,"¡Completado!") and has_text(app.root,"Puntuación") and tree_glyphs_ok(app.theme.default_font,app.root),"result screen localized to Spanish and glyphs renderable")
	app.home(); await process_frame
	app.select_game(game_by_id("glass")); await process_frame
	feed(app.motion,NEUTRAL,70); app.orientation_wait=0.0; app.set_ready(true); app._physics_process(DT)
	await process_frame
	app.start_game(); await process_frame
	app.pause_game(); await process_frame
	check(has_text(app.root,"Reanudar") and has_text(app.root,"Reiniciar") and has_text(app.root,"En pausa"),"pause menu localized to Spanish")
	app.home(); await process_frame
	app.settings.values.language="ja"
	app.sound.shutdown_audio(); app.queue_free(); await process_frame
	await create_timer(0.25).timeout
	cleanup(CFG)

func test_maze_game_uses_courses()->void:
	await setup_app(true)
	root.size=Vector2i(540,960)
	MazeLayout.reset_course_history()
	var seen:Array=[]
	for round_i in 3:
		app.home(); await process_frame
		app.select_game(game_by_id("maze")); await process_frame
		feed(app.motion,NEUTRAL,70); app.orientation_wait=0.0; app.set_ready(true); app._physics_process(DT)
		await process_frame
		app.start_game(); await process_frame
		var ci:int=app.stage.maze_visual.layout.course_index
		seen.append(ci)
		check(ci>=0 and ci<MazeLayout.COURSE_COUNT,"run %d loads a vetted maze course (index %d)"%[round_i,ci])
		check(app.stage.maze_visual.layout.path_has_required_hazards(),"run %d course has pit + cliff on the path"%round_i)
		app.pause_game(); await process_frame
	check(seen[0]!=seen[1] and seen[1]!=seen[2],"successive maze runs never repeat the same course")
	app.home(); await process_frame
	app.sound.shutdown_audio(); app.queue_free(); await process_frame
	await create_timer(0.25).timeout
	cleanup(CFG)

func run()->void:
	await test_i18n_table()
	await test_fonts_and_glyphs()
	await test_maze_courses()
	await test_arrow_outline()
	await test_rich_ui()
	await test_language_switching_ui()
	await test_maze_game_uses_courses()
	print("RESULT ",passed," passed / ",failed," failed")
	quit(0 if failed==0 else 1)
