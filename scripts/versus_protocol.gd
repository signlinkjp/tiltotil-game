extends RefCounted
# v7: 2-player real-time versus — protocol, room codes, QR payload and the
# pure session state machine (host / guest). No UI and no socket code here so
# every transition can be verified headlessly with a loopback transport.
#
# Phases:
#   idle -> waiting_host (host) / joining (guest) -> selecting (host) /
#   waiting_select (guest) -> ready -> countdown -> playing -> result
#   (result -> countdown on rematch)
#
# Wire messages (broadcast on channel "tiltotil-room:<CODE>"):
#   hello    {from, name}                     guest -> host
#   welcome  {from, to, name}                 host -> guest
#   select   {from, game, seed}               host -> guest
#   ready    {from, ready}                    both
#   start    {from, game, seed, countdown}    host -> guest
#   progress {from, score, time, frac, done, won, state}   both (~6 Hz)
#   result   {from, score, won, time}         both
#   rematch  {from}                           both
#   leave    {from}                           both
const MazeLayout = preload("res://scripts/maze_layout.gd")
const Pose = preload("res://scripts/versus_pose.gd")
const Catalog = preload("res://scripts/catalog.gd")
signal changed
signal event(kind: String, data: Dictionary)

const CHANNEL_PREFIX := "tiltotil-room:"
const CODE_ALPHABET := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const CODE_LEN := 6
const QR_SCHEME := "tiltotil://versus?room="
const COUNTDOWN_SECONDS := 3.0
const HELLO_INTERVAL := 1.1
const PROGRESS_INTERVAL := 0.15
const RESULT_GRACE := 25.0
const MAX_PROGRESS_KEYS := 16

var self_id := ""
var role := ""            # "host" | "guest" | ""
var room := ""
var phase := "idle"
var game_id := ""
var seed_value := 0
var self_ready := false
var opp_ready := false
var opp_id := ""
var opp_present := false
var joined_ok := false
var countdown := 0.0
var self_progress := {}
var opp_progress := {}
var self_result := {}
var opp_result := {}
var outcome := ""         # "win" | "lose" | "draw" | ""
var rematch_self := false
var rematch_opp := false
var transport: Object = null
var hello_clock := 0.0
var progress_clock := 0.0
var result_wait := 0.0
var round_number := 0
var pose_clock := 0.0
var pose_seq := 0
var final_pose_sent := false
var poses_published := 0
var poses_received := 0
var opp_pose_seq := -1
var opp_pose: Dictionary = {}
var opp_pose_age := 999.0

func reset_pose() -> void:
	pose_clock=0.0
	pose_seq=0
	final_pose_sent=false
	poses_published=0
	poses_received=0
	opp_pose_seq=-1
	opp_pose={}
	opp_pose_age=999.0

# Gate capture itself, not only transmission: avoids building a 3D snapshot every physics tick.
func pose_send_due(force:bool=false)->bool:
	return phase=="playing" and joined_ok and not final_pose_sent and (pose_clock<=0.000001 or force)

func send_pose(d:Dictionary, force:bool=false)->bool:
	if not pose_send_due(force) or not Pose.validate(game_id,d):return false
	pose_seq+=1
	var sent:=_send("pose",{"round":round_number,"seed":seed_value,"game":game_id,"seq":pose_seq,"data":d})
	pose_clock=0.10
	if sent:
		poses_published+=1
		if force:final_pose_sent=true
	return sent

func receive_pose(p:Dictionary)->void:
	if phase not in ["playing","countdown"]:return
	if not Pose.number(p.get("round"),1,100000) or float(p.round)!=round_number:return
	if not Pose.number(p.get("seed"),0,2147483647) or float(p.seed)!=seed_value:return
	if p.get("game")!=game_id:return
	if not Pose.number(p.get("seq"),1,1000000) or float(p.seq)!=floorf(float(p.seq)) or int(p.seq)<=opp_pose_seq:return
	if not Pose.validate(game_id,p.get("data")):return
	opp_pose_seq=int(p.seq)
	opp_pose=p.data.duplicate(true)
	opp_pose_age=0.0
	poses_received+=1

var last_message := ""
var message_count := 0
var _rng := RandomNumberGenerator.new()

