extends SceneTree
# v10 suite: all 10 single-player stages are free; PRO (¥200 one-time) is the
# Room Mode (2-player versus with QR code invite / scan + room code);
# 12-language wording matches the new free/PRO boundary.
const Catalog=preload("res://scripts/catalog.gd")
const I18n=preload("res://scripts/i18n.gd")
const Settings=preload("res://scripts/settings.gd")
const ProStore=preload("res://scripts/pro_store.gd")
const QrCode=preload("res://scripts/qr_code.gd")
const Protocol=preload("res://scripts/versus_protocol.gd")
const Transport=preload("res://scripts/versus_transport.gd")
const CFG:="user://test-v10.cfg"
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
		if String(g.id)==id: return g
	return {}

func find_named(n:Node,node_name:String)->Node:
	return n.find_child(node_name,true,false)

func find_button(n:Node,needle:String)->Button:
	for b in n.find_children("*","Button",true,false):
		if b is Button and needle in String(b.text): return b
	return null

func has_text(n:Node,needle:String)->bool:
	if needle=="": return false
	for l in n.find_children("*","Label",true,false):
		if l is Label and needle in String(l.text): return true
	for b in n.find_children("*","BaseButton",true,false):
		if b is BaseButton and needle in String(b.text): return true
	return false

func glyphs_tree_ok(font:Font,n:Node)->bool:
	if n is Label or n is BaseButton:
		if not I18n.glyphs_ok(font,String(n.get("text"))): return false
	for c in n.get_children():
		if not glyphs_tree_ok(font,c): return false
	return true

func font_stack()->Font:
	var stack:=FontVariation.new()
	stack.base_font=load("res://assets/fonts/TiltUIJP.otf")
	var fbs:Array[Font]=[]
	var cjk:Font=load("res://assets/fonts/TiltUIFallbackCJK.otf")
	var thai:Font=load("res://assets/fonts/TiltUIFallbackThai.otf")
	if cjk!=null: fbs.append(cjk)
	if thai!=null: fbs.append(thai)
	stack.fallbacks=fbs
	return stack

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

# The v7 English source keys that described the retired "4 free + 6 PRO" split.
const OLD_KEYS := [
	"Hold your phone sideways · 5 games (2 free · 3 PRO)",
	"Hold your phone vertically · 5 games (2 free · 3 PRO)",
	"4 free + 6 PRO games · 2-player versus",
	"2-Player Versus (QR / Room)",
	"PRO (¥200 one-time) unlocks the other 6 games and 2-player versus.",
	"10 tilt-controlled games! 4 free + 6 PRO games, plus 2-player versus.",
	"Unlocks the other 6 games (3 portrait · 3 landscape)",
	"Unlocks 2-player online versus (QR code · room)",
	"Four games are free (Gravity Maze, Glass Carry, Log Balance, Wave Surfing).",
	"PRO purchased! The other 6 games and 2-player versus are unlocked.",
	"PRO owned — the other 6 games and 2-player versus are unlocked",
	"Not purchased — PRO unlocks the other 6 games and 2-player versus",
	"Versus is unlocked with the one-time PRO purchase (¥200).",
	"Unlocked with PRO (¥200 one-time). Uses Supabase Realtime for connection (no shared Wi-Fi needed).",
	"Versus is unlocked with PRO (¥200 one-time).",
]

