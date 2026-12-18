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
 "surf":["surf_carve","near_miss","wipeout","success","shark","turtle_up"], "ski":["ski_air","ski_land","impact","ski_carve","near_miss","ski_fall","success","ski_jump","ramp_land","animal_spawn"],
 "bird":["wingbeat","air_ring","ring_miss","flight_crash","success"], "space":["thruster","near_miss","space_hit","success"],
 "sky":["chute","air_ring","ring_miss","flight_crash","landing","success"], "maze":["maze_hit","maze_tap","maze_clear","maze_fall"]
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
	if not looped:
		return _chime()
	return _bgm_loop()

func _chime() -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	var rate := 16000
	var count := int(rate * 0.32)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var t := float(i)/rate
		var wave: float = (sin(TAU*660*t)+sin(TAU*880*t)*0.35+sin(TAU*1320*t)*0.16)*minf(1.0,t*50.0)*exp(-12.0*t)*0.26
		data.encode_s16(i*2,int(clampf(wave,-1.0,1.0)*32767.0))
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	return wav

# Bright, layered, original loops: plucked arpeggio, warm pad, bouncy bass,
# soft kick/snare/hats and a whistling melody over a I-vi-IV-V progression.
# Each note is rendered into a float mix buffer and wrapped across the loop
# end, so the 16 second loop joins with no click or dip.
const BGM_RATE := 16000
const BGM_BEATS := 16
const BGM_BPM := 120.0
const BGM_CHORDS := [
	{"bass": 36, "pad": [48, 55, 64, 67], "arp": [72, 76, 79, 84]},
	{"bass": 33, "pad": [45, 52, 60, 64], "arp": [69, 72, 76, 81]},
	{"bass": 41, "pad": [41, 48, 57, 60], "arp": [65, 69, 72, 77]},
	{"bass": 43, "pad": [43, 50, 59, 62], "arp": [67, 71, 74, 79]}
]
const BGM_MELODY := [
	[[0.0, 0.5, 76],[0.5, 0.5, 79],[1.0, 0.5, 81],[1.5, 1.0, 79],[2.5, 0.5, 76],[3.0, 0.5, 74],[3.5, 0.5, 76]],
	[[0.0, 0.5, 81],[0.5, 0.5, 79],[1.0, 0.5, 76],[1.5, 1.0, 72],[2.5, 0.5, 76],[3.0, 0.5, 79],[3.5, 0.5, 81]],
	[[0.0, 0.5, 77],[0.5, 0.5, 76],[1.0, 0.5, 72],[1.5, 1.0, 77],[2.5, 0.5, 79],[3.0, 0.5, 81],[3.5, 0.5, 79]],
	[[0.0, 0.5, 74],[0.5, 0.5, 76],[1.0, 0.5, 79],[1.5, 1.0, 83],[2.5, 0.5, 81],[3.0, 0.5, 79],[3.5, 0.5, 74]]
]

func _hz(midi: int) -> float:
	return 440.0 * pow(2.0, (float(midi) - 69.0) / 12.0)

func _add_voice(buf: PackedFloat32Array, start: float, dur: float, freq: float, amp: float, kind: String, attack: float, decay: float) -> void:
	match kind:
		"pad":
			_osc_voice(buf, start, dur, freq, amp, attack, decay, [[1.0, 0.62], [1.003, 0.30], [2.0, 0.10]])
		"bass":
			_osc_voice(buf, start, dur, freq, amp, attack, decay, [[1.0, 0.72], [2.0, 0.34], [3.0, 0.12]])
		"pluck":
			_osc_voice(buf, start, dur, freq, amp, attack, decay, [[1.0, 0.70], [2.0, 0.24], [3.0, 0.08]])
		"melody":
			_osc_voice(buf, start, dur, freq, amp, attack, decay, [[1.0, 0.72], [2.0, 0.30], [3.0, 0.10]])
		"kick":
			_noise_kick(buf, start, dur, freq, amp, decay)
		"snare":
			_noise_snare(buf, start, dur, freq, amp, decay)
		"hat":
			_noise_hat(buf, start, dur, amp, decay)
		_:
			_osc_voice(buf, start, dur, freq, amp, attack, decay, [[1.0, 1.0]])

