extends Node
# iOS StoreKit bridge, registered at startup as Godot's `InAppStore` singleton.
#
# The native half is a Swift StoreKit 2 helper (tools/ios_storekit/
# TiltotilStoreKit.swift) that tools/ios-testflight.sh copies into the exported
# Xcode project. dummy.cpp starts it through
# `godot_apple_embedded_plugins_initialize()` before any script runs. It runs in
# the same app sandbox, so the two halves exchange JSON files in Godot's
# user:// folder (the app's Documents directory on iOS):
#
#   user://tiltotil_storekit/ready.json      written by Swift once at boot
#   user://tiltotil_storekit/req_<seq>.json  one request per file (Godot -> Swift)
#   user://tiltotil_storekit/events.jsonl    one JSON event per line (Swift -> Godot)
#
# Signals and method signatures follow Godot's native iOS InAppStore plugin
# contract, so scripts/pro_store.gd (NativeStoreKitBackend) drives real Apple
# StoreKit without any other change.
signal purchase_completed(product_id: String, receipt: String)
signal purchase_error(product_id: String, code: int)
signal restore_completed(products: Array)
signal restore_error(code: int)

const DEFAULT_DIR := "user://tiltotil_storekit"
const PROTOCOL := 1
const POLL_INTERVAL := 0.1

# Overridable so tests can point the bridge at a scratch folder.
var store_dir := DEFAULT_DIR
var _seq := 0
var _lines_seen := 0
var _poll_wait := 0.0

func _process(delta: float) -> void:
	_poll_wait += delta
	if _poll_wait < POLL_INTERVAL:
		return
	_poll_wait = 0.0
	poll_now()

func _ready_path() -> String:
	return store_dir.path_join("ready.json")

func _events_path() -> String:
	return store_dir.path_join("events.jsonl")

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

# InAppStore.purchase({ "product_id": ... }) -> Error (OK = request handed to StoreKit)
func purchase(params: Dictionary) -> int:
	var product_id := String(params.get("product_id", ""))
	if product_id == "":
		return ERR_INVALID_PARAMETER
	return _send_request("purchase", product_id)

# InAppStore.restore_purchases() -> Error (OK = restore handed to StoreKit)
func restore_purchases() -> int:
	return _send_request("restore", "")

func _send_request(action: String, product_id: String) -> int:
	if not native_ready():
		return ERR_UNAVAILABLE
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(store_dir))
	_seq += 1
	var request := {"action": action, "seq": _seq}
	if product_id != "":
		request["product_id"] = product_id
	var final_path := store_dir.path_join("req_%08d.json" % _seq)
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
	return OK

# Reads new lines from events.jsonl and emits the matching signals.
# Safe to call from _process or directly from tests.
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
	match String(event.get("type", "")):
		"purchase_completed":
			emit_signal("purchase_completed", String(event.get("product_id", "")), String(event.get("receipt", "")))
		"purchase_error":
			emit_signal("purchase_error", String(event.get("product_id", "")), int(event.get("code", 1)))
		"restore_completed":
			var products: Array = []
			var raw: Variant = event.get("products", [])
			if raw is Array:
				for item in raw:
					if item is Dictionary:
						products.append({
							"product_id": String(item.get("product_id", "")),
							"receipt": String(item.get("receipt", "")),
						})
			emit_signal("restore_completed", products)
		"restore_error":
			emit_signal("restore_error", int(event.get("code", 1)))
