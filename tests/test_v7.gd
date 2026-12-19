extends SceneTree
# v7 suite: PRO (¥200 one-time) / free 4 games / 2-player versus (QR + room,
# Supabase Realtime transport + loopback) / T-set 17 items.
const Catalog=preload("res://scripts/catalog.gd")
const Settings=preload("res://scripts/settings.gd")
const ProStore=preload("res://scripts/pro_store.gd")
const QrCode=preload("res://scripts/qr_code.gd")
const Protocol=preload("res://scripts/versus_protocol.gd")
const Transport=preload("res://scripts/versus_transport.gd")
const Stage=preload("res://scripts/stage.gd")
const DT:=1.0/60.0
const NEUTRAL:=Vector3(0,-9.8,0)
const CFG:="user://test-v7.cfg"
var passed:=0
var failed:=0
var app

func _initialize()->void: call_deferred("run")

func check(ok:bool,name:String)->void:
	if ok: passed+=1; print("PASS ",name)
	else: failed+=1; push_error("FAIL "+name)

func cleanup(path:String)->void:
	for suffix in ["",".tmp",".bak",".bak.tmp"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))

func glyphs_ok(font:Font,s:String)->bool:
	for ch in s:
		if ch=="\n" or ch==" ": continue
		if not font.has_char(ch.unicode_at(0)): return false
	return true

func glyphs_tree_ok(font:Font,n:Node)->bool:
	if n is Label or n is BaseButton:
		if not glyphs_ok(font,String(n.get("text"))): return false
	for c in n.get_children():
		if not glyphs_tree_ok(font,c): return false
	return true

func game_by_id(id:String)->Dictionary:
	for g in Catalog.GAMES:
		if g.id==id: return g
	return {}

func find_button(n:Node,needle:String)->Button:
	for b in n.find_children("*","Button",true,false):
		if b is Button and needle in String(b.text): return b
	return null

func find_named(n:Node,node_name:String)->Node:
	return n.find_child(node_name,true,false)

func has_text(n:Node,needle:String)->bool:
	for l in n.find_children("*","Label",true,false):
		if l is Label and needle in String(l.text): return true
	for b in n.find_children("*","BaseButton",true,false):
		if b is BaseButton and needle in String(b.text): return true
	return false

func feed(m,vec:Vector3,frames:int,gyro:=Vector3.ZERO)->void:
	for i in frames: m.feed(vec,vec,gyro,DT)

# ================================================================ 1. PRO / free structure
func test_free_and_pro_structure()->void:
	var free_ids:Array=[]
	var pro_ids:Array=[]
	var free_p:=0
	var free_l:=0
	var pro_p:=0
	var pro_l:=0
	for g in Catalog.GAMES:
		if ProStore.is_free_game(String(g.id)):
			free_ids.append(String(g.id))
			if bool(g.land): free_l+=1
			else: free_p+=1
		elif ProStore.is_pro_game(String(g.id)):
			pro_ids.append(String(g.id))
			if bool(g.land): pro_l+=1
			else: pro_p+=1
	check(free_ids.size()==4 and pro_ids.size()==6 and free_ids.size()+pro_ids.size()==10,"PRO split covers all 10 games (4 free / 6 PRO)")
	check(ProStore.is_free_game("maze") and ProStore.is_free_game("glass") and ProStore.is_free_game("log") and ProStore.is_free_game("surf"),"free 4 = maze, glass (portrait) + log, surf (landscape)")
	check(free_p==2 and free_l==2 and pro_p==3 and pro_l==3,"free 2 portrait + 2 landscape, PRO 3 portrait + 3 landscape")
	for id in ["ski","pan","tower","bird","space","sky"]:
		check(ProStore.is_pro_game(id),"%s is PRO-locked"%id)
	check(ProStore.PRODUCT_ID=="jp.signlink.Tiltotil.pro","StoreKit product id is jp.signlink.Tiltotil.pro")
	check(ProStore.PRICE_JPY==200 and ProStore.PRICE_LABEL=="¥200","PRO price is ¥200 one-time")