# Recurrence-based oscillator bank: no per-sample trig, so a rich 16 s loop
# still generates quickly on a phone startup.
func _osc_voice(buf: PackedFloat32Array, start: float, dur: float, freq: float, amp: float, attack: float, decay: float, partials: Array) -> void:
	var total := buf.size()
	var count := int(dur * float(BGM_RATE))
	if count <= 0:
		return
	var attack_n := maxi(1, int(attack * float(BGM_RATE)))
	var tail_n := maxi(1, int(0.018 * float(BGM_RATE)))
	var decay_mul := exp(-decay / float(BGM_RATE))
	var pcount := partials.size()
	var w1 := TAU * freq * float(partials[0][0]) / float(BGM_RATE)
	var g1 := float(partials[0][1])
	var w2 := 0.0
	var g2 := 0.0
	var w3 := 0.0
	var g3 := 0.0
	var w4 := 0.0
	var g4 := 0.0
	if pcount > 1:
		w2 = TAU * freq * float(partials[1][0]) / float(BGM_RATE)
		g2 = float(partials[1][1])
	if pcount > 2:
		w3 = TAU * freq * float(partials[2][0]) / float(BGM_RATE)
		g3 = float(partials[2][1])
	if pcount > 3:
		w4 = TAU * freq * float(partials[3][0]) / float(BGM_RATE)
		g4 = float(partials[3][1])
	var d1 := cos(w1)
	var e1 := sin(w1)
	var d2 := cos(w2)
	var e2 := sin(w2)
	var d3 := cos(w3)
	var e3 := sin(w3)
	var d4 := cos(w4)
	var e4 := sin(w4)
	var s1 := 0.0
	var c1 := 1.0
	var s2 := 0.0
	var c2 := 1.0
	var s3 := 0.0
	var c3 := 1.0
	var s4 := 0.0
	var c4 := 1.0
	var decay_env := 1.0
	var inv_attack := 1.0 / float(attack_n)
	var inv_tail := 1.0 / float(tail_n)
	var idx := posmod(int(start * float(BGM_RATE)), total)
	for i in count:
		var env := 1.0
		if i < attack_n:
			env = float(i) * inv_attack
		var rem := count - i
		if rem < tail_n:
			env *= float(rem) * inv_tail
		env *= decay_env * amp
		var v := s1 * g1
		var t := s1 * d1 + c1 * e1
		c1 = c1 * d1 - s1 * e1
		s1 = t
		if g2 != 0.0:
			v += s2 * g2
			t = s2 * d2 + c2 * e2
			c2 = c2 * d2 - s2 * e2
			s2 = t
		if g3 != 0.0:
			v += s3 * g3
			t = s3 * d3 + c3 * e3
			c3 = c3 * d3 - s3 * e3
			s3 = t
		if g4 != 0.0:
			v += s4 * g4
			t = s4 * d4 + c4 * e4
			c4 = c4 * d4 - s4 * e4
			s4 = t
		buf[idx] += v * env
		decay_env *= decay_mul
		idx += 1
		if idx >= total:
			idx = 0

func _noise_kick(buf: PackedFloat32Array, start: float, dur: float, freq: float, amp: float, decay: float) -> void:
	var total := buf.size()
	var count := int(dur * float(BGM_RATE))
	var idx := posmod(int(start * float(BGM_RATE)), total)
	var phase := 0.0
	var env := 1.0
	var env_mul := exp(-decay / float(BGM_RATE))
	for i in count:
		phase += TAU * freq * (1.0 + 2.2 * env) / float(BGM_RATE)
		var tail := clampf(float(count - i) / 160.0, 0.0, 1.0)
		buf[idx] += sin(phase) * env * tail * amp
		env *= env_mul
		idx += 1
		if idx >= total:
			idx = 0

func _noise_snare(buf: PackedFloat32Array, start: float, dur: float, freq: float, amp: float, decay: float) -> void:
	var total := buf.size()
	var count := int(dur * float(BGM_RATE))
	var idx := posmod(int(start * float(BGM_RATE)), total)
	var rng := RandomNumberGenerator.new()
	rng.seed = 771 + int(start * 1000.0)
	var lp := 0.0
	var env := 1.0
	var env_mul := exp(-decay / float(BGM_RATE))
	var tone_w := TAU * freq / float(BGM_RATE)
	for i in count:
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.5
		var tail := clampf(float(count - i) / 160.0, 0.0, 1.0)
		buf[idx] += (lp * 0.9 + sin(tone_w * float(i)) * 0.25) * env * tail * amp
		env *= env_mul
		idx += 1
		if idx >= total:
			idx = 0

func _noise_hat(buf: PackedFloat32Array, start: float, dur: float, amp: float, decay: float) -> void:
	var total := buf.size()
	var count := int(dur * float(BGM_RATE))
	var idx := posmod(int(start * float(BGM_RATE)), total)
	var rng := RandomNumberGenerator.new()
	rng.seed = 991 + int(start * 1000.0)
	var lp := 0.0
	var env := 1.0
	var env_mul := exp(-decay / float(BGM_RATE))
	for i in count:
		var noise := rng.randf_range(-1.0, 1.0)
		lp += (noise - lp) * 0.9
		var tail := clampf(float(count - i) / 80.0, 0.0, 1.0)
		buf[idx] += (noise - lp * 0.72) * env * tail * amp
		env *= env_mul
		idx += 1
		if idx >= total:
			idx = 0

