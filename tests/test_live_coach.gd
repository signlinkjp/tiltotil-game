extends SceneTree
const Coach=preload("res://scripts/live_coach.gd")
const Catalog=preload("res://scripts/catalog.gd")
const Stage=preload("res://scripts/stage.gd")
const Quality=preload("res://scripts/quality_policy.gd")
const Settings=preload("res://scripts/settings.gd")
const Layout=preload("res://scripts/maze_layout.gd")
var passed:=0
var failed:=0
const DT:=1.0/60
const NEUTRAL:=Vector3(0,0,-9.8)
func _initialize()->void:call_deferred("run")
func check(ok:bool,name:String)->void:
	if ok:passed+=1;print("PASS ",name)
	else:failed+=1;push_error("FAIL "+name)
func glyphs(font:Font,s:String)->bool:
	for ch in s:
		if ch!="\n" and not font.has_char(ch.unicode_at(0)):return false
	return true
func inside(rect:Rect2,bounds:Rect2)->bool:
	return bounds.grow(1.0).encloses(rect)
func expected(st:Stage,font:Font,key:String,command:Vector2)->void:
	var c:=Coach.evaluate(st)
	check(c.key==key and c.command==command,st.id+" state -> "+key+" "+str(command))
	for inv in [false,true]:
		check(glyphs(font,Coach.instruction(c,false,inv,inv)) and glyphs(font,Coach.instruction(c,true,inv,inv)),st.id+" "+key+" bilingual bundled glyphs (+ inversion="+str(inv)+")")
func set_scenario(st:Stage)->void:
	match st.id:
		"log":st.balance_sim.player=Vector2(0.7,0);st.balance_sim.danger=0.85
		"glass":st.balance_sim.distance=10;st.balance_sim.player.x=float(st.balance_sim.course[0].x)
		"pan":st.balance_sim.airborne=true
		"tower":st.balance_sim.tower_com=Vector2(-0.8,0);st.balance_sim.danger=0.85
		"surf":st.glide_sim.x=st.glide_sim.wave_crest(0,0)+1.4
		"ski":st.glide_sim.x=st.glide_sim.course_center(0)+4.5
		"bird":st.flight_sim.pos.y=st.flight_sim.ground_height(0,0)+4.0
		"space":st.flight_sim.course[0].p=Vector3(1,0,40)
		"sky":st.flight_sim.chute=true;st.flight_sim.pos=Vector3(st.flight_sim.landing_target.x-12,55,st.flight_sim.landing_target.y-20)
		"maze":st.ball.position=st.maze_visual.layout.center(Layout.START)
