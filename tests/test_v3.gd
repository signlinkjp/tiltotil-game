extends SceneTree
# v3 tests: Minecraft-style voxel art, 3-level Live Coach (size/colour), and
# responsive landscape home / settings.
const Catalog=preload("res://scripts/catalog.gd")
const Settings=preload("res://scripts/settings.gd")
const Stage=preload("res://scripts/stage.gd")
const Coach=preload("res://scripts/live_coach.gd")
const Voxel=preload("res://scripts/voxel_style.gd")
const Layout=preload("res://scripts/maze_layout.gd")
var passed:=0
var failed:=0
const NEUTRAL:=Vector3(0,0,-9.8)
const CFG:="user://test-v3.cfg"

func _initialize()->void: call_deferred("run")
func check(ok:bool,name:String)->void:
	if ok: passed+=1;print("PASS ",name)
	else: failed+=1;push_error("FAIL "+name)
func feed_n(m,gravity:Vector3,acc:Vector3,gyro:Vector3,n:int)->void:
	for i in n: m.feed(gravity,acc,gyro,1.0/60.0)
func cleanup(path:String)->void:
	for suffix in ["",".tmp",".bak",".bak.tmp"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
func glyphs(font:Font,s:String)->bool:
	for ch in s:
		if ch!="\n" and not font.has_char(ch.unicode_at(0)): return false
	return true
func inside(rect:Rect2,bounds:Rect2)->bool:
	return bounds.grow(1.0).encloses(rect)
func collect(n:Node,out:Array)->void:
	out.append(n)
	for c in n.get_children(): collect(c,out)
func _texts(n:Node,out:Array)->void:
	if n is Label or n is BaseButton:
		var t:String=String(n.get("text"))
		if not t.is_empty(): out.append(t)
	for c in n.get_children(): _texts(c,out)
func _has_text(n:Node,needle:String)->bool:
	var all:Array=[];_texts(n,all)
	for t in all:
		if needle in String(t): return true
	return false
func _glyphs_ok(font:Font,n:Node)->bool:
	if n is Label or n is BaseButton:
		for ch in String(n.get("text")):
			if ch=="\n":continue
			if not font.has_char(ch.unicode_at(0)):return false
	for c in n.get_children():
		if not _glyphs_ok(font,c):return false
	return true
func _find_card(n:Node,prefix:String)->Button:
	if n is Button and String(n.text).begins_with(prefix): return n
	for c in n.get_children():
		var b:=_find_card(c,prefix)
		if b!=null: return b
	return null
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

# --- Voxel art checks ------------------------------------------------------
func _count_mesh_types(n:Node,out:Dictionary)->void:
	if n is MeshInstance3D and n.mesh!=null:
		var key:String=n.mesh.get_class()
		if n.mesh is SphereMesh: key="SphereMesh"
		elif n.mesh is BoxMesh: key="BoxMesh"
		elif n.mesh is ArrayMesh: key="ArrayMesh"
		elif n.mesh is CylinderMesh: key="CylinderMesh"
		out[key]=int(out.get(key,0))+1
	for c in n.get_children(): _count_mesh_types(c,out)
func _tex_stats(n:Node)->Dictionary:
	var stats:Dictionary={"textured":0,"nearest":0}
	var seen:Dictionary={}
	var nodes:Array=[];collect(n,nodes)
	for node in nodes:
		if node is MeshInstance3D:
			var m:Material=node.material_override
			if m is StandardMaterial3D and m.albedo_texture!=null and not seen.has(m):
				seen[m]=true
				stats.textured=int(stats.textured)+1
				if m.texture_filter==BaseMaterial3D.TEXTURE_FILTER_NEAREST: stats.nearest=int(stats.nearest)+1
	return stats

func run()->void:
	# Voxel texture kit: sharp 16x16 pixel textures with nearest filtering.
	check(Voxel.has_tex("grass_top") and Voxel.has_tex("plank") and Voxel.has_tex("brick") and Voxel.has_tex("water") and Voxel.has_tex("snow") and Voxel.has_tex("face"),"voxel pixel texture kit covers grass/plank/brick/water/snow/face")
	var vt:ImageTexture=Voxel.tex("grass_top")
	check(vt!=null and vt.get_size()==Vector2(16,16),"procedural pixel texture is 16x16")
	var vm:=StandardMaterial3D.new()
	Voxel.apply(vm,"plank")
	check(vm.albedo_texture!=null and vm.texture_filter==BaseMaterial3D.TEXTURE_FILTER_NEAREST and vm.texture_repeat,"voxel material uses TEXTURE_FILTER_NEAREST")
	# Every game world is block-built (no loose sphere/cone primitives) with crisp pixel textures.
	for data in Catalog.GAMES:
		var st:=Stage.new();root.add_child(st)
		st.setup(data,"low",123);st.set_active(true)
		var types:Dictionary={}
		_count_mesh_types(st,types)
		var stats:=_tex_stats(st)
		var ok_box:=int(types.get("BoxMesh",0))>10
		if data.id=="maze":
			# Only the steel rolling ball stays a smooth sphere; everything else is blocks.
			check(int(types.get("SphereMesh",0))==1 and ok_box and int(types.get("CylinderMesh",0))==0,data.id+" voxel world (only rolling ball is round)")
		else:
			check(int(types.get("SphereMesh",0))==0 and int(types.get("CylinderMesh",0))==0 and ok_box,data.id+" voxel world built from cubes")
		check(int(stats.textured)>=3 and int(stats.nearest)==int(stats.textured),data.id+" pixel textures use nearest filter")
		st.set_active(false);root.remove_child(st);st.free()
	# Explicit character checks (voxel humanoids, wings, machinery, studded ball).
	var log_stage:=Stage.new();root.add_child(log_stage);log_stage.setup(Catalog.GAMES[0],"low",123);log_stage.set_active(true)
	var rider:Dictionary=log_stage.balance_visual.rider
	var rider_boxed:=true
	for node in rider.arms[0]+rider.arms[1]+rider.legs[0]+rider.legs[1]+[rider.hands[0],rider.hands[1],rider.shoes[0],rider.shoes[1]]:
		if not (node is MeshInstance3D and node.mesh is BoxMesh): rider_boxed=false
	check(rider_boxed and log_stage.balance_visual.rotor.get_child(0).mesh is BoxMesh,"log rider and log beam are voxel boxes")
	var log_types:Dictionary={};_count_mesh_types(log_stage,log_types)
	check(int(log_types.get("BoxMesh",0))>60,"log world is densely block-built")
	log_stage.set_active(false);root.remove_child(log_stage);log_stage.free()
	var tower_stage:=Stage.new();root.add_child(tower_stage);tower_stage.setup(Catalog.GAMES[6],"low",123);tower_stage.set_active(true)
	var tower_rig=tower_stage.balance_visual.rigs[0]
	var tower_boxed: bool=tower_rig.root.get_child_count()>=5
	for part in tower_rig.arms[0]+tower_rig.arms[1]+tower_rig.legs[0]+tower_rig.legs[1]:
		if not (part is MeshInstance3D and part.mesh is BoxMesh): tower_boxed=false
	check(tower_stage.balance_visual.rigs.size()>=1 and tower_boxed,"tower stacks voxel humans with box limbs")
	tower_stage.set_active(false);root.remove_child(tower_stage);tower_stage.free()
	var surf_stage:=Stage.new();root.add_child(surf_stage);surf_stage.setup(Catalog.GAMES[1],"low",123);surf_stage.set_active(true)
	var glide_limbs_boxed:=surf_stage.glide_visual.limbs.size()==2 and surf_stage.glide_visual.limbs[0].lu.mesh is BoxMesh and surf_stage.glide_visual.limbs[0].au.mesh is BoxMesh
	check(glide_limbs_boxed and surf_stage.glide_visual.board.get_child(0).mesh is BoxMesh,"surf rider limbs and board are voxel boxes")
	surf_stage.set_active(false);root.remove_child(surf_stage);surf_stage.free()
	var bird_stage:=Stage.new();root.add_child(bird_stage);bird_stage.setup(Catalog.GAMES[4],"low",123);bird_stage.set_active(true)
	var bird_types:Dictionary={};_count_mesh_types(bird_stage,bird_types)
	check(int(bird_types.get("SphereMesh",0))==0 and int(bird_types.get("BoxMesh",0))>60 and bird_stage.flight_visual.wings.size()==2,"bird flight voxel bird and world")
	bird_stage.set_active(false);root.remove_child(bird_stage);bird_stage.free()
	var sky_stage:=Stage.new();root.add_child(sky_stage);sky_stage.setup(Catalog.GAMES[8],"low",123);sky_stage.set_active(true)
	sky_stage.flight_sim.chute=true;sky_stage.flight_sim.chute_open=1.0
	sky_stage.flight_visual.update(sky_stage.flight_sim,0)
	var sky_types:Dictionary={};_count_mesh_types(sky_stage,sky_types)
	check(sky_stage.flight_visual.canopy.visible and int(sky_types.get("SphereMesh",0))==0 and sky_stage.flight_visual.ropes[0].mesh is BoxMesh,"skydiving voxel diver and square canopy")
	sky_stage.set_active(false);root.remove_child(sky_stage);sky_stage.free()
	var space_stage:=Stage.new();root.add_child(space_stage);space_stage.setup(Catalog.GAMES[7],"low",123);space_stage.set_active(true)
	var space_types:Dictionary={};_count_mesh_types(space_stage,space_types)
	check(space_stage.flight_visual.planet.mesh is BoxMesh and space_stage.flight_visual.moon.mesh is BoxMesh and space_stage.flight_visual.engines.size()==2,"space voxel ship, cube planet/moon and twin engines")
	check(int(space_types.get("BoxMesh",0))>50,"space world voxel density")
	space_stage.set_active(false);root.remove_child(space_stage);space_stage.free()
	var maze_stage:=Stage.new();root.add_child(maze_stage);maze_stage.setup(Catalog.GAMES[9],"low",123);maze_stage.set_active(true)
	var maze_types:Dictionary={};_count_mesh_types(maze_stage,maze_types)
	var stud_count:=0
	for c in maze_stage.maze_visual.ball_mesh.get_children():
		if c is MeshInstance3D and c.mesh is BoxMesh: stud_count+=1
	check(stud_count==6 and maze_stage.maze_visual.ball_mesh.mesh is SphereMesh and int(maze_types.get("BoxMesh",0))>30,"maze keeps readable rolling ball with voxel studs and block world")
	maze_stage.set_active(false);root.remove_child(maze_stage);maze_stage.free()
	await process_frame

	# --- Live Coach 3-stage size / colour ---------------------------------
	cleanup(CFG)
	var app=load("res://main.tscn").instantiate();root.add_child(app)
	app.set_physics_process(false)
	app.settings=Settings.new(CFG)
	app.settings.values.bgm=false;app.settings.values.sfx=false;app.settings.values.vibration=false
	app.settings.values.quality="low"
	var font:Font=app.theme.default_font
	# All instruction levels use bundled font glyphs only (no emoji text).
	for game in Catalog.GAMES:
		var probe:=Stage.new();root.add_child(probe);probe.setup(game,"low",123)
		var cues:Array=[]
		cues.append(Coach.evaluate(probe))
		# Priority warnings & critical level 2 variants.
		var warn:=Coach.evaluate(probe).duplicate()
		warn["level"]=1
		var danger:=Coach.evaluate(probe).duplicate()
		danger["level"]=2
		cues.append(warn);cues.append(danger)
		var c0:=Coach.cue("hold","このまま維持","Hold steady")
		cues.append(c0)
		var all_ok:=true
		for c in cues:
			for inv in [false,true]:
				for en in [false,true]:
					if not glyphs(font,Coach.instruction(c,en,inv,inv)): all_ok=false
		check(all_ok,game.id+" coach levels 0/1/2 text uses bundled glyphs")
		if game.id=="log":
			var calm_t:=Coach.instruction(c0,false,false,false)
			check(calm_t.begins_with("このまま維持"),"log calm wording このまま維持")
			var w2:=Coach.cue("log_center","丸太の中央へ","Return to log centre",Vector2.LEFT,1,"run",1)
			var d2:=Coach.cue("log_center","丸太の中央へ","Return to log centre",Vector2.LEFT,1,"run",2)
			check(Coach.instruction(w2,false,false,false)=="もう少し左へ！\n丸太の中央へ","warn Japanese wording with direction")
			check(Coach.instruction(d2,false,false,false)=="左！！" and Coach.instruction(d2,true,false,false)=="Left!!","danger Japanese/English supersized wording")
			check(Coach.instruction(w2,true,false,false)=="A little left!\nReturn to log centre","warn English wording")
		probe.free()
	# Drive a real portrait game (tower) through calm -> careful -> danger.
	root.size=Vector2i(540,960)
	app.settings.values.language="ja"
	app.home();await process_frame
	var tower:Dictionary=Catalog.GAMES[6]
	app.select_game(tower);await process_frame
	feed_n(app.motion,NEUTRAL,NEUTRAL,Vector3.ZERO,60)
	app.set_ready(true);app.start_game();await process_frame
	var st:Stage=app.stage
	check(st!=null and app.screen=="play" and app.guide.coach_mode,"tower play with live coach")
	var sim:=st.balance_sim
	sim.tower_com=Vector2.ZERO;sim.tower_offsets.fill(Vector2.ZERO);sim.tower_vels.fill(Vector2.ZERO);sim.danger=0.0;sim.elapsed=1.0
	app.live_coach.reset();app.update_hud();await process_frame;await process_frame
	var calm_level: int=app.guide.level
	var calm_size: int=app.guide.text_label.get_theme_font_size("font_size")
	var calm_color: Color=app.guide.text_label.get_theme_color("font_color")
	var calm_icon:Vector2=app.guide.icon.custom_minimum_size
	var calm_border:Color=(app.guide.get_theme_stylebox("panel") as StyleBoxFlat).border_color
	var calm_rect: Rect2=app.guide.get_global_rect()
	var full: Rect2=root.get_visible_rect()
	check(calm_level==0 and calm_size==27 and app.guide.text_label.text.begins_with("このまま維持"),"coach calm: cyan level 0, 27px wording")
	check(inside(calm_rect,full) and inside(app.guide.text_label.get_global_rect(),calm_rect) and not calm_rect.intersects(app.hud_card.get_global_rect()),"coach calm panel fits portrait screen without covering HUD")
	# Careful (yellow): tower tilt warning with danger 0.75 -> priority 1, level 1.
	sim.tower_com=Vector2(-0.55,0);sim.tower_offsets[0]=Vector2(-0.3,0);sim.tower_vels[0]=Vector2(-0.15,0);sim.danger=0.75;sim.elapsed=6.0
	app.live_coach.reset();app.update_hud();await process_frame;await process_frame
	var warn_level: int=app.guide.level
	var warn_size: int=app.guide.text_label.get_theme_font_size("font_size")
	var warn_color: Color=app.guide.text_label.get_theme_color("font_color")
	var warn_icon:Vector2=app.guide.icon.custom_minimum_size
	var warn_border:Color=(app.guide.get_theme_stylebox("panel") as StyleBoxFlat).border_color
	var warn_rect: Rect2=app.guide.get_global_rect()
	check(warn_level==1 and warn_size==32 and warn_size>calm_size,"coach careful: yellow level 1 is larger and bold")
	check(app.guide.text_label.text.begins_with("もう少し右へ！"),"coach careful wording \"もう少し右へ！\"")
	check(warn_color!=calm_color and warn_color.g>0.75 and warn_color.r>0.85 and warn_color.b<0.5,"coach careful text turns yellow")
	check(warn_border.r>0.9 and warn_border.g>0.75 and warn_border.b<0.4 and warn_border!=calm_border,"coach careful border turns yellow")
	check(warn_icon.x>calm_icon.x and warn_icon.y>calm_icon.y,"coach careful arrow area grows")
	check(app.guide.icon.level==1 and app.guide.icon.target==Vector2.RIGHT,"coach careful icon level 1 points right")
	check(inside(warn_rect,full) and inside(app.guide.text_label.get_global_rect(),warn_rect) and not warn_rect.intersects(app.hud_card.get_global_rect()),"coach careful panel fits portrait screen")
	check(app.guide.coach_title.text=="注意・実況","coach careful title 注意・実況")
	# Danger (red, extra large): danger 0.92 -> level 2.
	sim.tower_com=Vector2(-0.8,0);sim.tower_offsets[0]=Vector2(-0.5,0);sim.tower_vels[0]=Vector2(-0.2,0);sim.danger=0.92;sim.elapsed=11.0
	app.live_coach.reset();app.update_hud();await process_frame;await process_frame
	var danger_level: int=app.guide.level
	var danger_size: int=app.guide.text_label.get_theme_font_size("font_size")
	var danger_color: Color=app.guide.text_label.get_theme_color("font_color")
	var danger_icon:Vector2=app.guide.icon.custom_minimum_size
	var danger_border:Color=(app.guide.get_theme_stylebox("panel") as StyleBoxFlat).border_color
	var danger_rect: Rect2=app.guide.get_global_rect()
	check(danger_level==2 and danger_size==40 and danger_size>warn_size,"coach danger: red level 2 is extra large")
	check(app.guide.text_label.text=="右！！","coach danger wording \"右！！\"")
	check(danger_color!=warn_color and danger_color!=calm_color and danger_color.r>0.9 and danger_color.g<0.8,"coach danger text turns red-hot")
	check(danger_border.r>0.9 and danger_border.g<0.4 and danger_border.b<0.4 and danger_border!=warn_border,"coach danger border is red")
	check((app.guide.get_theme_stylebox("panel") as StyleBoxFlat).border_width_left>=3,"coach danger border is thicker")
	check(danger_icon.x>warn_icon.x and danger_icon.y>warn_icon.y and app.guide.icon.level==2,"coach danger arrows are biggest and level 2")
	check(inside(danger_rect,full) and inside(app.guide.text_label.get_global_rect(),danger_rect) and not danger_rect.intersects(app.hud_card.get_global_rect()),"coach danger panel fits portrait screen")
	check(app.guide.coach_title.text=="危険！！","coach danger title 危険！！")
	# English danger & wide/tall safe screens.
	app.settings.values.language="en";app.live_coach.reset();app.update_hud();await process_frame;await process_frame
	check(app.guide.text_label.text=="Right!!" and app.guide.coach_title.text=="DANGER!!","coach danger English wording")
	root.size=Vector2i(540,1150);await process_frame;await process_frame
	check(inside(app.guide.get_global_rect(),root.get_visible_rect()) and inside(app.guide.text_label.get_global_rect(),app.guide.get_global_rect()) and not app.guide.get_global_rect().intersects(app.hud_card.get_global_rect()),"coach danger English fits tall portrait screen")
	app.settings.values.language="ja"
	app.home();await process_frame
	root.size=Vector2i(540,960);app.home();await process_frame

	# Landscape game (log): coach stays within the short landscape height and clear of the HUD.
	root.size=Vector2i(960,540)
	var log_game:Dictionary=Catalog.GAMES[0]
	app.select_game(log_game);await process_frame
	feed_n(app.motion,NEUTRAL,NEUTRAL,Vector3.ZERO,60)
	app.set_ready(true);app.start_game();await process_frame
	check(app.screen=="play" and app.guide.max_width>=590.0,"landscape play uses wide coach")
	var lsim=app.stage.balance_sim
	lsim.player=Vector2.ZERO;lsim.player_vel=Vector2.ZERO;lsim.log_roll=0;lsim.danger=0.0;lsim.elapsed=1.0
	app.live_coach.reset();app.update_hud();await process_frame;await process_frame
	var l_calm: Rect2=app.guide.get_global_rect()
	check(app.guide.level==0 and inside(l_calm,root.get_visible_rect()) and not l_calm.intersects(app.hud_card.get_global_rect()) and inside(app.guide.text_label.get_global_rect(),l_calm),"landscape coach calm fits inside short screen")
	lsim.player=Vector2(0.45,0);lsim.danger=0.75;lsim.elapsed=6.0
	app.live_coach.reset();app.update_hud();await process_frame;await process_frame
	var l_warn: Rect2=app.guide.get_global_rect()
	check(app.guide.level==1 and app.guide.text_label.text.begins_with("もう少し左へ！") and inside(l_warn,root.get_visible_rect()) and not l_warn.intersects(app.hud_card.get_global_rect()) and inside(app.guide.text_label.get_global_rect(),l_warn),"landscape coach careful fits inside short screen")
	lsim.player=Vector2(0.7,0);lsim.danger=0.93;lsim.elapsed=11.0
	app.live_coach.reset();app.update_hud();await process_frame;await process_frame
	var l_danger: Rect2=app.guide.get_global_rect()
	check(app.guide.level==2 and app.guide.text_label.text=="左！！" and inside(l_danger,root.get_visible_rect()) and not l_danger.intersects(app.hud_card.get_global_rect()) and inside(app.guide.text_label.get_global_rect(),l_danger),"landscape coach danger fits inside short screen")
	app.home();await process_frame

	# --- Landscape home / settings ----------------------------------------
	check(int(ProjectSettings.get_setting("display/window/handheld/orientation",0))==6,"project allows sensor portrait + landscape rotation")
	root.size=Vector2i(960,540)
	app.home();await process_frame;await process_frame
	check(app.home_land and app.screen=="home","home detects landscape device orientation")
	check(app.get_window().content_scale_size==Vector2i(960,540),"landscape home uses 960x540 logical canvas")
	check(_has_text(app.root,"縦画面で遊ぶゲーム") and _has_text(app.root,"横画面で遊ぶゲーム"),"landscape home keeps both orientation sections")
	var all_games:=true
	for data in Catalog.GAMES:
		if _find_card(app.root,data.ja)==null: all_games=false
	check(all_games,"landscape home lists all ten games")
	check(_glyphs_ok(font,app.root),"landscape home glyphs all renderable")
	var sc:ScrollContainer=app.active_scroll
	check(sc!=null and sc.vertical_scroll_mode!=ScrollContainer.SCROLL_MODE_DISABLED,"landscape home is a touch scroll view")
	# Two columns: portrait games left, landscape games right.
	var left_x:float=_find_card(app.root,"グラス運び").get_global_rect().position.x
	var right_x:float=_find_card(app.root,"丸太バランス").get_global_rect().position.x
	check(right_x>left_x+200.0,"landscape home arranges cards in two columns (portrait | landscape)")
	var cols_ok:=true
	for data in Catalog.GAMES:
		var card:=_find_card(app.root,data.ja)
		if card==null: cols_ok=false;continue
		var cx:=card.get_global_rect().position.x
		if data.land and cx<right_x-1.0: cols_ok=false
		if not data.land and absf(cx-left_x)>1.0: cols_ok=false
	check(cols_ok,"portrait games sit in the left column and landscape games in the right")
	var max_scroll:float=sc.get_v_scroll_bar().max_value-sc.get_v_scroll_bar().page
	check(max_scroll>0.0,"landscape home content scrolls vertically")
	# Drag that starts on a card scrolls the list without opening it.
	var card_pos:Vector2=_find_card(app.root,"グラス運び").get_global_rect().get_center()
	_drag(root,card_pos,180.0,11)
	await process_frame;await process_frame
	check(sc.scroll_vertical>60 and app.screen=="home","dragging on a card scrolls the landscape home list")
	sc.scroll_vertical=0;await process_frame
	# Clean tap opens the game and switches to its required orientation in play.
	card_pos=_find_card(app.root,"グラス運び").get_global_rect().get_center()
	_tap(root,card_pos,12)
	await process_frame;await process_frame
	check(app.screen=="calibrate" and String(app.selected.get("id",""))=="glass","tapping a portrait card in landscape home opens it")
	check(app.get_window().content_scale_size==Vector2i(540,960),"portrait game selection requests portrait orientation")
	app.home();await process_frame;await process_frame
	check(app.home_land and app.get_window().content_scale_size==Vector2i(960,540),"returning home from portrait locks back to landscape home layout")
	card_pos=_find_card(app.root,"巨大波サーフィン").get_global_rect().get_center()
	_tap(root,card_pos,13)
	await process_frame;await process_frame
	check(app.screen=="calibrate" and String(app.selected.get("id",""))=="surf" and app.get_window().content_scale_size==Vector2i(960,540),"landscape game selection keeps landscape orientation")
	# Settings responsive in landscape: two columns, scrollable, glyph-safe.
	app.home();await process_frame;await process_frame
	app.open_settings();await process_frame;await process_frame
	check(app.screen=="settings" and app.settings_land and app.get_window().content_scale_size==Vector2i(960,540),"landscape settings layout opens")
	check(_has_text(app.root,"設定") and _has_text(app.root,"BGM") and _has_text(app.root,"最高記録（端末内）"),"landscape settings shows all cards")
	check(_glyphs_ok(font,app.root),"landscape settings glyphs all renderable")
	var ssc:ScrollContainer=app.active_scroll
	var sound_lbl:Label=null
	var display_lbl:Label=null
	for n in app.root.find_children("*","Label",true,false):
		if n.text=="音": sound_lbl=n
		if n.text=="画面": display_lbl=n
	check(sound_lbl!=null and display_lbl!=null and display_lbl.get_global_rect().position.x>sound_lbl.get_global_rect().position.x+300.0,"landscape settings arranges cards in two columns")
	var t_toggle:CheckButton=app.root.find_children("*","CheckButton",true,false)[0]
	var before_scroll:int=ssc.scroll_vertical
	_drag(root,t_toggle.get_global_rect().get_center(),200.0,14)
	await process_frame;await process_frame
	check(ssc.scroll_vertical>before_scroll and ssc.vertical_scroll_mode!=ScrollContainer.SCROLL_MODE_DISABLED,"landscape settings scrolls by touch drag")
	# Rotate back to portrait while on settings -> rebuilds responsive portrait.
	root.size=Vector2i(540,960)
	await process_frame;await process_frame;await process_frame
	check(app.screen=="settings" and not app.settings_land and app.get_window().content_scale_size==Vector2i(540,960),"rotating to portrait rebuilds portrait settings")
	check(_glyphs_ok(font,app.root),"portrait settings glyphs renderable after rotation")
	app.home();await process_frame;await process_frame
	check(not app.home_land and app.get_window().content_scale_size==Vector2i(540,960),"rotating to portrait rebuilds portrait home")
	check(_has_text(app.root,"縦画面で遊ぶゲーム") and _has_text(app.root,"横画面で遊ぶゲーム"),"portrait home shows both sections again")
	var psc:ScrollContainer=app.active_scroll
	var pcard:Vector2=_find_card(app.root,"グラス運び").get_global_rect().get_center()
	_drag(root,pcard,220.0,15)
	await process_frame;await process_frame
	check(psc.scroll_vertical>100 and app.screen=="home","portrait home push_input drag scroll still works")
	app.sound.shutdown_audio()
	app.queue_free();await process_frame;await create_timer(0.35).timeout
	cleanup(CFG)
	print("RESULT ",passed," passed / ",failed," failed")
	quit(0 if failed==0 else 1)