func test_pro_store_transitions()->void:
	cleanup(CFG)
	var s=Settings.new(CFG)
	check(Settings.DEFAULTS.has("pro_owned") and s.values.pro_owned==false,"pro_owned defaults to false")
	var mock=ProStore.MockBackend.new()
	var store=ProStore.new(s,mock)
	check(store.state==ProStore.S_IDLE and not store.owns(),"store starts idle / not owned")
	# cancel
	mock.purchase_results=["cancel"]
	check(store.purchase()==ProStore.S_CANCELLED and not store.owns() and not s.values.pro_owned,"cancelled purchase stays locked")
	check(Settings.new(CFG).values.pro_owned==false,"cancelled purchase is not persisted")
	# failure
	mock.purchase_results=["failed"]
	check(store.purchase()==ProStore.S_FAILED and not store.owns(),"failed purchase stays locked")
	# success
	mock.purchase_results=["ok"]
	check(store.purchase()==ProStore.S_OWNED and store.owns() and s.values.pro_owned,"successful purchase grants PRO")
	check(mock.calls[mock.calls.size()-1]=="purchase:"+ProStore.PRODUCT_ID,"purchase uses the PRO product id")
	check(Settings.new(CFG).values.pro_owned==true,"PRO entitlement persists in the local settings file")
	# purchase while owned never calls the backend again
	var before=mock.calls.size()
	check(store.purchase()==ProStore.S_OWNED and mock.calls.size()==before,"owning PRO does not re-purchase")
	# restore when already owned
	check(store.restore()==ProStore.S_OWNED and store.owns(),"restore when owned keeps PRO")
	check(glyphs_ok(load("res://assets/fonts/TiltUIJP.otf"),store.status_text(true)+store.status_text(false)),"PRO status texts use bundled glyphs")
	# fresh device restore flows
	cleanup(CFG)
	var s2=Settings.new(CFG)
	var mock2=ProStore.MockBackend.new()
	var store2=ProStore.new(s2,mock2)
	mock2.restore_results=["none"]
	check(store2.restore()==ProStore.S_NOT_FOUND and not store2.owns(),"restore with no prior purchase reports not_found and stays locked")
	mock2.restore_results=["ok"]
	check(store2.restore()==ProStore.S_OWNED and store2.owns() and s2.values.pro_owned,"restore finds the purchase and grants PRO")
	check(Settings.new(CFG).values.pro_owned==true,"restored PRO persists")
	check(mock2.calls[mock2.calls.size()-1]=="restore:"+ProStore.PRODUCT_ID,"restore uses the PRO product id")
	# unavailable backend (mobile without StoreKit)
	cleanup(CFG)
	var s3=Settings.new(CFG)
	var store3=ProStore.new(s3,ProStore.MockBackend.new())
	store3.backend=null
	check(store3.purchase()==ProStore.S_UNAVAILABLE and not store3.owns(),"missing store backend never fakes a purchase")
	# pending (async StoreKit) -> completion
	cleanup(CFG)
	var s4=Settings.new(CFG)
	var mock4=ProStore.MockBackend.new()
	var store4=ProStore.new(s4,mock4)
	mock4.purchase_results=["pending"]
	check(store4.purchase()==ProStore.S_PURCHASING and store4.is_busy(),"async StoreKit request enters purchasing state")
	mock4.purchase_results=["cancel"]
	check(store4.purchase()=="busy" and store4.state==ProStore.S_PURCHASING and store4.purchase_attempts==1,"busy state ignores a second purchase tap")
	check(store4.complete_purchase(true)==ProStore.S_OWNED and store4.owns(),"StoreKit completion grants PRO")
	# saved entitlement survives a new app session and clean_values validates text_size
	var old:=ConfigFile.new()
	old.set_value("settings","language","ja")
	old.set_value("settings","sensitivity",1.0)
	old.save(CFG)
	var migrated=Settings.new(CFG)
	check(migrated.values.pro_owned==false and migrated.values.effects==true and migrated.values.text_size=="standard","older settings files migrate with v7 defaults")
	check(migrated.clean_values({"text_size":"huge"}).text_size=="standard" and migrated.clean_values({"effects":"bad"}).effects==true,"invalid v7 setting values fall back to defaults")
	migrated.values.text_size="xlarge"; migrated.values.effects=false; migrated.values.pro_owned=true
	check(migrated.save_data()==OK,"v7 settings save")
	var back=Settings.new(CFG)
	check(back.values.text_size=="xlarge" and back.values.effects==false and back.values.pro_owned==true,"v7 settings restore from disk")
	cleanup(CFG)

# ================================================================ 2. QR code
func test_qr()->void:
	check(Protocol.normalize_code("abc-234")=="ABC234","room codes normalize case and separators")
	check(Protocol.normalize_code("ABC10O")=="","invalid room code characters are rejected")
	check(Protocol.normalize_code("AB")=="","short codes are rejected")
	var code=Protocol.make_code()
	check(code.length()==6 and Protocol.is_valid_code(code),"make_code produces a valid 6-char code (%s)"%code)
	var payload=Protocol.encode_payload(code)
	check(payload.begins_with("tiltotil://versus?room=") and Protocol.parse_payload(payload)==code,"QR payload round-trips to the room code")
	check(Protocol.parse_payload("  "+payload.to_upper()+" ")==code,"QR payload parse tolerates case/whitespace")
	var m:Array=QrCode.encode_text(payload)
	check(m.size()==25 and int(m[0].size())==25,"versus payload encodes as a 25x25 (v2) QR matrix")
	check(QrCode.encode_text(payload)==m,"QR encoding is deterministic")
	# Finder patterns (7x7 corners): outer ring dark, inner ring light, centre 3x3 dark.
	var finder_ok:=true
	for corner in [[0,0],[18,0],[0,18]]:
		var ox:int=corner[0]
		var oy:int=corner[1]
		for dy in 7:
			for dx in 7:
				var dist:=maxi(absi(dx-3),absi(dy-3))
				var want:=dist!=2
				if bool(m[oy+dy][ox+dx])!=want: finder_ok=false
	check(finder_ok,"QR matrix has three proper finder patterns")
	check(bool(m[25-8][8])==true,"QR dark module is set")
	var img=QrCode.to_image(m,8,4)
	check(img.get_width()==(25+8)*8 and img.get_height()==(25+8)*8,"QR image includes a 4-module quiet zone")
	var tex=QrCode.to_texture(m,7,4)
	check(tex.get_width()>0,"QR texture is created for the lobby")
	var short:Array=QrCode.encode_text("HELLO")
	check(short.size()==21,"short text encodes as version 1 (21x21)")
	var wide:Array=QrCode.encode_text("x".repeat(60))
	check(wide.size()==33,"longer text upgrades to version 4 (33x33)")
	check(QrCode.encode_text("x".repeat(79)).is_empty(),"payloads beyond version 4 are refused")

# ================================================================ 3. versus protocol (loopback)
func pump(h,g,hr,gr,dt:float=0.0)->void:
	hr.poll(dt); gr.poll(dt)
	h.tick(dt); g.tick(dt)
	hr.poll(0.0); gr.poll(0.0)
	h.tick(0.0); g.tick(0.0)

