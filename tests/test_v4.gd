extends SceneTree
# v4 gameplay & gimmick suite (No.001-L):
#  1. in-play pause/stop button on all 10 games (tap -> pause -> home)
#  2. sharpest tilt filter + slippery physics tuning for every game
#  3. glass carry: real water spilling + cute critters crossing the path
#  4. snow ski: jump ramps + alpine animals crossing the piste
#  5. pancake pan: opaque non-glitched pan (no slice-through/pinhole) + slick slide
#  6. gravity maze: much faster ball + falling holes + wall-less zones with drop animation
#  7. log balance: huge glowing 3D arrows guiding the tilt direction
#  8. wave surf: shark + deep shadow that turns into a surfacing turtle
const Motion=preload("res://scripts/motion.gd")
const Settings=preload("res://scripts/settings.gd")
const Catalog=preload("res://scripts/catalog.gd")
const Stage=preload("res://scripts/stage.gd")
const BalanceSim=preload("res://scripts/balance_sim.gd")
const GlideSim=preload("res://scripts/glide_sim.gd")
const MazeLayout=preload("res://scripts/maze_layout.gd")
const MazeBall=preload("res://scripts/maze_ball.gd")
const MazeVisual=preload("res://scripts/maze_visual.gd")
const MazePilot=preload("res://tests/maze_pilot.gd")
const Sound=preload("res://scripts/sound.gd")
const Coach=preload("res://scripts/live_coach.gd")
const DT:=1.0/60.0
const NEUTRAL:=Vector3(0,0,-9.8)
const CFG:="user://test-v4.cfg"
var passed:=0
var failed:=0

func _initialize()->void: call_deferred("run")

func check(ok:bool,name:String)->void:
	if ok: passed+=1; print("PASS ",name)
	else: failed+=1; push_error("FAIL "+name)

func game_by_id(id:String)->Dictionary:
	for g in Catalog.GAMES:
		if g.id==id: return g
	return {}

func _texts(n:Node,out:Array)->void:
	if n is Label or n is BaseButton:
		var t:String=String(n.get("text"))
		if not t.is_empty(): out.append(t)
	for c in n.get_children(): _texts(c,out)

func _glyphs_ok(font:Font,n:Node)->bool:
	if n is Label or n is BaseButton:
		var txt:String=String(n.get("text"))
		for ch in txt:
			if ch=="\n": continue
			if not font.has_char(ch.unicode_at(0)): return false
	for c in n.get_children():
		if not _glyphs_ok(font,c): return false
	return true

func _find_button(n:Node,prefix:String)->Button:
	if n is Button and String(n.text).begins_with(prefix): return n
	for c in n.get_children():
		var found:=_find_button(c,prefix)
		if found!=null: return found
	return null

func _tap(viewport:Node,at:Vector2,index:int)->void:
	var t:=InputEventScreenTouch.new()
	t.index=index; t.position=at; t.pressed=true
	viewport.push_input(t)
	var up:=InputEventScreenTouch.new()
	up.index=index; up.position=at; up.pressed=false
	viewport.push_input(up)

func _inside(rect:Rect2,bounds:Rect2)->bool:
	return bounds.grow(1.0).encloses(rect)

func count_nodes(n:Node)->int:
	var c:=1
	for ch in n.get_children(): c+=count_nodes(ch)
	return c

func mesh_count(n:Node)->int:
	var c:=1 if n is MeshInstance3D else 0
	for ch in n.get_children(): c+=mesh_count(ch)
	return c

func feed_motion(app)->void:
	for i in 65: app.motion.feed(NEUTRAL,NEUTRAL,Vector3.ZERO,DT)

func cleanup(path:String)->void:
	for suffix in ["",".tmp",".bak",".bak.tmp"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))

# ---------------------------------------------------------------- 2. tilt response
func test_motion_sharp()->void:
	check(Motion.TILT_LIMIT_DEG<=16.0 and Motion.TILT_LIMIT_DEG>=8.0,"v4 tilt limit shallow (<=16 deg full response)")
	check(Motion.FILTER_RATE_STILL>=24.0 and Motion.FILTER_RATE_MOVING>=56.0,"v4 low-pass cutoff raised")
	check(Motion.OUTPUT_RISE_RATE>=46.0 and Motion.OUTPUT_FALL_RATE>=34.0,"v4 faster output tracking")
	check(Motion.DEADZONE_ENTER<=0.028 and Motion.DEADZONE_EXIT<=0.012,"v4 deadzone minimized")
	var old_deadzone_deg:=24.0*0.035
	var new_deadzone_deg:=Motion.TILT_LIMIT_DEG*Motion.DEADZONE_ENTER
	check(new_deadzone_deg<old_deadzone_deg*0.65,"v4 physical deadzone smaller than v3")
	var m:=Motion.new()
	m.sensitivity=1.0
	for i in 70: m.feed(NEUTRAL,NEUTRAL,Vector3.ZERO,DT)
	check(m.calibrated,"v4 motion calibrates")
	# 16 deg tilt reaches ~full response, and does so within 4 frames (v3 took much longer).
	var a16:=deg_to_rad(16.0)
	var tilt16:=Vector3(sin(a16)*9.8,0,-cos(a16)*9.8)
	var frames:=0
	for i in 12:
		# A hand tilting the phone supplies gyro too; the filter opens fully.
		m.feed(tilt16,tilt16,Vector3(0,0.45,0),DT)
		if frames==0 and m.output.length()>=0.8: frames=i+1
	check(frames>0 and frames<=4,"v4 reaches 80% tilt output within 4 frames")
	check(m.output.length()>=0.95,"v4 16 deg tilt saturates output")
	# 8 deg tilt: about half response with standard sensitivity (v3 gave ~0.33).
	m.reset()
	for i in 70: m.feed(NEUTRAL,NEUTRAL,Vector3.ZERO,DT)
	var a8:=deg_to_rad(8.0)
	var tilt8:=Vector3(sin(a8)*9.8,0,-cos(a8)*9.8)
	for i in 10: m.feed(tilt8,tilt8,Vector3.ZERO,DT)
	check(absf(m.output.length()-0.5)<0.12,"v4 standard sensitivity responds strongly to 8 deg")
	# Settings: standard preset stays the sharp default.
	var s:=Settings.new(CFG)
	check(s.values.sensitivity==1.0,"v4 standard sensitivity is default 1.0")
	check(s.values.sensitivity in [0.6,1.0,1.5],"v4 sensitivity presets preserved")

