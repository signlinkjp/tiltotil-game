extends RefCounted
# v7: versus transports.
#  - LoopbackBroker / LoopbackTransport: in-memory 2-client channel used by the
#    headless tests (2-player sync, rematch, disconnect, win/lose).
#  - SupabaseTransport: production transport over the Supabase `games-realtime`
#    project (Phoenix channels over WebSocket), the same proven stack used by
#    SHOOTOUT 4 / JANKeN PoN / CODE DUEL / ICE WOLF. broadcast + presence only:
#    no database tables, no auth accounts, no SDK. Reconnects with backoff and
#    re-joins the channel after phx_close / phx_error.
const SUPABASE_URL := "https://siivncidktbuyqwsjeqd.supabase.co"
const SUPABASE_KEY := "sb_publishable_lrs0ilfAGmibFiiP4DHYaA_Bk7lgzuZ"
const HEARTBEAT_MS := 25.0
const MAX_RETRY := 15.0
const CONNECT_TIMEOUT := 5.0
const JOIN_TIMEOUT := 7.0

class LoopbackBroker extends RefCounted:
	var channels := {}
	var offline := false
	var published := 0
	func transport(id: String = "") -> Object:
		var t := LoopbackTransport.new()
		t.broker = self
		t.id = id
		return t
	func register(t: Object) -> void:
		if not channels.has(t.channel):
			channels[t.channel] = []
		if not channels[t.channel].has(t):
			channels[t.channel].append(t)
	func unregister(t: Object) -> void:
		if channels.has(t.channel):
			channels[t.channel].erase(t)
	func member_count(channel: String) -> int:
		return channels.get(channel, []).size()
	func publish(from: Object, channel: String, event_name: String, payload: Dictionary) -> int:
		if offline:
			return 0
		var delivered := 0
		for t in channels.get(channel, []).duplicate():
			if t == from or not t.connected or t.closed:
				continue
			t.inbox.append({"event": event_name, "payload": payload.duplicate(true)})
			delivered += 1
		if delivered > 0:
			published += 1
		return delivered

class LoopbackTransport extends RefCounted:
	var broker: Object = null
	var id := ""
	var channel := ""
	var handlers: Dictionary = {}
	var inbox: Array = []
	var sent: Array = []
	var connected := false
	var closed := true
	var join_ref := "1"
	func open(ch: String, h: Dictionary) -> void:
		channel = ch
		handlers = h
		closed = false
		connected = true
		if broker != null:
			broker.register(self)
		if handlers.has("on_status") and handlers.on_status.is_valid():
			handlers.on_status.call("joined")
		if handlers.has("on_presence") and handlers.on_presence.is_valid():
			handlers.on_presence.call(_members())
	func _members() -> Array:
		var out: Array = []
		if broker == null:
			return out
		for t in broker.channels.get(channel, []):
			out.append({"key": t.id})
		return out
	func send(event_name: String, payload: Dictionary) -> bool:
		if not connected or closed:
			return false
		sent.append({"event": event_name, "payload": payload.duplicate(true)})
		if broker != null:
			broker.publish(self, channel, event_name, payload)
		return true
	func track(_meta: Dictionary) -> void:
		pass
	func poll(_dt: float = 0.0) -> void:
		var guard := 0
		while not inbox.is_empty() and guard < 256:
			guard += 1
			var m: Dictionary = inbox.pop_front()
			if handlers.has("on_broadcast") and handlers.on_broadcast.is_valid():
				handlers.on_broadcast.call(String(m.event), m.payload)
	func close() -> void:
		if closed:
			return
		closed = true
		connected = false
		if broker != null:
			broker.unregister(self)
		if handlers.has("on_status") and handlers.on_status.is_valid():
			handlers.on_status.call("closed")
	func drop_silently() -> void:
		# Simulates losing the socket without telling the peer.
		closed = true
		connected = false
		if broker != null:
			broker.unregister(self)

