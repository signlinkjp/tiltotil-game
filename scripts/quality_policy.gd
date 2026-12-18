extends RefCounted
# Per-game, per-process adaptation. Explicit quality always wins; never rebuild a live run.
const MIN_SECONDS := 8.0
var recommendations: Dictionary={}
var steady_runs: Dictionary={}
var game_id: String=""
var chosen: String="low"
var automatic := false
var warmup := 0.0
var duration := 0.0
var frames := 0
var slow := 0
var severe := 0
var stalls:=0

func begin(id: String, preference: String) -> String:
	game_id=id
	automatic=preference=="auto"
	chosen=str(recommendations.get(id,"high")) if automatic else preference
	if chosen not in ["low","medium","high"]: chosen="low"
	warmup=0.0
	duration=0.0
	frames=0
	slow=0
	severe=0
	stalls=0
	return chosen

func observe(dt: float) -> void:
	if not automatic or not is_finite(dt) or dt<=0: return
	if warmup<1.0:
		warmup+=dt
		return
	duration+=minf(dt,2.0)
	frames+=1
	if dt>0.1:stalls+=1
	if dt>0.022: slow+=1
	if dt>0.035: severe+=1

func finish() -> void:
	if not automatic or duration<MIN_SECONDS or frames<100: return
	var slow_ratio:=float(slow)/frames
	var severe_ratio:=float(severe)/frames
	if slow_ratio>0.25 or severe_ratio>0.10 or stalls>=2:
		recommendations[game_id]="medium" if chosen=="high" and severe_ratio<=0.10 and stalls<2 else "low"
		steady_runs[game_id]=0
	elif chosen!="high" and slow_ratio<0.10 and severe_ratio<0.02 and stalls==0:
		var good:=int(steady_runs.get(game_id,0))+1
		steady_runs[game_id]=good
		if good>=2:
			recommendations[game_id]="medium" if chosen=="low" else "high"
			steady_runs[game_id]=0
	elif chosen!="high": steady_runs[game_id]=0