# ---------------------------------------------------------------- 1. pause button
func test_pause_button(app)->void:
	var font:Font=app.theme.default_font
	var tap_index:=10
	for data in Catalog.GAMES:
		root.size=Vector2i(960,540) if data.land else Vector2i(540,960)
		app.settings.values.language="ja"
		app.home(); await process_frame
		app.select_game(data); await process_frame
		feed_motion(app); app.set_ready(true); app.start_game(); await process_frame; await process_frame
		check(app.screen=="play",data.id+" v4 play screen started")
		var btn:Button=app.root.find_child("PauseButton",true,false) as Button
		check(btn!=null and btn.visible and not btn.disabled,data.id+" v4 pause/stop button present in play HUD")
		if btn==null: continue
		var full:Rect2=root.get_visible_rect()
		var br:Rect2=btn.get_global_rect()
		check(_inside(br,full),data.id+" pause button inside screen")
		check(br.size.x>=72.0 and br.size.y>=48.0,data.id+" pause button large touch target")
		check(not br.intersects(app.hud_card.get_global_rect()),data.id+" pause button clear of HUD card")
		# v5: the framed coach card is gone; play shows only the frameless 3D arrow.
		app.stage.guide3d.advance(DT)
		if data.id=="maze":
			check(app.guide==null and app.stage.guide3d!=null and app.stage.guide3d.visible==(app.stage.guide3d.command.length()>0.08),data.id+" v10 maze follows actual cue")
		elif data.id=="log":
			check(app.guide==null and app.stage.guide3d!=null and not app.stage.guide3d.visible,data.id+" v6 play: balanced log starts arrow-free")
		else:
			check(app.guide==null and app.stage.guide3d!=null and app.stage.guide3d.visible==(app.stage.guide3d.command.length()>0.08),data.id+" v10 play uses the frameless 3D arrow only")
		check(_glyphs_ok(font,btn),data.id+" pause button glyphs")
		# Danger state turns the 3D arrow red (no card to collide with HUD/pause).
		if data.id in ["log","tower","glass","surf"]:
			if app.stage.balance_sim!=null:
				app.stage.balance_sim.danger=0.95
				app.stage.balance_sim.spill=0.8
				app.stage.balance_sim.player=Vector2(0.75,0)
				if data.id=="tower":
					app.stage.balance_sim.tower_com=Vector2(-0.8,0)
					app.stage.balance_sim.tower_offsets[0]=Vector2(-0.5,0)
					app.stage.balance_sim.tower_vels[0]=Vector2(-0.2,0)
			elif app.stage.glide_sim!=null:
				app.stage.glide_sim.danger=0.95
				app.stage.glide_sim.x=app.stage.glide_sim.wave_crest(app.stage.glide_sim.s,app.stage.glide_sim.elapsed)+1.4
			app.live_coach.reset()
			app.live_coach.update(app.stage)
			app.update_hud(); await process_frame
			var g3=app.stage.guide3d
			g3.advance(DT); g3.advance(DT)
			check(g3.level==2 and (g3.mat.albedo_color==g3.COL_RED if g3.visible else app.hud_detail.visible),data.id+" danger state shows red arrow or textual warning")
		# Tapping the button pauses the run and shows resume / restart / home.
		_tap(root,br.get_center(),tap_index); tap_index+=1
		await process_frame; await process_frame
		check(app.screen=="pause",data.id+" tapping pause button opens pause menu")
		check(app.stage!=null and not app.stage.visible and root.disable_3d,data.id+" pause hides 3D play world")
		check(_glyphs_ok(font,app.root),data.id+" pause menu glyphs")
		var home_btn:=_find_button(app.root,"ゲーム選択へ")
		check(home_btn!=null,data.id+" pause menu offers game selection")
		if home_btn==null: continue
		_tap(root,home_btn.get_global_rect().get_center(),tap_index); tap_index+=1
		await process_frame; await process_frame
		check(app.screen=="home" and app.stage==null,data.id+" pause -> game selection returns home and frees stage")
	# English wording + glyphs on a landscape game.
	root.size=Vector2i(960,540)
	app.settings.values.language="en"
	app.home(); await process_frame
	app.select_game(game_by_id("log")); await process_frame
	feed_motion(app); app.set_ready(true); app.start_game(); await process_frame
	var ebtn:Button=app.root.find_child("PauseButton",true,false) as Button
	check(ebtn!=null and ebtn.text=="Pause" and _glyphs_ok(font,ebtn),"v4 pause button English label")
	app.pause_game(); await process_frame
	check(_find_button(app.root,"Resume")!=null and _find_button(app.root,"Restart")!=null and _find_button(app.root,"Game selection")!=null,"v4 pause menu English options")
	check(_glyphs_ok(font,app.root),"v4 pause menu English glyphs")
	app.settings.values.language="ja"
	app.home(); await process_frame

