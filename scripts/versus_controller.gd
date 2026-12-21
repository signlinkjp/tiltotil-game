extends RefCounted
# v7: 2-player versus UI + transport lifecycle. The session state machine lives
# in versus_protocol.gd (headless-testable); this controller renders the lobby,
# QR / room join, host game selection, ready screen, in-play bar and result.
const Protocol = preload("res://scripts/versus_protocol.gd")
const Transport = preload("res://scripts/versus_transport.gd")
const QrCode = preload("res://scripts/qr_code.gd")
const Catalog = preload("res://scripts/catalog.gd")

var app: Node = null
var session: Object = null
var transport: Object = null
var broker: Object = null       # LoopbackBroker in tests (null = Supabase)
var use_loopback := false
var room_code := ""
var mode := "room"
var notice := ""
var join_text := ""
var last_qr: ImageTexture = null
var last_qr_matrix: Array = []
var last_self_result := {}
var last_award_record := false
var rematch_notice := ""
var status_text := ""
var _dynamic_label: Label = null
var _result_label: Label = null
var _code_input: LineEdit = null
var _next_id := ""
var _qr_rect: TextureRect = null
var _active := false

func _init(p_app: Node) -> void:
	app = p_app

# ---------------------------------------------------------------- helpers
func _tr(ja: String, en: String) -> String:
	return app.tr2(ja, en)

func _accent() -> Color:
	return Color("#ffd166")

func _make_transport() -> Object:
	if use_loopback and broker != null:
		return broker.transport(session.self_id if session != null else "")
	return Transport.SupabaseTransport.new(Transport.SUPABASE_URL, Transport.SUPABASE_KEY)

func _new_session() -> void:
	if session != null:
		_disconnect_session()
	session = Protocol.new(_next_id)
	_next_id = ""
	session.changed.connect(_on_changed)
	session.event.connect(_on_event)

func _disconnect_session() -> void:
	if session == null:
		return
	if session.changed.is_connected(_on_changed):
		session.changed.disconnect(_on_changed)
	if session.event.is_connected(_on_event):
		session.event.disconnect(_on_event)

func is_active() -> bool:
	return _active and session != null and session.phase != "idle"

func poll(dt: float) -> void:
	if transport != null and transport.has_method("poll"):
		transport.poll(dt)
	if session != null:
		session.tick(dt)
	_refresh_dynamic()

func _refresh_dynamic() -> void:
	if session == null:
		return
	if app.screen == "versus_host" and is_instance_valid(_dynamic_label):
		var t := _tr("相手の参加を待っています…", "Waiting for your opponent…")
		if not session.joined_ok:
			t = _tr("サーバーに接続中…", "Connecting to the server…")
		elif session.opp_present:
			t = _tr("相手が参加しました！", "Opponent joined!")
		if _dynamic_label.text != t:
			_dynamic_label.text = t
	elif app.screen == "versus_joining" and is_instance_valid(_dynamic_label):
		var t2 := _tr("ルームに参加しています… 相手の応答を待っています", "Joining the room… waiting for the host")
		if not session.joined_ok:
			t2 = _tr("サーバーに接続中…", "Connecting to the server…")
		elif session.opp_present:
			t2 = _tr("ホストに接続しました！種目が選ばれるのを待っています…", "Connected to the host! Waiting for the game choice…")
		if _dynamic_label.text != t2:
			_dynamic_label.text = t2
	elif app.screen == "versus_guest_wait" and is_instance_valid(_dynamic_label):
		var t3 := _tr("ホストが対戦種目を選んでいます…", "The host is choosing the game…")
		if session.opp_present:
			t3 = _tr("ホストが対戦種目を選んでいます… (接続OK)", "The host is choosing the game… (connected)")
		if _dynamic_label.text != t3:
			_dynamic_label.text = t3
	elif app.screen == "versus_ready" and is_instance_valid(_dynamic_label):
		var t4 := ""
		if session.self_ready and not session.opp_ready:
			t4 = _tr("あなたは準備完了。相手の準備を待っています…", "You are ready. Waiting for your opponent…")
		elif not session.self_ready and session.opp_ready:
			t4 = _tr("相手は準備完了！「準備完了」を押してください。", "Your opponent is ready! Tap Ready.")
		elif session.self_ready and session.opp_ready:
			t4 = _tr("両者準備完了！まもなくスタート", "Both ready! Starting soon")
		else:
			t4 = _tr("お互いに「準備完了」を押すとカウントダウンで同時スタートします。", "When both tap Ready, a countdown starts the game for both.")
		if _dynamic_label.text != t4:
			_dynamic_label.text = t4
	elif app.screen == "versus_wait" and is_instance_valid(_dynamic_label):
		var op: Dictionary = session.opp_progress
		var line := _tr("相手の結果を待っています…", "Waiting for your opponent's result…")
		if not op.is_empty():
			var g: Dictionary = Protocol.game_by_id(session.game_id)
			line = _tr("相手: ", "Opponent: ") + _format_score(g, float(op.get("score", 0.0))) + "  " + _state_word(op)
		if _dynamic_label.text != line:
			_dynamic_label.text = line
	elif app.screen == "versus_result" and is_instance_valid(_result_label):
		if rematch_notice != "":
			if _result_label.text != rematch_notice:
				_result_label.text = rematch_notice

