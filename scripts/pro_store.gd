extends RefCounted
# v10: PRO (one-time purchase, ¥200) entitlement and StoreKit connection layer.
#
# Product: jp.signlink.Tiltotil.pro (non-consumable / 買い切り).
# - Free mode: every single-player stage (all 10 games) is free.
# - PRO mode: Room Mode — 2-player versus with room creation, room-code join
#   and QR code invite / scan / code entry.
# - Entitlement is persisted locally in the Settings file (`pro_owned`) only
#   after the store confirms a purchase or a restore.
# - On iOS devices the Godot `InAppStore` singleton (StoreKit) is used when it
#   is present. On desktop / headless test runs an injectable mock backend
#   drives every state transition deterministically.
# - No card data, no account, no receipt data is stored in the app.
const I18n = preload("res://scripts/i18n.gd")
const PRODUCT_ID := "jp.signlink.Tiltotil.pro"
const PRICE_JPY := 200
const PRICE_LABEL := "¥200"
# v10: all 10 single-player stages are free; no game is PRO-locked any more.
const ALL_GAME_IDS := ["log", "surf", "glass", "ski", "bird", "pan", "tower", "space", "sky", "maze"]
const FREE_GAME_IDS := ["log", "surf", "glass", "ski", "bird", "pan", "tower", "space", "sky", "maze"]
const PRO_GAME_IDS := []
# v10: PRO is the Room Mode (2-player versus with QR codes).
const PRO_MODE_ID := "room_versus_qr"
const PRO_FEATURES := ["room_mode", "qr_versus", "room_code_join"]

# states (string names are stable for UI and tests)
const S_IDLE := "idle"
const S_PURCHASING := "purchasing"
const S_RESTORING := "restoring"
const S_OWNED := "owned"
const S_FAILED := "failed"
const S_CANCELLED := "cancelled"
const S_NOT_FOUND := "not_found"
const S_UNAVAILABLE := "unavailable"
const S_PENDING := "pending"

# Backend contract: purchase(product_id) -> String and restore(product_id) -> String.
# Results: "ok", "cancel", "none", "failed", "pending", "unavailable".
class MockBackend extends RefCounted:
	var purchase_results: Array = []
	var restore_results: Array = []
	var calls: Array = []
	func purchase(product_id: String) -> String:
		calls.append("purchase:" + product_id)
		if purchase_results.size() > 0:
			return String(purchase_results.pop_front())
		return "ok"
	func restore(product_id: String) -> String:
		calls.append("restore:" + product_id)
		if restore_results.size() > 0:
			return String(restore_results.pop_front())
		return "ok"