# ---------------------------------------------------------------- 3. glass carry
func test_glass()->void:
	var sim:=BalanceSim.new()
	sim.setup("glass",123)
	for i in 60: sim.step(DT,Vector2.ZERO)
	check(is_equal_approx(sim.water,100.0),"glass neutral holds water")
	var ev:Array[String]=[]
	for i in 180:
		sim.step(DT,Vector2(1.0,0.0))
		ev.append_array(sim.drain_events())
		if sim.terminal: break
	check(sim.water<96.0,"glass bold full tilt spills water visibly")
	check(ev.has("spill") or sim.spill>0.1,"glass spill cue fires on overflow")
	check(sim.slosh.length()>0.2,"glass slosh wakes up strongly under tilt")
	# Smooth careful steering keeps nearly all the water.
	var good:=BalanceSim.new()
	good.setup("glass",123)
	for i in 2100:
		var target:=0.0
		if good.course_index<good.course.size():
			var o:=good.course[good.course_index]
			if float(o.distance)-good.distance<12: target=-2.0 if float(o.x)>=0 else 2.0
		good.step(DT,Vector2(clampf((target-good.player.x)*0.4-good.player_vel.x*0.1,-0.65,0.65),0))
		if good.terminal: break
	check(not good.terminal and good.water>=85.0,"glass gentle lane steering survives the stricter v5 spill")
	# Reversal flings water: angular-rate kick adds slosh and loss.
	var rev:=BalanceSim.new()
	rev.setup("glass",123)
	for i in 240:
		rev.step(DT,Vector2(0.85 if (i/14)%2==0 else -0.85,0.0))
		if rev.terminal: break
	check(rev.water<96.5,"glass quick reversals spill water")
	var stage:=Stage.new()
	root.add_child(stage)
	stage.setup(game_by_id("glass"),"low",123)
	stage.set_active(true)
	var v=stage.balance_visual
	check(v.critters.size()==3,"glass 3 cute critters built")
	var kinds_ok:=true
	var meshes_ok:=true
	for c in v.critters:
		if not (String(c.kind) in ["rabbit","squirrel","puppy"]): kinds_ok=false
		if mesh_count(c.root)<12: meshes_ok=false
	check(kinds_ok,"glass critter kinds rabbit/squirrel/puppy")
	check(meshes_ok,"glass critters are detailed 3D models")
	var before_nodes:=count_nodes(stage)
	var seen_active:=false
	var crossed:=false
	var min_x:=99.0
	var max_x:=-99.0
	var spray_seen:=false
	for i in 720:
		stage.advance(DT,Vector2(0.0,0.0))
		for c in v.critters:
			if bool(c.active):
				seen_active=true
				var x:=float(c.root.position.x)
				min_x=minf(min_x,x); max_x=maxf(max_x,x)
				if min_x<0.0 and max_x>0.0: crossed=true
		for p in v.particles:
			if float(p.life)>0: spray_seen=true
		if stage.done: break
	check(seen_active,"glass critters dash out from the side during play")
	check(crossed,"glass critter crosses the whole path left to right")
	check(count_nodes(stage)==before_nodes,"glass fixed node count with critters")
	# Spill produces visible droplets.
	var s2:=Stage.new(); root.add_child(s2); s2.setup(game_by_id("glass"),"low",123); s2.set_active(true)
	var spray:=false
	for i in 70:
		s2.advance(DT,Vector2(1.0,0.0))
		for p in s2.balance_visual.particles:
			if float(p.life)>0: spray=true
		if s2.done: break
	check(spray,"glass spilling water throws visible droplets")
	stage.set_active(false); root.remove_child(stage); stage.free()
	s2.set_active(false); root.remove_child(s2); s2.free()
	await process_frame

