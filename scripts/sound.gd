extends Node
var bgm: AudioStreamPlayer
var effect: AudioStreamPlayer
var flight_bed: AudioStreamPlayer
var flight_loops:={}
var bed_kind:=""
var song: AudioStreamWAV
var chime: AudioStreamWAV
var suspended:=false
var last_effect: int=-1000
var last_key: String=""
var last_priority:=0
var effect_count:=0
var haptic_count:=0
const GAME_CUES={
 "log":["bump","splash","success"], "glass":["impact","bump","spill","success"],
 "pan":["flip","catch","bump","impact","success"], "tower":["stack","collapse","success"],
 "surf":["surf_carve","near_miss","wipeout","success"], "ski":["ski_air","ski_land","impact","ski_carve","near_miss","ski_fall","success"],
 "bird":["wingbeat","air_ring","ring_miss","flight_crash","success"], "space":["thruster","near_miss","space_hit","success"],
 "sky":["chute","air_ring","ring_miss","flight_crash","landing","success"], "maze":["maze_hit","maze_tap","maze_clear"]
}
func _ready() -> void:
	bgm = AudioStreamPlayer.new()
	effect = AudioStreamPlayer.new()
	add_child(bgm)
	add_child(effect)
	flight_bed=AudioStreamPlayer.new()
	add_child(flight_bed)
	song = synth(true)
	chime = synth(false)
	bgm.stream = song
	effect.stream = chime