# [ja, en] keys introduced by v10 (all 12 languages must have them).
const NEW_KEYS := [
	["スマホを横に持って遊ぶ 5ゲーム（すべて無料）","Hold your phone sideways · 5 games (all free)"],
	["スマホを縦に持って遊ぶ 5ゲーム（すべて無料）","Hold your phone vertically · 5 games (all free)"],
	["全10ステージ無料・PROでルーム対戦（QR）","All 10 stages free · Room Mode (QR) with PRO"],
	["ルームモード（2人対戦・QR）","Room Mode (2-Player Versus · QR)"],
	["PRO（¥200 買い切り）でルームモード（QRコード付き2人対戦）が解放されます。","PRO (¥200 one-time) unlocks Room Mode (2-player versus with QR codes)."],
	["スマホがそのままコントローラーになる傾けゲーム10本！ 全10ステージ無料・PROでルーム対戦（QR）つき","10 tilt-controlled games! All 10 stages free, plus Room Mode (QR versus) with PRO."],
	["ルームモード（2人対戦）が解放：ルーム作成・QRコード招待・QR読み取り・ルームコード参加","Unlocks Room Mode (2-player versus): create a room, invite by QR code, scan/enter QR, or join by room code"],
	["全10ステージの1人プレイは無料で遊べます","All 10 single-player stages are free to play"],
	["1人プレイの全10ステージは無料で遊べます。PROでルームモード（QRコード対戦）が解放されます。","All 10 single-player stages are free. PRO unlocks Room Mode (QR versus)."],
	["PROを購入しました。ルームモード（QRコード対戦）が解放されました！","PRO purchased! Room Mode (QR versus) is unlocked."],
	["PRO 購入済み — ルームモード（QRコード対戦）が解放されています","PRO owned — Room Mode (QR versus) is unlocked"],
	["未購入 — ルームモード（QRコード対戦）はPRO（¥200 買い切り）で解放","Not purchased — Room Mode (QR versus) is unlocked with PRO (¥200 one-time)"],
	["ルームモード（QRコード対戦）は買い切りPRO（¥200）で解放されます。","Room Mode (QR versus) is unlocked with the one-time PRO purchase (¥200)."],
	["ルームモード（2人対戦）はPRO（¥200 買い切り）で解放されます。通信は Supabase Realtime を使用します（同じWi-Fiは不要）。","Room Mode (2-player versus) is unlocked with PRO (¥200 one-time). Uses Supabase Realtime for connection (no shared Wi-Fi needed)."],
	["PRO（¥200 買い切り）でルームモード（QRコード対戦）が解放されます。","Room Mode (QR versus) is unlocked with PRO (¥200 one-time)."],
]

# Localised fragments of the retired 4-free/6-PRO wording that must not survive.
const LEGACY_NEEDLES := [
	"残り6","無料4本","PRO6本","無料2・PRO3","無料2","PRO3","PRO6","無料でも4本",
	"4 free","6 PRO","2 free","3 PRO","other 6 games","Four games are free","unlocks the other 6","remaining 6",
	"무료 4","免费 4","免費 4","gratis 4","4 gratis","4 gratuits","4 miễn phí","ฟรี 4","PRO 6",
	"6ゲーム","6 games","其余 6","其餘 6","其他 6",
]

# ================================================================ 1. free model
func test_free_stage_model()->void:
	check(ProStore.all_games_free(),"v10: ProStore reports all games free")
	check(ProStore.PRO_GAME_IDS.is_empty() and ProStore.FREE_GAME_IDS.size()==10 and ProStore.ALL_GAME_IDS.size()==10,"v10: PRO game list is empty, free list holds all 10")
	check(ProStore.FREE_GAME_IDS==ProStore.ALL_GAME_IDS,"v10: every listed game id is free")
	var catalog_ok:=true
	var seen:={}
	for g in Catalog.GAMES:
		var id:=String(g.id)
		seen[id]=true
		if not ProStore.is_free_game(id) or ProStore.is_pro_game(id): catalog_ok=false
	for id in ProStore.FREE_GAME_IDS:
		if not seen.has(id): catalog_ok=false
	check(catalog_ok and seen.size()==10,"v10: ProStore free list matches all 10 Catalog games (no lockable stage)")
	check(ProStore.pro_unlocks_room_mode() and ProStore.PRO_MODE_ID=="room_versus_qr","v10: PRO is the Room Mode (QR versus)")
	check(ProStore.PRODUCT_ID=="jp.signlink.Tiltotil.pro" and ProStore.PRICE_JPY==200 and ProStore.PRICE_LABEL=="¥200","v10: PRO stays a ¥200 one-time purchase (jp.signlink.Tiltotil.pro)")

