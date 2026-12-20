extends SceneTree
# iOS StoreKit bridge: scripts/inapp_store.gd (GDScript side of the `InAppStore`
# singleton) + pro_store.gd NativeStoreKitBackend, driven through the same
# JSON-file protocol the Swift helper (tools/ios_storekit/TiltotilStoreKit.swift)
# uses on device. Everything runs in a scratch folder under user://.
const Settings=preload("res://scripts/settings.gd")
const ProStore=preload("res://scripts/pro_store.gd")
const InAppStore=preload("res://scripts/inapp_store.gd")
const DIR:="user://test-ios-storekit"
const CFG:="user://test-ios-storekit.cfg"
var passed:=0
var failed:=0

func _initialize()->void: call_deferred("run")

func check(ok:bool,name:String)->void:
	if ok: passed+=1; print("PASS ",name)
	else: failed+=1; push_error("FAIL "+name)

func cleanup(path:String)->void:
	for suffix in ["",".tmp",".bak",".bak.tmp"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))

func reset_dir()->void:
	var abs_dir:=ProjectSettings.globalize_path(DIR)
	if DirAccess.dir_exists_absolute(abs_dir):
		for name in DirAccess.get_files_at(abs_dir):
			DirAccess.remove_absolute(abs_dir.path_join(name))
		DirAccess.remove_absolute(abs_dir)
	cleanup(DIR)

func write_ready(text:String="{\"protocol\":1,\"native\":\"storekit2\"}\n")->void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var f:=FileAccess.open(DIR.path_join("ready.json"),FileAccess.WRITE)
	f.store_string(text)
	f.close()

func append_events(text:String)->void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var path:=DIR.path_join("events.jsonl")
	var old:=""
	if FileAccess.file_exists(path): old=FileAccess.get_file_as_string(path)
	var f:=FileAccess.open(path,FileAccess.WRITE)
	f.store_string(old+text)
	f.close()

func request_files()->Array:
	var abs_dir:=ProjectSettings.globalize_path(DIR)
	var out:Array=[]
	if not DirAccess.dir_exists_absolute(abs_dir): return out
	for name in DirAccess.get_files_at(abs_dir):
		if String(name).begins_with("req_") and String(name).ends_with(".json"): out.append(String(name))
	out.sort()
	return out

func last_request()->Dictionary:
	var files:=request_files()
	if files.is_empty(): return {}
	var parsed:Variant=JSON.parse_string(FileAccess.get_file_as_string(DIR.path_join(String(files[files.size()-1]))))
	return parsed if parsed is Dictionary else {}