func test_versus_protocol()->void:
	var broker=Transport.LoopbackBroker.new()
	var host_id="host1"
	var guest_id="guest1"
	var h=Protocol.new(host_id)
	var g=Protocol.new(guest_id)
	var hr=broker.transport(host_id)
	var gr=broker.transport(guest_id)
	var code="ABC234"
	h.attach_and_host(code,hr)
	g.attach_and_join(code,gr)
	check(h.phase=="waiting_host" and h.is_host(),"host starts in waiting_host")
	pump(h,g,hr,gr)
	check(h.phase=="selecting" and h.opp_id==guest_id and h.opp_present,"guest hello pairs the host -> selecting")
	check(g.phase=="waiting_select" and g.opp_id==host_id and g.opp_present,"host welcome moves the guest -> waiting_select")
	# host picks any of the 10 games
	var all_ok:=true
	for data in Catalog.GAMES:
		if not Protocol.valid_game_id(String(data.id)): all_ok=false
	check(all_ok,"all 10 games are selectable for versus")
	check(h.select_game("ski",4242), "host selects ski")
	check(h.phase=="ready" and h.game_id=="ski" and h.seed_value==4242,"host enters ready with the chosen game/seed")
	pump(h,g,hr,gr)
	check(g.phase=="ready" and g.game_id=="ski" and g.seed_value==4242,"guest receives the same game and seed")
	check(h.set_ready(true),"host can ready up")
	check(h.phase=="ready","countdown waits for both players")
	pump(h,g,hr,gr)
	check(g.opp_ready==true and not g.self_ready,"guest sees host ready")
	var events_g:Array=[]
	g.event.connect(func(kind,_d): events_g.append(kind))
	check(g.set_ready(true),"guest readies up")
	check(g.phase=="ready" and g.self_ready,"guest ready before host start arrives")
	pump(h,g,hr,gr)
	check(h.phase=="countdown" and g.phase=="countdown","both enter countdown when both are ready")
	check(events_g.has("countdown"),"guest got the countdown event")
	check(g.seed_value==4242 and g.game_id=="ski","countdown keeps the same game/seed")
	# countdown -> simultaneous play
	var ev_h:Array=[]
	var ev_g:Array=[]
	h.event.connect(func(kind,_d): ev_h.append(kind))
	g.event.connect(func(kind,_d): ev_g.append(kind))
	for i in 40: pump(h,g,hr,gr,0.1)
	check(h.phase=="playing" and g.phase=="playing","both start playing after the 3s countdown")
	check(ev_h.has("start_play") and ev_g.has("start_play"),"both got start_play")
	# progress exchange
	h.set_self_progress(12.5,12.5,0.35,false,false,"playing")
	hr.poll(0.0); gr.poll(0.0)
	pump(h,g,hr,gr,0.05)
	check(not g.opp_progress.is_empty() and is_equal_approx(float(g.opp_progress.score),12.5),"guest receives the host's progress score")
	check(is_equal_approx(float(g.opp_progress.frac),0.35),"guest receives the host's progress fraction")
	# guest finishes first (cleared), host then finishes lower -> guest wins, host loses
	g.finish_self({"score":80.0,"won":true,"time":35.0})
	pump(h,g,hr,gr)
	check(h.opp_result.get("won",false)==true and h.phase=="playing","host sees the opponent's result while still playing")
	h.finish_self({"score":40.0,"won":false,"time":20.0})
	pump(h,g,hr,gr)
	check(h.phase=="result" and h.outcome=="lose","host loses to the cleared opponent")
	check(g.phase=="result" and g.outcome=="win","guest wins")
	check(Protocol.decide({"score":10.0,"won":false},{"score":10.0,"won":false})=="draw","equal scores draw")
	check(Protocol.decide({"score":99.0,"won":true},{"score":1000.0,"won":false})=="win","a cleared run beats an uncleared higher score")
	check(Protocol.decide({"score":1.0,"won":false},{"score":0.0,"won":false,"forfeit":true})=="win","forfeit is a win")
	# rematch: both tap -> new seed, new countdown
	var old_seed=h.seed_value
	var ev_g2:Array=[]
	g.event.connect(func(kind,_d): ev_g2.append(kind))
	check(h.request_rematch(),"host requests rematch")
	pump(h,g,hr,gr)
	check(g.rematch_opp and g.phase=="result" and g.outcome=="win","guest is told the host wants a rematch (result kept)")
	var ev_h2:Array=[]
	h.event.connect(func(kind,_d): ev_h2.append(kind))
	check(g.request_rematch(),"guest requests rematch")
	pump(h,g,hr,gr)
	check(h.phase=="countdown" and g.phase=="countdown","both rematch into a new countdown")
	check(h.seed_value!=old_seed and g.seed_value==h.seed_value,"rematch uses a fresh seed shared by both")
	for i in 40: pump(h,g,hr,gr,0.1)
	check(h.phase=="playing" and g.phase=="playing","rematch round starts")
	# opponent disconnect mid-match -> forfeit win
	g.leave()
	pump(h,g,hr,gr)
	check(h.phase=="result" and h.outcome=="win" and h.opp_result.get("forfeit",false)==true,"opponent leaving mid-match is a forfeit win")
	h.leave()
	# guest retries hello while the host has not arrived yet
	var broker2=Transport.LoopbackBroker.new()
	var g2=Protocol.new("guest2")
	var g2r=broker2.transport("guest2")
	g2.attach_and_join("xyz", g2r) # invalid -> normalized empty channel; use valid code instead
	g2.leave()
	g2=Protocol.new("guest2")
	g2r=broker2.transport("guest2")
	g2.attach_and_join("DEF567",g2r)
	for i in 15: g2.tick(0.2)
	var hellos:=0
	for m in g2r.sent:
		if String(m.event)=="hello": hellos+=1
	check(hellos>=2,"guest re-sends hello until the host answers")
	var broker_offline=Transport.LoopbackBroker.new()
	broker_offline.offline=true
	var h3=Protocol.new("h3")
	var g3=Protocol.new("g3")
	h3.attach_and_host("GHI789",broker_offline.transport("h3"))
	g3.attach_and_join("GHI789",broker_offline.transport("g3"))
	for i in 5: g3.tick(0.2); h3.tick(0.0)
	check(h3.phase=="waiting_host","no pairing while offline")