# ---------------------------------------------------------------- static helpers
static func normalize_code(raw: String) -> String:
	var t := raw.strip_edges().to_upper()
	if t.begins_with(QR_SCHEME.to_upper()):
		t = t.substr(QR_SCHEME.length())
	var out := ""
	for ch in t:
		if ch == " " or ch == "-" or ch == "_":
			continue
		if CODE_ALPHABET.find(ch) < 0:
			return ""
		out += ch
	if out.length() != CODE_LEN:
		return ""
	return out

static func is_valid_code(raw: String) -> bool:
	return normalize_code(raw) != ""

static func make_code(rng: RandomNumberGenerator = null) -> String:
	var out := ""
	for i in CODE_LEN:
		var k := (rng.randi() if rng != null else randi()) % CODE_ALPHABET.length()
		if k < 0:
			k = -k
		out += CODE_ALPHABET[k]
	return out

static func encode_payload(code: String) -> String:
	var c := normalize_code(code)
	if c == "":
		return ""
	return QR_SCHEME + c

static func parse_payload(text: String) -> String:
	return normalize_code(text)

static func channel_for(code: String) -> String:
	var c := normalize_code(code)
	return CHANNEL_PREFIX + (c if c != "" else code.to_upper())

static func game_by_id(id: String) -> Dictionary:
	for g in Catalog.GAMES:
		if String(g.id) == id:
			return g
	return {}

static func valid_game_id(id: String) -> bool:
	return not game_by_id(id).is_empty()

static func make_id(rng: RandomNumberGenerator = null) -> String:
	var n := (rng.randi() if rng != null else randi()) & 0x7FFFFFFF
	return "t" + str(n)

# Winner: a cleared run beats an uncleared run; same status -> higher score
# (score is always "higher is better" in every TILOTIT!! game). A forfeit
# (opponent left) is a win.
static func decide(self_res: Dictionary, opp_res: Dictionary) -> String:
	if bool(opp_res.get("forfeit", false)):
		return "win"
	if bool(self_res.get("forfeit", false)):
		return "lose"
	var sw := bool(self_res.get("won", false))
	var ow := bool(opp_res.get("won", false))
	if sw != ow:
		return "win" if sw else "lose"
	var ss := float(self_res.get("score", 0.0))
	var os := float(opp_res.get("score", 0.0))
	if ss > os + 0.0001:
		return "win"
	if ss < os - 0.0001:
		return "lose"
	return "draw"

static func sanitize_progress(d: Dictionary) -> Dictionary:
	return {
		"score": float(d.get("score", 0.0)),
		"time": float(d.get("time", 0.0)),
		"frac": clampf(float(d.get("frac", 0.0)), 0.0, 1.0),
		"done": bool(d.get("done", false)),
		"won": bool(d.get("won", false)),
		"state": String(d.get("state", "playing")).substr(0, 24),
	}

# ---------------------------------------------------------------- session
func _init(p_self_id: String = "", rng: RandomNumberGenerator = null) -> void:
	if rng != null:
		_rng = rng
	else:
		_rng.randomize()
	self_id = p_self_id if p_self_id != "" else make_id(_rng)

func _emit_changed() -> void:
	changed.emit()

func _emit(kind: String, data: Dictionary = {}) -> void:
	event.emit(kind, data)

func _reset_pair() -> void:
	reset_pose()
	round_number=0
	game_id = ""
	seed_value = 0
	self_ready = false
	opp_ready = false
	countdown = 0.0
	self_progress = {}
	opp_progress = {}
	self_result = {}
	opp_result = {}
	outcome = ""
	rematch_self = false
	rematch_opp = false
	result_wait = 0.0
	progress_clock = 0.0

func _open_transport(t: Object) -> void:
	if transport != null and transport.has_method("close"):
		transport.close()
	transport = t
	joined_ok = false
	if transport == null:
		return
	transport.open(channel_for(room), {
		"on_broadcast": Callable(self, "_on_broadcast"),
		"on_status": Callable(self, "_on_status"),
		"on_presence": Callable(self, "_on_presence"),
	})

func attach_and_host(code: String, t: Object) -> void:
	_reset_pair()
	role = "host"
	room = normalize_code(code)
	phase = "waiting_host"
	opp_id = ""
	opp_present = false
	hello_clock = 0.0
	_open_transport(t)
	_emit_changed()