func run()->void:
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	app.set_physics_process(false)
	app.settings=Settings.new("user://test-live-coach-I.cfg")
	app.settings.values.bgm=false;app.settings.values.sfx=false;app.settings.values.vibration=false
	app.settings.values.quality="high"
	var font:Font=app.theme.default_font
	for game in Catalog.GAMES:
		root.size=Vector2i(960,540) if game.land else Vector2i(540,960)
		app.settings.values.language="ja"
		app.select_game(game)
		await process_frame
		for i in 65:app.motion.feed(NEUTRAL,NEUTRAL,Vector3.ZERO,DT)
		app.set_ready(true);app.start_game()
		await process_frame
		var st:Stage=app.stage
		check(st!=null and app.guide==null and st.guide3d!=null and app.active_quality=="high",game.id+" high mode + frameless 3D arrow integrated (no coach card)")
		check(root.msaa_3d==Viewport.MSAA_4X,game.id+" high 4x MSAA selected")
		if st.balance_visual!=null:
			check(st.balance_visual.segments==40,game.id+" upgraded high geometry")
		elif st.glide_visual!=null:
			check(st.glide_visual.segments==40 and st.glide_visual.terrain_mat.get_shader_parameter("detail_quality")==1.0,game.id+" upgraded high surface shader")
		elif st.flight_visual!=null:
			check(st.flight_visual.segments==40,game.id+" upgraded high flight geometry")
		else:
			check(st.maze_visual.ball_mesh.mesh.radial_segments==56 and st.maze_visual.materials.floor.get_shader_parameter("detail_quality")==1.0,game.id+" upgraded high studio quality")
		var initial:=Coach.evaluate(st)
		check(not initial.ja.is_empty() and not initial.en.is_empty(),game.id+" initial state guidance")
		set_scenario(st)
		match game.id:
			"log":expected(st,font,"log_center",Vector2.LEFT)
			"glass":
				var x:float=st.balance_sim.player.x
				expected(st,font,"glass_avoid",Vector2.LEFT if x>=0 else Vector2.RIGHT)
				st.balance_sim.spill=0.8;expected(st,font,"glass_spill",Vector2.ZERO)
			"pan":
				expected(st,font,"pan_catch",Vector2.ZERO)
				st.balance_sim.airborne=false;st.balance_sim.armed=false;expected(st,font,"pan_reset",Vector2.ZERO)
				st.balance_sim.armed=true;expected(st,font,"pan_flip",Vector2.UP)
				st.balance_sim.airborne=true
			"tower":expected(st,font,"tower_balance",Vector2.RIGHT)
			"surf":expected(st,font,"surf_crest",Vector2.RIGHT)
			"ski":expected(st,font,"ski_edge",Vector2.LEFT)
			"bird":expected(st,font,"bird_climb",Vector2.UP)
			"space":expected(st,font,"space_dodge",Vector2.LEFT)
			"sky":expected(st,font,"sky_land",Vector2.RIGHT)
			"maze":
				var openings:Array[Vector2]=[]
				for i in 4:
					if st.maze_visual.layout.is_open(Layout.START,i):openings.append(Vector2(Layout.DIRS[i]))
				if openings.size()==1:expected(st,font,"maze_roll",openings[0])
				else:expected(st,font,"maze_choose",Vector2.ZERO)
				st.ball.position=st.goal
				expected(st,font,"maze_goal",Vector2.ZERO)
		app.live_coach.reset();app.update_hud()
		await process_frame;await process_frame
		var g3=st.guide3d
		g3.advance(DT);g3.advance(DT)
		var cur:Dictionary=app.live_coach.current
		var lv:int=int(cur.get("level",0))
		var want_col:Color=g3.COL_GREEN if lv==0 else g3.COL_YELLOW if lv==1 else g3.COL_RED
		if game.id=="maze":
			# v6: Gravity Maze never shows a 3D guide arrow, even with hints ON.
			check(g3.visible==(cur.command.length()>0.08) and g3.mode=="arrow",game.id+" gravity maze guides only explicit directions")
		else:
			check(g3.visible==(cur.command.length()>0.08) and g3.level==lv,game.id+" frameless 3D arrow shows the current cue")
			check(not g3.visible or g3.mat.albedo_color==want_col,game.id+" arrow colour matches state (green/yellow/red)")
			if game.id=="log":
				check(is_instance_valid(g3.text_node) and g3.text_node.visible,game.id+" log arrow shows the big coloured word")
		check(inside(app.hud_card.get_global_rect(),root.get_visible_rect()),game.id+" HUD within logical safe screen")
		check(app.guide==null,game.id+" no framed coach panel in play")
		app.settings.values.language="en";app.update_hud()
		root.size=Vector2i(1220,540) if game.land else Vector2i(540,1150)
		await process_frame;await process_frame
		g3.advance(DT)
		if game.id=="maze":
			check(g3.visible==(cur.command.length()>0.08) and app.guide==null,game.id+" English wide/tall maze cue")
		else:
			check(g3.visible==(cur.command.length()>0.08) and app.guide==null,game.id+" English wide/tall screen respects cue")
			if game.id=="log":
				check(g3.text_node.text==g3.LOG_TEXT_LEFT_EN or g3.text_node.text==g3.LOG_TEXT_RIGHT_EN,game.id+" log arrow word switches to English (LEFT!!/RIGHT!!)")
		app.settings.values.language="ja";app.update_hud()
		root.size=Vector2i(960,540) if game.land else Vector2i(540,960)
		await process_frame;await process_frame
		# Dynamic warning changes only the arrow state, not gameplay physics.
		var before:=st.time
		var command:=Coach.evaluate(st).command as Vector2
		app.motion.invert_x=true;app.motion.invert_y=true
		app.update_hud()
		check(g3.command==-command and st.time==before,game.id+" physical inversion and no simulation mutation")
		app.motion.invert_x=false;app.motion.invert_y=false
		var c:=Coach.new()
		var first:=c.update(st)
		st.time+=0.1
		st.finish(true)
		var last:=c.update(st)
		check(last.phase=="end" and last.key!=first.key,game.id+" terminal cue immediate")
		app.home()
		await process_frame
	# Quality escalation and fallback are bounded per title and never change a live run.
	var q:=Quality.new()
	check(q.begin("maze","auto")=="high","auto high first")
	for i in 650:q.observe(1.0/40.0)
	q.finish()
	check(q.begin("maze","auto")=="medium","moderate load falls back to medium")
	for run in 2:
		q.begin("maze","auto")
		for i in 650:q.observe(1.0/60.0)
		q.finish()
	check(q.begin("maze","auto")=="high","two clean medium sessions restore high")
	check(q.begin("maze","low")=="low","explicit low preserved")
	# Rapid changes hold a normal cue long enough to read; urgent changes preempt.
	var st:=Stage.new();root.add_child(st);st.setup(Catalog.GAMES[0],"low",123)
	var c:=Coach.new();c.update(st)
	st.balance_sim.player.x=0.35;st.time=0.1
	check(c.update(st).key=="log_hold","ordinary cue dwell prevents flicker")
	st.time=0.20
	check(c.update(st).key=="log_center","new direction delivered after dwell")
	st.balance_sim.danger=0.9;st.time=0.7
	check(c.update(st).priority==1,"danger interrupt bypasses dwell")
	st.free()
	app.queue_free();await process_frame;await create_timer(0.35).timeout
	print("RESULT ",passed," passed / ",failed," failed")
	quit(0 if failed==0 else 1)