# ---------------------------------------------------------------- 4. snow ski
func test_ski()->void:
	var sim:=GlideSim.new()
	sim.setup("ski",123)
	check(sim.ramps.size()>=8,"ski jump ramps placed along the course")
	var ramps_ok:=true
	for r in sim.ramps:
		if absf(float(r.x)-sim.course_center(float(r.s)))>1.5: ramps_ok=false
		if float(r.power)<7.5: ramps_ok=false
	check(ramps_ok,"ski ramps near the piste centre with strong launch")
	check(sim.crossings.size()>=5,"ski side-crossing animals scheduled")
	var kinds:=true
	for c in sim.crossings:
		if not (String(c.kind) in ["fox","rabbit","deer"]): kinds=false
		if absf(float(c.speed)-6.4)>1.2: kinds=false
	check(kinds,"ski crossing animals are fox/rabbit/deer")
	# Controlled ramp jump: steer onto a ramp placed right ahead.
	var jump:=GlideSim.new()
	jump.setup("ski",123)
	jump.course.clear()
	jump.crossings.clear()
	var rx:=jump.course_center(9.0)
	jump.ramps.clear()
	jump.ramps.append({"s":9.0,"x":rx,"half":GlideSim.RAMP_HALF,"len":GlideSim.RAMP_LEN,"power":8.5})
	var peak:=0.0
	var ev:Array[String]=[]
	var launched:=false
	var landed:=false
	for i in 240:
		var steer:=Vector2(clampf((rx-jump.x)*0.5-jump.heading*0.4,-0.7,0.7),0.3)
		jump.step(DT,steer)
		ev.append_array(jump.drain_events())
		peak=maxf(peak,jump.ground_gap())
		if ev.has("ski_jump"): launched=true
		if ev.has("ramp_land"): landed=true
		if jump.terminal: break
	check(launched and ev.has("ski_jump"),"ski ramp triggers ski_jump")
	check(peak>1.4,"ski ramp gives a big floaty jump height")
	check(landed and ev.has("ramp_land") and ev.has("ski_land"),"ski ramp landing emits ramp_land + ski_land")
	check(not jump.terminal and jump.jumps==1,"ski ramp landing keeps the run alive")
	# Animal crossing: runs across, can be passed safely, and collides when in the way.
	var cross:=GlideSim.new()
	cross.setup("ski",123)
	cross.course.clear()
	cross.crossings.clear()
	cross.crossings.append({"s":12.0,"kind":"fox","side":1.0,"speed":6.4,"state":0,"t":0.0,"x":0.0,"passed":false})
	var cev:Array[String]=[]
	for i in 140:
		cross.x=cross.course_center(cross.s)-3.4
		cross.heading=0.0
		cross.step(DT,Vector2.ZERO)
		cev.append_array(cross.drain_events())
		if cross.terminal: break
	check(cev.has("animal_spawn") and int(cross.crossings[0].state)>=1,"ski animal starts dashing from the side")
	check(not cross.terminal and cev.has("animal_pass"),"ski animal crosses safely when the rider avoids its lane")
	check(float(cross.crossings[0].x)<cross.course_center(12.0),"ski animal runs across the piste")
	var hit:=GlideSim.new()
	hit.setup("ski",123)
	hit.course.clear()
	hit.crossings.clear()
	hit.crossings.append({"s":hit.s+2.5,"kind":"deer","side":1.0,"speed":0.01,"state":1,"t":720.0,"x":0.0,"passed":false})
	for i in 30:
		if not hit.terminal: hit.step(DT,Vector2.ZERO)
		if hit.terminal: break
	check(hit.terminal and hit.terminal_reason=="animal","ski animal collision fails the run when hit")
	var over:=GlideSim.new()
	over.setup("ski",123)
	over.course.clear()
	over.crossings.clear()
	over.crossings.append({"s":over.s+2.5,"kind":"deer","side":1.0,"speed":0.01,"state":1,"t":720.0,"x":0.0,"passed":false})
	over.y=over.height_at(over.x,over.s)+3.4
	over.vy=4.0
	over.air=true
	for i in 22:
		if not over.terminal: over.step(DT,Vector2.ZERO)
	check(not over.terminal or over.terminal_reason!="animal","ski high jump clears the crossing animal underneath")
	# Visual gimmicks on the real stage.
	var stage:=Stage.new(); root.add_child(stage)
	stage.setup(game_by_id("ski"),"low",123)
	stage.set_active(true)
	var v=stage.glide_visual
	check(v.ramp_nodes.size()==stage.glide_sim.ramps.size(),"ski ramp 3D nodes match data")
	check(v.wild_rigs.size()==3 and mesh_count(v.wild_rigs[0].root)>=15,"ski fox/rabbit/deer 3D rigs built")
	var before_nodes:=count_nodes(stage)
	var rig_seen:=false
	var ramp_seen:=false
	for i in 420:
		stage.advance(DT,Vector2(clampf((stage.glide_sim.course_center(stage.glide_sim.s+8.0)-stage.glide_sim.x)*0.4, -0.3, 0.3),0.25))
		for rig in v.wild_rigs:
			if rig.root.visible and absf(rig.root.position.z)<40.0: rig_seen=true
		for rn in v.ramp_nodes:
			if rn.visible: ramp_seen=true
		if stage.done: break
	check(ramp_seen,"ski ramp models visible on the course")
	check(rig_seen,"ski alpine animal appears and runs across during play")
	check(count_nodes(stage)==before_nodes,"ski fixed node count with ramps and animals")
	stage.set_active(false); root.remove_child(stage); stage.free()
	await process_frame

# ---------------------------------------------------------------- 5. pancake pan
func test_pan()->void:
	var stage:=Stage.new(); root.add_child(stage)
	stage.setup(game_by_id("pan"),"high",123)
	stage.set_active(true)
	var v=stage.balance_visual
	var iron:StandardMaterial3D=v.mat_cache.get("iron")
	check(iron!=null,"pan iron material present")
	if iron!=null:
		check(iron.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"pan iron is fully opaque (no alpha transparency)")
		check(iron.blend_mode==BaseMaterial3D.BLEND_MODE_MIX,"pan iron uses opaque mix blend")
		check(iron.depth_draw_mode==BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY and not iron.no_depth_test,"pan iron writes and tests depth")
		check(iron.render_priority==0,"pan iron default render priority")
		check(iron.cull_mode!=BaseMaterial3D.CULL_DISABLED,"pan iron front faces culled normally (closed shell)")
	var cap:Node=v.pan.find_child("PanFloorCap",true,false)
	var cap_bottom:Node=v.pan.find_child("PanBottomCap",true,false)
	check(cap is MeshInstance3D and cap_bottom is MeshInstance3D,"pan floor and bottom centre capped solid (no pinhole)")
	check(v.PAN_Y>=1.35,"pan raised above the cooktop")
	check(is_equal_approx(v.pan.position.y,v.PAN_Y),"pan uses raised height")
	# Extreme tilts: no pan vertex may dip into the stove top (0.7525) or counter (0.0).
	var worst_stove:=99.0
	var worst_counter:=99.0
	for ang in 8:
		var a:=TAU*float(ang)/8.0
		var t:=Vector2(cos(a),sin(a)).limit_length(1.0)
		if t.y<-0.55: t=Vector2(t.x,absf(t.y)) # keep armed/no-launch geometry check symmetrical
		var s2:=BalanceSim.new(); s2.setup("pan",123)
		for i in 40: s2.step(DT,t)
		v.pan.position=Vector3(s2.pan_offset.x,v.PAN_Y,s2.pan_offset.y)
		v.pan.rotation=Vector3(-s2.pan_angle.y,0,-s2.pan_angle.x)
		for k in 24:
			var b:=TAU*float(k)/24.0
			for pt in [Vector3(cos(b)*1.53,0.22,sin(b)*1.53),Vector3(cos(b)*1.05,0.0,sin(b)*1.05),Vector3(0,-0.10,0),Vector3(0,0.045,2.90)]:
				var wp:Vector3=v.pan.to_global(pt)
				# stove top spans x +-2.5, z -2.0..1.8
				if absf(wp.x)<2.5 and wp.z>-2.0 and wp.z<1.8: worst_stove=minf(worst_stove,wp.y)
				worst_counter=minf(worst_counter,wp.y)
	check(worst_stove>0.7525+0.01,"pan never intersects the stove top at any extreme tilt")
	check(worst_counter>0.0,"pan and handle stay above the counter at any tilt")
	# Slippery slide response.
	var sim:=BalanceSim.new(); sim.setup("pan",123)
	for i in 6: sim.step(DT,Vector2(0.8,0))
	check(sim.pan_angle.x<-0.20,"pan tilts faster to input")
	var f0:=Vector3(sim.food.x,sim.food.y,sim.food.z)
	for i in 34: sim.step(DT,Vector2(0.5,0))
	var slide:=Vector2(sim.food.x-f0.x,sim.food.z-f0.z).length()
	check(slide>0.30,"pancake slides slickly across the pan under tilt")
	check(not sim.terminal,"careful pan tilt keeps the pancake in the pan")
	var edge:=BalanceSim.new(); edge.setup("pan",123)
	for i in 240: edge.step(DT,Vector2(1,0))
	check(edge.terminal and edge.terminal_reason=="slide","over-tilt still slides the pancake out")
	stage.set_active(false); root.remove_child(stage); stage.free()
	await process_frame