func _format_score(game: Dictionary, score: float) -> String:
	var unit := String(game.get("unit", "count"))
	match unit:
		"time": return "%.1f s" % score
		"distance": return "%.1f m" % score
		"water": return "%.0f%%" % score
		"maze": return "%d pt" % roundi(score)
		_: return "%d" % roundi(score)

func _state_word(p: Dictionary) -> String:
	if bool(p.get("done", false)):
		return _tr("クリア！", "Cleared!") if bool(p.get("won", false)) else _tr("終了", "Ended")
	var st := String(p.get("state", "playing"))
	if st == "cleared":
		return _tr("クリア！", "Cleared!")
	if st == "ended":
		return _tr("終了", "Ended")
	return _tr("プレイ中", "Playing")

func _header(v: Node, back_cb: Callable, accent: Color) -> void:
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", 10)
	v.add_child(head)
	var back: Button = app.button(head, _tr("戻る", "Back"), back_cb)
	back.name = "VersusBack"
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	app.set_fs(back, 19)
	back.custom_minimum_size.y = 50
	var sb: Button = app.settings_button(head, "versus")
	if sb != null:
		sb.custom_minimum_size = Vector2(112, 50)

func _lane_for(game_id: String) -> bool:
	var g: Dictionary = Protocol.game_by_id(game_id)
	return bool(g.get("land", false))

# ---------------------------------------------------------------- lobby
func open_lobby() -> void:
	# v10: Room Mode (QR / room versus) is the PRO feature; never render the lobby without PRO.
	if not bool(app.settings.values.get("pro_owned", false)):
		app.open_pro_modal("versus")
		return
	notice = ""
	join_text = ""
	_active = true
	var land: bool = app.device_landscape()
	app.orient_page(land)
	app.screen = "versus_lobby"
	app.page(true, _accent())
	var v: Node = app.column()
	_header(v, _on_lobby_back, _accent())
	var title: Label = app.label(v, _tr("ルームモード（2人対戦・QR）", "Room Mode (2-Player Versus · QR)"), 34 if land else 38)
	title.add_theme_color_override("font_color", _accent().lightened(0.25))
	title.name = "VersusTitle"
	app.label(v, _tr("2台のスマホで同じ種目に同時挑戦！ ホストがルームを作り、相手がQRコードまたはルームコードで参加します。全10ゲームから対戦種目を選べます。", "Two phones, one event! The host creates a room and the other player joins by QR code or room code. Choose any of the 10 games."), 19 if land else 21, true)
	if notice != "":
		var n: Label = app.label(v, notice, 20)
		n.add_theme_color_override("font_color", Color("#ffb469"))
	var qr_card: VBoxContainer = app.settings_card(v, _tr("QRコードで対戦", "Play by QR code"), _accent(), "neon")
	app.label(qr_card, _tr("ルームを作るとQRコードが表示されます。相手はそれを読み取るか、コードを入力して参加します。", "Creating a room shows a QR code. The other player scans it or enters the code."), 18, true)
	var qr_create: Button = app.button(qr_card, _tr("ルームを作成してQRを表示", "Create room & show QR"), create_room.bind("qr"))
	qr_create.name = "VersusQrCreate"
	qr_create.add_theme_color_override("font_color", _accent().lightened(0.25))
	var qr_join: Button = app.button(qr_card, _tr("QRを読み取る・コード入力", "Scan QR / enter code"), open_join.bind("qr", ""))
	qr_join.name = "VersusQrJoin"
	var room_card: VBoxContainer = app.settings_card(v, _tr("ルームで対戦", "Play by room"), Color("#5fe3cb"), "neon")
	app.label(room_card, _tr("6文字のルームコードで参加できます。", "Join with a 6-character room code."), 18, true)
	var room_create: Button = app.button(room_card, _tr("ルームを作成", "Create room"), create_room.bind("room"))
	room_create.name = "VersusRoomCreate"
	room_create.add_theme_color_override("font_color", Color("#8af5e4"))
	var room_join: Button = app.button(room_card, _tr("ルームコードで参加", "Join with room code"), open_join.bind("room", ""))
	room_join.name = "VersusRoomJoin"
	var rules_btn: Button = app.button(v, _tr("2人対戦の遊び方・ルール", "Versus how to play · Rules"), _on_rules)
	rules_btn.name = "VersusRulesButton"
	rules_btn.custom_minimum_size.y = 52
	app.set_fs(rules_btn, 20)
	app.label(v, _tr("ルームモード（QRコード対戦）は買い切りPRO（¥200）で解放されます。", "Room Mode (QR versus) is unlocked with the one-time PRO purchase (¥200)."), 17, true)

