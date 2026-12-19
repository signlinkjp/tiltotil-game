extends SceneTree
# v3 MAX quality suite:
#  - 3-level Live Coach (calm cyan 27px / careful yellow bold 32px / danger red 40px + "!!")
#  - responsive landscape home & settings (2 columns, rotation relayout, scroll, tap)
#  - cinematic lighting/sky/fog/rim/shadows and per-game MAX detail & particles
#  - anti-dizziness camera horizon for all 10 games in high quality
const Coach=preload("res://scripts/live_coach.gd")
const Catalog=preload("res://scripts/catalog.gd")
const Stage=preload("res://scripts/stage.gd")
const Settings=preload("res://scripts/settings.gd")
const TiltGuide=preload("res://scripts/tilt_guide.gd")
const MazeLayout=preload("res://scripts/maze_layout.gd")
const FILE:="user://test-v3-max.cfg"
const NEUTRAL:=Vector3(0,0,-9.8)
const DT:=1.0/60.0
var passed:=0
var failed:=0

func _initialize()->void: call_deferred("run")

func check(ok:bool,name:String)->void:
	if ok: passed+=1; print("PASS ",name)
	else: failed+=1; push_error("FAIL "+name)

func glyphs(font:Font,s:String)->bool:
	for ch in s:
		if ch!="\n" and not font.has_char(ch.unicode_at(0)): return false
	return true

func inside(rect:Rect2,bounds:Rect2)->bool:
	return bounds.grow(1.0).encloses(rect)

func game_by_id(id:String)->Dictionary:
	for g in Catalog.GAMES:
		if g.id==id: return g
	return {}

func feed_motion(app)->void:
	for i in 65: app.motion.feed(NEUTRAL,NEUTRAL,Vector3.ZERO,DT)

func cleanup(path:String)->void:
	for suffix in ["",".tmp",".bak",".bak.tmp"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))

func _texts(n:Node,out:Array)->void:
	if n is Label or n is BaseButton:
		var t:String=String(n.get("text"))
		if not t.is_empty(): out.append(t)
	for c in n.get_children(): _texts(c,out)

func _has_text(n:Node,needle:String)->bool:
	var all:Array=[]
	_texts(n,all)
	for t in all:
		if needle in String(t): return true
	return false

func _glyphs_ok(font:Font,n:Node)->bool:
	if n is Label or n is BaseButton:
		var txt:String=String(n.get("text"))
		for ch in txt:
			if ch=="\n": continue
			if not font.has_char(ch.unicode_at(0)): return false
	for c in n.get_children():
		if not _glyphs_ok(font,c): return false
	return true

func _drag(viewport:Node,from:Vector2,dy:float,index:int)->void:
	var t:=InputEventScreenTouch.new()
	t.index=index; t.position=from; t.pressed=true
	viewport.push_input(t)
	for i in 10:
		var d:=InputEventScreenDrag.new()
		d.index=index; d.position=from-Vector2(0,dy/10.0*(i+1)); d.relative=Vector2(0,-dy/10.0)
		viewport.push_input(d)
	var up:=InputEventScreenTouch.new()
	up.index=index; up.position=from-Vector2(0,dy); up.pressed=false
	viewport.push_input(up)

func _tap(viewport:Node,at:Vector2,index:int)->void:
	var t:=InputEventScreenTouch.new()
	t.index=index; t.position=at; t.pressed=true
	viewport.push_input(t)
	var up:=InputEventScreenTouch.new()
	up.index=index; up.position=at; up.pressed=false
	viewport.push_input(up)

func _find_button(n:Node,prefix:String)->Button:
	if n is Button and String(n.text).begins_with(prefix): return n
	for c in n.get_children():
		var found:=_find_button(c,prefix)
		if found!=null: return found
	return null

func _columns(scroll:ScrollContainer)->Array:
	# Return the two column VBoxes of the landscape layout.
	var result:Array=[]
	if scroll==null: return result
	var content:=scroll.get_child(0)
	for c in content.get_children():
		if c is HBoxContainer:
			for col in c.get_children():
				if col is VBoxContainer: result.append(col)
	return result