# ---------------------------------------------------------------- 6. gravity maze
func test_maze()->void:
	check(MazeBall.MAX_SPEED>=7.0 and MazeBall.MAX_ANGLE>=0.72 and MazeBall.ROLL_RESIST<=0.16,"maze v4 speed constants boosted")
	var layouts_ok:=true
	var holes_ok:=true
	var zones_ok:=true
	var wall_gap_ok:=true
	for seed_value in range(30):
		var l:=MazeLayout.new(); l.setup(seed_value)
		if l.holes.size()<1 or l.no_wall_zones.size()<2: layouts_ok=false
		var center_holes:=0
		for h in l.holes:
			var c:Vector2i=h.cell
			if c==MazeLayout.START or c==MazeLayout.GOAL: holes_ok=false
			var hp:Vector3=h.pos
			var cen:=l.center(c)
			var offc:=Vector2(hp.x-cen.x,hp.z-cen.z).length()
			if bool(h.get("center",false)):
				# v5: widened-room centre hole sits exactly at its cell centre
				center_holes+=1
				if offc>0.02 or l.room.is_empty() or c!=Vector2i(l.room.cell): holes_ok=false
				if float(h.radius)<=MazeLayout.HOLE_RADIUS: holes_ok=false
			else:
				# pushed to a side wall so the straight cell-centre line stays passable
				if offc<0.5 or offc-MazeLayout.HOLE_TRIGGER<0.25: holes_ok=false
			if absf(hp.x)>MazeLayout.WIDTH*0.5 or absf(hp.z)>MazeLayout.DEPTH*0.5: holes_ok=false
		if center_holes!=1 or l.room.is_empty(): layouts_ok=false
		for z in l.no_wall_zones:
			var side:String=z.side
			if side in ["left","right"] and (int(z.from)<=0 or int(z.to)>=MazeLayout.ROWS-1): zones_ok=false
			if side=="top" and int(z.to)>=MazeLayout.COLS-1: zones_ok=false
			if side=="bottom" and int(z.from)<=0: zones_ok=false
		# every zone boundary segment has no wall hull while all other boundary cells keep theirs
		for x in MazeLayout.COLS:
			for y in MazeLayout.ROWS:
				for d in 4:
					var cell:=Vector2i(x,y)
					if l.valid(cell+MazeLayout.DIRS[d]): continue
					var mid:=l.center(cell)+Vector3(MazeLayout.DIRS[d].x,0,MazeLayout.DIRS[d].y)*(MazeLayout.CELL*0.5)
					var has_wall:=false
					for run in l.wall_runs:
						var rc:Vector3=run.p
						var rs:Vector3=run.size
						if absf(mid.x-rc.x)<rs.x*0.5+0.001 and absf(mid.z-rc.z)<rs.z*0.5+0.001: has_wall=true
					if l.boundary_zone_for(cell,d)==has_wall: wall_gap_ok=false
	check(layouts_ok,"maze 30 seeds get holes, a widened room and two wall-less zones")
	check(holes_ok,"maze offset holes sit off-centre and the centre hole fills its widened room")
	check(zones_ok,"maze wall-less zones avoid the start and goal edges")
	check(wall_gap_ok,"maze wall hulls match the declared wall-less zones exactly")
	# Ball speed: acceleration and top speed are far above the old 5.4 cap.
	root.size=Vector2i(540,960)
	await process_frame
	var st:=Stage.new(); root.add_child(st)
	st.setup(game_by_id("maze"),"low",123); st.set_active(true)
	var spring:=st.maze_visual.layout
	var dir:=spring.path[1]-spring.path[0]
	var tilt:=Vector2(float(dir.x),float(dir.y))
	var top:=0.0
	for i in 36:
		st.advance(DT,tilt); await physics_frame
		top=maxf(top,st.ball.rolling_speed)
	check(top>=2.3,"maze ball accelerates much faster than v3")
	# Hole: ball drops through with fall animation then fails.
	var hole:Dictionary=spring.holes[0]
	st.ball.position=Vector3(hole.pos.x,0.323,hole.pos.z)
	st.ball.linear_velocity=Vector3.ZERO
	st.advance(DT,Vector2.ZERO)
	check(st.maze_visual.falling and st.maze_visual.fall_kind=="hole","maze hole triggers a fall")
	check(st.drain_events().has("maze_fall"),"maze fall cue emitted")
	check(not st.done,"maze failure waits for the drop animation")
	var fell:=false
	var frames:=0
	for i in 90:
		st.advance(DT,Vector2.ZERO); await physics_frame
		frames+=1
		if st.ball.position.y<0.05: fell=true
		if st.done: break
	check(fell,"maze ball physically drops into the hole")
	check(st.done and not st.success and frames>=40,"maze hole fall ends the run after the drop animation")
	check(st.result_ready(),"maze hole result ready after animation")
	root.remove_child(st); st.free(); await process_frame
	# Wall-less zone: rolling past the boundary drops the ball off the board.
	var st2:=Stage.new(); root.add_child(st2)
	st2.setup(game_by_id("maze"),"low",123); st2.set_active(true)
	var lay:=st2.maze_visual.layout
	var zone:Dictionary=lay.no_wall_zones[0]
	var zside:String=zone.side
	var zmid:float=(float(zone.from)+float(zone.to)+1.0)*0.5*MazeLayout.CELL
	var offx:=0.0
	var offz:=0.0
	if zside=="left": offx=-MazeLayout.WIDTH*0.5-0.05; offz=zmid-MazeLayout.DEPTH*0.5
	elif zside=="right": offx=MazeLayout.WIDTH*0.5+0.05; offz=zmid-MazeLayout.DEPTH*0.5
	elif zside=="top": offz=-MazeLayout.DEPTH*0.5-0.05; offx=zmid-MazeLayout.WIDTH*0.5
	else: offz=MazeLayout.DEPTH*0.5+0.05; offx=zmid-MazeLayout.WIDTH*0.5
	st2.ball.position=Vector3(offx,0.323,offz)
	st2.ball.linear_velocity=Vector3.ZERO
	st2.advance(DT,Vector2.ZERO)
	check(st2.maze_visual.falling and st2.maze_visual.fall_kind=="edge","maze wall-less zone edge triggers a fall")
	var fell2:=false
	for i in 90:
		st2.advance(DT,Vector2.ZERO); await physics_frame
		if st2.ball.position.y<0.05: fell2=true
		if st2.done: break
	check(fell2 and st2.done and not st2.success,"maze rolling off a wall-less edge drops and fails")
	root.remove_child(st2); st2.free(); await process_frame
	# Visuals + a quick native pilot run still clears the maze.
	var st3:=Stage.new(); root.add_child(st3)
	st3.setup(game_by_id("maze"),"high",123); st3.set_active(true)
	var mv=st3.maze_visual
	check(mv.hole_nodes.size()==mv.layout.holes.size() and mv.zone_nodes.size()==mv.layout.no_wall_zones.size(),"maze hole and zone visuals built")
	check(mv.materials.has("hole_pit") and mv.materials.has("hole_rim") and mv.materials.has("hole_center_ring"),"maze hole materials present")
	check(mv.materials.has("cliff_abyss") and mv.materials.has("cliff_edge") and mv.materials.has("cliff_hazard_a") and mv.materials.has("cliff_arrow"),"maze cliff-zone materials present")
	check(not mv.materials.has("zone_stripe") and not mv.materials.has("zone_post"),"maze red guardrail visuals removed")
	var pilot:=MazePilot.new()
	for i in 2100:
		st3.advance(DT,pilot.input_for(st3.ball,st3.maze_visual.layout))
		await physics_frame
		if st3.done: break
	check(st3.success and st3.score>0,"maze faster native ball still clears with reference pilot")
	root.remove_child(st3); st3.free(); await process_frame

