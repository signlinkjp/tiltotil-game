extends SceneTree
const Catalog=preload("res://scripts/catalog.gd")
const Stage=preload("res://scripts/stage.gd")
const Pose=preload("res://scripts/versus_pose.gd")
const Proto=preload("res://scripts/versus_protocol.gd")
const Transport=preload("res://scripts/versus_transport.gd")
const View=preload("res://scripts/versus_view.gd")
const Report=preload("res://scripts/device_report.gd")
const DT:=1.0/60.0
var passed:=0
var failed:=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,what:String)->void:
	if ok:passed+=1;print("PASS ",what)
	else:failed+=1;push_error("FAIL "+what)
func pump(a,b,at,bt,dt:float=0.0)->void:
	for i in 3:at.poll(0.0);bt.poll(0.0)
	a.tick(dt);b.tick(dt)
	at.poll(0.0);bt.poll(0.0)
func update(view,session,dt:float)->void:
	view.update_remote(session,dt,"Wait","Stale","Live","End")
func run()->void:
	for spec in Catalog.GAMES:
		var broker=Transport.LoopbackBroker.new()
		var a=Proto.new("A");var b=Proto.new("B")
		var at=broker.transport("A");var bt=broker.transport("B")
		a.attach_and_host("ABC234",at);b.attach_and_join(Proto.parse_payload(Proto.encode_payload("ABC234")),bt)
		pump(a,b,at,bt);a.select_game(spec.id,201);pump(a,b,at,bt)
		a.set_ready(true);b.set_ready(true);pump(a,b,at,bt);pump(a,b,at,bt,3.2)
		check(a.phase=="playing" and b.phase=="playing",spec.id+" paired")
		var sa=Stage.new();root.add_child(sa);sa.setup(spec,"low",201);sa.set_active(true)
		var sb=Stage.new();root.add_child(sb);sb.setup(spec,"low",201);sb.set_active(true)
		var va=View.new();root.add_child(va);va.setup(spec,201,spec.land,"B")
		var vb=View.new();root.add_child(vb);vb.setup(spec,201,spec.land,"A")
		for i in 25:
			if spec.id=="maze":
				sa.ball.position.x+=0.002;sb.ball.position.x-=0.002
			else:sa.advance(DT,Vector2(0.35,0.12));sb.advance(DT,Vector2(-0.45,-0.18))
		var aa:Dictionary=Pose.capture(sa);var bb:Dictionary=Pose.capture(sb)
		check(aa!=bb,spec.id+" independent inputs")
		var captures_a:=0;var captures_b:=0
		# 360 ticks. Local stages are frozen here to measure transport and rendering schedule,
		# not gameplay duration or GPU performance.
		for i in 360:
			pump(a,b,at,bt,DT)
			if a.pose_send_due():captures_a+=1;a.send_pose(Pose.capture(sa))
			if b.pose_send_due():captures_b+=1;b.send_pose(Pose.capture(sb))
			pump(a,b,at,bt)
			update(va,a,DT);update(vb,b,DT)
		check(captures_a==60 and captures_b==60 and a.poses_published==60 and b.poses_published==60,spec.id+" exactly 10Hz capture and publish at 60Hz")
		check(a.poses_received==60 and b.poses_received==60 and a.opp_pose==bb and b.opp_pose==aa,spec.id+" all snapshots received both directions")
		check(va.pose_applications>=119 and va.pose_applications<=121 and va.render_requests==va.pose_applications and vb.render_requests==va.render_requests,spec.id+" opponent apply/request capped at 20Hz")
		check(Pose.capture(sa)==aa and Pose.capture(sb)==bb,spec.id+" remote display never changes own state")
		var base_pixels:int=va.requested_pixels
		var base_requests:int=va.render_requests
		for i in 160:va.observe_frame(0.035)
		check(va.budget_tier==2,spec.id+" sustained overload reduces opponent budget")
		for i in 60:
			pump(a,b,at,bt,DT)
			if b.pose_send_due():b.send_pose(bb)
			pump(a,b,at,bt);update(va,a,DT)
		var limited:int=va.render_requests-base_requests
		var pixels:int=va.requested_pixels-base_pixels
		check(limited>=9 and limited<=11 and va.viewport.size==(Vector2i(192,108) if spec.land else Vector2i(108,140)),spec.id+" low-tier 10Hz / reduced resolution")
		check(pixels<base_pixels/6*0.24,spec.id+" reduced requested pixel work")
		var count:int=va.render_requests
		a.tick(2.0);update(va,a,DT)
		for i in 60:update(va,a,DT)
		check(va.render_requests==count and va.state_label.text=="Stale",spec.id+" stale connection freezes render")
		b.tick(0.11);b.send_pose(bb);pump(a,b,at,bt);update(va,a,DT)
		check(va.render_requests==count+1 and va.state_label.text=="Live",spec.id+" fresh reconnect renders immediately")
		for i in 600:va.observe_frame(DT)
		check(va.budget_tier==0,spec.id+" sustained recovery restores quality")
		check(a.send_pose(aa,true) and not a.send_pose(aa,true) and not a.pose_send_due(),spec.id+" terminal pose sends exactly once")
		pump(a,b,at,bt)
		var qa=Report.new("user://v11-test-report.json")
		qa.begin(spec.id,"low",spec.land,0.0,0)
		qa.record_versus(a.poses_published,a.poses_received,va.metrics())
		check(qa.active.versus.render_requests==va.render_requests and qa.active.versus.poses_published==a.poses_published,spec.id+" QA counters")
		print("METRIC ",JSON.stringify({"game":spec.id,"baseline_capture_opportunities":360,"actual_captures":captures_a,"normal_requests_6s":base_requests,"normal_requested_pixels_6s":base_pixels,"limited_requests_1s":limited,"limited_requested_pixels_1s":pixels}))
		a.leave();b.leave();sa.free();sb.free();va.free();vb.free();await process_frame
	print("RESULT ",passed," passed / ",failed," failed")
	quit(0 if failed==0 else 1)