# ---------------------------------------------------------------- Supabase Realtime
class SupabaseTransport extends RefCounted:
	const DEFAULT_URL := "https://siivncidktbuyqwsjeqd.supabase.co"
	const DEFAULT_KEY := "sb_publishable_lrs0ilfAGmibFiiP4DHYaA_Bk7lgzuZ"
	const HEARTBEAT_SEC := 25.0
	const MAX_RETRY_SEC := 15.0
	const CONNECT_TIMEOUT_SEC := 5.0
	const JOIN_TIMEOUT_SEC := 7.0

	var base_url := DEFAULT_URL
	var api_key := DEFAULT_KEY
	var channel := ""
	var handlers: Dictionary = {}
	var ws: WebSocketPeer = null
	var state := "idle"
	var joined := false
	var closed := false
	var join_ref := "1"
	var ref_counter := 0
	var outbox: Array = []
	var pending_track: Variant = null
	var heartbeat_clock := 0.0
	var connect_clock := 0.0
	var join_clock := 0.0
	var retry := 0
	var reconnect_clock := -1.0
	var last_error := ""
	var sent_count := 0
	var recv_count := 0
	var rejoin_tries := 0

	func _init(p_base: String = DEFAULT_URL, p_key: String = DEFAULT_KEY) -> void:
		base_url = p_base
		api_key = p_key

	static func realtime_url(base: String, key: String) -> String:
		var b := base.strip_edges()
		if b.begins_with("https://"):
			b = "wss://" + b.substr(8)
		elif b.begins_with("http://"):
			b = "ws://" + b.substr(7)
		while b.ends_with("/"):
			b = b.substr(0, b.length() - 1)
		return b + "/realtime/v1/websocket?apikey=" + key.uri_encode() + "&vsn=1.0.0"

	static func join_frame(topic_name: String, key: String, client_id: String, jref: String) -> Dictionary:
		return {
			"topic": "realtime:" + topic_name,
			"event": "phx_join",
			"payload": {
				"access_token": key,
				"config": {
					"broadcast": {"ack": false, "self": false},
					"presence": {"key": client_id, "enabled": true},
					"postgres_changes": [],
				},
			},
			"ref": jref,
			"join_ref": jref,
		}

	static func broadcast_frame(topic_name: String, event_name: String, payload: Dictionary, jref: String) -> Dictionary:
		return {
			"topic": "realtime:" + topic_name,
			"event": "broadcast",
			"payload": {"type": "broadcast", "event": event_name, "payload": payload},
			"ref": null,
			"join_ref": jref,
		}

	static func presence_frame(topic_name: String, meta: Dictionary, jref: String) -> Dictionary:
		return {
			"topic": "realtime:" + topic_name,
			"event": "presence",
			"payload": {"type": "presence", "event": "track", "payload": meta},
			"ref": null,
			"join_ref": jref,
		}

	static func heartbeat_frame(n: int) -> Dictionary:
		return {"topic": "phoenix", "event": "heartbeat", "payload": {}, "ref": "hb%d" % n}

	static func presence_members(payload: Dictionary) -> Array:
		var members: Array = []
		for key in payload:
			var entry: Variant = payload[key]
			if entry is Dictionary and entry.get("metas") is Array:
				for meta in entry.metas:
					if meta is Dictionary:
						var m: Dictionary = meta.duplicate(true)
						m["key"] = key
						members.append(m)
		return members

	func open(ch: String, h: Dictionary) -> void:
		channel = ch
		handlers = h
		closed = false
		joined = false
		retry = 0
		rejoin_tries = 0
		outbox.clear()
		_connect()

	func _connect() -> void:
		state = "connecting"
		last_error = ""
		connect_clock = 0.0
		reconnect_clock = -1.0
		ws = WebSocketPeer.new()
		var err := ws.connect_to_url(realtime_url(base_url, api_key))
		if err != OK:
			last_error = "ws-connect-error:%d" % err
			state = "error"
			_schedule_reconnect()
			_notify("error")

	func _notify(status: String) -> void:
		if handlers.has("on_status") and handlers.on_status.is_valid():
			handlers.on_status.call(status)

	func _send_frame(frame: Dictionary) -> bool:
		if ws == null:
			return false
		if ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
			return false
		var txt := JSON.stringify(frame)
		var err := ws.send_text(txt)
		if err == OK:
			sent_count += 1
			return true
		return false

	func _send_join() -> void:
		joined = false
		join_clock = 0.0
		ref_counter += 1
		join_ref = str(ref_counter)
		_send_frame(join_frame(channel, api_key, str(hash(join_ref + channel)), join_ref))

	func send(event_name: String, payload: Dictionary) -> bool:
		if closed or channel == "":
			return false
		ref_counter += 1
		var frame := broadcast_frame(channel, event_name, payload, join_ref)
		if joined and _send_frame(frame):
			return true
		outbox.append(frame)
		if outbox.size() > 64:
			outbox.pop_front()
		return true

	func track(meta: Dictionary) -> bool:
		pending_track = meta.duplicate(true)
		if joined:
			return _send_frame(presence_frame(channel, meta, join_ref))
		return true

	func poll(dt: float) -> void:
		if closed:
			return
		if reconnect_clock >= 0.0:
			reconnect_clock -= dt
			if reconnect_clock <= 0.0:
				_connect()
			return
		if ws == null:
			return
		ws.poll()
		var st := ws.get_ready_state()
		if st == WebSocketPeer.STATE_CONNECTING:
			connect_clock += dt
			if connect_clock > CONNECT_TIMEOUT_SEC:
				last_error = "ws-connecting-timeout"
				ws.close()
				state = "error"
				_schedule_reconnect()
				_notify("error")
			return
		if st == WebSocketPeer.STATE_OPEN:
			if state != "open" and state != "joined":
				_on_open()
			while ws.get_available_packet_count() > 0:
				var raw := ws.get_packet().get_string_from_utf8()
				handle_raw(raw)
			heartbeat_clock += dt
			if heartbeat_clock >= HEARTBEAT_SEC:
				heartbeat_clock = 0.0
				ref_counter += 1
				_send_frame(heartbeat_frame(ref_counter))
			if not joined:
				join_clock += dt
				if join_clock > JOIN_TIMEOUT_SEC and rejoin_tries < 3:
					rejoin_tries += 1
					_send_join()
			return
		if st == WebSocketPeer.STATE_CLOSED:
			last_error = "ws-closed"
			_schedule_reconnect()
			_notify("closed" if state == "joined" else "error")

	func _on_open() -> void:
		state = "open"
		retry = 0
		rejoin_tries = 0
		heartbeat_clock = 0.0
		_send_join()

	func _schedule_reconnect() -> void:
		if closed:
			return
		joined = false
		state = "reconnecting"
		reconnect_clock = minf(MAX_RETRY_SEC, 0.5 * pow(2.0, float(retry)))
		retry += 1

	func handle_raw(raw: String) -> void:
		var parsed: Variant = JSON.parse_string(raw)
		if not (parsed is Dictionary):
			return
		recv_count += 1
		_handle_frame(parsed)

	func _handle_frame(msg: Dictionary) -> void:
		var topic := String(msg.get("topic", ""))
		var ev := String(msg.get("event", ""))
		var payload: Variant = msg.get("payload", {})
		if topic == "phoenix":
			return
		if topic != "realtime:" + channel:
			return
		if ev == "phx_reply":
			if str(msg.get("ref", "")) != join_ref:
				return
			var ok := payload is Dictionary and String(payload.get("status", "")) == "ok"
			if ok:
				joined = true
				state = "joined"
				rejoin_tries = 0
				if pending_track != null:
					_send_frame(presence_frame(channel, pending_track, join_ref))
				var queued := outbox.duplicate()
				outbox.clear()
				for frame in queued:
					_send_frame(frame)
				_notify("joined")
			else:
				last_error = "join-rejected"
				joined = false
				_notify("error")
			return
		if ev == "system":
			if payload is Dictionary and String(payload.get("status", "")) == "error":
				last_error = "system-error"
				joined = false
				_notify("error")
			return
		if ev == "presence_state":
			if handlers.has("on_presence") and handlers.on_presence.is_valid() and payload is Dictionary:
				handlers.on_presence.call(presence_members(payload))
			return
		if ev == "presence_diff":
			return
		if ev == "broadcast":
			if payload is Dictionary and handlers.has("on_broadcast") and handlers.on_broadcast.is_valid():
				handlers.on_broadcast.call(String(payload.get("event", "")), payload.get("payload", {}))
			return
		if ev == "phx_close" or ev == "phx_error":
			joined = false
			state = "open"
			_notify("closed")
			# Re-join shortly after a server-side channel close.
			rejoin_tries += 1
			if rejoin_tries <= 8:
				_send_join()

	func close() -> void:
		closed = true
		joined = false
		state = "closed"
		outbox.clear()
		if ws != null and ws.get_ready_state() <= WebSocketPeer.STATE_OPEN:
			ws.close()
		ws = null
		_notify("closed")

func make_default_transport() -> Object:
	return SupabaseTransport.new(SUPABASE_URL, SUPABASE_KEY)