func run()->void:
	check(not Engine.has_singleton("InAppStore"),"InAppStore singleton is not present before the iOS bridge registers it")
	# ---- bridge alone: no native helper yet ---------------------------------
	reset_dir()
	var bridge=InAppStore.new()
	bridge.store_dir=DIR
	root.add_child(bridge)
	await process_frame
	check(not bridge.native_ready(),"bridge reports native helper not ready without ready.json")
	check(bridge.purchase({"product_id":ProStore.PRODUCT_ID})==ERR_UNAVAILABLE,"purchase returns ERR_UNAVAILABLE when the native helper is missing")
	check(bridge.restore_purchases()==ERR_UNAVAILABLE,"restore returns ERR_UNAVAILABLE when the native helper is missing")
	check(bridge.purchase({})==ERR_INVALID_PARAMETER,"purchase without product_id is rejected")
	write_ready("{\"protocol\":99}\n")
	check(not bridge.native_ready(),"bridge rejects an unknown protocol version")
	write_ready()
	check(bridge.native_ready(),"bridge sees the native helper once ready.json (protocol 1) exists")

	# ---- requests are written as req_<seq>.json -----------------------------
	var got:Array=[]
	bridge.purchase_completed.connect(func(pid:String,receipt:String): got.append(["completed",pid,receipt]))
	bridge.purchase_error.connect(func(pid:String,code:int): got.append(["perror",pid,code]))
	bridge.restore_completed.connect(func(products:Array): got.append(["restored",products]))
	bridge.restore_error.connect(func(code:int): got.append(["rerror",code]))
	check(bridge.purchase({"product_id":ProStore.PRODUCT_ID})==OK,"purchase returns OK when the native helper is ready")
	var req=last_request()
	check(String(req.get("action",""))=="purchase" and String(req.get("product_id",""))==ProStore.PRODUCT_ID,"purchase request carries action + product_id")
	check(request_files().size()==1 and String(request_files()[0]).ends_with(".json"),"request is an atomic req_*.json file")
	check(bridge.restore_purchases()==OK,"restore returns OK when the native helper is ready")
	req=last_request()
	check(String(req.get("action",""))=="restore" and not req.has("product_id"),"restore request carries action only")
	check(request_files().size()==2,"each request gets its own sequence file")

	# ---- native events -> signals -------------------------------------------
	append_events("{\"type\":\"purchase_completed\",\"product_id\":\"jp.signlink.Tiltotil.pro\",\"receipt\":\"\"}\n")
	bridge.poll_now()
	check(got.size()==1 and got[0][0]=="completed" and got[0][1]==ProStore.PRODUCT_ID,"purchase_completed event emits the signal")
	# a partial line must wait for the rest of the write
	append_events("{\"type\":\"purchase_error\",\"product_id\":\"jp.signlink.Tiltotil.pro\",\"code\":2")
	bridge.poll_now()
	check(got.size()==1,"partial event line is not dispatched early")
	append_events("}\n")
	bridge.poll_now()
	check(got.size()==2 and got[1][0]=="perror" and got[1][2]==2,"completed event line emits purchase_error with its code")
	append_events("{\"type\":\"restore_completed\",\"products\":[{\"product_id\":\"jp.signlink.Tiltotil.pro\",\"receipt\":\"\"}]}\n{\"type\":\"restore_error\",\"code\":1}\n")
	bridge.poll_now()
	check(got.size()==4 and got[2][0]=="restored" and got[2][1] is Array and got[2][1].size()==1 and String(got[2][1][0].get("product_id",""))==ProStore.PRODUCT_ID,"restore_completed event emits the product list")
	check(got[3][0]=="rerror" and got[3][1]==1,"restore_error event emits its code")
	bridge.poll_now()
	check(got.size()==4,"re-polling without new events emits nothing")
	bridge.queue_free()
	await process_frame

	# ---- registered as Engine singleton -> pro_store drives it --------------
	reset_dir()
	write_ready()
	var store_bridge=InAppStore.new()
	store_bridge.store_dir=DIR
	root.add_child(store_bridge)
	Engine.register_singleton("InAppStore", store_bridge)
	check(Engine.has_singleton("InAppStore"),"Engine.has_singleton(\"InAppStore\") becomes true")
	check(Engine.get_singleton("InAppStore").has_signal("purchase_completed") and Engine.get_singleton("InAppStore").has_signal("restore_completed"),"InAppStore singleton exposes the StoreKit signals")

	cleanup(CFG)
	var s=Settings.new(CFG)
	var store=ProStore.new(s)
	check(store.backend is ProStore.NativeStoreKitBackend,"pro_store selects the StoreKit backend when InAppStore is registered")
	var before_reqs=request_files().size()
	check(store.purchase()==ProStore.S_PURCHASING and store.is_busy(),"purchase enters purchasing state while StoreKit is answering")
	check(request_files().size()==before_reqs+1 and String(last_request().get("action",""))=="purchase","purchase asks StoreKit for jp.signlink.Tiltotil.pro")
	append_events("{\"type\":\"purchase_completed\",\"product_id\":\"jp.signlink.Tiltotil.pro\",\"receipt\":\"\"}\n")
	store_bridge.poll_now()
	check(store.state==ProStore.S_OWNED and store.owns() and s.values.pro_owned,"purchase_completed from StoreKit grants PRO")
	check(Settings.new(CFG).values.pro_owned==true,"granted PRO is persisted")

	# user cancelled (code 2)
	cleanup(CFG)
	var s2=Settings.new(CFG)
	var store2=ProStore.new(s2)
	check(store2.purchase()==ProStore.S_PURCHASING,"second purchase starts waiting")
	append_events("{\"type\":\"purchase_error\",\"product_id\":\"jp.signlink.Tiltotil.pro\",\"code\":2}\n")
	store_bridge.poll_now()
	check(store2.state==ProStore.S_CANCELLED and not store2.owns(),"user cancel (code 2) leaves PRO locked and shows cancelled")
	check(store2.status_text(true).contains("キャンセル"),"cancel status text explains the cancel")

	# product not found (code 3) -> clearer message
	check(store2.purchase()==ProStore.S_PURCHASING,"retry after cancel starts a new request")
	append_events("{\"type\":\"purchase_error\",\"product_id\":\"jp.signlink.Tiltotil.pro\",\"code\":3}\n")
	store_bridge.poll_now()
	check(store2.state==ProStore.S_FAILED and store2.last_error=="product_not_found","product not found (code 3) is reported distinctly")
	check(store2.status_text(true).contains("ストアから情報を取得できませんでした"),"product-not-found status text is specific")
	store2.clear_entitlement()

	# pending (code 5) -> approved later by an unsolicited purchase_completed
	var s3=Settings.new(CFG)
	var store3=ProStore.new(s3)
	check(store3.purchase()==ProStore.S_PURCHASING,"purchase before pending starts waiting")
	append_events("{\"type\":\"purchase_error\",\"product_id\":\"jp.signlink.Tiltotil.pro\",\"code\":5}\n")
	store_bridge.poll_now()
	check(store3.state==ProStore.S_PENDING and store3.is_pending() and not store3.is_busy() and not store3.owns(),"pending purchase (code 5) shows awaiting approval without staying busy")
	check(store3.status_text(true).contains("完了待ち"),"pending status text explains the wait")
	append_events("{\"type\":\"purchase_completed\",\"product_id\":\"jp.signlink.Tiltotil.pro\",\"receipt\":\"\"}\n")
	store_bridge.poll_now()
	check(store3.state==ProStore.S_OWNED and store3.owns() and s3.values.pro_owned,"approval of a pending purchase grants PRO when the update arrives")

	# restore flows
	cleanup(CFG)
	var s4=Settings.new(CFG)
	var store4=ProStore.new(s4)
	check(store4.restore()==ProStore.S_RESTORING and store4.is_busy(),"restore enters restoring state")
	check(String(last_request().get("action",""))=="restore","restore asks StoreKit to restore purchases")
	append_events("{\"type\":\"restore_completed\",\"products\":[{\"product_id\":\"jp.signlink.Tiltotil.pro\",\"receipt\":\"\"}]}\n")
	store_bridge.poll_now()
	check(store4.state==ProStore.S_OWNED and store4.owns() and s4.values.pro_owned,"restore_completed with the PRO product grants PRO")
	cleanup(CFG)
	var s5=Settings.new(CFG)
	var store5=ProStore.new(s5)
	check(store5.restore()==ProStore.S_RESTORING,"second restore starts waiting")
	append_events("{\"type\":\"restore_completed\",\"products\":[]}\n")
	store_bridge.poll_now()
	check(store5.state==ProStore.S_NOT_FOUND and not store5.owns(),"restore_completed with no products reports not_found")
	check(store5.restore()==ProStore.S_RESTORING,"retry restore starts waiting")
	append_events("{\"type\":\"restore_error\",\"code\":1}\n")
	store_bridge.poll_now()
	check(store5.state==ProStore.S_FAILED and not store5.owns(),"restore_error leaves PRO locked with a failure status")

	# singleton present but native helper missing -> unavailable, never a fake purchase
	reset_dir()
	check(store5.purchase()==ProStore.S_UNAVAILABLE and not store5.owns(),"bridge without native helper reports store unavailable")

	Engine.unregister_singleton("InAppStore")
	check(not Engine.has_singleton("InAppStore"),"InAppStore singleton can be unregistered")
	store_bridge.queue_free()
	await process_frame
	reset_dir()
	cleanup(CFG)
	print("RESULT ",passed," passed / ",failed," failed")
	quit(0 if failed==0 else 1)