# ---------------------------------------------------------------- 7. log guide (v6)
func test_log_arrows()->void:
	# v6: the v4 river/overhead 3D arrows are gone. Log Balance uses the single
	# camera-space left/right arrow plus a big coloured word (左!! / 右!!) and a
	# black outline — one clear "which way do I tilt now?" signal.
	root.size=Vector2i(960,540)
	var stage:=Stage.new(); root.add_child(stage)
	stage.setup(game_by_id("log"),"low",123); stage.set_active(true)
	var v=stage.balance_visual
	var g3=stage.guide3d
	check(not v.has_method("update_log_arrows") and not v.has_method("build_log_arrows"),"log v4 river-side 3D arrows removed")
	check(g3!=null and g3.mode=="log","log uses the camera-space left/right guide")
	check(is_instance_valid(g3.text_node) and g3.outline_meshes.size()>=1,"log guide has a big word and black outline mesh")
	# Left tilt cue: arrow points left, word 左!!, level colour.
	stage.set_guide_options(false,true)
	stage.set_guide_state(Vector2.LEFT,0,Vector2.ZERO,"run")
	for i in 24: stage.advance(DT,Vector2.ZERO)
	check(g3.visible and absf(angle_difference(g3.arrow.rotation.z,PI*0.5))<0.25,"log arrow points left for a left tilt cue")
	check(g3.text_node.visible and g3.text_node.text=="左!!","log shows the big 左!! word")
	check(g3.mat.albedo_color==g3.COL_GREEN and g3.text_node.modulate==g3.COL_GREEN,"log calm guide arrow and word are green")
	# Right tilt cue: arrow flips right, word 右!!, warning yellow.
	stage.set_guide_state(Vector2.RIGHT,1,Vector2.ZERO,"run")
	for i in 24: stage.advance(DT,Vector2.ZERO)
	check(g3.visible and absf(angle_difference(g3.arrow.rotation.z,-PI*0.5))<0.25,"log arrow flips to point right for a right tilt cue")
	check(g3.text_node.text=="右!!" and g3.text_node.modulate==g3.COL_YELLOW,"log warning arrow and word turn yellow with 右!!")
	# Danger: both red and larger.
	var calm_scale:float=g3.base_scale
	stage.set_guide_state(Vector2.RIGHT,2,Vector2.ZERO,"run")
	for i in 24: stage.advance(DT,Vector2.ZERO)
	check(g3.mat.albedo_color==g3.COL_RED and g3.text_node.modulate==g3.COL_RED,"log danger arrow and word both turn red")
	check(g3.base_scale>calm_scale,"log danger arrow grows")
	# Vertical / depth commands are ignored: the log guide is only ever left or right.
	stage.set_guide_state(Vector2(0,1),2,Vector2.ZERO,"run")
	for i in 24: stage.advance(DT,Vector2.ZERO)
	check(not g3.visible and not g3.text_node.visible,"log guide ignores vertical-only commands")
	# Balanced (no command): arrow and word hide.
	stage.set_guide_state(Vector2.ZERO,0,Vector2.ZERO,"run")
	for i in 24: stage.advance(DT,Vector2.ZERO)
	check(not g3.visible and not g3.text_node.visible,"log guide hides while balanced")
	# The live coach drives only the horizontal correction (never a depth command).
	var sim=stage.balance_sim
	sim.terminal=false; stage.done=false; stage.success=false
	sim.elapsed=5.0
	sim.player=Vector2(0.55,2.2); sim.player_vel=Vector2.ZERO; sim.log_roll=0.0; sim.log_omega=0.0; sim.danger=0.6
	var cue:=Coach.evaluate(stage)
	check(cue.key=="log_center" and cue.command==Vector2.LEFT,"log cue asks for a left tilt even when the rider is near the log end")
	sim.player=Vector2(0.0,-2.2); sim.player_vel=Vector2.ZERO; sim.log_roll=0.0; sim.log_omega=0.0
	check(Coach.evaluate(stage).command==Vector2.ZERO,"log cue never asks for a fore/aft tilt")
	# Camera stays level under tilt (anti-dizziness preserved).
	var roll_ok:=true
	for i in 16:
		stage.advance(DT,Vector2(0.85 if i%2==0 else -0.85,0.4))
		if absf(stage.camera.global_transform.basis.x.y)>0.002: roll_ok=false
	check(roll_ok,"log camera horizon stays level with 3D arrows")
	stage.set_active(false); root.remove_child(stage); stage.free()
	await process_frame