# ================================================================ 2. free home UI
func test_free_home_all_cards()->void:
	await setup_app(false)
	root.size=Vector2i(540,960)
	app.home(); await process_frame; await process_frame
	check(app.screen=="home" and not app.pro_owned(),"home opens without PRO")
	var font:Font=app.theme.default_font
	var cards:=0
	for data in Catalog.GAMES:
		var btn:=find_button(app.root,String(data.ja))
		var free_badge:=btn!=null and "無料" in String(btn.text)
		var no_pro:=btn!=null and "PRO" not in String(btn.text) and "解放済み" not in String(btn.text)
		var no_lock:=btn!=null and find_named(btn,"ProLockIcon")==null
		check(free_badge and no_pro and no_lock,"home card is free with no lock icon (%s)"%String(data.id))
		if btn!=null: cards+=1
	check(cards==10,"home shows all 10 stage cards")
	check(has_text(app.root,"スマホを横に持って遊ぶ 5ゲーム（すべて無料）") and has_text(app.root,"スマホを縦に持って遊ぶ 5ゲーム（すべて無料）"),"section headers state all 5 games are free")
	check(has_text(app.root,"全10ステージ無料・PROでルーム対戦（QR）"),"footer states all 10 stages free + PRO Room Mode")
	check(has_text(app.root,"PRO（¥200 買い切り）でルームモード（QRコード付き2人対戦）が解放されます。"),"PRO banner now describes Room Mode (QR versus)")
	for needle in ["無料4本","PRO6本","無料2・PRO3","残り6"]:
		check(not has_text(app.root,needle),"home has no legacy wording (%s)"%needle)
	check(glyphs_tree_ok(font,app.root),"home (ja) glyphs renderable")
	# Every one of the 10 cards opens its own calibration screen directly — no purchase needed.
	var all_open:=true
	for data in Catalog.GAMES:
		app.home(); await process_frame
		var btn2:=find_button(app.root,String(data.ja))
		if btn2==null: all_open=false; continue
		btn2.pressed.emit(); await process_frame
		if app.screen!="calibrate" or String(app.selected.id)!=String(data.id): all_open=false
	check(all_open,"all 10 stage cards open calibration directly without PRO")
	app.home(); await process_frame
	# Share text also reflects the new free/PRO boundary.
	find_named(app.root,"HomeShareButton").pressed.emit(); await process_frame
	check("全10ステージ無料・PROでルーム対戦（QR）つき" in app.last_copied and not ("無料4本" in app.last_copied) and not ("PRO6本" in app.last_copied),"home share text uses the v10 wording")
	app.sound.shutdown_audio(); app.queue_free(); await process_frame
	await create_timer(0.25).timeout
	cleanup(CFG)