func _on_lobby_back() -> void:
	_abort_session()
	app.home()

func abort_for_home() -> void:
	_abort_session()

func return_from_settings() -> void:
	if session == null or session.phase == "idle":
		open_lobby()
		return
	match session.phase:
		"waiting_host": _build_host_wait()
		"selecting": _build_host_select()
		"joining": _build_joining()
		"waiting_select": _build_guest_wait()
		"ready": _build_ready()
		"result": show_result()
		_: open_lobby()

func _on_rules() -> void:
	_abort_session()
	app.open_versus_rules()

func _abort_session() -> void:
	if session != null:
		var was: String = session.phase
		if was != "idle":
			session.leave()
		_disconnect_session()
	session = null
	transport = null
	_active = false

# ---------------------------------------------------------------- host: create room
func create_room(p_mode: String) -> void:
	if not bool(app.settings.values.get("pro_owned", false)):
		app.open_pro_modal("versus")
		return
	mode = p_mode
	notice = ""
	room_code = Protocol.make_code()
	_new_session()
	transport = _make_transport()
	session.attach_and_host(room_code, transport)
	if transport != null and transport.has_method("track"):
		transport.track({"role": "host", "name": "host"})
	last_qr_matrix = QrCode.encode_text(Protocol.encode_payload(room_code))
	last_qr = QrCode.to_texture(last_qr_matrix, 7, 4)
	_build_host_wait()