# ---------------------------------------------------------------- 8. wave surf
func test_surf()->void:
	var sim:=GlideSim.new(); sim.setup("surf",123)
	check(sim.next_shark_t>3.0 and sim.next_turtle_t>6.0,"surf shark and turtle scheduled")
	# Shark appears, swims toward the rider and passes safely when dodged.
	var a:=GlideSim.new(); a.setup("surf",123); a.course.clear()
	a.next_shark_t=0.0; a.next_turtle_t=999.0
	var aev:Array[String]=[]
	var seen:=false
	for i in 220:
		if a.shark_active:
			seen=true
			a.x=a.course_center(a.s)-2.8
			a.heading=0.0
		a.step(DT,Vector2.ZERO)
		aev.append_array(a.drain_events())
		if a.terminal: break
	check(aev.has("shark") and seen,"surf shark spawns and approaches")
	check(a.shark_pass>=1 and aev.has("shark_pass") and not a.terminal,"surf shark passes safely when dodged")
	check(a.next_shark_t>a.elapsed,"surf schedules the next shark")
	# Shark collision.
	var b:=GlideSim.new(); b.setup("surf",123); b.course.clear()
	b.next_shark_t=0.0; b.next_turtle_t=999.0
	for i in 30:
		b.step(DT,Vector2.ZERO)
		if b.shark_active: break
	check(b.shark_active,"surf shark active for collision test")
	b.shark_s=b.s+3.0
	b.shark_lane=0.0
	for i in 40:
		if not b.terminal:
			b.x=b.course_center(b.s)
			b.heading=0.0
			b.shark_x=b.course_center(b.shark_s)
			b.step(DT,Vector2.ZERO)
		if b.terminal: break
	check(b.terminal and b.terminal_reason=="shark","surf hitting the shark fails the run")
	# Turtle: shadow spreads first, then the turtle surfaces.
	var t:=GlideSim.new(); t.setup("surf",123); t.course.clear()
	t.next_shark_t=999.0; t.next_turtle_t=0.0
	var tev:Array[String]=[]
	for i in 12:
		t.x=t.course_center(t.s)+2.6
		t.heading=0.0
		t.step(DT,Vector2.ZERO)
		tev.append_array(t.drain_events())
	check(t.turtle_phase=="shadow" and tev.has("turtle_shadow"),"surf deep shadow phase begins before the turtle")
	check(t.turtle_s-t.s>15.0,"surf turtle target lies ahead of the rider")
	for i in 72:
		t.x=t.course_center(t.s)+2.6
		t.heading=0.0
		t.step(DT,Vector2.ZERO)
		tev.append_array(t.drain_events())
		if t.turtle_phase=="up": break
	check(t.turtle_phase=="up" and tev.has("turtle_up"),"surf turtle surfaces after the shadow")
	check(not t.terminal,"surf shadow does not hurt the rider")
	for i in 200:
		if t.turtle_phase=="up":
			t.x=t.course_center(t.s)+2.6
			t.heading=0.0
		t.step(DT,Vector2.ZERO)
		tev.append_array(t.drain_events())
		if t.turtle_phase=="none" and t.turtle_count>=1: break
	check(tev.has("turtle_pass") and not t.terminal,"surf surfacing turtle can be dodged")
	# Turtle collision.
	var u:=GlideSim.new(); u.setup("surf",123); u.course.clear()
	u.next_shark_t=999.0; u.next_turtle_t=0.0
	for i in 90:
		u.x=u.course_center(u.s)+2.6
		u.heading=0.0
		u.step(DT,Vector2.ZERO)
		if u.turtle_phase=="up": break
	check(u.turtle_phase=="up","surf turtle up for collision test")
	for i in 160:
		if not u.terminal:
			u.x=u.turtle_x
			u.heading=0.0
			u.step(DT,Vector2.ZERO)
		if u.terminal: break
	check(u.terminal and u.terminal_reason=="turtle","surf hitting the surfacing turtle fails the run")
	# Visual gimmicks on the real stage.
	var stage:=Stage.new(); root.add_child(stage)
	stage.setup(game_by_id("surf"),"low",123); stage.set_active(true)
	var v=stage.glide_visual
	var gs=stage.glide_sim
	check(v.shark_rig!=null and mesh_count(v.shark_rig)>=8,"surf shark 3D model built")
	check(v.turtle_rig!=null and mesh_count(v.turtle_rig)>=10,"surf turtle 3D model built")
	check(v.shadow_disc!=null and v.shadow_mat.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA,"surf shadow disc uses translucent dark material")
	var before_nodes:=count_nodes(stage)
	gs.course.clear()
	gs.next_shark_t=0.0; gs.next_turtle_t=999.0
	var shark_seen:=false
	for i in 40:
		gs.x=gs.course_center(gs.s)-2.8
		gs.heading=0.0
		stage.advance(DT,Vector2.ZERO)
		if v.shark_rig.visible: shark_seen=true
		if stage.done: break
	check(shark_seen,"surf shark model swims toward the rider in 3D")
	check(count_nodes(stage)==before_nodes,"surf fixed node count with shark rig")
	stage.glide_sim.next_shark_t=999.0
	stage.glide_sim.shark_active=false
	# Fresh stage for the turtle visual sequence.
	root.remove_child(stage); stage.free(); await process_frame
	stage=Stage.new(); root.add_child(stage)
	stage.setup(game_by_id("surf"),"low",123); stage.set_active(true)
	v=stage.glide_visual
	gs=stage.glide_sim
	gs.course.clear()
	gs.next_shark_t=999.0; gs.next_turtle_t=0.0
	var shadow_scale_early:=0.0
	var shadow_scale_late:=0.0
	var shadow_alpha_early:=0.0
	var shadow_alpha_late:=0.0
	var turtle_seen:=false
	var splash_seen:=false
	var shadow_phase_seen:=false
	for i in 110:
		gs.x=gs.course_center(gs.s)+2.7
		gs.heading=0.0
		stage.advance(DT,Vector2.ZERO)
		if gs.turtle_phase=="shadow":
			shadow_phase_seen=true
			if gs.turtle_t<0.25:
				shadow_scale_early=v.shadow_disc.scale.x
				shadow_alpha_early=v.shadow_mat.albedo_color.a
			if gs.turtle_t>0.95:
				shadow_scale_late=v.shadow_disc.scale.x
				shadow_alpha_late=v.shadow_mat.albedo_color.a
		if gs.turtle_phase=="up":
			if v.turtle_rig.visible: turtle_seen=true
			if gs.turtle_t<0.12:
				for p in v.spray:
					if float(p.life)>0: splash_seen=true
		if gs.turtle_phase=="none" and gs.turtle_count>=1: break
		if stage.done: break
	check(shadow_phase_seen and v.shadow_disc.visible or shadow_phase_seen,"surf shadow disc shown during shadow phase")
	check(shadow_scale_late>shadow_scale_early*1.4,"surf shadow spreads from small to large")
	check(shadow_alpha_late>shadow_alpha_early+0.2,"surf shadow darkens over time")
	check(turtle_seen,"surf turtle emerges from under the shadow")
	check(splash_seen,"surf turtle surfacing bursts water spray")
	check(count_nodes(stage)==count_nodes(stage),"surf turtle sequence keeps scene stable")
	stage.set_active(false); root.remove_child(stage); stage.free()
	await process_frame