# ================================================================ 3. PRO gate + purchase
func test_pro_room_mode_gate_and_purchase()->void:
	await setup_app(false)
	root.size=Vector2i(540,960)
	app.home(); await process_frame; await process_frame
	var vs_btn:=find_button(app.root,"2人対戦")
	check(vs_btn!=null and "ルームモード" in String(vs_btn.text) and "PRO" in String(vs_btn.text) and find_named(vs_btn,"ProLockIcon")!=null,"home Room Mode entry shows PRO lock while unowned")
	# Unpurchased: every Room Mode entry point leads to the PRO purchase modal.
	vs_btn.pressed.emit(); await process_frame
	check(app.screen=="pro_modal","unowned Room Mode tap opens the PRO modal")
	check(has_text(app.root,"TILTOTIL!! PRO") and has_text(app.root,"¥200") and has_text(app.root,"買い切り"),"PRO modal shows title, ¥200 one-time purchase")
	check(has_text(app.root,"ルームモード（2人対戦）が解放") and has_text(app.root,"全10ステージの1人プレイは無料で遊べます"),"PRO modal explains Room Mode + all 10 stages free")
	check(has_text(app.root,"1人プレイの全10ステージは無料で遊べます。PROでルームモード（QRコード対戦）が解放されます。"),"PRO modal bottom note states the free/PRO split")
	check(find_named(app.root,"ProPurchaseButton") is Button and find_named(app.root,"ProRestoreButton") is Button,"PRO modal has purchase and restore buttons")
	check(not has_text(app.root,"残り6"),"PRO modal has no legacy remaining-6 wording")
	check(glyphs_tree_ok(app.theme.default_font,app.root),"PRO modal (ja) glyphs renderable")
	# Direct gate calls while unowned.
	app.home(); await process_frame
	app.on_versus_pressed(); await process_frame
	check(app.screen=="pro_modal","on_versus_pressed gates on PRO")
	app.home(); await process_frame
	app.open_versus_lobby(); await process_frame
	check(app.screen=="pro_modal","open_versus_lobby gates on PRO")
	var before_code:=String(app.versus.room_code)
	app.versus.create_room("qr"); await process_frame
	check(app.screen=="pro_modal" and app.versus.session==null and String(app.versus.room_code)==before_code,"create_room is blocked without PRO")
	app.home(); await process_frame
	var joined:bool=app.versus.join_room(Protocol.encode_payload("ABC234")); await process_frame
	check(joined==false and app.screen=="pro_modal" and app.versus.session==null,"join_room is blocked without PRO")
	# Direct controller gate too; backing out while still unowned returns home (no modal loop).
	app.versus.open_lobby(); await process_frame
	check(app.screen=="pro_modal" and app.pro_return=="versus","versus.open_lobby also gates on PRO")
	find_named(app.root,"ProBack").pressed.emit(); await process_frame
	check(app.screen=="home","PRO modal back returns home from a Room Mode gate while unowned")
	# Purchase flow (mock StoreKit) from the home Room Mode entry: cancel -> locked, then success -> owned.
	find_button(app.root,"2人対戦").pressed.emit(); await process_frame
	check(app.screen=="pro_modal" and app.pro_return=="home","home Room Mode entry opens the PRO modal")
	app.pro_store.backend.purchase_results=["cancel"]
	find_named(app.root,"ProPurchaseButton").pressed.emit(); await process_frame
	check(not app.pro_owned() and app.screen=="pro_modal" and has_text(app.root,"キャンセル"),"cancelled purchase keeps Room Mode locked")
	app.pro_store.backend.purchase_results=[]
	find_named(app.root,"ProPurchaseButton").pressed.emit(); await process_frame
	check(app.pro_owned() and bool(app.settings.values.pro_owned),"purchase grants PRO (Room Mode)")
	check(Settings.new(CFG).values.pro_owned,"purchased PRO persists on disk")
	check(has_text(app.root,"PROを購入しました。ルームモード（QRコード対戦）が解放されました！"),"purchase message announces Room Mode unlock")
	find_named(app.root,"ProBack").pressed.emit(); await process_frame
	check(app.screen=="home","PRO modal back returns home")
	var vs_owned:=find_button(app.root,"2人対戦")
	check(vs_owned!=null and "PRO" not in String(vs_owned.text) and find_named(vs_owned,"ProLockIcon")==null,"owned Room Mode entry is unlocked")
	check(find_button(app.root,"雪山スキー")!=null and "無料" in String(find_button(app.root,"雪山スキー").text),"game cards remain free after buying PRO")
	vs_owned.pressed.emit(); await process_frame
	check(app.screen=="versus_lobby","owned Room Mode opens the lobby")
	check(has_text(app.root,"ルームモード（2人対戦・QR）") and has_text(app.root,"ルームモード（QRコード対戦）は買い切りPRO（¥200）で解放されます。"),"lobby states Room Mode + PRO pricing")
	check(glyphs_tree_ok(app.theme.default_font,app.root),"versus lobby (ja) glyphs renderable")
	# Restore path grants PRO on a fresh device too.
	app.settings.values.pro_owned=false
	app.pro_store.state=ProStore.S_IDLE
	app.home(); await process_frame
	find_button(app.root,"2人対戦").pressed.emit(); await process_frame
	app.pro_store.backend.restore_results=["ok"]
	find_named(app.root,"ProRestoreButton").pressed.emit(); await process_frame
	check(app.pro_owned() and has_text(app.root,"購入を復元しました"),"restore grants PRO and reports success")
	app.close_pro_modal(); await process_frame
	# Settings card reflects the new model too.
	app.settings.values.pro_owned=false
	app.pro_store.state=ProStore.S_IDLE
	app.open_settings("home"); await process_frame
	check(has_text(app.root,"未購入 — ルームモード（QRコード対戦）はPRO（¥200 買い切り）で解放") and has_text(app.root,"全10ステージの1人プレイは無料で遊べます"),"settings PRO card explains Room Mode + free stages")
	check(not has_text(app.root,"残り6"),"settings PRO card has no legacy wording")
	app.settings.values.pro_owned=true
	app.pro_store.state=ProStore.S_OWNED
	app.open_settings("home"); await process_frame
	check(has_text(app.root,"PRO 購入済み — ルームモード（QRコード対戦）が解放されています"),"settings PRO card shows owned Room Mode")
	app.sound.shutdown_audio(); app.queue_free(); await process_frame
	await create_timer(0.25).timeout
	cleanup(CFG)