func _build_host_wait() -> void:
	app.screen = "versus_host"
	var land: bool = app.device_landscape()
	app.orient_page(land)
	app.page(true, _accent())
	var v: Node = app.column()
	_header(v, _on_cancel_room, _accent())
	var title: Label = app.label(v, _tr("ルームを作成しました", "Room created"), 34 if land else 38)
	title.add_theme_color_override("font_color", _accent().lightened(0.25))
	app.label(v, _tr("相手のスマホで「QRを読み取る・コード入力」または「ルームコードで参加」から、下のQR／コードを入力してください。", "On the other phone, use Scan QR / enter code (or Join with room code) and enter the QR / code below."), 19 if land else 21, true)
	var card: VBoxContainer = app.settings_card(v, _tr("ルームコード", "Room code"), _accent(), "gold")
	var code_lbl: Label = app.label(card, room_code, 52 if land else 58)
	code_lbl.name = "VersusRoomCode"
	code_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	code_lbl.add_theme_color_override("font_color", Color("#fff4d6"))
	code_lbl.add_theme_color_override("font_shadow_color", Color(1.0, 0.78, 0.25, 0.55))
	code_lbl.add_theme_constant_override("shadow_outline_size", 8)
	var payload: String = Protocol.encode_payload(room_code)
	app.label(card, payload, 17, true)
	var qr_panel := PanelContainer.new()
	qr_panel.name = "VersusQrPanel"
	qr_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var qst := StyleBoxFlat.new()
	qst.bg_color = Color("#f7fbff")
	qst.set_corner_radius_all(18)
	qst.content_margin_left = 10
	qst.content_margin_right = 10
	qst.content_margin_top = 10
	qst.content_margin_bottom = 10
	qr_panel.add_theme_stylebox_override("panel", qst)
	qr_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	card.add_child(qr_panel)
	_qr_rect = TextureRect.new()
	_qr_rect.name = "VersusQrTexture"
	_qr_rect.texture = last_qr
	_qr_rect.custom_minimum_size = Vector2(228, 228) if land else Vector2(252, 252)
	_qr_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_qr_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_qr_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_qr_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	qr_panel.add_child(_qr_rect)
	_dynamic_label = app.label(v, _tr("相手の参加を待っています…", "Waiting for your opponent…"), 22)
	_dynamic_label.name = "VersusStatus"
	_dynamic_label.add_theme_color_override("font_color", Color("#8af5e4"))
	var copy_btn: Button = app.button(v, _tr("ルームコードをコピー", "Copy room code"), _copy_room_code)
	copy_btn.name = "VersusCopyCode"
	app.set_fs(copy_btn, 20)
	var cancel_btn: Button = app.button(v, _tr("キャンセルして戻る", "Cancel and go back"), _on_cancel_room)
	cancel_btn.name = "VersusCancel"

func _copy_room_code() -> void:
	var text: String = Protocol.encode_payload(room_code)
	app.copy_share_text(text, _tr("ルームコードをコピーしました", "Room code copied"))

func _on_cancel_room() -> void:
	_abort_session()
	open_lobby()

# ---------------------------------------------------------------- guest: join
func open_join(p_mode: String, prefill: String = "") -> void:
	mode = p_mode
	notice = ""
	join_text = prefill
	_active = true
	_build_join(p_mode)

func _build_join(p_mode: String) -> void:
	app.screen = "versus_join"
	var land: bool = app.device_landscape()
	app.orient_page(land)
	app.page(true, _accent())
	var v: Node = app.column()
	_header(v, open_lobby, _accent())
	var title_text := _tr("QRを読み取る・コード入力", "Scan QR / enter code") if p_mode == "qr" else _tr("ルームコードで参加", "Join with room code")
	var title: Label = app.label(v, title_text, 34 if land else 38)
	title.add_theme_color_override("font_color", _accent().lightened(0.25))
	app.label(v, _tr("相手のルームコード（6文字）を入力してください。QRの内容（tiltotil://versus?room=...）を貼り付けても参加できます。", "Enter the host's 6-character room code. You can also paste the QR text (tiltotil://versus?room=...)."), 19 if land else 21, true)
	var card: VBoxContainer = app.settings_card(v, _tr("ルームコード / QRの内容", "Room code / QR text"), _accent())
	_code_input = LineEdit.new()
	_code_input.name = "VersusCodeInput"
	_code_input.placeholder_text = _tr("例: ABC234", "e.g. ABC234")
	_code_input.text = join_text
	_code_input.max_length = 64
	_code_input.custom_minimum_size.y = 58
	_code_input.focus_mode = Control.FOCUS_ALL
	_code_input.add_theme_font_size_override("font_size", app.fs(24))
	card.add_child(_code_input)
	if notice != "":
		var n: Label = app.label(card, notice, 19)
		n.add_theme_color_override("font_color", Color("#ffb469"))
		n.name = "VersusJoinNotice"
	var join_btn: Button = app.button(card, _tr("参加する", "Join"), _on_join_submit)
	join_btn.name = "VersusJoinButton"
	join_btn.add_theme_color_override("font_color", _accent().lightened(0.25))
	app.label(v, _tr("ヒント: 同じWi-Fiは不要です。ルームコードは作ったルームごとにランダムに決まります。", "Tip: no shared Wi-Fi needed. Each room gets a random code."), 18, true)