# ================================================================ 4. Supabase Realtime transport (protocol frames)
func test_supabase_transport()->void:
	var T=Transport.SupabaseTransport
	check(Transport.SUPABASE_URL=="https://siivncidktbuyqwsjeqd.supabase.co" and Transport.SUPABASE_KEY.begins_with("sb_publishable_"),"games-realtime Supabase project + publishable key configured")
	var url=T.realtime_url("https://siivncidktbuyqwsjeqd.supabase.co",Transport.SUPABASE_KEY)
	check(url.begins_with("wss://siivncidktbuyqwsjeqd.supabase.co/realtime/v1/websocket?apikey=") and url.ends_with("&vsn=1.0.0"),"realtime websocket URL uses wss + apikey + vsn")
	var topic=Protocol.channel_for("ABC234")
	check(topic=="tiltotil-room:ABC234" and topic.begins_with(Protocol.CHANNEL_PREFIX),"room channel name is tiltotil-room:<CODE>")
	var join=T.join_frame(topic,Transport.SUPABASE_KEY,"clientA","1")
	check(join.topic=="realtime:"+topic and join.event=="phx_join" and join.join_ref=="1","phx_join frame targets realtime:<channel>")
	check(join.payload.access_token==Transport.SUPABASE_KEY and join.payload.config.broadcast.ack==false and join.payload.config.broadcast.self==false and join.payload.config.presence.enabled==true,"phx_join config: broadcast self=false, presence on")
	var bf=T.broadcast_frame(topic,"progress",{"from":"a","score":1.5},"1")
	check(bf.topic=="realtime:"+topic and bf.event=="broadcast" and bf.payload.type=="broadcast" and bf.payload.event=="progress" and is_equal_approx(float(bf.payload.payload.score),1.5),"broadcast frame wraps type/event/payload")
	var pf=T.presence_frame(topic,{"role":"host"},"1")
	check(pf.event=="presence" and pf.payload.event=="track" and pf.payload.payload.role=="host","presence track frame")
	check(T.heartbeat_frame(7).topic=="phoenix" and T.heartbeat_frame(7).event=="heartbeat","heartbeat frame")
	var members=T.presence_members({"k1":{"metas":[{"role":"host","name":"a"}]}})
	check(members.size()==1 and members[0].key=="k1" and members[0].role=="host","presence members are unpacked")
	# inbound frame dispatch (no socket needed)
	var tr=T.new()
	tr.channel=topic
	tr.join_ref="1"
	var got:Array=[]
	var statuses:Array=[]
	tr.handlers={"on_broadcast":func(ev,p): got.append([ev,p]), "on_status":func(s): statuses.append(s)}
	tr.handle_raw(JSON.stringify({"topic":"realtime:"+topic,"event":"phx_reply","ref":"1","payload":{"status":"ok","response":{}}}))
	check(tr.joined and statuses.has("joined"),"phx_reply ok marks the channel joined")
	tr.handle_raw(JSON.stringify({"topic":"realtime:"+topic,"event":"broadcast","payload":{"type":"broadcast","event":"progress","payload":{"from":"x","score":9.0}}}))
	check(got.size()==1 and got[0][0]=="progress" and is_equal_approx(float(got[0][1].score),9.0),"inbound broadcast reaches the handler")
	tr.handle_raw(JSON.stringify({"topic":"realtime:other","event":"broadcast","payload":{"event":"progress","payload":{}}}))
	check(got.size()==1,"broadcasts on other channels are ignored")
	tr.handle_raw(JSON.stringify({"topic":"realtime:"+topic,"event":"phx_close","payload":{}}))
	check(not tr.joined,"phx_close drops the joined state (re-join path)")
	tr.closed=true
	# live socket object can be constructed without connecting
	var live=T.new(Transport.SUPABASE_URL,Transport.SUPABASE_KEY)
	live.channel=topic
	live.closed=true
	check(live.send("hello",{"from":"a"})==false,"closed transport refuses to send")

# ================================================================ 5. app: PRO UI / versus UI / T-set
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

func test_home_pro_lock_and_modal()->void:
	await setup_app(false)
	root.size=Vector2i(540,960)
	check(app.screen=="opening","opening screen shows at launch")
	check(has_text(app.root,"タップしてスタート"),"opening has a tap-to-start / skip control")
	var skip=find_button(app.root,"タップしてスタート")
	if skip!=null: skip.pressed.emit()
	await process_frame
	check(app.screen=="home","opening skip goes to home")
	check(glyphs_tree_ok(app.theme.default_font,app.root),"home (ja) glyphs renderable")
	# badges & lock icons
	var glass_btn=find_button(app.root,"グラス運び")
	var ski_btn=find_button(app.root,"雪山スキー")
	var maze_btn=find_button(app.root,"重力迷路")
	var log_btn=find_button(app.root,"丸太バランス")
	check(glass_btn!=null and "無料" in String(glass_btn.text),"free card shows 無料 badge (glass)")
	check(log_btn!=null and "無料" in String(log_btn.text),"free card shows 無料 badge (log)")
	check(ski_btn!=null and "PRO" in String(ski_btn.text),"locked PRO card shows PRO badge (ski)")
	check(maze_btn!=null and find_named(maze_btn,"ProLockIcon")==null,"free card has no lock icon")
	check(ski_btn!=null and find_named(ski_btn,"ProLockIcon")!=null,"locked PRO card shows the lock icon")
	check(glass_btn!=null and find_named(glass_btn,"ProLockIcon")==null,"free glass card has no lock icon")
	var vs_btn=find_button(app.root,"2人対戦")
	check(vs_btn!=null and "PRO" in String(vs_btn.text) and find_named(vs_btn,"ProLockIcon")!=null,"versus entry shows PRO lock")
	# free card still opens calibration directly
	glass_btn.pressed.emit(); await process_frame
	check(app.screen=="calibrate" and String(app.selected.id)=="glass","tapping a free card opens calibration without PRO")
	app.home(); await process_frame
	# locked game card tap opens the PRO modal
	ski_btn=find_button(app.root,"雪山スキー")
	ski_btn.pressed.emit(); await process_frame
	check(app.screen=="pro_modal","tapping a locked PRO card opens the PRO purchase modal")
	check(has_text(app.root,"TILTOTIL!! PRO") and has_text(app.root,"¥200") and has_text(app.root,"買い切り"),"PRO modal shows title, ¥200 and one-time purchase")
	check(has_text(app.root,"2人通信対戦") and has_text(app.root,"残り6ゲーム"),"PRO modal lists the benefits (6 games + versus)")
	var buy=find_named(app.root,"ProPurchaseButton")
	var restore=find_named(app.root,"ProRestoreButton")
	check(buy is Button and restore is Button and "購入" in String(buy.text) and "復元" in String(restore.text),"PRO modal has purchase and restore buttons")
	check(glyphs_tree_ok(app.theme.default_font,app.root),"PRO modal (ja) glyphs renderable")
	# cancel flow from the modal
	app.pro_store.backend.purchase_results=["cancel"]
	buy.pressed.emit(); await process_frame
	check(app.screen=="pro_modal" and not app.pro_owned() and has_text(app.root,"キャンセル"),"cancelled payment keeps PRO locked and explains it")
	# failed restore
	app.pro_store.backend.purchase_results=[]
	app.pro_store.backend.restore_results=["none"]
	find_named(app.root,"ProRestoreButton").pressed.emit(); await process_frame
	check(not app.pro_owned() and has_text(app.root,"見つかりませんでした"),"restore without a purchase reports not found")
	# successful purchase
	find_named(app.root,"ProPurchaseButton").pressed.emit(); await process_frame
	check(app.pro_owned() and app.settings.values.pro_owned,"purchasing with the mock store grants and persists PRO")
	check(Settings.new(CFG).values.pro_owned,"purchased PRO is saved to disk")
	check(has_text(app.root,"購入済み") or has_text(app.root,"PROを購入しました"),"PRO modal reflects the owned state")
	find_named(app.root,"ProBack").pressed.emit(); await process_frame
	check(app.screen=="home","PRO modal back returns home")
	ski_btn=find_button(app.root,"雪山スキー")
	check(ski_btn!=null and "解放済み" in String(ski_btn.text) and find_named(ski_btn,"ProLockIcon")==null,"owned PRO card shows unlocked badge and no lock")
	# owned PRO card opens calibration now
	ski_btn.pressed.emit(); await process_frame
	check(app.screen=="calibrate" and String(app.selected.id)=="ski","tapping an unlocked PRO card opens calibration")
	app.home(); await process_frame
	# versus entry works when owned
	vs_btn=find_button(app.root,"2人対戦")
	check(vs_btn!=null and "PRO" not in String(vs_btn.text) or "解放" in String(vs_btn.text),"owned versus button is unlocked")
	app.open_versus_lobby(); await process_frame
	check(app.screen=="versus_lobby","versus lobby opens when PRO is owned")
	# locked versus lobby gate
	app.settings.values.pro_owned=false
	app.pro_store.state=ProStore.S_IDLE
	app.home(); await process_frame
	find_button(app.root,"2人対戦").pressed.emit(); await process_frame
	check(app.screen=="pro_modal","locked versus button opens the PRO modal")
	app.close_pro_modal(); await process_frame
	app.sound.shutdown_audio(); app.queue_free(); await process_frame
	await create_timer(0.25).timeout
	cleanup(CFG)