# ================================================================ 4. QR / room after PRO
func test_room_mode_qr_after_pro()->void:
	await setup_app(true)
	root.size=Vector2i(540,960)
	app.home(); await process_frame
	app.open_versus_lobby(); await process_frame; await process_frame
	check(app.screen=="versus_lobby","owned PRO opens the Room Mode lobby")
	check(find_named(app.root,"VersusQrCreate")!=null and find_named(app.root,"VersusQrJoin")!=null and find_named(app.root,"VersusRoomCreate")!=null and find_named(app.root,"VersusRoomJoin")!=null,"lobby exposes QR create/read and room create/join entries")
	check(has_text(app.root,"QRコードで対戦") and has_text(app.root,"ルームで対戦"),"lobby shows QR and room mode cards")
	var broker=Transport.LoopbackBroker.new()
	app.versus.use_loopback=true
	app.versus.broker=broker
	# Host creates a QR room.
	app.versus.create_room("qr"); await process_frame; await process_frame
	check(app.screen=="versus_host" and app.versus.room_code.length()==6 and Protocol.is_valid_code(app.versus.room_code),"QR room creation works after PRO purchase")
	var code_lbl=find_named(app.root,"VersusRoomCode")
	check(code_lbl!=null and String(code_lbl.text)==app.versus.room_code,"host screen shows the 6-character room code")
	var qr_rect=find_named(app.root,"VersusQrTexture")
	check(qr_rect is TextureRect and qr_rect.texture!=null and qr_rect.texture.get_width()>0,"host screen displays a real QR texture")
	check(app.versus.last_qr_matrix.size()==25 and int(app.versus.last_qr_matrix[0].size())==25,"QR matrix is 25x25 for the versus payload")
	var payload:=Protocol.encode_payload(app.versus.room_code)
	check(payload.begins_with("tiltotil://versus?room=") and Protocol.parse_payload(payload)==app.versus.room_code,"QR payload encodes/decodes to the room code")
	check(QrCode.encode_text(payload)==app.versus.last_qr_matrix,"displayed QR matrix matches the room payload")
	check(glyphs_tree_ok(app.theme.default_font,app.root),"host waiting (ja) glyphs renderable")
	# The guest side of the QR read path: the scanned/pasted QR text resolves to the room code and joins.
	var guest_id:="guestV10"
	var g=Protocol.new(guest_id)
	var gr=broker.transport(guest_id)
	g.attach_and_join(Protocol.parse_payload(payload),gr)
	var pump:=func(dt:float):
		app.versus.poll(dt)
		gr.poll(0.0)
		g.tick(dt)
		gr.poll(0.0)
		app.versus.poll(0.0)
	for i in 3: pump.call(0.05)
	await process_frame
	check(app.versus.session!=null and app.versus.session.phase=="selecting" and app.screen=="versus_select","guest joining via the QR payload reaches host game selection")
	check(g.phase=="waiting_select" and g.opp_present,"guest waits for the host selection after QR join")
	var pick_count:=0
	for data in Catalog.GAMES:
		if find_named(app.root,"VersusPick_"+String(data.id))!=null: pick_count+=1
	check(pick_count==10,"host can pick any of the 10 free stages for the Room Mode match")
	# Host picks a previously PRO-locked game (bird) — now free and selectable in Room Mode.
	app.versus._on_host_pick("bird"); await process_frame
	check(app.screen=="versus_ready" and app.versus.session.game_id=="bird","host selects bird for the Room Mode match")
	pump.call(0.05); await process_frame
	check(g.phase=="ready" and g.game_id=="bird","guest receives the chosen stage (bird)")
	# Cancel and exercise the in-app "Scan QR / enter code" join path with the QR text itself.
	app.versus._on_cancel_room(); await process_frame
	check(app.screen=="versus_lobby","cancel returns to the Room Mode lobby")
	app.versus.open_join("qr",""); await process_frame
	check(app.screen=="versus_join" and find_named(app.root,"VersusCodeInput") is LineEdit,"QR read/code entry screen has an input field")
	var ok_join:bool=app.versus.join_room(payload); await process_frame
	check(ok_join and app.screen=="versus_joining" and app.versus.session!=null and app.versus.session.role=="guest","entering the QR text joins the room after PRO purchase")
	app.versus._on_cancel_join(); await process_frame
	# Room-code mode also works after purchase.
	app.versus.create_room("room"); await process_frame
	check(app.screen=="versus_host" and app.versus.mode=="room" and app.versus.room_code.length()==6,"room-code room creation works after PRO purchase")
	app.versus._on_cancel_room(); await process_frame
	app.sound.shutdown_audio(); app.queue_free(); await process_frame
	await create_timer(0.25).timeout
	cleanup(CFG)