func _on_join_submit() -> void:
	var raw := join_text
	if is_instance_valid(_code_input):
		raw = _code_input.text
	join_text = raw
	join_room(raw)

func join_room(raw: String) -> bool:
	if not bool(app.settings.values.get("pro_owned", false)):
		app.open_pro_modal("versus")
		return false
	var code: String = Protocol.parse_payload(raw)
	if code == "":
		notice = _tr("ルームコードが正しくありません（半角英数字6文字、例: ABC234）。", "Invalid room code (6 letters/digits, e.g. ABC234).")
		_build_join(mode)
		return false
	notice = ""
	room_code = code
	_new_session()
	transport = _make_transport()
	session.attach_and_join(code, transport)
	if transport != null and transport.has_method("track"):
		transport.track({"role": "guest", "name": "guest"})
	_build_joining()
	return true

func _build_joining() -> void:
	app.screen = "versus_joining"
	var land: bool = app.device_landscape()
	app.orient_page(land)
	app.page(true, _accent())
	var v: Node = app.column()
	_header(v, _on_cancel_join, _accent())
	var title: Label = app.label(v, _tr("ルームに参加", "Joining room"), 34 if land else 38)
	title.add_theme_color_override("font_color", _accent().lightened(0.25))
	var card: VBoxContainer = app.settings_card(v, _tr("ルームコード", "Room code"), _accent(), "gold")
	var code_lbl: Label = app.label(card, room_code, 52 if land else 58)
	code_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dynamic_label = app.label(v, _tr("ルームに参加しています… 相手の応答を待っています", "Joining the room… waiting for the host"), 22)
	_dynamic_label.name = "VersusStatus"
	_dynamic_label.add_theme_color_override("font_color", Color("#8af5e4"))
	var cancel_btn: Button = app.button(v, _tr("キャンセルして戻る", "Cancel and go back"), _on_cancel_join)
	cancel_btn.name = "VersusCancel"

func _on_cancel_join() -> void:
	_abort_session()
	open_lobby()

# ---------------------------------------------------------------- host: select game
func _build_host_select() -> void:
	app.screen = "versus_select"
	var land: bool = app.device_landscape()
	app.orient_page(land)
	app.page(true, _accent())
	var v: Node = app.column()
	_header(v, _on_cancel_room, _accent())
	var title: Label = app.label(v, _tr("対戦種目を選ぶ（全10ゲーム）", "Choose the game (all 10)"), 30 if land else 32)
	title.add_theme_color_override("font_color", _accent().lightened(0.25))
	app.label(v, _tr("相手も同じ種目・同じコースで同時に挑戦します。タップで決定。", "Both players play the same game and course at the same time. Tap to choose."), 19 if land else 21, true)
	for data in Catalog.GAMES:
		var hold := _tr("（縦画面）", " (Portrait)") if not bool(data.land) else _tr("（横画面）", " (Landscape)")
		var b: Button = app.button(v, Catalog.title(data, app.lang()) + hold + "\n" + Catalog.desc(data, app.lang()), _on_host_pick.bind(String(data.id)))
		b.name = "VersusPick_" + String(data.id)
		b.add_theme_color_override("font_color", Color(data.color).lightened(0.42))
		b.add_theme_stylebox_override("normal", app.card_style(Color(data.color), "normal"))
		b.add_theme_stylebox_override("hover", app.card_style(Color(data.color), "hover"))
		b.add_theme_stylebox_override("pressed", app.card_style(Color(data.color), "pressed"))
		b.add_theme_stylebox_override("focus", app.card_style(Color(data.color), "normal"))
		app.set_fs(b, 20)
		b.custom_minimum_size.y = 78 if land else 86

func _on_host_pick(game_id: String) -> void:
	if session == null:
		return
	session.select_game(game_id)