func test_t_set_items()->void:
	await setup_app(true)
	root.size=Vector2i(540,960)
	app.home(); await process_frame
	# 1 opening: effects ON auto duration, OFF short/skip
	check(app.opening_seconds()>1.5,"opening plays with Effects ON")
	app.settings.values.effects=false
	check(app.opening_seconds()<=0.5,"opening is shortened/skipped when Effects are OFF")
	app.show_opening(); await process_frame
	check(app.screen=="opening" and app.has_method("opening_finish"),"opening screen can be shown and skipped")
	app.opening_elapsed=1.0
	app._physics_process(0.4)
	check(app.screen=="home","effects-OFF opening auto-finishes immediately")
	app.settings.values.effects=true
	# 2 home: sections, badges, versus, rules
	app.home(); await process_frame
	check(has_text(app.root,"縦画面で遊ぶゲーム") and has_text(app.root,"横画面で遊ぶゲーム"),"home keeps portrait/landscape sections")
	check(has_text(app.root,"無料") and has_text(app.root,"PRO"),"home shows free/PRO badges")
	check(find_button(app.root,"遊び方・ルール")!=null,"home has the rules entry")
	check(find_button(app.root,"2人対戦")!=null,"home has the versus entry")
	# 15 share on home
	find_named(app.root,"HomeShareButton").pressed.emit(); await process_frame
	check("TILTOTIL!!" in app.last_copied and app.SHARE_URL in app.last_copied and "#TILTOTIL" in app.last_copied,"home share copies app text with URL and hashtag")
	# 3 settings openable from each major screen + 11 text size + 13 effects + 17 contact + 5 privacy
	app.open_settings("home"); await process_frame
	check(app.screen=="settings","settings opens")
	check(has_text(app.root,"文字サイズ") and has_text(app.root,"演出（パーティクル）"),"settings shows text size and effects controls")
	check(has_text(app.root,"プライバシーポリシー") and has_text(app.root,"t.maks.ts@gmail.com"),"settings shows privacy policy and contact email")
	var font:Font=app.theme.default_font
	check(glyphs_tree_ok(font,app.root),"settings (ja) glyphs renderable")
	# text size default standard → switch large → xlarge
	var std_title_size:=0
	for l in app.root.find_children("*","Label",true,false):
		if l is Label and String(l.text)=="設定": std_title_size=l.get_theme_font_size("font_size")
	check(std_title_size>0,"settings title exists")
	app.settings.values.text_size="large"
	app.open_settings("home"); await process_frame
	var large_size:=0
	for l2 in app.root.find_children("*","Label",true,false):
		if l2 is Label and String(l2.text)=="設定": large_size=l2.get_theme_font_size("font_size")
	check(large_size>std_title_size and large_size==roundi(38*1.2),"text size large scales UI fonts (%d -> %d)"%[std_title_size,large_size])
	app.settings.values.text_size="xlarge"
	app.open_settings("home"); await process_frame
	var xl_size:=0
	for l3 in app.root.find_children("*","Label",true,false):
		if l3 is Label and String(l3.text)=="設定": xl_size=l3.get_theme_font_size("font_size")
	check(xl_size>large_size and xl_size==roundi(38*1.4),"text size extra large scales UI fonts further (%d)"%xl_size)
	check(glyphs_tree_ok(font,app.root),"settings xlarge glyphs renderable")
	app.settings.values.text_size="standard"
	app.open_settings("home"); await process_frame
	# toggles exist: BGM, SFX, vibration, effects
	var cb_texts:Array=[]
	for cb in app.root.find_children("*","CheckButton",true,false):
		cb_texts.append(String(cb.text))
	check("BGM" in cb_texts and "効果音" in cb_texts and "振動" in cb_texts,"BGM / SFX / vibration toggles exist")
	var sliders=app.root.find_children("*","HSlider",true,false)
	check(sliders.size()>=2 and cb_texts.has("演出（パーティクル）"),"BGM/SFX volume sliders and effects toggle exist")
	# contact copy
	var cbtn=find_named(app.root,"ContactButton")
	check(cbtn is Button and app.CONTACT_EMAIL in String(cbtn.text),"contact button shows t.maks.ts@gmail.com")
	cbtn.pressed.emit(); await process_frame
	check(app.last_copied==app.CONTACT_EMAIL,"tapping contact copies t.maks.ts@gmail.com")
	# privacy screen
	find_named(app.root,"PrivacyButton").pressed.emit(); await process_frame
	check(app.screen=="privacy" and has_text(app.root,"プライバシーポリシー") and has_text(app.root,app.PRIVACY_URL),"privacy screen shows policy and external URL")
	check(has_text(app.root,"収集する情報") and has_text(app.root,"Supabase Realtime"),"privacy screen explains local-only data and versus traffic")
	check(FileAccess.file_exists("res://docs/privacy.html"),"external privacy page (docs/privacy.html) exists")
	var ext_html:=FileAccess.get_file_as_string("res://docs/privacy.html")
	check("Supabase Realtime" in ext_html and "t.maks.ts@gmail.com" in ext_html and "StoreKit" in ext_html,"external privacy page matches the in-app content")
	check(glyphs_tree_ok(font,app.root),"privacy (ja) glyphs renderable")
	app.settings.values.language="en"
	app.open_privacy("settings"); await process_frame
	check(has_text(app.root,"Privacy Policy") and has_text(app.root,"Information we collect") and glyphs_tree_ok(font,app.root),"privacy screen in English")
	app.settings.values.language="ja"
	app.open_settings("home"); await process_frame
	# settings back + settings from calibrate / rules / pause
	find_named(app.root,"SettingsBack").pressed.emit(); await process_frame
	check(app.screen=="home","settings back returns home when opened from home")
	app.select_game(game_by_id("glass")); await process_frame
	check(app.screen=="calibrate","calibration opens")
	check(find_named(app.root,"SettingsButton")!=null and find_button(app.root,"ゲーム選択へ")!=null,"calibration has settings and back-to-selection")
	check(glyphs_tree_ok(font,app.root),"calibration glyphs renderable")
	find_named(app.root,"SettingsButton").pressed.emit(); await process_frame
	check(app.screen=="settings" and app.settings_from=="calibrate","settings opens from calibration")
	find_named(app.root,"SettingsBack").pressed.emit(); await process_frame
	check(app.screen=="calibrate" and String(app.selected.id)=="glass","settings back returns to calibration")
	# 4 rules (10 games + versus explanation) and settings from rules
	app.open_rules_index(); await process_frame
	check(find_button(app.root,"2人対戦の遊び方")!=null,"rules index has the versus explanation entry")
	check(find_named(app.root,"SettingsButton")!=null,"rules index has a settings button")
	find_button(app.root,"2人対戦の遊び方").pressed.emit(); await process_frame
	check(app.screen=="versus_rules" and has_text(app.root,"準備") and has_text(app.root,"再戦") and has_text(app.root,"勝敗"),"versus rules page explains setup/winner/rematch")
	check(glyphs_tree_ok(font,app.root),"versus rules (ja) glyphs renderable")
	app.versus_rules_back(); await process_frame
	check(app.screen=="rules_index","versus rules back returns to index")
	app.open_rules(game_by_id("maze"),"index"); await process_frame
	check(find_named(app.root,"SettingsButton")!=null and find_button(app.root,"戻る")!=null,"rule page has settings and back")
	# 6 start button + 16 home route + pause settings
	app.home(); await process_frame
	app.select_game(game_by_id("maze")); await process_frame
	var start_btn=find_named(app.root,"Start")
	check(start_btn is Button and start_btn.disabled,"start button is present and gated until calibrated")
	feed(app.motion,NEUTRAL,60)
	app.set_ready(true); app.start_game(); await process_frame
	check(app.screen=="play","start button starts the run")
	check(glyphs_tree_ok(font,app.root),"play HUD glyphs renderable")
	app.pause_game(); await process_frame
	check(app.screen=="pause" and find_named(app.root,"SettingsButton")!=null and find_button(app.root,"ゲーム選択へ")!=null,"pause has settings and home route")
	app.open_settings("pause"); await process_frame
	check(app.screen=="settings","settings opens from pause")
	find_named(app.root,"SettingsBack").pressed.emit(); await process_frame
	check(app.screen=="home","settings back from pause returns home")
	# 15 share on result
	app.select_game(game_by_id("maze")); await process_frame
	feed(app.motion,NEUTRAL,60); app.set_ready(true); app.start_game(); await process_frame
	app.stage.finish(true); app.show_result(); await process_frame
	check(app.screen=="result","result screen shows")
	check(find_named(app.root,"ResultShareButton")!=null and find_named(app.root,"SettingsButton")!=null,"result has share and settings buttons")
	find_named(app.root,"ResultShareButton").pressed.emit(); await process_frame
	check("TILTOTIL!!" in app.last_copied and app.SHARE_URL in app.last_copied,"result share copies score text with URL")
	check(glyphs_tree_ok(font,app.root),"result glyphs renderable")
	# 10 multilingual: English across home/settings/pro/versus/privacy
	app.settings.values.language="en"
	app.home(); await process_frame
	check(has_text(app.root,"Play in portrait") and has_text(app.root,"FREE") and has_text(app.root,"PRO") and glyphs_tree_ok(font,app.root),"home English")
	app.open_settings("home"); await process_frame
	check(has_text(app.root,"Text size") and has_text(app.root,"Effects (particles)") and has_text(app.root,"Privacy Policy") and glyphs_tree_ok(font,app.root),"settings English")
	app.settings.values.language="en"
	app.settings.values.pro_owned=false
	app.pro_store.state=ProStore.S_IDLE
	app.open_pro_modal("home"); await process_frame
	check(has_text(app.root,"Buy PRO (¥200)") and has_text(app.root,"Restore purchase") and glyphs_tree_ok(font,app.root),"PRO modal English")
	app.close_pro_modal(); await process_frame
	app.settings.values.pro_owned=true
	app.pro_store.state=ProStore.S_OWNED
	app.open_versus_lobby(); await process_frame
	check(has_text(app.root,"2-Player Versus") and has_text(app.root,"Play by QR code") and has_text(app.root,"Play by room") and glyphs_tree_ok(font,app.root),"versus lobby English")
	app.settings.values.language="ja"
	app.home(); await process_frame
	# 13 effects wiring: stage particles off/on
	await test_effects_wiring()
	app.sound.shutdown_audio(); app.queue_free(); await process_frame
	await create_timer(0.25).timeout
	cleanup(CFG)

