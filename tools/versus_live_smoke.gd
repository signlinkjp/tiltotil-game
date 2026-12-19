extends SceneTree
# Live smoke test for the v7 versus transport on the real Supabase Realtime
# `games-realtime` project (not part of tests/run.sh: needs the internet).
#   godot --headless --path . --script tools/versus_live_smoke.gd
# Opens two WebSocket clients on a random tiltotil-room channel and walks the
# lobby -> select -> ready -> countdown handshake, then prints LIVE_SMOKE OK.
const T=preload("res://scripts/versus_transport.gd").SupabaseTransport
const P=preload("res://scripts/versus_protocol.gd")

func _initialize()->void: call_deferred("run")

func _pump(a,b,ta,tb,seconds:float,stop:Callable)->void:
	var n:=int(seconds/0.1)
	for i in n:
		ta.poll(0.1); tb.poll(0.1); a.tick(0.1); b.tick(0.1)
		await create_timer(0.1).timeout
		if stop.call(): return

func run()->void:
	var code=P.make_code()
	var a=P.new("liveHost"); var b=P.new("liveGuest")
	var ta=T.new(); var tb=T.new()
	a.attach_and_host(code,ta)
	await _pump(a,b,ta,tb,6.0,func(): return ta.joined)
	if not ta.joined:
		print("LIVE_SMOKE FAIL host not joined: ",ta.last_error)
		quit(1); return
	b.attach_and_join(code,tb)
	await _pump(a,b,ta,tb,10.0,func(): return a.phase=="selecting" and b.phase=="waiting_select")
	var ok1:bool=a.phase=="selecting" and b.phase=="waiting_select"
	a.select_game("log",1234)
	await _pump(a,b,ta,tb,6.0,func(): return b.phase=="ready" and b.seed_value==1234)
	var ok2:bool=b.phase=="ready" and b.seed_value==1234
	b.set_ready(true); a.set_ready(true)
	await _pump(a,b,ta,tb,6.0,func(): return a.phase=="countdown" and b.phase=="countdown")
	var ok3:bool=a.phase=="countdown" and b.phase=="countdown"
	print("LIVE_SMOKE ",("OK" if ok1 and ok2 and ok3 else "FAIL")," room=",code," paired=",ok1," selected=",ok2," countdown=",ok3," sent=",ta.sent_count,"/",tb.sent_count)
	a.leave(); b.leave()
	await create_timer(0.3).timeout
	quit(0 if ok1 and ok2 and ok3 else 1)