func _bgm_loop() -> AudioStreamWAV:
	var beat := 60.0 / BGM_BPM
	var n := int(round(float(BGM_BEATS) * beat * BGM_RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	buf.fill(0.0)
	for c in 4:
		var chord: Dictionary = BGM_CHORDS[c]
		var base := float(c) * 4.0 * beat
		# Warm sustained pad (one bar per chord, tails wrap around the loop).
		for i in mini(3, chord.pad.size()):
			var f := _hz(int(chord.pad[i]))
			_add_voice(buf, base, 4.0 * beat + 0.4, f, 0.10 if i == 0 else 0.066, "pad", 0.28, 0.0)
		# Bouncy bass figure.
		var root := _hz(int(chord.bass))
		var fifth := _hz(int(chord.bass) + 7)
		var octave := _hz(int(chord.bass) + 12)
		for item in [[0.0, root], [1.5, root], [2.5, fifth], [3.25, octave]]:
			_add_voice(buf, base + float(item[0]) * beat, 0.40 * beat, float(item[1]), 0.30, "bass", 0.010, 7.5)
		# Sparkling 16th-note arpeggio, gently accented on the beat.
		for step in 16:
			var note: int = chord.arp[step % chord.arp.size()]
			if step % 8 == 3 or step % 8 == 7:
				note += 12
			var accent := 0.066 if step % 4 == 0 else 0.048
			_add_voice(buf, base + float(step) * 0.25 * beat, 0.30 * beat, _hz(note), accent, "pluck", 0.005, 12.0)
			if step % 2 == 0:
				_add_voice(buf, base + (float(step) + 0.75) * 0.25 * beat, 0.26 * beat, _hz(note + 12), accent * 0.30, "pluck", 0.005, 15.0)
	# Whistling lead melody, one short phrase per chord.
	for c in 4:
		for note in BGM_MELODY[c]:
			var start := (float(c) * 4.0 + float(note[0])) * beat
			_add_voice(buf, start, float(note[1]) * beat * 0.94, _hz(int(note[2])), 0.24, "melody", 0.016, 4.2)
	# Light, friendly percussion.
	for step in BGM_BEATS * 2:
		var t := float(step) * beat * 0.5
		if step % 4 == 0 or step % 16 == 10:
			_add_voice(buf, t, 0.22, 150.0, 0.42, "kick", 0.004, 17.0)
		if step % 8 == 4:
			_add_voice(buf, t, 0.16, 210.0, 0.17, "snare", 0.003, 22.0)
		_add_voice(buf, t, 0.055, 400.0, 0.085 if step % 2 == 0 else 0.05, "hat", 0.002, 52.0)
	# Normalize, then soft-clip for a clean, warm master.
	var peak := 0.0001
	for i in n:
		peak = maxf(peak, absf(buf[i]))
	var gain := 0.90 / peak
	var wav := AudioStreamWAV.new()
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var v := buf[i] * gain
		v = v - 0.10 * v * v * v
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = BGM_RATE
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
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
		"maze_fall": base=150.0
		"ski_jump": base=520.0
		"ramp_land": base=140.0
		"animal_spawn": base=880.0
		"shark": base=92.0
		"turtle_up": base=190.0
	for i in n:
		var t:=float(i)/rate
		var env:=minf(1.0,t*100.0)*exp(-14.0*t)
		var hz:=base+(120.0*t/duration if key in ["catch","stack","flip","success","ski_air","near_miss","air_ring","landing","ski_jump","animal_spawn"] else -55.0*t/duration)
		var noise_amount:=0.72 if key in ["splash","spill","collapse","impact","surf_carve","ski_carve","ski_land","wipeout","ski_fall","wingbeat","thruster","chute","flight_crash","space_hit","maze_fall","ramp_land","turtle_up","shark"] else 0.15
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
	if key in ["success","maze_clear","collapse","wipeout","ski_fall","flight_crash","space_hit","landing","splash","maze_fall"]: return 3
	if key in ["catch","stack","impact","ski_land","air_ring","chute","maze_hit","spill","ramp_land","turtle_up","shark"]: return 2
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
	if key in ["catch","stack","impact","collapse","splash","surf_carve","ski_carve","ski_land","wipeout","ski_fall","air_ring","chute","landing","flight_crash","space_hit","maze_hit","maze_clear","ski_jump","ramp_land","turtle_up","shark","maze_fall","animal_spawn"]:
		haptic(45 if key in ["catch","stack","surf_carve","ski_carve","ski_land","maze_hit","ramp_land","ski_jump"] else 80,v)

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