func _dir_lights(st:Stage)->Array:
	return st.find_children("*","DirectionalLight3D",true,false)

func _run_guide_style_tests(app)->void:
	var font:Font=app.theme.default_font
	var g:=TiltGuide.new()
	g.max_width=486.0
	g.setup("このまま維持\n丸太の中央でバランス","Hold steady\nBalance in the centre",false,"xy",Color("#6ee7d0"),font,true)
	app.ui.add_child(g)
	await process_frame
	check(g.coach_mode and g.level==0 and g.text_label.get_theme_font_size("font_size")==27,"live coach calm starts at 27px cyan")
	check(g.coach_title.text=="実況ガイド" and g.icon.custom_minimum_size==Vector2(92,68),"calm title and compact icon")
	var c_calm:=Coach.cue("log_hold","丸太の中央でバランス","Balance in the centre",Vector2.ZERO,0,"run",0)
	g.set_commentary(Coach.instruction(c_calm,false,false,false),c_calm,Vector2.ZERO,false)
	await process_frame
	check(g.level==0 and g.custom_minimum_size.x==430.0 and g.coach_title.text=="実況ガイド","calm card width 430 and cyan title")
	var c_warn:=Coach.cue("tower_balance","タワーの揺れを戻す","Counter the tower sway",Vector2.RIGHT,1,"run",1)
	g.set_commentary(Coach.instruction(c_warn,false,false,false),c_warn,Vector2.RIGHT,false)
	await process_frame
	check(g.level==1 and g.text_label.get_theme_font_size("font_size")==32 and g.coach_title.text=="注意・実況","careful level 32px bold yellow card")
	check(g.text_label.text=="もう少し右へ！\nタワーの揺れを戻す" and g.icon.custom_minimum_size==Vector2(104,76),"careful instruction and larger icon")
	check(g.custom_minimum_size.x==468.0 and g.text_label.get_theme_font("font") is FontVariation,"careful card width 468 and bold font")
	var c_danger:=Coach.cue("tower_balance","タワーの揺れを戻す","Counter the tower sway",Vector2.LEFT,1,"run",2)
	g.set_commentary(Coach.instruction(c_danger,false,false,false),c_danger,Vector2.LEFT,false)
	await process_frame
	check(g.level==2 and g.text_label.get_theme_font_size("font_size")==40 and g.coach_title.text=="危険！！","danger level 40px extra-bold red card")
	check(g.text_label.text=="左！！" and g.icon.custom_minimum_size==Vector2(118,86),"danger short instruction and huge icon")
	check(g.custom_minimum_size.x==486.0, "danger card width 486")
	# English danger state uses drawn !! plus short text (glyph safe).
	g.set_commentary(Coach.instruction(c_danger,true,false,false),c_danger,Vector2.LEFT,true)
	await process_frame
	check(g.coach_title.text=="DANGER!!" and g.text_label.text=="Left!!","danger English title and text")
	# All level instructions are covered by the bundled font (Japanese and English, both inversion settings).
	var ok_glyphs:=true
	for cmd in [Vector2.ZERO,Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
		for lv in 3:
			var cue:=Coach.cue("t","丸太の中央へ\nタワーの揺れを戻す","Return to log centre\nCounter the tower sway",cmd,0 if lv==0 else 1,"run",lv)
			for inv in [false,true]:
				if not glyphs(font,Coach.instruction(cue,false,inv,inv)) or not glyphs(font,Coach.instruction(cue,true,inv,inv)): ok_glyphs=false
	check(ok_glyphs,"all coach level instructions render with bundled glyphs")
	# Cue defaults: priority warnings start at level 1, calm at level 0.
	check(int(Coach.cue("a","ja","en").get("level",-1))==0 and int(Coach.cue("b","ja","en",Vector2.ZERO,1).get("level",-1))==1,"cue level defaults from priority")
	check(int(Coach.cue("c","ja","en",Vector2.ZERO,0,"run",2).get("level",-1))==2,"cue explicit level honoured")
	g.free()
	await process_frame

func _run_urgency_tests()->void:
	# Per-game stress thresholds promote to the red danger level only when critical.
	for g in Catalog.GAMES:
		var st:=Stage.new(); root.add_child(st); st.setup(g,"low",123)
		var calm_cue:=Coach.cue("x","ja","en",Vector2.ZERO,0,"run")
		var warn_cue:=Coach.cue("x","ja","en",Vector2.LEFT,1,"run")
		check(Coach.urgency_level(st,calm_cue)==0,g.id+" calm cue level 0")
		var w_ok:=false
		var d_ok:=false
		match g.id:
			"log":
				var b_log=st.balance_sim
				b_log.danger=0.70
				w_ok=Coach.urgency_level(st,warn_cue)==1
				b_log.danger=0.93
				check(w_ok and Coach.urgency_level(st,warn_cue)==2,"log danger level thresholds")
			"glass":
				var b_glass=st.balance_sim
				b_glass.spill=0.10; b_glass.danger=0.60
				w_ok=Coach.urgency_level(st,warn_cue)==1
				b_glass.spill=0.50
				check(w_ok and Coach.urgency_level(st,warn_cue)==2,"glass spill level thresholds")
			"pan":
				var b_pan=st.balance_sim
				b_pan.airborne=true
				w_ok=Coach.urgency_level(st,warn_cue)==1
				b_pan.pan_offset=Vector2.ZERO; b_pan.food=Vector3(1.30,1.0,0.0)
				check(w_ok and Coach.urgency_level(st,warn_cue)==2,"pan airborne offset level thresholds")
			"tower":
				var b_tower=st.balance_sim
				b_tower.danger=0.70
				w_ok=Coach.urgency_level(st,warn_cue)==1
				b_tower.danger=0.92
				check(w_ok and Coach.urgency_level(st,warn_cue)==2,"tower sway level thresholds")
			"surf","ski":
				var gl=st.glide_sim
				gl.danger=0.50
				w_ok=Coach.urgency_level(st,warn_cue)==1
				gl.danger=0.90
				check(w_ok and Coach.urgency_level(st,warn_cue)==2,g.id+" glide danger thresholds")
			"bird":
				var f_bird=st.flight_sim
				f_bird.danger=0.30; f_bird.pos.y=f_bird.ground_height(0,0)+4.0
				w_ok=Coach.urgency_level(st,warn_cue)==1
				f_bird.danger=0.90
				check(w_ok and Coach.urgency_level(st,warn_cue)==2,"bird altitude/danger thresholds")
			"space":
				var f_space=st.flight_sim
				f_space.danger=0.50
				w_ok=Coach.urgency_level(st,warn_cue)==1
				f_space.danger=0.90
				check(w_ok and Coach.urgency_level(st,warn_cue)==2,"space danger thresholds")
			"sky":
				var f_sky=st.flight_sim
				f_sky.chute=false; f_sky.danger=0.50
				w_ok=Coach.urgency_level(st,warn_cue)==1
				f_sky.danger=0.90
				d_ok=Coach.urgency_level(st,warn_cue)==2
				f_sky.chute=true; f_sky.danger=0.30; f_sky.pos.y=20.0
				check(w_ok and d_ok and Coach.urgency_level(st,warn_cue)==2,"sky chute low altitude thresholds")
			"maze":
				st.ball.linear_velocity=Vector3(1.0,0,0)
				w_ok=Coach.urgency_level(st,warn_cue)==1
				st.ball.linear_velocity=Vector3(4.0,0,0)
				check(w_ok and Coach.urgency_level(st,warn_cue)==2,"maze ball speed thresholds")
		root.remove_child(st); st.free()
		await process_frame

func _run_coach_app_tests(app)->void:
	# v5: in-play guidance is the frameless 3D arrow only (no card, no frame).
	root.size=Vector2i(540,960)
	app.home(); await process_frame
	app.select_game(game_by_id("tower")); await process_frame
	feed_motion(app); app.set_ready(true); app.start_game(); await process_frame
	check(app.screen=="play" and app.guide==null and app.stage.guide3d!=null,"tower enters play with only the frameless 3D arrow")
	var tsim=app.stage.balance_sim
	var g3=app.stage.guide3d
	var states:=[
		[Vector2(-0.45,0),Vector2(-0.25,0),Vector2(-0.10,0),0.40,8.0,0,"#2fe04a"],
		[Vector2(-0.55,0),Vector2(-0.30,0),Vector2(-0.15,0),0.75,12.0,1,"#ffd21f"],
		[Vector2(-0.80,0),Vector2(-0.50,0),Vector2(-0.20,0),0.92,16.0,2,"#ff3b30"]
	]
	for sd in states:
		tsim.tower_com=sd[0]; tsim.tower_offsets.fill(Vector2.ZERO); tsim.tower_vels.fill(Vector2.ZERO)
		tsim.tower_offsets[0]=sd[1]; tsim.tower_vels[0]=sd[2]; tsim.danger=float(sd[3]); tsim.elapsed=float(sd[4]); tsim.terminal=false
		app.stage.balance_visual.update(tsim,0.0)
		app.live_coach.reset(); app.update_hud()
		for i in 20: g3.advance(DT)
		app.update_hud(); g3.advance(DT)
		var lv:int=int(sd[5])
		var want:Color=Color(String(sd[6]))
		check(g3.level==lv and g3.visible,"tower arrow portrait level %d active"%lv)
		check(g3.mat.albedo_color==want and g3.mat.emission==want,"tower arrow portrait level %d colour %s"%[lv,String(sd[6])])
		check(absf(angle_difference(g3.arrow.rotation.z,-PI*0.5))<0.22,"tower arrow portrait level %d points right"%lv)
		var he:Vector2=g3._layout()
		check(g3.base_scale>he.x*0.30 and g3.base_scale<he.x*0.80,"tower arrow portrait level %d is large"%lv)
		check(g3.arrow_root.position.z<0.0 and g3.arrow_root.position.y<0.0,"tower arrow portrait level %d floats in the play view"%lv)
	# No framed coach/guide control exists in the play tree any more.
	check(app.root.find_children("*","TiltGuide",true,false).is_empty() and not _has_text(app.root,"実況ガイド") and not _has_text(app.root,"注意・実況"),"tower play has no framed coach card or panel")
	check(g3.arrow.get_child_count()>=2,"arrow is built from 3D meshes")
	app.home(); await process_frame
	# Landscape: log calm → warning → danger colours + direction flip.
	root.size=Vector2i(960,540); app.home(); await process_frame
	app.select_game(game_by_id("log")); await process_frame
	feed_motion(app); app.set_ready(true); app.start_game(); await process_frame
	check(app.screen=="play" and app.guide==null and app.stage.guide3d!=null,"log landscape enters play with only the frameless 3D arrow")
	var lsim=app.stage.balance_sim
	g3=app.stage.guide3d
	var lstates:=[[0.0,0.0,0.0,0.0,8.0,0,"hold"],[0.45,0,0,0.75,12.0,1,"left"],[0.70,0,0,0.93,16.0,2,"left"]]
	for sd2 in lstates:
		lsim.player=Vector2(float(sd2[0]),0); lsim.player_vel=Vector2.ZERO; lsim.log_roll=0.0; lsim.danger=float(sd2[3]); lsim.elapsed=float(sd2[4])
		app.stage.balance_visual.update(lsim,0.0)
		app.live_coach.reset(); app.update_hud()
		for i in 20: g3.advance(DT)
		app.update_hud(); g3.advance(DT)
		var lv2:int=int(sd2[5])
		var col:Color=g3.COL_GREEN if lv2==0 else g3.COL_YELLOW if lv2==1 else g3.COL_RED
		if String(sd2[6])=="hold":
			# v6: a balanced log shows no arrow and no word.
			check(g3.command.length()<0.05 and not g3.visible and not g3.text_node.visible,"log arrow landscape hold hides the guide (no direction needed)")
			continue
		check(g3.level==lv2 and g3.visible and g3.mat.albedo_color==col,"log arrow landscape level %d colour"%lv2)
		check(absf(angle_difference(g3.arrow.rotation.z,PI*0.5))<0.25,"log arrow landscape level %d points left"%lv2)
		check(g3.text_node.visible and g3.text_node.text=="左!!" and g3.text_node.modulate==col,"log arrow landscape level %d shows coloured 左!!"%lv2)
		var he2:Vector2=g3._layout()
		check(g3.base_scale>he2.x*0.30 and g3.base_scale<he2.x*0.80,"log arrow landscape level %d large"%lv2)
	# Arrow hides when the round ends (cue phase end).
	app.stage.set_guide_state(Vector2.RIGHT,0,Vector2.ZERO,"end")
	g3.advance(DT)
	check(not g3.visible,"arrow hides when the cue phase is end")
	app.home(); await process_frame

func _run_landscape_home_tests(app)->void:
	var font:Font=app.theme.default_font
	root.size=Vector2i(960,540)
	app.home(); await process_frame; await process_frame
	check(app.home_land and app.get_window().content_scale_size==Vector2i(960,540),"landscape home uses 960x540 scale")
	check(_has_text(app.root,"縦画面で遊ぶゲーム") and _has_text(app.root,"横画面で遊ぶゲーム"),"landscape home shows both game sections")
	check(_glyphs_ok(font,app.root),"landscape home glyphs renderable")
	var sc:ScrollContainer=app.active_scroll
	check(sc!=null,"landscape home has scroll view")
	var cols:=_columns(sc)
	check(cols.size()==2,"landscape home uses two side-by-side columns")
	if cols.size()==2:
		var left_ok:=true
		var right_ok:=true
		var left_count:=0
		var right_count:=0
		for ch in cols[0].get_children():
			if ch is Button:
				left_count+=1
				if not _row_text_has_orientation(ch,"（縦画面）"): left_ok=false
		for ch in cols[1].get_children():
			if ch is Button:
				right_count+=1
				if not _row_text_has_orientation(ch,"（横画面）"): right_ok=false
		check(left_count==5 and right_count==5,"each landscape column holds its 5 games")
		check(left_ok and right_ok,"landscape columns group portrait and landscape cards correctly")
	var portrait_btn:=_find_button(app.root,"グラス運び")
	var landscape_btn:=_find_button(app.root,"丸太バランス")
	check(portrait_btn!=null and landscape_btn!=null,"landscape home cards are present")
	if portrait_btn!=null and landscape_btn!=null:
		check(portrait_btn.get_global_rect().position.x < landscape_btn.get_global_rect().position.x,"portrait games sit in the left column")
	# Drag on a card scrolls the landscape columns and does not open a card.
	var before:int=sc.scroll_vertical
	if portrait_btn!=null:
		_drag(root,portrait_btn.get_global_rect().get_center(),240.0,2)
		await process_frame; await process_frame
	check(sc.scroll_vertical>before+50 and app.screen=="home","dragging a landscape home card scrolls without opening")
	sc.scroll_vertical=0; await process_frame; await process_frame
	# Tap a portrait card in landscape opens its calibration in portrait layout.
	if portrait_btn!=null:
		_tap(root,portrait_btn.get_global_rect().get_center(),3)
		await process_frame; await process_frame
	check(app.screen=="calibrate" and String(app.selected.get("id",""))=="glass","tapping a landscape home card opens the game")
	check(app.get_window().content_scale_size==Vector2i(540,960),"portrait card switches calibration to portrait")
	# Back to landscape home and tap a landscape game.
	root.size=Vector2i(960,540); app.home(); await process_frame; await process_frame
	var log_btn:=_find_button(app.root,"丸太バランス")
	if log_btn!=null: _tap(root,log_btn.get_global_rect().get_center(),4)
	await process_frame; await process_frame
	check(app.screen=="calibrate" and String(app.selected.get("id",""))=="log" and app.get_window().content_scale_size==Vector2i(960,540),"landscape card opens landscape calibration")
	# Rotation relayout: landscape home -> rotate to portrait -> back to landscape.
	root.size=Vector2i(960,540); app.home(); await process_frame; await process_frame
	root.size=Vector2i(540,960); await process_frame; await process_frame; await process_frame
	check(not app.home_land and app.get_window().content_scale_size==Vector2i(540,960),"rotating home to portrait rebuilds portrait layout")
	var cols_after:=_columns(app.active_scroll)
	check(cols_after.is_empty(),"portrait home uses single column")
	root.size=Vector2i(960,540); await process_frame; await process_frame; await process_frame
	check(app.home_land and _columns(app.active_scroll).size()==2,"rotating home back to landscape rebuilds two columns")

func _row_text_has_orientation(btn:Button,tag:String)->bool:
	return tag in String(btn.text)

func _run_landscape_settings_tests(app)->void:
	var font:Font=app.theme.default_font
	root.size=Vector2i(960,540)
	app.open_settings(); await process_frame; await process_frame
	check(app.settings_land and app.get_window().content_scale_size==Vector2i(960,540),"landscape settings uses 960x540 scale")
	check(_has_text(app.root,"設定") and _has_text(app.root,"音") and _has_text(app.root,"操作") and _has_text(app.root,"画面"),"landscape settings shows all cards")
	check(_glyphs_ok(font,app.root),"landscape settings glyphs renderable")
	var sc:ScrollContainer=app.active_scroll
	var cols:=_columns(sc)
	check(cols.size()==2,"landscape settings uses two columns")
	if cols.size()==2:
		check(_has_text(cols[0],"音") and _has_text(cols[0],"操作"),"landscape settings left column holds sound and control")
		check(_has_text(cols[1],"画面") and _has_text(cols[1],"最高記録（端末内）"),"landscape settings right column holds display and records")
	# Dragging on a toggle scrolls the landscape settings and never changes the value.
	var bgm_before:bool=app.settings.values.bgm
	var toggle_row:Control=null
	for cb in sc.find_children("*","CheckButton",true,false):
		toggle_row=cb; break
	check(toggle_row!=null,"landscape settings shows toggle controls")
	if toggle_row!=null:
		var before_scroll:int=sc.scroll_vertical
		_drag(root,toggle_row.get_global_rect().get_center(),240.0,5)
		await process_frame; await process_frame
		check(sc.scroll_vertical>before_scroll,"dragging a settings toggle scrolls the landscape page")
		check(app.settings.values.bgm==bgm_before,"scroll gesture on landscape toggle does not change the setting")
	# English landscape settings wording and rotation to portrait.
	app.settings.values.language="en"
	app.open_settings(); await process_frame; await process_frame
	check(_has_text(app.root,"Settings") and _has_text(app.root,"Sound") and _has_text(app.root,"Display"),"landscape settings localized in English")
	check(_glyphs_ok(font,app.root),"landscape settings English glyphs renderable")
	app.settings.values.language="ja"
	root.size=Vector2i(540,960); await process_frame; await process_frame; await process_frame
	check(not app.settings_land and _columns(app.active_scroll).is_empty(),"rotating settings to portrait rebuilds portrait layout")
	app.home(); await process_frame; await process_frame

func _run_visual_max_tests()->void:
	var outdoor:=["log","glass","tower","surf","ski","bird","sky"]
	for g in Catalog.GAMES:
		var st:=Stage.new(); root.add_child(st); st.setup(g,"high",123); st.set_active(true)
		var env:Environment=null
		for c in st.get_children():
			if c is WorldEnvironment: env=c.environment
		check(env!=null,g.id+" high has WorldEnvironment")
		var lights:=_dir_lights(st)
		check(lights.size()==2,g.id+" high has key sun and rim light")
		var sun:DirectionalLight3D=null
		var rim:DirectionalLight3D=null
		for l in lights:
			if l.shadow_enabled: sun=l
			else: rim=l
		if g.id=="space":
			check(env.sky==null and env.background_color.r<0.05 and env.fog_enabled==false,"space deep space background no fog")
			check(rim!=null and rim.light_energy>0.25 and rim.light_color.b>rim.light_color.r,"space blue rim light separates ship")
		else:
			check(env.sky!=null and env.sky.sky_material is ProceduralSkyMaterial,"%s cinematic procedural sky"%g.id)
			var sky_m:ProceduralSkyMaterial=env.sky.sky_material
			check(sky_m.sky_top_color!=sky_m.sky_horizon_color and sky_m.sky_energy_multiplier>0.85,"%s sky gradient tuned"%g.id)
			check(sun!=null and rim!=null,g.id+" shadowed sun and rim light")
		if sun!=null:
			check(sun.shadow_enabled and sun.directional_shadow_mode==DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS and sun.shadow_blur>0.5,"%s high soft 4-split shadows"%g.id)
			check(sun.directional_shadow_max_distance>=22.0,"%s shadow distance covers play area"%g.id)
		if g.id in outdoor:
			check(env.fog_enabled and env.fog_density>0.0001 and env.fog_density<0.01,"%s depth fog enabled"%g.id)
		else:
			check(not env.fog_enabled,g.id+" no fog (studio/space/kitchen)")
		if g.id!="space":
			check(env.adjustment_enabled and env.adjustment_contrast>=1.10 and env.adjustment_saturation>1.09,"%s high rich colour grade"%g.id)
		# Per-game MAX detail & particles.
		if st.balance_visual!=null:
			var vb=st.balance_visual
			match g.id:
				"log":
					check(vb.fireflies.size()>0 and vb.mat_cache.has("firefly") and vb.particles.size()==18,"log fireflies and splash pool")
					check(vb.rider.arms.size()==2 and vb.rider.legs.size()==2 and vb.foam.size()==8,"log articulated rider and river foam")
				"glass":
					check(vb.petals.size()>0 and vb.petals.size()>12,"glass drifting blossom petals")
					var gm:StandardMaterial3D=vb.mat_cache.get("glass")
					var lm:StandardMaterial3D=vb.mat_cache.get("liquid")
					check(gm!=null and gm.rim_enabled and lm!=null and lm.rim_enabled,"glass fresnel rim and glossy water")
					check(vb.tray.get_child_count()>=8,"glass tray with wooden handles")
				"pan":
					check(vb.steam.size()>0 and vb.steam.size()==12,"pan rising steam pool")
					check(vb.flame_mat!=null and vb.kitchen_lamp!=null,"pan burner flame and warm lamp references")
					check(vb.mesh_cache.has("pan_lip") and vb.mesh_cache.has("cake_toast"),"pan polished lip and toasted pancake ring")
					check(vb.food.get_child_count()>=10,"pan stacked fluffy pancake with toppings")
				"tower":
					check(vb.confetti.size()>0 and vb.confetti.size()==28,"tower drifting festival confetti")
					check(vb.rigs.size()==st.balance_sim.tower_count and vb.rigs[0].upper.get_child_count()>=20,"tower characters carry layered outfits and faces")
		elif st.glide_visual!=null:
			var vg=st.glide_visual
			if g.id=="surf":
				check(vg.mats.has("light_lamp") and vg.mats.has("boat_sail2") and vg.mats.get("crestfoam").emission_enabled,"surf lighthouse, extra sails and glowing crest foam")
				check(vg.spray.size()==40 and vg.trail.size()==26,"surf high particle and wake pools")
			else:
				check(vg.smoke.size()>0 and vg.smoke.size()==10,"ski chalet chimney smoke pool")
				check(vg.mats.has("piste_flag") and vg.mats.has("chalet_halo"),"ski piste flags and chalet window halo")
				check(vg.spray.size()==40 and vg.trail.size()==26,"ski high particle and wake pools")
			check(vg.limbs.size()==2 and vg.segments==40,"%s articulated detailed rider and smooth geometry"%g.id)
		elif st.flight_visual!=null:
			var vf=st.flight_visual
			match g.id:
				"bird":
					check(vf.rig.get_child_count()>=20,"bird layered feather rig")
					check(vf.wings.size()==2 and vf.tips.size()==2,"bird articulated wings")
				"space":
					var tori:=0
					for node in vf.find_children("*","MeshInstance3D",true,false):
						if node.mesh is TorusMesh: tori+=1
					check(tori>=3 and vf.mats.has("ringband43.6"),"space layered golden planet rings")
					check(vf.mats.has("moon2") and vf.mats.has("beacon"),"space icy moon and ship beacon")
					check(vf.engines.size()==2 and vf.starfield.multimesh.instance_count==220,"space twin engines and star field")
				"sky":
					check(vf.mats.has("landing_beacon") and vf.mats.has("windsock0") and vf.mats.has("alt_screen"),"sky landing beacons, windsock and altimeter")
					check(vf.ropes.size()==8 and vf.canopy!=null,"sky canopy and ropes")
			check(vf.segments==40 and vf.particles.size()==36,"%s high detail geometry and wind pool"%g.id)
		else:
			var vm=st.maze_visual
			check(vm.materials.has("brass_inlay") and vm.materials.has("goal_gem") and vm.materials.has("walnut_caps"),"maze brass inlay, emerald gem and walnut cap materials")
			check(vm.goal_sparkles.size()==10 and vm.floor_body.get_child_count()==1,"maze orbiting goal sparkles fixed pool")
			check(vm.ball_mesh.mesh.radial_segments==56 and vm.materials.floor.get_shader_parameter("detail_quality")==1.0,"maze high geometry and wood detail")
			check(vm.wall_multimesh.material_override is ShaderMaterial and vm.ball_mesh.material_override is ShaderMaterial,"maze wood and steel shaders")
		# Anti-dizziness: camera horizon never rolls with tilt (all 10 games).
		var roll_ok:=true
		for i in 16:
			st.advance(DT,Vector2(0.85 if i%2==0 else -0.85,0.55))
			if absf(st.camera.global_transform.basis.x.y)>0.002: roll_ok=false
		check(roll_ok,g.id+" high camera horizon stays level under tilt")
		root.remove_child(st); st.free()
		await process_frame
	# Low tier keeps the lightweight path (no grade/shadows) and medium shares shadows.
	for id in ["log","maze"]:
		var lo:=Stage.new(); root.add_child(lo); lo.setup(game_by_id(id),"low",123)
		var le:Environment=null
		for c in lo.get_children():
			if c is WorldEnvironment: le=c.environment
		check(le!=null and not le.adjustment_enabled,id+" low keeps lightweight grade off")
		var shadows:=0
		for l in _dir_lights(lo):
			if l.shadow_enabled: shadows+=1
		check(shadows==0,id+" low disables shadows")
		root.remove_child(lo); lo.free()
		var med:=Stage.new(); root.add_child(med); med.setup(game_by_id(id),"medium",123)
		var mshadows:=0
		for l in _dir_lights(med):
			if l.shadow_enabled: mshadows+=1
		check(mshadows==1,id+" medium keeps one shadowed sun")
		root.remove_child(med); med.free()
		await process_frame
	# All 10 MAX thumbnails load for the home cards.
	var thumbs_ok:=true
	for data in Catalog.GAMES:
		var tex=load("res://assets/game_previews/"+data.id+".webp")
		if tex==null: thumbs_ok=false
	check(thumbs_ok,"all 10 home thumbnails load")

func run()->void:
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	app.set_physics_process(false)
	app.settings=Settings.new(FILE)
	app.settings.values.bgm=false; app.settings.values.sfx=false; app.settings.values.vibration=false
	app.settings.values.quality="high"; app.settings.values.language="ja"
	app.sound.apply_values(app.settings.values)
	await process_frame
	await _run_guide_style_tests(app)
	await _run_urgency_tests()
	await _run_coach_app_tests(app)
	await _run_landscape_home_tests(app)
	await _run_landscape_settings_tests(app)
	await _run_visual_max_tests()
	# Urgent level increase pre-empts the normal cue dwell.
	var st:=Stage.new(); root.add_child(st); st.setup(game_by_id("log"),"low",123)
	var c:=Coach.new(); c.update(st)
	st.balance_sim.player=Vector2(0.45,0); st.balance_sim.danger=0.75; st.time=0.10
	var warn:=c.update(st)
	st.balance_sim.player=Vector2(0.70,0); st.balance_sim.danger=0.93; st.time=0.12
	var danger:=c.update(st)
	check(int(warn.get("level",-1))==1 and int(danger.get("level",-1))==2,"coach level promotion pre-empts dwell")
	st.free()
	app.sound.shutdown_audio()
	app.queue_free()
	await process_frame; await create_timer(0.35).timeout
	cleanup(FILE)
	print("RESULT ",passed," passed / ",failed," failed")
	quit(0 if failed==0 else 1)
