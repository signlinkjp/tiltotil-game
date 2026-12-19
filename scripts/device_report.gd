extends RefCounted
# Internal QA only. Bounded local report, never sends data over a network.
# No device serial, name, location, account, contacts, or raw sensor stream.
const PATH:="user://tilt_device_qa.json"
const MAX_RUNS:=60
const MAX_POSES:=12
const MAX_BYTES:=262144
const HISTOGRAM_BINS:=501 # 1ms bins up to 500ms; overflow conservatively uses 500ms lower bound
var path:String
var meta:Dictionary={}
var runs:Array=[]
var poses:Array=[]
var active:Dictionary={}
var hist:=PackedInt32Array()
var last_error:Error=OK
var loaded:=false
var last_us:=0
var warmup:=1.0
var last_mon:=0.0

func _init(saved_path:=PATH)->void:
	path=saved_path
	hist.resize(HISTOGRAM_BINS)
	load_existing()

func load_existing()->void:
	runs=[];poses=[];loaded=false
	if not FileAccess.file_exists(path):return
	var f:=FileAccess.open(path,FileAccess.READ)
	if f==null or f.get_length()>MAX_BYTES:return
	var parsed=JSON.parse_string(f.get_as_text())
	f.close()
	if not parsed is Dictionary or parsed.get("schema")!=1:return
	if parsed.get("runs") is Array:runs=parsed.runs.slice(maxi(0,parsed.runs.size()-MAX_RUNS))
	if parsed.get("axis_tests") is Array:poses=parsed.axis_tests.slice(maxi(0,parsed.axis_tests.size()-MAX_POSES))
	loaded=true

func set_environment(context:Dictionary)->void:
	meta=context.duplicate(true)

func begin(id:String,quality:String,land:bool,setup_ms:float,axis_mode:int)->void:
	if not active.is_empty():finish("replaced")
	active={"game":id,"quality":quality,"orientation":"landscape" if land else "portrait","axis_mode":axis_mode,"setup_ms":maxf(0.0,setup_ms),"frames":0,"measured_seconds":0.0,"slow_frames":0,"over_100ms":0,"max_ms":0.0,"peak_engine_memory_bytes":null,"peak_render_draw_calls":null,"peak_render_primitives":null,"peak_video_memory_bytes":null,"pauses":0,"gravity_ticks":0,"accel_ticks":0,"missing_ticks":0,"sfx_attempts":0,"haptic_attempts":0}
	hist.fill(0);reset_clock();last_mon=0.0

func reset_clock()->void:
	last_us=0;warmup=1.0

func tick(now_us:int)->float:
	if active.is_empty():return 0.0
	if last_us<=0 or now_us<=last_us:
		last_us=now_us;return 0.0
	var dt:=float(now_us-last_us)/1000000.0
	last_us=now_us
	observe(dt)
	return dt

func observe(dt:float)->void:
	if active.is_empty() or not is_finite(dt) or dt<=0:return
	if warmup>0:
		warmup-=dt;return
	var ms:=dt*1000.0
	hist[mini(500,maxi(0,ceili(ms)))]+=1
	active.frames+=1
	active.measured_seconds+=dt
	active.max_ms=maxf(active.max_ms,ms)
	if ms>33.333:active.slow_frames+=1
	if ms>100.0:active.over_100ms+=1

func monitor(memory:float,draws:float,primitives:float,video:float)->void:
	if active.is_empty():return
	# 0 video memory often means unsupported renderer metric, not 0 GPU usage.
	var values:=[memory,draws,primitives,video]
	var keys:=["peak_engine_memory_bytes","peak_render_draw_calls","peak_render_primitives","peak_video_memory_bytes"]
	for i in 4:
		var v:float=values[i]
		if is_finite(v) and v>0:
			active[keys[i]]=maxi(int(v),int(active[keys[i]]) if active[keys[i]]!=null else 0)

func sensor(source:String)->void:
	if active.is_empty():return
	match source:
		"gravity":active.gravity_ticks+=1
		"accelerometer":active.accel_ticks+=1
		_:active.missing_ticks+=1

func pause()->void:
	if not active.is_empty():active.pauses+=1
	reset_clock()

func count_audio(sfx:int,haptic:int)->void:
	if active.is_empty():return
	active.sfx_attempts+=maxi(0,sfx)
	active.haptic_attempts+=maxi(0,haptic)

func record_versus(published:int,received:int,view:Dictionary)->void:
	if active.is_empty():return
	active.versus={"poses_published":maxi(0,published),"poses_received":maxi(0,received)}
	for key in ["pose_applications","render_requests","requested_pixels","budget_tier"]:
		active.versus[key]=maxi(0,int(view.get(key,0)))

func percentile95()->Variant:
	if active.is_empty() or int(active.frames)==0:return null
	var threshold:=ceili(float(active.frames)*0.95)
	var n:=0
	for i in hist.size():
		n+=hist[i]
		if n>=threshold:return i
	return null

func finish(outcome:String)->Error:
	if active.is_empty():return OK
	active.outcome=outcome
	active.p95_frame_ms_lower_bound_if_500=percentile95()
	active.average_fps=float(active.frames)/float(active.measured_seconds) if active.measured_seconds>0 else null
	# Evidence classification requires enough uninterrupted samples, not just a launched game.
	active.evidence="measured" if active.frames>=100 and active.measured_seconds>=8.0 else "insufficient"
	runs.append(active.duplicate(true))
	while runs.size()>MAX_RUNS:runs.pop_front()
	active={};reset_clock()
	return save()

func axis_result(land:bool,samples:Array,result:Dictionary,source:String)->Error:
	var values:Array=[]
	for v in samples:
		if v is Vector2 and v.is_finite():values.append([v.x,v.y])
	poses.append({"orientation":"landscape" if land else "portrait","vectors":values,"fit":result.duplicate(true),"source_at_finish":source})
	while poses.size()>MAX_POSES:poses.pop_front()
	return save()

func as_dict()->Dictionary:
	return {"schema":1,"build":"No.002-C","environment":meta,"runs":runs,"axis_tests":poses,"notes":["Frame durations are engine wall-clock intervals, not GPU timestamps.","Memory monitors are engine metrics, not OS RSS; null means unavailable.","Sensor ticks are polls, not fresh OS samples. SFX/haptics count requested events, not measured output.","Opponent requested_pixels is a render-work proxy, not actual GPU pixel throughput.","Temperature and battery must be measured by external device tools or tester."]}

func json_text()->String:
	return JSON.stringify(as_dict(),"  ")

func save()->Error:
	var raw:=json_text()
	if raw.to_utf8_buffer().size()>MAX_BYTES:
		last_error=ERR_OUT_OF_MEMORY;return last_error
	var f:=FileAccess.open(path+".tmp",FileAccess.WRITE)
	if f==null:last_error=FileAccess.get_open_error();return last_error
	f.store_string(raw);f.flush();last_error=f.get_error();f.close()
	if last_error!=OK:return last_error
	last_error=DirAccess.rename_absolute(ProjectSettings.globalize_path(path+".tmp"),ProjectSettings.globalize_path(path))
	return last_error