# ---------------------------------------------------------------- guest waiting / ready
func _build_guest_wait() -> void:
	app.screen = "versus_guest_wait"
	var land: bool = app.device_landscape()
	app.orient_page(land)
	app.page(true, _accent())
	var v: Node = app.column()
	_header(v, _on_cancel_join, _accent())
	var title: Label = app.label(v, _tr("ホストが種目を選んでいます", "Host is choosing the game"), 32 if land else 36)
	title.add_theme_color_override("font_color", _accent().lightened(0.25))
	var card: VBoxContainer = app.settings_card(v, _tr("ルーム", "Room"), _accent())
	app.label(card, room_code, 40)
	_dynamic_label = app.label(v, _tr("ホストが対戦種目を選んでいます…", "The host is choosing the game…"), 22)
	_dynamic_label.add_theme_color_override("font_color", Color("#8af5e4"))
	app.button(v, _tr("キャンセルして戻る", "Cancel and go back"), _on_cancel_join)

func _build_ready() -> void:
	app.screen = "versus_ready"
	var land: bool = app.device_landscape()
	app.orient_page(land)
	app.page(true, _accent())
	var v: Node = app.column()
	_header(v, _on_cancel_room if session.is_host() else _on_cancel_join, _accent())
	var g: Dictionary = Protocol.game_by_id(session.game_id)
	var title: Label = app.label(v, _tr("対戦準備", "Versus Ready"), 32 if land else 36)
	title.add_theme_color_override("font_color", _accent().lightened(0.25))
	var card: VBoxContainer = app.settings_card(v, _tr("対戦種目", "Game"), Color(String(g.get("color", "#ffd166"))))
	var gname: Label = app.label(card, Catalog.title(g, app.lang()), 30 if land else 34)
	gname.add_theme_color_override("font_color", Color(g.color).lightened(0.4))
	app.label(card, Catalog.desc(g, app.lang()) + "  " + (_tr("（縦画面）", " (Portrait)") if not bool(g.land) else _tr("（横画面）", " (Landscape)")), 19, true)
	app.label(v, _tr("同じ種目・同じコースで2人が同時にスタートします。準備ができたら下のボタンを押してください。", "Both players start the same game and course at the same time. Tap Ready when you are set."), 19 if land else 21, true)
	_dynamic_label = app.label(v, _tr("お互いに「準備完了」を押すとカウントダウンで同時スタートします。", "When both tap Ready, a countdown starts the game for both."), 21)
	_dynamic_label.name = "VersusStatus"
	_dynamic_label.add_theme_color_override("font_color", Color("#8af5e4"))
	var ready_btn: Button = app.button(v, _tr("準備完了", "Ready!"), _on_ready_pressed)
	ready_btn.name = "VersusReadyButton"
	ready_btn.disabled = session.self_ready
	app.set_fs(ready_btn, 25)
	ready_btn.custom_minimum_size.y = 62
	if session.self_ready:
		ready_btn.text = _tr("準備完了 ✓", "Ready ✓")

func _on_ready_pressed() -> void:
	if session != null:
		session.set_ready(true)

# ---------------------------------------------------------------- countdown / play hooks
func _on_event(kind: String, data: Dictionary) -> void:
	match kind:
		"countdown":
			var gid := String(data.get("game", session.game_id))
			app.open_versus_prestart(gid, int(data.get("seed", session.seed_value)))
		"start_play":
			app.try_versus_autostart()
		"result":
			if app.screen == "versus_wait" or app.screen == "versus_result":
				show_result()
		"rematch_requested":
			rematch_notice = _tr("相手が再戦を希望しています。「再戦」を押してください。", "Your opponent wants a rematch. Tap Rematch.")
		"opponent_left":
			notice = _tr("相手が退出しました。", "Your opponent left.")
			if session.phase == "waiting_host":
				if app.screen != "versus_host":
					_build_host_wait()
			elif session.is_guest():
				pass
		"connection":
			pass

func _on_changed() -> void:
	if session == null:
		return
	match session.phase:
		"waiting_host":
			if app.screen != "versus_host":
				_build_host_wait()
			else:
				_refresh_dynamic()
		"selecting":
			if app.screen != "versus_select":
				_build_host_select()
		"joining":
			if app.screen != "versus_joining":
				_build_joining()
			else:
				_refresh_dynamic()
		"waiting_select":
			if app.screen != "versus_guest_wait":
				_build_guest_wait()
			else:
				_refresh_dynamic()
		"ready":
			if app.screen != "versus_ready":
				_build_ready()
			else:
				_refresh_dynamic()
				var rb: Button = app.root.find_child("VersusReadyButton", true, false) as Button
				if rb != null:
					rb.disabled = session.self_ready
					rb.text = _tr("準備完了 ✓", "Ready ✓") if session.self_ready else _tr("準備完了", "Ready!")
		"result":
			_refresh_dynamic()