func test_effects_wiring()->void:
	root.size=Vector2i(540,960)
	var st:=Stage.new(); root.add_child(st)
	st.setup(game_by_id("tower"),"low",77); st.set_active(true)
	st.set_effects_enabled(false)
	check(st.effects_enabled==false and st.balance_visual.effects_enabled==false,"effects OFF reaches the balance visual")
	st.balance_visual.spawn_particles(Vector3.ZERO,5,1.0,Color.WHITE)
	var live:=0
	for p in st.balance_visual.particles:
		if float(p.life)>0: live+=1
	check(live==0,"effects OFF blocks new particles")
	st.set_effects_enabled(true)
	st.balance_visual.spawn_particles(Vector3.ZERO,5,1.0,Color.WHITE)
	live=0
	for p2 in st.balance_visual.particles:
		if float(p2.life)>0: live+=1
	check(live>0,"effects ON spawns particles again")
	st.set_active(false); root.remove_child(st); st.free(); await process_frame
	var g:=Stage.new(); root.add_child(g)
	g.setup(game_by_id("surf"),"low",77); g.set_active(true)
	g.set_effects_enabled(false)
	g.glide_visual.burst(g.glide_sim,3,1.0)
	live=0
	for q in g.glide_visual.spray:
		if float(q.life)>0: live+=1
	check(g.glide_visual.effects_enabled==false and live==0,"effects OFF stops glide spray")
	g.set_active(false); root.remove_child(g); g.free(); await process_frame
	var f:=Stage.new(); root.add_child(f)
	f.setup(game_by_id("bird"),"low",77); f.set_active(true)
	f.set_effects_enabled(false)
	f.flight_visual.spawn_fx(f.flight_sim,3,false)
	live=0
	for w in f.flight_visual.particles:
		if float(w.life)>0: live+=1
	check(f.flight_visual.effects_enabled==false and live==0,"effects OFF stops flight wind particles")
	f.set_active(false); root.remove_child(f); f.free(); await process_frame
	var mz:=Stage.new(); root.add_child(mz)
	mz.setup(game_by_id("maze"),"low",77); mz.set_active(true)
	mz.set_effects_enabled(false)
	var sp_visible:=0
	for sp in mz.maze_visual.goal_sparkles:
		if sp.node.visible: sp_visible+=1
	check(mz.maze_visual.effects_enabled==false and sp_visible==0,"effects OFF hides maze goal sparkles")
	mz.set_active(false); root.remove_child(mz); mz.free(); await process_frame