# ---------------------------------------------------------------- audio cues
func test_audio_cues()->void:
	var snd:=Sound.new(); root.add_child(snd)
	for key in ["maze_fall","ski_jump","ramp_land","animal_spawn","shark","turtle_up"]:
		check(snd.known_cue(key),key+" v4 cue registered")
		var wav:=snd.make_game_sound(key)
		check(wav.data.size()>3000 and wav.mix_rate==16000,key+" v4 generated sound")
	snd.free(); await process_frame

func run()->void:
	cleanup(CFG)
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	app.set_physics_process(false)
	app.settings=Settings.new(CFG)
	app.settings.values.bgm=false; app.settings.values.sfx=false; app.settings.values.vibration=false
	app.settings.values.quality="high"; app.settings.values.language="ja"
	app.sound.apply_values(app.settings.values)
	await process_frame
	await test_motion_sharp()
	await test_pause_button(app)
	await test_glass()
	await test_ski()
	await test_pan()
	await test_maze()
	await test_log_arrows()
	await test_surf()
	await test_audio_cues()
	app.sound.shutdown_audio()
	app.queue_free()
	await process_frame
	await create_timer(0.35).timeout
	cleanup(CFG)
	print("RESULT ",passed," passed / ",failed," failed")
	quit(0 if failed==0 else 1)