# ---------------------------------------------------------------- waiting / result
func show_wait() -> void:
	app.screen = "versus_wait"
	var land: bool = app.device_landscape()
	app.orient_page(land)
	app.page(true, _accent())
	var v: Node = app.column()
	_header(v, _on_result_home, _accent())
	var g: Dictionary = Protocol.game_by_id(session.game_id)
	var title: Label = app.label(v, _tr("対戦終了 — 相手の結果待ち", "Finished — waiting for opponent"), 30 if land else 34)
	title.add_theme_color_override("font_color", _accent().lightened(0.25))
	var card: VBoxContainer = app.settings_card(v, Catalog.title(g, app.lang()), Color(String(g.get("color", "#ffd166"))))
	app.label(card, _tr("あなた", "You") + ": " + _format_score(g, float(last_self_result.get("score", 0.0))) + "  " + (_tr("クリア！", "Cleared!") if bool(last_self_result.get("won", false)) else _tr("終了", "Ended")), 26)
	_dynamic_label = app.label(v, _tr("相手の結果を待っています…", "Waiting for your opponent's result…"), 22)
	_dynamic_label.name = "VersusStatus"
	_dynamic_label.add_theme_color_override("font_color", Color("#8af5e4"))
	var home_btn: Button = app.button(v, _tr("ホームへ", "Home"), _on_result_home)
	app.set_fs(home_btn, 22)

func show_result() -> void:
	rematch_notice = ""
	app.screen = "versus_result"
	app.orient_page(app.device_landscape())
	var land: bool = app.device_landscape()
	app.page(true, _accent())
	var v: Node = app.column()
	_header(v, _on_result_home, _accent())
	var g: Dictionary = Protocol.game_by_id(session.game_id)
	var outcome := String(session.outcome)
	var headline_text := _tr("勝利！", "Victory!") if outcome == "win" else (_tr("敗北…", "Defeat…") if outcome == "lose" else _tr("引き分け", "Draw"))
	var headline_color := Color("#8af5e4") if outcome == "win" else (Color("#ff9b8a") if outcome == "lose" else Color("#ffe08a"))
	var head: Label = app.label(v, headline_text, 52 if land else 58)
	head.name = "VersusOutcome"
	head.add_theme_color_override("font_color", headline_color)
	head.add_theme_constant_override("outline_size", 8)
	head.add_theme_color_override("font_outline_color", Color(headline_color.r, headline_color.g, headline_color.b, 0.35))
	head.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	head.add_theme_constant_override("shadow_offset_y", 5)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	app.label(v, Catalog.title(g, app.lang()), 24, true).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var card: VBoxContainer = app.settings_card(v, _tr("両者の記録", "Both records"), Color(String(g.get("color", "#ffd166"))), "gold")
	var self_res: Dictionary = session.self_result
	var opp_res: Dictionary = session.opp_result
	var self_line: Label = app.label(card, _tr("あなた", "You") + "   " + _format_score(g, float(self_res.get("score", 0.0))) + "  ·  " + (_tr("クリア！", "Cleared!") if bool(self_res.get("won", false)) else _tr("終了", "Ended")), 28)
	self_line.name = "VersusSelfRecord"
	self_line.add_theme_color_override("font_color", Color("#e8fbff"))
	var opp_line: Label = app.label(card, _tr("相手", "Opponent") + "   " + (_tr("退出（不戦勝）", "Left (forfeit)") if bool(opp_res.get("forfeit", false)) else _format_score(g, float(opp_res.get("score", 0.0))) + "  ·  " + (_tr("クリア！", "Cleared!") if bool(opp_res.get("won", false)) else _tr("終了", "Ended"))), 28)
	opp_line.name = "VersusOppRecord"
	opp_line.add_theme_color_override("font_color", Color("#ffd9a8"))
	if last_award_record:
		app.label(card, _tr("自己ベスト更新！", "New personal best!"), 22)
	app.label(card, _tr("最高記録", "Best") + "   " + _format_score(g, float(app.settings.records.get(session.game_id, 0.0))), 20, true)
	_result_label = app.label(v, "", 20)
	_result_label.add_theme_color_override("font_color", Color("#ffe08a"))
	_result_label.name = "VersusNotice"
	_result_label.visible = rematch_notice != ""
	if rematch_notice != "":
		_result_label.text = rematch_notice
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	var rematch_btn: Button = app.button(row, _tr("再戦", "Rematch"), _on_rematch)
	rematch_btn.name = "VersusRematchButton"
	app.set_fs(rematch_btn, 25)
	rematch_btn.custom_minimum_size.y = 62
	var share_btn: Button = app.button(row, _tr("シェア", "Share"), _on_share)
	share_btn.name = "VersusShareButton"
	app.set_fs(share_btn, 21)
	share_btn.custom_minimum_size.y = 62
	var home_btn: Button = app.button(v, _tr("ホームへ", "Home"), _on_result_home)
	home_btn.name = "VersusHomeButton"
	app.set_fs(home_btn, 22)
	app.label(v, _tr("「再戦」は両者が押すと新しいコースでカウントダウンが始まります。", "A rematch starts a new countdown on both phones once both players tap Rematch."), 18, true)