func attach_and_join(code: String, t: Object) -> void:
	_reset_pair()
	role = "guest"
	room = normalize_code(code)
	phase = "joining"
	opp_id = ""
	opp_present = false
	hello_clock = 0.0
	_open_transport(t)
	_send("hello", {"name": ""})
	hello_clock = HELLO_INTERVAL
	_emit_changed()

func _send(kind: String, payload: Dictionary = {}) -> bool:
	if transport == null:
		return false
	var body := payload.duplicate(true)
	body["from"] = self_id
	if kind in ["progress","result"]:
		body["round"]=round_number
		body["seed"]=seed_value
	message_count += 1
	return bool(transport.send(kind, body))

func _on_status(status: String) -> void:
	if status == "joined":
		joined_ok = true
		if role == "guest" and phase in ["joining", "waiting_select"]:
			_send("hello", {"name": ""})
			hello_clock = HELLO_INTERVAL
		_emit_changed()
	elif status in ["closed", "error", "reconnecting"]:
		joined_ok = false
		_emit("connection", {"status": status})
		_emit_changed()

func _on_presence(members: Array) -> void:
	# Presence is advisory: a guest that is present makes the host greet it.
	if role != "host" or phase != "waiting_host":
		return
	for m in members:
		if m is Dictionary and String(m.get("key", "")) != self_id and String(m.get("role", "")) == "guest":
			_on_broadcast("hello", {"from": String(m.get("key", "")), "name": String(m.get("name", ""))})
			break

func _on_broadcast(kind: String, payload: Variant) -> void:
	if not (payload is Dictionary):
		return
	var p: Dictionary = payload
	if not p.get("from") is String:return
	var from := String(p.get("from", ""))
	if from == "" or from == self_id:
		return
	if kind not in ["hello","welcome"] and (opp_id.is_empty() or from!=opp_id):return
	if kind in ["progress","result"] and p.has("round") and (p.get("round")!=round_number or p.get("seed")!=seed_value):return
	last_message = kind
	match kind:
		"hello":
			_on_hello(p, from)
		"welcome":
			_on_welcome(p, from)
		"select":
			_on_select(p, from)
		"ready":
			_on_ready(p, from)
		"start":
			_on_start(p, from)
		"pose":
			receive_pose(p)
		"progress":
			if phase in ["playing", "result", "countdown"]:
				opp_progress = sanitize_progress(p)
				_emit("opponent_progress", opp_progress)
		"result":
			_on_result(p, from)
		"rematch":
			_on_rematch(p, from)
		"leave":
			_on_leave(p, from)

func _on_hello(_p: Dictionary, from: String) -> void:
	if role != "host" or (not opp_id.is_empty() and from!=opp_id):
		return
	if phase == "waiting_host":
		opp_id = from
		opp_present = true
		phase = "selecting"
		_send("welcome", {"to": from})
		_emit("paired", {"opponent": from})
		_emit_changed()
	else:
		# Lost welcome (e.g. guest re-joined): answer again, plus current select.
		opp_present = true
		_send("welcome", {"to": from})
		if game_id != "" and phase in ["ready", "countdown", "playing", "result"]:
			_send("select", {"game": game_id, "seed": seed_value})

func _on_welcome(_p: Dictionary, from: String) -> void:
	if role != "guest" or String(_p.get("to",""))!=self_id or (not opp_id.is_empty() and from!=opp_id):
		return
	opp_id = from
	opp_present = true
	if phase == "joining":
		phase = "waiting_select"
		_emit("paired", {"opponent": from})
		_emit_changed()

func _on_select(p: Dictionary, _from: String) -> void:
	if role != "guest":
		return
	var id := String(p.get("game", ""))
	if not valid_game_id(id):
		return
	if phase in ["waiting_select", "ready", "result", "waiting_select_retry"]:
		game_id = id
		seed_value = int(p.get("seed", 0))
		self_ready = false
		opp_ready = false
		countdown = 0.0
		self_progress = {}
		opp_progress = {}
		self_result = {}
		opp_result = {}
		outcome = ""
		rematch_self = false
		rematch_opp = false
		result_wait = 0.0
		phase = "ready"
		_emit("selected", {"game": game_id, "seed": seed_value})
		_emit_changed()