func synth(looped: bool) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	var rate := 16000
	var duration := 8.0 if looped else 0.32
	var count := int(rate * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var notes := [261.63,329.63,392.00,440.0,392.0,329.63,293.66,261.63]
	for i in count:
		var t := float(i)/rate
		var wave: float
		if looped:
			var step := int(t) % notes.size()
			var frac := fmod(t,1.0)
			var env := minf(1.0,frac*12.0)*pow(maxf(0.0,1.0-frac),1.5)
			wave = sin(TAU*notes[step]*frac)*env*0.15 + sin(TAU*130.815*t)*0.025
		else:
			wave = (sin(TAU*660*t)+sin(TAU*880*t)*0.35)*minf(1.0,t*50.0)*exp(-12.0*t)*0.28
		data.encode_s16(i*2,int(clampf(wave,-1.0,1.0)*32767.0))
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	if looped:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = count
	return wav
func apply_values(v: Dictionary) -> void:
	bgm.volume_db = linear_to_db(maxf(0.0001,v.bgm_volume))
	effect.volume_db = linear_to_db(maxf(0.0001,v.sfx_volume))
	if v.bgm and not bgm.playing and not suspended: bgm.play()
	if not v.bgm and bgm.playing: bgm.stop()
	if not v.sfx: stop_transient(); stop_flight_bed()
	bgm.stream_paused=suspended
func stop_transient() -> void:
	if is_instance_valid(effect): effect.stop()

func set_suspended(value: bool,v: Dictionary) -> void:
	suspended=value
	if suspended:
		stop_transient()
		stop_flight_bed()
	apply_values(v)

func haptic(ms: int,v: Dictionary) -> void:
	var now:=Time.get_ticks_msec()
	if not suspended and v.vibration and now-last_haptic>=180:
		last_haptic=now
		haptic_count+=1
		if OS.has_feature("mobile"): Input.vibrate_handheld(ms)

func cue(v: Dictionary) -> void:
	if suspended: return
	if v.sfx and Time.get_ticks_msec()-last_effect>=200:
		effect.stream=chime
		effect.play()
		last_effect=Time.get_ticks_msec()
		last_key="result"
		last_priority=3
		effect_count+=1
	haptic(60,v)

func shutdown_audio() -> void:
	suspended=true
	release_streams()
	flight_loops.clear()
	cues.clear()
	song=null
	chime=null

func _exit_tree() -> void:
	release_streams()

func release_streams() -> void:
	if is_instance_valid(flight_bed):
		flight_bed.stop()
		flight_bed.stream=null
	if is_instance_valid(bgm):
		bgm.stop()
		bgm.stream = null
	if is_instance_valid(effect):
		effect.stop()
		effect.stream = null

# Short original cues reused per game; no additional downloads or audio files.
var cues := {}
var last_haptic := -1000
func make_game_sound(key: String) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	var rate:=16000
	var duration:=0.55 if key=="maze_clear" else 0.15 if key=="maze_tap" else 0.24 if key=="maze_hit" else 0.36 if key in ["wipeout","ski_fall","flight_crash","space_hit","chute","landing"] else 0.30 if key in ["splash","spill","collapse","surf_carve","ski_carve","wingbeat","thruster"] else 0.19
	var data:=PackedByteArray()
	var n:=int(rate*duration)
	data.resize(n*2)
	var r:=RandomNumberGenerator.new()
	r.seed=key.hash()
	var base:=480.0
	match key:
		"catch","stack","success": base=740.0
		"flip": base=420.0
		"bump","impact","collapse": base=120.0
		"splash","spill": base=220.0
		"surf_carve": base=245.0
		"ski_carve": base=165.0
		"ski_air": base=400.0
		"ski_land": base=130.0
		"near_miss": base=610.0
		"wipeout": base=100.0
		"ski_fall": base=90.0
		"wingbeat": base=160.0
		"thruster": base=95.0
		"air_ring": base=820.0
		"ring_miss": base=280.0
		"chute": base=210.0
		"landing": base=630.0
		"flight_crash": base=112.0
		"space_hit": base=80.0
		"maze_tap": base=540.0
		"maze_hit": base=340.0
		"maze_clear": base=660.0
	for i in n:
		var t:=float(i)/rate
		var env:=minf(1.0,t*100.0)*exp(-14.0*t)
		var hz:=base+(120.0*t/duration if key in ["catch","stack","flip","success","ski_air","near_miss","air_ring","landing"] else -55.0*t/duration)
		var noise_amount:=0.72 if key in ["splash","spill","collapse","impact","surf_carve","ski_carve","ski_land","wipeout","ski_fall","wingbeat","thruster","chute","flight_crash","space_hit"] else 0.15
		var sample:float=(sin(TAU*hz*t)*(1.0-noise_amount)+r.randf_range(-1,1)*noise_amount)*env*0.35
		if key in ["maze_tap","maze_hit"]:
			sample=(sin(TAU*base*t)*0.50+sin(TAU*base*2.56*t)*0.24+r.randf_range(-1,1)*0.26)*minf(1,t*380.0)*exp(-22.0*t)*(0.26 if key=="maze_hit" else 0.16)
		elif key=="maze_clear":
			sample=(sin(TAU*523.25*t)+sin(TAU*659.25*t)*0.60+sin(TAU*783.99*t)*0.40)*minf(1,t*55)*exp(-6.5*t)*0.17
		data.encode_s16(i*2,int(clampf(sample,-1,1)*32767))
	wav.format=AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate=rate
	wav.data=data
	return wav

func priority(key: String) -> int:
	if key in ["success","maze_clear","collapse","wipeout","ski_fall","flight_crash","space_hit","landing","splash"]: return 3
	if key in ["catch","stack","impact","ski_land","air_ring","chute","maze_hit","spill"]: return 2
	return 1

func known_cue(key: String) -> bool:
	for id in GAME_CUES:
		if key in GAME_CUES[id]: return true
	return false

func prepare_game(id: String,v: Dictionary) -> void:
	if not v.sfx: return
	# Only the selected game's sounds are synthesized, before its first physics tick.
	for key in GAME_CUES.get(id,[]):
		if not cues.has(key): cues[key]=make_game_sound(key)
	if id in ["bird","space","sky","maze"] and not flight_loops.has(id):
		flight_loops[id]=make_flight_loop(id)

func dispatch_events(events: Array,v: Dictionary) -> void:
	var best: String=""
	for key in events:
		if known_cue(key) and (best.is_empty() or priority(key)>priority(best)): best=key
	if not best.is_empty(): game_cue(best,v)

func game_cue(key: String,v: Dictionary) -> void:
	if suspended or not known_cue(key): return
	var now:=Time.get_ticks_msec()
	var p:=priority(key)
	if v.sfx and (now-last_effect>=90 or (key!=last_key and p>last_priority)):
		if not cues.has(key): cues[key]=make_game_sound(key)
		effect.stream=cues[key]
		effect.play()
		last_effect=now
		last_key=key
		last_priority=p
		effect_count+=1
	if key in ["catch","stack","impact","collapse","splash","surf_carve","ski_carve","ski_land","wipeout","ski_fall","air_ring","chute","landing","flight_crash","space_hit","maze_hit","maze_clear"]:
		haptic(45 if key in ["catch","stack","surf_carve","ski_carve","ski_land","maze_hit"] else 80,v)

# Seamless, original synthetic environmental loops. Cached only on demand.
func make_flight_loop(id:String)->AudioStreamWAV:
	var wav:=AudioStreamWAV.new()
	var rate:=16000
	var n:=rate*2
	var data:=PackedByteArray();data.resize(n*2)
	var r:=RandomNumberGenerator.new();r.seed=id.hash()
	var freqs:Array[float]=[]
	var phases:Array[float]=[]
	for i in 18:
		freqs.append(float(r.randi_range(60,620) if id=="maze" else r.randi_range(20,260))/2.0)
		phases.append(r.randf_range(0,TAU))
	for i in n:
		var t:=float(i)/rate
		var v:=0.0
		for j in freqs.size():
			v+=sin(TAU*freqs[j]*t+phases[j])*(0.007 if id=="space" else 0.013)
		if id=="space":v+=sin(TAU*59.5*t)*0.048+sin(TAU*119*t)*0.022
		elif id=="maze":v*=0.35*(0.87+0.13*sin(TAU*4.5*t))
		else:v*=0.86+0.14*sin(TAU*1.5*t)
		data.encode_s16(i*2,int(clampf(v,-1,1)*32767))
	wav.format=AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate=rate
	wav.data=data
	wav.loop_mode=AudioStreamWAV.LOOP_FORWARD
	wav.loop_end=n
	return wav

func update_flight_bed(id:String,speed:float,chute:bool,v:Dictionary)->void:
	if not is_instance_valid(flight_bed):return
	if suspended or not v.sfx or id not in ["bird","space","sky"]:
		stop_flight_bed();return
	if bed_kind!=id or not flight_bed.playing:
		if not flight_loops.has(id):flight_loops[id]=make_flight_loop(id)
		flight_bed.stream=flight_loops[id]
		bed_kind=id
		flight_bed.play()
	flight_bed.pitch_scale=clampf(speed/(32.0 if id=="space" else 20.0),0.65,1.35)
	var gain:=clampf(speed/28.0,0.2,1.0)*0.58*(0.65 if chute else 1.0)
	flight_bed.volume_db=linear_to_db(maxf(0.0001,float(v.sfx_volume)*gain))

func stop_flight_bed()->void:
	if is_instance_valid(flight_bed):
		if flight_bed.playing:flight_bed.stop()
		flight_bed.stream=null
	bed_kind=""


func update_maze_bed(speed:float,v:Dictionary)->void:
	if not is_instance_valid(flight_bed):return
	if suspended or not v.sfx or speed<0.13:
		stop_flight_bed();return
	if bed_kind!="maze" or not flight_bed.playing:
		if not flight_loops.has("maze"):flight_loops["maze"]=make_flight_loop("maze")
		flight_bed.stream=flight_loops["maze"]
		bed_kind="maze"
		flight_bed.play()
	flight_bed.pitch_scale=clampf(0.65+speed*0.16,0.65,1.45)
	flight_bed.volume_db=linear_to_db(maxf(0.0001,float(v.sfx_volume)*clampf(speed/4.0,0.03,0.8)))