# ================================================================ 5. 12-language consistency
func test_i18n_v10_all_languages()->void:
	var stack:=font_stack()
	# Old wording keys are gone from the table.
	var old_left:Array=[]
	for k in OLD_KEYS:
		if I18n.has(k): old_left.append(k)
	check(old_left.is_empty(),"all 15 retired 4-free/6-PRO keys are removed (left: %s)"%str(old_left.slice(0,2)))
	# New keys exist with 10 non-empty, glyph-safe translations.
	var table_ok:=true
	var glyph_bad:Array=[]
	for pair in NEW_KEYS:
		var en:String=pair[1]
		if not I18n.has(en): table_ok=false; continue
		var row:Array=I18n.row_for(en)
		if row.size()!=10: table_ok=false
		for i in row.size():
			if not (row[i] is String) or String(row[i]).strip_edges()=="": table_ok=false
			if not I18n.glyphs_ok(stack,String(row[i])): glyph_bad.append([en,I18n.ORDER[i]])
		if not I18n.glyphs_ok(stack,en) or not I18n.glyphs_ok(stack,String(pair[0])): glyph_bad.append([en,"ja/en"])
	check(table_ok,"all %d new v10 i18n keys have 10 non-empty translations"%NEW_KEYS.size())
	check(glyph_bad.is_empty(),"all new v10 translations are tofu-free (bad: %s)"%str(glyph_bad.slice(0,2)))
	# No legacy 4-free/6-PRO wording survives in ANY key or translation.
	var legacy_hits:Array=[]
	for key in I18n.Data.STRINGS:
		var strings:Array=[key]
		for s in I18n.row_for(key): strings.append(String(s))
		for s in strings:
			for needle in LEGACY_NEEDLES:
				if needle in s: legacy_hits.append([needle,key])
	check(legacy_hits.is_empty(),"no legacy 4-free/6-PRO wording in any of the 12 languages (hits: %s)"%str(legacy_hits.slice(0,2)))
	# All 12 languages resolve the new keys to non-empty text.
	var all_langs_ok:=true
	for lang in I18n.LANGS:
		for pair in NEW_KEYS:
			var t:=I18n.t(String(pair[0]),String(pair[1]),lang)
			if t.strip_edges()=="": all_langs_ok=false
	check(all_langs_ok,"all 12 languages resolve every new v10 key")