# Thin StoreKit bridge over Godot's iOS InAppStore singleton. Requests are
# asynchronous; the singleton signals complete the pending transition.
class NativeStoreKitBackend extends RefCounted:
	var store: Object
	var owner: Object
	var pending_kind := ""
	func _init(p_owner: Object) -> void:
		owner = p_owner
		store = Engine.get_singleton("InAppStore") if Engine.has_singleton("InAppStore") else null
		if store != null:
			if store.has_signal("purchase_completed"):
				store.connect("purchase_completed", Callable(self, "_on_purchase_completed"))
			if store.has_signal("purchase_error"):
				store.connect("purchase_error", Callable(self, "_on_purchase_error"))
			if store.has_signal("restore_completed"):
				store.connect("restore_completed", Callable(self, "_on_restore_completed"))
			if store.has_signal("restore_error"):
				store.connect("restore_error", Callable(self, "_on_restore_error"))
	func purchase(product_id: String) -> String:
		if store == null:
			return "unavailable"
		pending_kind = "purchase"
		var err: Variant = store.call("purchase", {"product_id": product_id})
		# Godot's iOS plugin returns an Error code (OK = request sent).
		if err is int and int(err) != OK:
			pending_kind = ""
			return "unavailable" if int(err) == ERR_UNAVAILABLE else "failed"
		return "pending"
	func restore(product_id: String) -> String:
		if store == null:
			return "unavailable"
		pending_kind = "restore"
		var err: Variant = store.call("restore_purchases")
		if err is int and int(err) != OK:
			pending_kind = ""
			return "unavailable" if int(err) == ERR_UNAVAILABLE else "failed"
		return "pending"
	func _on_purchase_completed(product_id: String, _receipt: String) -> void:
		var matches := product_id == "jp.signlink.Tiltotil.pro" or product_id == ""
		if pending_kind != "purchase":
			# A deferred purchase (Ask to Buy / SCA) approved later arrives as an unsolicited update.
			if pending_kind == "" and matches and owner != null and is_instance_valid(owner) and bool(owner.is_pending()):
				owner.complete_purchase(true)
			return
		pending_kind = ""
		if owner != null and is_instance_valid(owner):
			owner.complete_purchase(matches)
	func _on_purchase_error(_product_id: String, code: int) -> void:
		if pending_kind != "purchase":
			return
		pending_kind = ""
		if owner != null and is_instance_valid(owner):
			var reason := "store_error"
			match code:
				2:
					reason = "cancelled"
				3:
					reason = "product_not_found"
				5:
					reason = "awaiting"
			owner.complete_purchase(false, reason)
	func _on_restore_completed(products: Array) -> void:
		if pending_kind != "restore":
			return
		pending_kind = ""
		var found := false
		for item in products:
			if item is Dictionary and String(item.get("product_id", "")) == "jp.signlink.Tiltotil.pro":
				found = true
			elif item is String and String(item) == "jp.signlink.Tiltotil.pro":
				found = true
		if owner != null and is_instance_valid(owner):
			owner.complete_restore("ok" if found else "none")
	func _on_restore_error(_code: int) -> void:
		if pending_kind != "restore":
			return
		pending_kind = ""
		if owner != null and is_instance_valid(owner):
			owner.complete_restore("failed")

var settings: Object = null
var backend: Object = null
var state := S_IDLE
var last_result := ""
var purchase_attempts := 0
var restore_attempts := 0
var last_error := ""

func _init(p_settings: Object = null, p_backend: Object = null) -> void:
	settings = p_settings
	if p_backend != null:
		backend = p_backend
	elif Engine.has_singleton("InAppStore"):
		backend = NativeStoreKitBackend.new(self)
	elif OS.has_feature("mobile"):
		# Mobile build without the StoreKit module: never fake a purchase.
		backend = null
	else:
		# Desktop / headless previews and tests use a deterministic mock.
		backend = MockBackend.new()
	if owns():
		state = S_OWNED

func owns() -> bool:
	return settings != null and bool(settings.values.get("pro_owned", false))

func is_busy() -> bool:
	return state == S_PURCHASING or state == S_RESTORING

func is_pending() -> bool:
	return state == S_PENDING

func state_name() -> String:
	return state

func can_purchase() -> bool:
	return not owns() and not is_busy()

func purchase() -> String:
	last_result = ""
	if owns():
		state = S_OWNED
		return state
	if is_busy():
		return "busy"
	state = S_PURCHASING
	purchase_attempts += 1
	if backend == null:
		state = S_UNAVAILABLE
		last_error = "store_unavailable"
		return state
	var r := String(backend.purchase(PRODUCT_ID))
	return _apply_purchase_result(r)

func complete_purchase(ok: bool, reason: String = "store_error") -> String:
	if state != S_PURCHASING and state != S_PENDING:
		return state
	return _apply_purchase_result("ok" if ok else reason)

func _apply_purchase_result(r: String) -> String:
	last_result = r
	match r:
		"ok":
			if _grant():
				state = S_OWNED
				last_error = ""
			else:
				state = S_FAILED
				last_error = "save_failed"
		"cancel", "cancelled":
			state = S_CANCELLED
			last_error = "cancelled"
		"pending":
			state = S_PURCHASING
		"awaiting":
			state = S_PENDING
			last_error = "awaiting"
		"product_not_found":
			state = S_FAILED
			last_error = "product_not_found"
		"unavailable":
			state = S_UNAVAILABLE
			last_error = "store_unavailable"
		_:
			state = S_FAILED
			last_error = "store_error"
	return state