func _on_ready(p: Dictionary, _from: String) -> void:
	if phase != "ready":
		return
	opp_ready = bool(p.get("ready", true))
	_emit_changed()
	_maybe_start_countdown()

func _maybe_start_countdown() -> void:
	if role == "host" and phase == "ready" and self_ready and opp_ready:
		_start_countdown()

func _start_countdown() -> void:
	phase = "countdown"
	countdown = COUNTDOWN_SECONDS
	self_progress = {}
	opp_progress = {}
	round_number += 1
	reset_pose()
	_send("start", {"game": game_id, "seed": seed_value, "countdown": COUNTDOWN_SECONDS,"round":round_number})
	_emit("countdown", {"game": game_id, "seed": seed_value, "countdown": COUNTDOWN_SECONDS})
	_emit_changed()

func _on_start(p: Dictionary, _from: String) -> void:
	if role != "guest" or phase not in ["ready","result"]:
		return
	var id := String(p.get("game", ""))
	if not valid_game_id(id):
		return
	var incoming_round:Variant=p.get("round",round_number+1)
	if not Pose.number(incoming_round,round_number+1,100000) or float(incoming_round)!=floorf(float(incoming_round)):return
	game_id = id
	seed_value = int(p.get("seed", 0))
	countdown = clampf(float(p.get("countdown", COUNTDOWN_SECONDS)), 0.5, 10.0)
	self_ready = true
	opp_ready = true
	self_progress = {}
	opp_progress = {}
	self_result = {}
	opp_result = {}
	outcome = ""
	rematch_self = false
	rematch_opp = false
	result_wait = 0.0
	phase = "countdown"
	round_number = int(incoming_round)
	reset_pose()
	_emit("countdown", {"game": game_id, "seed": seed_value, "countdown": countdown})
	_emit_changed()

func select_game(id: String, p_seed: int = 0) -> bool:
	if role != "host" or phase != "selecting":
		return false
	if not valid_game_id(id):
		return false
	game_id = id
	seed_value = p_seed if p_seed != 0 else (_rng.randi() & 0x7FFFFFFF)
	if id=="maze" and seed_value not in MazeLayout.COURSE_SEEDS:seed_value=MazeLayout.COURSE_SEEDS[posmod(seed_value,MazeLayout.COURSE_SEEDS.size())]
	self_ready = false
	opp_ready = false
	phase = "ready"
	_send("select", {"game": game_id, "seed": seed_value})
	_emit("selected", {"game": game_id, "seed": seed_value})
	_emit_changed()
	return true

func set_ready(on: bool = true) -> bool:
	if phase != "ready":
		return false
	self_ready = on
	_send("ready", {"ready": on})
	_emit_changed()
	_maybe_start_countdown()
	return true

func set_self_progress(score: float, time: float, frac: float, done: bool, won: bool, state: String = "playing") -> void:
	if phase != "playing":
		return
	self_progress = sanitize_progress({"score": score, "time": time, "frac": frac, "done": done, "won": won, "state": state})
	if progress_clock <= 0.0:
		_send("progress", self_progress)
		progress_clock = PROGRESS_INTERVAL

func finish_self(result: Dictionary) -> void:
	if phase != "playing":
		return
	result_wait=0.0
	self_result = {
		"score": float(result.get("score", 0.0)),
		"won": bool(result.get("won", false)),
		"time": float(result.get("time", 0.0)),
		"forfeit": false,
	}
	self_progress = sanitize_progress({
		"score": float(self_result.score),
		"time": float(self_result.time),
		"frac": 1.0,
		"done": true,
		"won": bool(self_result.won),
		"state": "cleared" if bool(self_result.won) else "ended",
	})
	_send("result", {"score": float(self_result.score), "won": bool(self_result.won), "time": float(self_result.time)})
	if not opp_result.is_empty():
		_resolve()
	else:
		_emit("self_finished", self_result)
		_emit_changed()

func _on_result(p: Dictionary, _from: String) -> void:
	if phase != "playing" and phase != "result":
		return
	opp_result = {
		"score": float(p.get("score", 0.0)),
		"won": bool(p.get("won", false)),
		"time": float(p.get("time", 0.0)),
		"forfeit": false,
	}
	opp_progress = sanitize_progress({
		"score": float(opp_result.score),
		"time": float(opp_result.time),
		"frac": 1.0,
		"done": true,
		"won": bool(opp_result.won),
		"state": "cleared" if bool(opp_result.won) else "ended",
	})
	if not self_result.is_empty():
		_resolve()
	else:
		_emit("opponent_result", opp_result)
		_emit_changed()