func test_versus_ui_flow()->void:
	await setup_app(true)
	root.size=Vector2i(540,960)
	app.home(); await process_frame
	app.pro_store.state=ProStore.S_OWNED
	# lobby & both modes visible
	app.open_versus_lobby(); await process_frame
	check(app.screen=="versus_lobby","versus lobby screen")
	check(find_named(app.root,"VersusQrCreate")!=null and find_named(app.root,"VersusQrJoin")!=null and find_named(app.root,"VersusRoomCreate")!=null and find_named(app.root,"VersusRoomJoin")!=null,"lobby has QR display/read and room create/join entries")
	check(has_text(app.root,"QRコードで対戦") and has_text(app.root,"ルームで対戦"),"lobby shows the two versus modes")
	check(glyphs_tree_ok(app.theme.default_font,app.root),"versus lobby (ja) glyphs renderable")
	# host creates a QR room
	var broker=Transport.LoopbackBroker.new()
	app.versus.use_loopback=true
	app.versus.broker=broker
	app.versus.create_room("qr"); await process_frame
	check(app.screen=="versus_host" and app.versus.room_code.length()==6,"QR host room created with a 6-char code")
	var code_lbl=find_named(app.root,"VersusRoomCode")
	check(code_lbl!=null and String(code_lbl.text)==app.versus.room_code,"host screen shows the room code")
	var qr_tex=find_named(app.root,"VersusQrTexture")
	check(qr_tex is TextureRect and qr_tex.texture!=null and qr_tex.texture.get_width()>0,"host screen displays the QR texture")
	check(app.versus.last_qr_matrix.size()==25 and Protocol.parse_payload(Protocol.encode_payload(app.versus.room_code))==app.versus.room_code,"QR encodes the join payload")
	check(glyphs_tree_ok(app.theme.default_font,app.root),"host waiting (ja) glyphs renderable")
	# guest joins by QR payload (code input) via loopback
	var guest_id="guestUi"
	var g=Protocol.new(guest_id)
	var gr=broker.transport(guest_id)
	g.attach_and_join(app.versus.room_code,gr)
	var pump_ui:=func(dt:float):
		app.versus.poll(dt)
		gr.poll(0.0)
		g.tick(dt)
		gr.poll(0.0)
		app.versus.poll(0.0)
	for i in 3: pump_ui.call(0.05)
	await process_frame
	check(app.versus.session.phase=="selecting" and app.screen=="versus_select","guest joins -> host picks the game")
	check(g.phase=="waiting_select","guest waits for the host selection")
	check(app.root.find_children("*","Button",true,false).size()>0 and find_named(app.root,"VersusPick_log")!=null,"host can pick from all 10 games (VersusPick_log)")
	var pick_count:=0
	for data in Catalog.GAMES:
		if find_named(app.root,"VersusPick_"+String(data.id))!=null: pick_count+=1
	check(pick_count==10,"host selection lists all 10 games")
	# host picks log
	app.versus._on_host_pick("log"); await process_frame
	check(app.screen=="versus_ready" and app.versus.session.game_id=="log","host goes to the ready screen with the chosen game")
	pump_ui.call(0.05); await process_frame
	check(g.phase=="ready" and g.game_id=="log","guest receives the selection")
	check(glyphs_tree_ok(app.theme.default_font,app.root),"ready screen (ja) glyphs renderable")
	var ready_btn=find_named(app.root,"VersusReadyButton")
	check(ready_btn is Button and "準備完了" in String(ready_btn.text),"ready button shown")
	g.set_ready(true)
	pump_ui.call(0.05); await process_frame
	check(app.versus.session.opp_ready and app.screen=="versus_ready","host sees guest ready")
	ready_btn=find_named(app.root,"VersusReadyButton")
	ready_btn.pressed.emit(); await process_frame
	check(app.versus.session.phase=="countdown","both ready -> countdown starts")
	check(app.screen=="calibrate" and app.versus_active and String(app.selected.id)=="log","countdown opens calibration for the versus game")
	pump_ui.call(0.05)
	check(g.phase=="countdown","guest entered countdown too")
	# calibrate during countdown and auto start when countdown ends
	root.size=Vector2i(960,540)
	feed(app.motion,Vector3(0,-9.8,0),60)
	check(app.motion.calibrated,"versus calibration completes")
	app.set_ready(true)
	check(app.start_ready,"versus start becomes ready")
	for i in 12: pump_ui.call(0.3)
	await process_frame
	check(app.versus.session.phase=="playing" and g.phase=="playing","countdown ends -> both playing")
	check(app.screen=="play" and is_instance_valid(app.versus_bar), "versus play starts automatically with the versus bar")
	# opponent progress appears in the compact bar
	g.set_self_progress(7.5,7.5,0.2,false,false,"playing")
	g.tick(0.0)
	pump_ui.call(0.05)
	app.stage.balance_sim.elapsed=7.0
	app.stage.time=7.0
	app.stage.score=7.0
	app.update_hud()
	check(app.versus_bar_label.text.contains("対戦中") and app.versus_bar_label.text.contains("7.5 s") and app.versus_bar_label.text.contains("プレイ中"),"versus bar shows opponent progress/state (%s)"%app.versus_bar_label.text)
	check(app.versus_bar_progress.value>0.0,"versus bar progress reflects the opponent progress")
	# host finishes first -> waits for opponent result
	app.stage.score=20.0; app.stage.success=true; app.stage.done=true
	app.show_result(); await process_frame
	check(app.screen=="versus_wait","finishing first shows the waiting-for-opponent screen")
	check(glyphs_tree_ok(app.theme.default_font,app.root),"versus wait glyphs renderable")
	# guest finishes lower -> host wins
	g.finish_self({"score":9.0,"won":false,"time":7.5})
	gr.poll(0.0); app.versus.poll(0.0); g.tick(0.0)
	await process_frame
	check(app.screen=="versus_result" and app.versus.session.outcome=="win","opponent result arrives -> versus result screen (win)")
	check(has_text(app.root,"勝利！") and has_text(app.root,"あなた") and has_text(app.root,"相手"),"result shows win headline and both records")
	var self_rec=find_named(app.root,"VersusSelfRecord")
	var opp_rec=find_named(app.root,"VersusOppRecord")
	check(self_rec!=null and "20.0 s" in String(self_rec.text) and opp_rec!=null and "9.0 s" in String(opp_rec.text),"result lists both players' scores")
	check(find_named(app.root,"VersusRematchButton")!=null and find_named(app.root,"VersusHomeButton")!=null and find_named(app.root,"VersusShareButton")!=null,"result has rematch / home / share buttons")
	find_named(app.root,"VersusShareButton").pressed.emit(); await process_frame
	check("TILTOTIL!!" in app.last_copied and app.SHARE_URL in app.last_copied,"versus share copies result text")
	check(glyphs_tree_ok(app.theme.default_font,app.root),"versus result (ja) glyphs renderable")
	# rematch from result screen
	g.request_rematch()
	gr.poll(0.0); app.versus.poll(0.0); g.tick(0.0); await process_frame
	check(has_text(app.root,"再戦を希望"),"rematch request from opponent is shown")
	find_named(app.root,"VersusRematchButton").pressed.emit(); await process_frame
	check(app.versus.session.phase=="countdown" and app.screen=="calibrate","both rematch -> new countdown")
	pump_ui.call(0.05)
	check(g.phase=="countdown","guest gets the rematch countdown")
	# leave to home from calibration -> abort session
	app.home(); await process_frame
	check(app.screen=="home" and app.versus.session==null,"home from versus aborts the session")
	# room join by code input screen
	app.open_versus_lobby(); await process_frame
	find_named(app.root,"VersusRoomJoin").pressed.emit(); await process_frame
	check(app.screen=="versus_join" and find_named(app.root,"VersusCodeInput") is LineEdit,"room join screen has a code input")
	# invalid code stays on the screen with a notice
	app.versus.join_room("ZZZ"); await process_frame
	check(app.screen=="versus_join" and has_text(app.root,"正しくありません"),"invalid room code shows a notice")
	# valid code from the QR payload joins a room via loopback
	app.versus.use_loopback=true
	app.versus.broker=broker
	check(app.versus.join_room(Protocol.encode_payload("XYZ234")),"join with QR payload text accepted")
	await process_frame
	check(app.screen=="versus_joining" and app.versus.session.role=="guest","valid code opens the joining screen")
	find_named(app.root,"VersusCancel").pressed.emit(); await process_frame
	check(app.screen=="versus_lobby","cancel join returns to the lobby")
	# settings from versus lobby and back
	find_named(app.root,"SettingsButton").pressed.emit(); await process_frame
	check(app.screen=="settings" and app.settings_from=="versus","settings opens from versus lobby")
	find_named(app.root,"SettingsBack").pressed.emit(); await process_frame
	check(app.screen=="versus_lobby","settings back returns to versus lobby")
	app.home(); await process_frame
	app.sound.shutdown_audio(); app.queue_free(); await process_frame
	await create_timer(0.25).timeout
	cleanup(CFG)

func run()->void:
	test_free_and_pro_structure()
	test_pro_store_transitions()
	test_qr()
	test_versus_protocol()
	test_supabase_transport()
	await test_home_pro_lock_and_modal()
	await test_t_set_items()
	await test_versus_ui_flow()
	print("RESULT ",passed," passed / ",failed," failed")
	quit(0 if failed==0 else 1)
