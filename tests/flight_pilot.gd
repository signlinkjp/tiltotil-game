extends RefCounted
const Sim=preload("res://scripts/flight_sim.gd")
static func pilot(s:Sim)->Vector2:
	var target:=Vector3.ZERO
	if s.kind=="bird":
		target=Vector3(s.center(s.pos.z+20),26,s.pos.z+20)
		if s.course_index<s.course.size() and s.course[s.course_index].p.z-s.pos.z<50:target=s.course[s.course_index].p
		return Vector2(clampf((target.x-s.pos.x)*0.13-s.vel.x*0.14,-0.85,0.85),clampf((s.pos.y-target.y)*0.18+s.vel.y*0.18,-0.85,0.85)).limit_length(1)
	if s.kind=="space":
		if s.course_index<s.course.size():
			var p:Vector3=s.course[s.course_index].p
			if p.z-s.pos.z<75:target=Vector3(-9 if p.x>0 else 9,-6 if p.y>0 else 6,0)
		return Vector2(clampf((target.x-s.pos.x)*0.12-s.vel.x*0.10,-0.8,0.8),clampf((s.pos.y-target.y)*0.12+s.vel.y*0.10,-0.8,0.8)).limit_length(1)
	var target2:=s.landing_target
	if s.course_index<s.course.size():
		var p:Vector3=s.course[s.course_index].p;target2=Vector2(p.x,p.z)
	var remaining:=maxf(0.7,(s.pos.y-(s.course[s.course_index].p.y if s.course_index<s.course.size() else 0.0))/maxf(1.0,-s.vel.y))
	var wanted_z:=clampf((target2.y-s.pos.z)/remaining,1.0,13.0)
	return Vector2(clampf((target2.x-s.pos.x)*0.14-s.vel.x*0.15,-0.8,0.8),clampf((wanted_z-(5.4 if s.chute else 8.6))/(4.5 if s.chute else 5.2),-0.9,0.9)).limit_length(1)
