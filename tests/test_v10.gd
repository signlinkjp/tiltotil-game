extends SceneTree
const Catalog=preload("res://scripts/catalog.gd")
const Stage=preload("res://scripts/stage.gd")
const Pose=preload("res://scripts/versus_pose.gd")
const Proto=preload("res://scripts/versus_protocol.gd")
const Transport=preload("res://scripts/versus_transport.gd")
const View=preload("res://scripts/versus_view.gd")
const Guide=preload("res://scripts/guide_arrow_3d.gd")
const Coach=preload("res://scripts/live_coach.gd")
const I18n=preload("res://scripts/i18n.gd")
const Maze=preload("res://scripts/maze_layout.gd")
var passed:=0
var failed:=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,what:String)->void:
	if ok:passed+=1;print("PASS ",what)
	else:failed+=1;push_error("FAIL "+what)
func pump(a,b,at,bt,dt:float=0.0)->void:
	for i in 3:
		at.poll(0.0);bt.poll(0.0)
	a.tick(dt);b.tick(dt)
	at.poll(0.0);bt.poll(0.0)
func run()->void:
	for spec in Catalog.GAMES:
		var broker=Transport.LoopbackBroker.new()
		var a=Proto.new("player_a");var b=Proto.new("player_b")
		var at=broker.transport("player_a");var bt=broker.transport("player_b")
		a.attach_and_host("ABC234",at)
		b.attach_and_join(Proto.parse_payload(Proto.encode_payload("ABC234")),bt)
		pump(a,b,at,bt)
		a.select_game(spec.id,201);pump(a,b,at,bt)
		a.set_ready(true);b.set_ready(true);pump(a,b,at,bt);pump(a,b,at,bt,3.2)
		check(a.phase=="playing" and b.phase=="playing" and a.seed_value==b.seed_value and a.round_number==b.round_number,spec.id+" same seeded match through QR/room transport")
		var sa=Stage.new();root.add_child(sa);sa.setup(spec,"low",a.seed_value);sa.set_active(true)
		var sb=Stage.new();root.add_child(sb);sb.setup(spec,"low",b.seed_value);sb.set_active(true)
		var inset=View.new();root.add_child(inset);inset.setup(spec,a.seed_value,spec.land,"P2")
		if spec.id=="maze":
			sa.ball.position+=Vector3(0.2,0,0)
			sb.ball.position+=Vector3(-0.2,0,0)
		else:
			for i in 20:sa.advance(1.0/60.0,Vector2(0.30,0.12));sb.advance(1.0/60.0,Vector2(-0.45,-0.18))
		var aa:Dictionary=Pose.capture(sa)
		var bb:Dictionary=Pose.capture(sb)
		# Real wire path uses JSON, not engine Vector variants.
		aa=JSON.parse_string(JSON.stringify(aa));bb=JSON.parse_string(JSON.stringify(bb))
		check(Pose.validate(spec.id,aa) and Pose.validate(spec.id,bb),spec.id+" both snapshots survive JSON")
		check(aa!=bb,spec.id+" A/B independent controls produce distinct state")
		a.send_pose(aa);b.send_pose(bb);pump(a,b,at,bt)
		check(a.opp_pose==bb and b.opp_pose==aa,spec.id+" bidirectional peer snapshots")
		inset.update_remote(a,0.1,"Wait","Stale","Live","End")
		check(inset.has_pose and inset.texture_view.visible and inset.state_label.text=="Live",spec.id+" opponent 3D viewport receives data")
		check(inset.viewport.world_3d!=root.world_3d and not inset.remote.guide3d.hints_enabled,spec.id+" remote world/input isolation")
		check(Pose.capture(sa)==Pose.capture(sa) and JSON.parse_string(JSON.stringify(Pose.capture(sa)))==aa,spec.id+" opponent updates never change local state")
		# Reject bad order, sender, game, round, and malformed data.
		var msg={"from":"player_b","round":a.round_number,"seed":a.seed_value,"game":spec.id,"seq":a.opp_pose_seq+2,"data":bb}
		var before:int=a.opp_pose_seq
		var bad:=msg.duplicate(true);bad.from="intruder";a._on_broadcast("pose",bad)
		bad=msg.duplicate(true);bad.round-=1;a._on_broadcast("pose",bad)
		bad=msg.duplicate(true);bad.seq=before;a._on_broadcast("pose",bad)
		bad=msg.duplicate(true);bad.data={};a._on_broadcast("pose",bad)
		check(a.opp_pose_seq==before,spec.id+" rejects third peer / old round / duplicate / malformed")
		a.tick(2.0);inset.update_remote(a,0.1,"Wait","Stale","Live","End")
		check(inset.state_label.text=="Stale",spec.id+" stale status, no invented movement")
		sa.set_guide_language("ja");sa.set_guide_options(false,true)
		sa.set_guide_state(Vector2.RIGHT,0,Vector2.ZERO,"run");sa.guide3d.advance(0.02)
		check(sa.guide3d.visible,spec.id+" right guidance")
		if spec.id!="log":
			sa.set_guide_state(Vector2.DOWN,1,Vector2.ZERO,"run");sa.guide3d.advance(0.02)
			check(sa.guide3d.text_node.visible and sa.guide3d.text_node.text=="奥に傾けて！",spec.id+" forward depth word")
			sa.set_guide_state(Vector2.UP,1,Vector2.ZERO,"run");sa.guide3d.advance(0.02)
			check(sa.guide3d.text_node.visible and sa.guide3d.text_node.text=="手前に傾けて！",spec.id+" backward depth word")
		sa.set_guide_state(Vector2.ZERO,1,Vector2.RIGHT,"run");sa.guide3d.advance(0.02)
		check(not sa.guide3d.visible,spec.id+" no false direction")
		sa.set_guide_options(false,false);sa.set_guide_state(Vector2.RIGHT,2,Vector2.ZERO,"run");sa.guide3d.advance(0.02)
		check(not sa.guide3d.visible,spec.id+" hints off")
		a.leave();b.leave()
		sa.free();sb.free();inset.free();await process_frame
	var st=Stage.new();root.add_child(st);st.setup(Catalog.GAMES[0],"low",201)
	var sim=st.balance_sim
	sim.log_omega=1.5
	check(Coach.evaluate(st).command==Vector2.LEFT,"log top moves right -> tilt left")
	sim.log_omega=-1.5
	check(Coach.evaluate(st).command==Vector2.RIGHT,"log top moves left -> tilt right")
	for lang in I18n.LANGS:
		check(I18n.glyphs_ok(st.guide3d.text_font,Guide.depth_text(1,lang)) and I18n.glyphs_ok(st.guide3d.text_font,Guide.depth_text(-1,lang)),lang+" direction text glyphs")
	st.free()
	print("RESULT ",passed," passed / ",failed," failed")
	quit(0 if failed==0 else 1)