func restore() -> String:
	last_result = ""
	if owns():
		state = S_OWNED
		return state
	if is_busy():
		return "busy"
	state = S_RESTORING
	restore_attempts += 1
	if backend == null:
		state = S_UNAVAILABLE
		last_error = "store_unavailable"
		return state
	var r := String(backend.restore(PRODUCT_ID))
	return _apply_restore_result(r)

func complete_restore(r: String) -> String:
	if state != S_RESTORING:
		return state
	return _apply_restore_result(r)

func _apply_restore_result(r: String) -> String:
	last_result = r
	match r:
		"ok":
			if _grant():
				state = S_OWNED
				last_error = ""
			else:
				state = S_FAILED
				last_error = "save_failed"
		"none", "not_found":
			state = S_NOT_FOUND
			last_error = "not_found"
		"cancel", "cancelled":
			state = S_CANCELLED
			last_error = "cancelled"
		"pending":
			state = S_RESTORING
		"unavailable":
			state = S_UNAVAILABLE
			last_error = "store_unavailable"
		_:
			state = S_FAILED
			last_error = "store_error"
	return state

func _grant() -> bool:
	if settings == null:
		return false
	var previous: bool = bool(settings.values.get("pro_owned", false))
	settings.values["pro_owned"] = true
	var err: Error = settings.save_data()
	if err != OK:
		settings.values["pro_owned"] = previous
		return false
	return true

# Revoke locally (only used by tests / developer reset; not exposed in UI).
func clear_entitlement() -> void:
	if settings == null:
		return
	settings.values["pro_owned"] = false
	settings.save_data()
	state = S_IDLE

func status_text(lang: Variant) -> String:
	# v8: accepts a language code ("ko", "th", ...) or the legacy ja bool.
	var code := ("ja" if bool(lang) else "en") if (lang is bool) else String(lang)
	match state:
		S_OWNED:
			return I18n.t("PRO 購入済み", "PRO owned", code)
		S_PURCHASING:
			return I18n.t("購入処理中…", "Purchasing…", code)
		S_RESTORING:
			return I18n.t("復元処理中…", "Restoring…", code)
		S_CANCELLED:
			return I18n.t("購入をキャンセルしました。", "Purchase cancelled.", code)
		S_NOT_FOUND:
			return I18n.t("復元できる購入が見つかりませんでした。", "No previous purchase found.", code)
		S_PENDING:
			return I18n.t("購入の完了待ちです。完了すると解放されます。", "Purchase pending. PRO unlocks once it completes.", code)
		S_UNAVAILABLE:
			return I18n.t("ストアに接続できません。時間をおいて再度お試しください。", "Store unavailable. Please try again later.", code)
		S_FAILED:
			if last_error == "product_not_found":
				return I18n.t("ストアから情報を取得できませんでした。時間をおいて再度お試しください。", "The App Store product is not ready yet. Please try again later.", code)
			return I18n.t("処理に失敗しました。もう一度お試しください。", "Something went wrong. Please try again.", code)
		_:
			return I18n.t("未購入", "Not purchased", code)

static func is_pro_game(game_id: String) -> bool:
	return game_id in PRO_GAME_IDS

static func is_free_game(game_id: String) -> bool:
	return game_id in FREE_GAME_IDS

# v10: PRO unlocks the Room Mode (QR 2-player versus), never a single-player stage.
static func pro_unlocks_room_mode() -> bool:
	return true

static func all_games_free() -> bool:
	return PRO_GAME_IDS.is_empty() and FREE_GAME_IDS.size() == ALL_GAME_IDS.size()
