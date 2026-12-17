extends RefCounted
# Discrete screen axes, fitted only from four observed physical directions.
# 0 is legacy identity; 1..7 are signed permutations of the two tangent axes.
const EXPECTED := [Vector2.RIGHT,Vector2.LEFT,Vector2.DOWN,Vector2.UP]
const MIN_SIGNAL:=0.38
const MIN_ALIGNMENT:=0.88
const MIN_MARGIN:=0.25

static func valid_mode(mode:int)->bool:
	return mode>=0 and mode<8

static func transform(v:Vector2,mode:int)->Vector2:
	if not valid_mode(mode) or not v.is_finite():return Vector2.ZERO
	var r:=Vector2(v.y,v.x) if (mode&4)!=0 else v
	if (mode&1)!=0:r.x=-r.x
	if (mode&2)!=0:r.y=-r.y
	return r

static func fit(poses:Array)->Dictionary:
	if poses.size()!=4:return {"ok":false,"reason":"count"}
	for v in poses:
		if not v is Vector2 or not v.is_finite() or v.length()<MIN_SIGNAL or v.length()>1.05:
			return {"ok":false,"reason":"signal"}
	# Opposites must genuinely oppose each other, not merely have similar magnitude.
	if poses[0].normalized().dot(poses[1].normalized())> -0.88 or poses[2].normalized().dot(poses[3].normalized())> -0.88:
		return {"ok":false,"reason":"opposites"}
	var best:=-1;var best_score:=-2.0;var runner_up:=-2.0;var worst:=-2.0
	for mode in 8:
		var total:=0.0;var lowest:=1.0
		for i in 4:
			var dot:=transform(poses[i],mode).normalized().dot(EXPECTED[i])
			total+=dot;lowest=minf(lowest,dot)
		var score:=total/4.0
		if score>best_score:
			runner_up=best_score;best_score=score;best=mode;worst=lowest
		else:runner_up=maxf(runner_up,score)
	if worst<MIN_ALIGNMENT or best_score-runner_up<MIN_MARGIN:
		return {"ok":false,"reason":"ambiguous","alignment":best_score}
	return {"ok":true,"mode":best,"alignment":worst,"margin":best_score-runner_up}

# Automatic capture after a direction-specific stable hold. Between poses
# the tester must return to the exact calibrated neutral for a stable interval.
var poses:Array=[]
var waiting_neutral:=true
var stable:=0.0
var sum:=Vector2.ZERO
var reference:=Vector2.ZERO
var finished:=false
var result:Dictionary={}
var elapsed:=0.0
const TIMEOUT:=90.0

func reset()->void:
	poses.clear();waiting_neutral=true;stable=0.0;sum=Vector2.ZERO;reference=Vector2.ZERO
	finished=false;result={};elapsed=0.0

func clear_hold()->void:
	stable=0.0;sum=Vector2.ZERO;reference=Vector2.ZERO

func feed(v:Vector2,healthy:bool,dt:float)->void:
	if finished:return
	if not is_finite(dt) or dt<=0:return
	elapsed+=dt
	if elapsed>TIMEOUT:
		finished=true;result={"ok":false,"reason":"timeout"};return
	if not healthy or not v.is_finite() or dt>0.2:
		clear_hold();return
	if waiting_neutral:
		if v.length()<=0.10:
			stable+=dt
			if stable>=0.45:waiting_neutral=false;clear_hold()
		else:clear_hold()
		return
	if v.length()<0.42 or v.length()>1.01:
		clear_hold();return
	if stable==0:
		reference=v
	elif v.distance_to(reference)>0.12:
		clear_hold();reference=v
	stable+=dt;sum+=v*dt
	if stable>=0.65:
		poses.append(sum/stable);clear_hold();waiting_neutral=true
		if poses.size()==4:
			result=fit(poses);finished=true