func _resolve() -> void:
	if phase == "result":
		return
	outcome = decide(self_result, opp_result)
	phase = "result"
	_emit("result", {"outcome": outcome, "self": self_result.duplicate(), "opp": opp_result.duplicate()})
	_emit_changed()

func _on_rematch(p: Dictionary, _from: String) -> void:
	if phase != "result":
		return
	rematch_opp = true
	_emit("rematch_requested", {})
	if role == "host" and rematch_self:
		_host_rematch()
	_emit_changed()

func request_rematch() -> bool:
	if phase != "result":
		return false
	rematch_self = true
	_send("rematch", {})
	if role == "host" and rematch_opp:
		_host_rematch()
	_emit_changed()
	return true

func _host_rematch() -> void:
	rematch_self = false
	rematch_opp = false
	self_ready = true
	opp_ready = true
	self_progress = {}
	opp_progress = {}
	self_result = {}
	opp_result = {}
	outcome = ""
	result_wait = 0.0
	seed_value = (_rng.randi() & 0x7FFFFFFF)
	if game_id=="maze":seed_value=MazeLayout.COURSE_SEEDS[posmod(seed_value,MazeLayout.COURSE_SEEDS.size())]
	phase = "countdown"
	countdown = COUNTDOWN_SECONDS
	round_number += 1
	reset_pose()
	_send("start", {"game": game_id, "seed": seed_value, "countdown": COUNTDOWN_SECONDS,"round":round_number})
	_emit("countdown", {"game": game_id, "seed": seed_value, "countdown": COUNTDOWN_SECONDS})
	_emit_changed()

func _on_leave(_p: Dictionary, _from: String) -> void:
	opp_present = false
	if phase in ["playing", "result"]:
		if self_result.is_empty():
			self_result = {"score": 0.0, "won": false, "time": 0.0, "forfeit": false}
		opp_result = {"score": 0.0, "won": false, "time": 0.0, "forfeit": true}
		outcome = "win"
		if phase != "result":
			phase = "result"
			_emit("result", {"outcome": outcome, "self": self_result.duplicate(), "opp": opp_result.duplicate()})
		_emit_changed()
	elif phase == "waiting_host" or (role == "host" and phase == "selecting"):
		phase = "waiting_host"
		opp_id = ""
		_emit("opponent_left", {})
		_emit_changed()
	elif role == "guest":
		_emit("opponent_left", {})
		_emit_changed()

func leave(silent: bool = false) -> void:
	if not silent and room != "":
		_send("leave", {})
	if transport != null and transport.has_method("close"):
		transport.close()
	transport = null
	phase = "idle"
	role = ""
	room = ""
	opp_id = ""
	opp_present = false
	joined_ok = false
	_reset_pair()
	_emit_changed()

func tick(dt: float) -> void:
	if dt <= 0.0:
		return
	progress_clock = maxf(0.0, progress_clock - dt)
	pose_clock=maxf(0.0,pose_clock-dt)
	opp_pose_age=minf(999.0,opp_pose_age+dt)
	if phase == "joining" or phase == "waiting_select":
		hello_clock -= dt
		if joined_ok and hello_clock <= 0.0:
			_send("hello", {"name": ""})
			hello_clock = HELLO_INTERVAL
	elif phase == "countdown":
		countdown = maxf(0.0, countdown - dt)
		if countdown <= 0.0:
			phase = "playing"
			result_wait = 0.0
			_emit("start_play", {"game": game_id, "seed": seed_value})
			_emit_changed()
	elif phase == "playing":
		result_wait += dt
		if result_wait >= RESULT_GRACE and not self_result.is_empty() and opp_result.is_empty():
			opp_result = {"score": 0.0, "won": false, "time": 0.0, "forfeit": true}
			_resolve()

func is_host() -> bool:
	return role == "host"

func is_guest() -> bool:
	return role == "guest"

func opponent_name() -> String:
	return "相手" if opp_id != "" else ""

func phase_allows_play() -> bool:
	return phase == "playing"