func _on_rematch() -> void:
	if session == null or session.phase != "result":
		return
	session.request_rematch()
	if not session.is_host():
		rematch_notice = _tr("再戦を希望しました。相手の「再戦」を待っています…", "Rematch requested. Waiting for your opponent…")
		if is_instance_valid(_result_label):
			_result_label.text = rematch_notice
			_result_label.visible = true

func _on_share() -> void:
	if session == null:
		return
	var g: Dictionary = Protocol.game_by_id(session.game_id)
	var outcome_text := _tr("勝利！", "Victory!") if session.outcome == "win" else (_tr("敗北…", "Defeat…") if session.outcome == "lose" else _tr("引き分け", "Draw"))
	var text: String = "TILTOTIL!! " + _tr("2人対戦", "2-Player Versus") + " [" + Catalog.title(g, app.lang()) + "] " + outcome_text + " " + _tr("自分", "Me") + " " + _format_score(g, float(session.self_result.get("score", 0.0))) + " / " + _tr("相手", "Opponent") + " " + _format_score(g, float(session.opp_result.get("score", 0.0))) + " #TILTOTIL #TiltGame " + String(app.SHARE_URL)
	var msg := _tr("対戦結果をコピーしました（X・LINEなどに貼り付け）", "Versus result copied (paste into X, LINE, etc.)")
	var notice: String = app.share_text(text, msg)
	if is_instance_valid(_result_label):
		_result_label.text = notice
		_result_label.visible = true

func _on_result_home() -> void:
	_abort_session()
	app.home()

# ---------------------------------------------------------------- in-play bar (called by main.update_hud)
func self_state_word() -> String:
	return _state_word(self_progress_view())

func self_progress_view() -> Dictionary:
	if session == null:
		return {}
	var p: Dictionary = session.self_progress.duplicate()
	if p.is_empty():
		p = {"score": 0.0, "time": 0.0, "frac": 0.0, "done": false, "won": false, "state": "playing"}
	return p

func bar_text(game: Dictionary) -> String:
	if session == null:
		return ""
	var op: Dictionary = session.opp_progress
	var mine: Dictionary = session.self_progress
	var mine_part := _format_score(game, float(mine.get("score", 0.0))) + " " + _state_word(mine)
	var opp_part := "—"
	if not op.is_empty():
		opp_part = _format_score(game, float(op.get("score", 0.0))) + " " + _state_word(op)
	return _tr("対戦中", "Versus") + "  ·  " + _tr("あなた", "You") + " " + mine_part + "   ｜   " + _tr("相手", "Opponent") + " " + opp_part

func bar_progress(game: Dictionary) -> float:
	if session == null:
		return 0.0
	var op: Dictionary = session.opp_progress
	if not op.is_empty():
		return clampf(float(op.get("frac", 0.0)), 0.0, 1.0) * 100.0
	var st := String(op.get("state", "playing"))
	return 100.0 if st == "cleared" else 0.0
