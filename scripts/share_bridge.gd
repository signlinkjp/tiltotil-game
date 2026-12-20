extends Node
# v9: iOS share sheet bridge (UIActivityViewController) behind the same
# Documents/tiltotil_storekit JSON-file protocol as the StoreKit helper
# (tools/ios_storekit/TiltotilStoreKit.swift, embedded as dummy.swift by
# tools/ios-testflight.sh). Both halves run in the same app sandbox and talk
# through Godot's user:// folder (the app's Documents directory on iOS):
#
#   user://tiltotil_storekit/ready.json             written once at boot by Swift
#   user://tiltotil_storekit/share_req_<seq>.json   {seq, text}   (Godot -> Swift)
#   user://tiltotil_storekit/share_events.jsonl     one JSON event per line (Swift -> Godot)
#
# Event contract (matches the Swift half):
#   {"type":"share_presented","seq":n}                sheet is on screen
#   {"type":"share_closed","seq":n}                   finish / cancel / dismiss
#   {"type":"share_error","seq":n,"message":"..."}    could not be presented
signal share_presented
signal share_closed
signal share_failed(message: String)

const DEFAULT_DIR := "user://tiltotil_storekit"
const PROTOCOL := 1
const POLL_INTERVAL := 0.1

# Overridable so tests can point the bridge at a scratch folder.
var store_dir := DEFAULT_DIR
var _seq := 0
var _lines_seen := 0
var _poll_wait := 0.0
var _active_seq := -1

func _process(delta: float) -> void:
	_poll_wait += delta
	if _poll_wait < POLL_INTERVAL:
		return
	_poll_wait = 0.0
	poll_now()

func _ready_path() -> String:
	return store_dir.path_join("ready.json")

func _events_path() -> String:
	return store_dir.path_join("share_events.jsonl")

# True once the native Swift helper has announced itself for this launch.
func native_ready() -> bool:
	if not FileAccess.file_exists(_ready_path()):
		return false
	var f := FileAccess.open(_ready_path(), FileAccess.READ)
	if f == null:
		return false
	var text := f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return false
	return int(json.data.get("protocol", 0)) == PROTOCOL

# Hands the text to the native share sheet. OK = request written for Swift.
func present_text(text: String) -> int:
	if text.strip_edges() == "":
		return ERR_INVALID_PARAMETER
	if not native_ready():
		return ERR_UNAVAILABLE
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(store_dir))
	_seq += 1
	var request := {"seq": _seq, "text": text}
	var final_path := store_dir.path_join("share_req_%08d.json" % _seq)
	var tmp_path := final_path + ".tmp"
	var out := FileAccess.open(tmp_path, FileAccess.WRITE)
	if out == null:
		return ERR_FILE_CANT_WRITE
	out.store_string(JSON.stringify(request) + "\n")
	out.close()
	var abs_tmp := ProjectSettings.globalize_path(tmp_path)
	var abs_final := ProjectSettings.globalize_path(final_path)
	if DirAccess.rename_absolute(abs_tmp, abs_final) != OK:
		DirAccess.remove_absolute(abs_tmp)
		return ERR_FILE_CANT_WRITE
	_active_seq = _seq
	return OK

# Reads new lines from share_events.jsonl and emits the matching signals.
func poll_now() -> void:
	var path := _events_path()
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var text := f.get_as_text()
	f.close()
	if text == "":
		return
	var lines := text.split("\n")
	# The last piece is either the empty string after the final newline or a
	# trailing partial line (native side mid-write); it waits for the next poll.
	if lines.size() > 0:
		lines.remove_at(lines.size() - 1)
	while _lines_seen < lines.size():
		var line := String(lines[_lines_seen]).strip_edges()
		_lines_seen += 1
		if line == "":
			continue
		var json := JSON.new()
		if json.parse(line) == OK and json.data is Dictionary:
			_dispatch(json.data)

func _dispatch(event: Dictionary) -> void:
	var seq := int(event.get("seq", -1))
	if _active_seq >= 0 and seq >= 0 and seq != _active_seq:
		return
	match String(event.get("type", "")):
		"share_presented":
			emit_signal("share_presented")
		"share_closed":
			emit_signal("share_closed")
		"share_error":
			emit_signal("share_failed", String(event.get("message", "")))