# ================================================================ 6. 12-language UI walk
func test_i18n_screens_all_languages()->void:
	await setup_app(false)
	root.size=Vector2i(540,960)
	var font:Font=app.theme.default_font
	var all_ok:=true
	var bad:=""
	for lang in I18n.LANGS:
		app.settings.values.language=lang
		app.settings.values.pro_owned=false
		app.pro_store.state=ProStore.S_IDLE
		app.home(); await process_frame; await process_frame
		var lang_ok:=true
		if not glyphs_tree_ok(font,app.root): lang_ok=false
		if not has_text(app.root,I18n.t("スマホを横に持って遊ぶ 5ゲーム（すべて無料）","Hold your phone sideways · 5 games (all free)",lang)): lang_ok=false
		if not has_text(app.root,I18n.t("全10ステージ無料・PROでルーム対戦（QR）","All 10 stages free · Room Mode (QR) with PRO",lang)): lang_ok=false
		if not has_text(app.root,I18n.t("PRO（¥200 買い切り）でルームモード（QRコード付き2人対戦）が解放されます。","PRO (¥200 one-time) unlocks Room Mode (2-player versus with QR codes).",lang)): lang_ok=false
		if has_text(app.root,"無料4本") or has_text(app.root,"残り6"): lang_ok=false
		# PRO modal: localized Room Mode benefits + free-all-stages note, tofu-free.
		app.open_pro_modal("home"); await process_frame; await process_frame
		if not glyphs_tree_ok(font,app.root): lang_ok=false
		if not has_text(app.root,I18n.t("ルームモード（2人対戦）が解放：ルーム作成・QRコード招待・QR読み取り・ルームコード参加","Unlocks Room Mode (2-player versus): create a room, invite by QR code, scan/enter QR, or join by room code",lang)): lang_ok=false
		if not has_text(app.root,I18n.t("全10ステージの1人プレイは無料で遊べます","All 10 single-player stages are free to play",lang)): lang_ok=false
		if not has_text(app.root,I18n.t("1人プレイの全10ステージは無料で遊べます。PROでルームモード（QRコード対戦）が解放されます。","All 10 single-player stages are free. PRO unlocks Room Mode (QR versus).",lang)): lang_ok=false
		app.close_pro_modal(); await process_frame
		# Settings PRO card.
		app.open_settings("home"); await process_frame; await process_frame
		if not glyphs_tree_ok(font,app.root): lang_ok=false
		if not has_text(app.root,I18n.t("未購入 — ルームモード（QRコード対戦）はPRO（¥200 買い切り）で解放","Not purchased — Room Mode (QR versus) is unlocked with PRO (¥200 one-time)",lang)): lang_ok=false
		# Owned: home Room Mode entry, lobby + versus rules, tofu-free and localized.
		app.settings.values.language=lang
		app.settings.values.pro_owned=true
		app.pro_store.state=ProStore.S_OWNED
		app.home(); await process_frame; await process_frame
		if not glyphs_tree_ok(font,app.root): lang_ok=false
		if not has_text(app.root,I18n.t("ルームモード（2人対戦・QR）","Room Mode (2-Player Versus · QR)",lang)): lang_ok=false
		app.open_versus_lobby(); await process_frame; await process_frame
		if not glyphs_tree_ok(font,app.root): lang_ok=false
		if not has_text(app.root,I18n.t("ルームモード（QRコード対戦）は買い切りPRO（¥200）で解放されます。","Room Mode (QR versus) is unlocked with the one-time PRO purchase (¥200).",lang)): lang_ok=false
		app.open_versus_rules("index"); await process_frame; await process_frame
		if not glyphs_tree_ok(font,app.root): lang_ok=false
		if not has_text(app.root,I18n.t("ルームモード（2人対戦）はPRO（¥200 買い切り）で解放されます。通信は Supabase Realtime を使用します（同じWi-Fiは不要）。","Room Mode (2-player versus) is unlocked with PRO (¥200 one-time). Uses Supabase Realtime for connection (no shared Wi-Fi needed).",lang)): lang_ok=false
		if not lang_ok:
			all_ok=false
			if bad=="": bad=lang
	check(all_ok,"all 12 languages render the v10 home / PRO modal / settings / Room Mode lobby / versus rules with the new wording and no tofu (bad: %s)"%bad)
	# Share text is localized in all 12 languages.
	app.settings.values.language="ja"
	app.settings.values.pro_owned=false
	app.pro_store.state=ProStore.S_IDLE
	app.home(); await process_frame
	var share_ok:=true
	for lang in I18n.LANGS:
		app.settings.values.language=lang
		app.share_app()
		var expect_share:=I18n.t("スマホがそのままコントローラーになる傾けゲーム10本！ 全10ステージ無料・PROでルーム対戦（QR）つき","10 tilt-controlled games! All 10 stages free, plus Room Mode (QR versus) with PRO.",lang)
		if not expect_share in app.last_copied: share_ok=false
		if "4 free" in app.last_copied or "6 PRO" in app.last_copied: share_ok=false
	check(share_ok,"share text carries localized v10 wording in all 12 languages")
	app.settings.values.language="ja"
	app.sound.shutdown_audio(); app.queue_free(); await process_frame
	await create_timer(0.25).timeout
	cleanup(CFG)

func run()->void:
	test_free_stage_model()
	await test_free_home_all_cards()
	await test_pro_room_mode_gate_and_purchase()
	await test_room_mode_qr_after_pro()
	test_i18n_v10_all_languages()
	await test_i18n_screens_all_languages()
	print("RESULT ",passed," passed / ",failed," failed")
	quit(0 if failed==0 else 1)
