extends RefCounted
# Verification-only tilt source. Not exported. Uses known cell centers to
# exercise actual native rigid body motion and the complete score path.
# v5: the widened-room centre holes sit on the path cell's centre, so those
# cells are passed on the exit side at a lateral offset (the room's opened side).
const Layout=preload("res://scripts/maze_layout.gd")
var next:=1
var waypoints:Array[Vector3]=[]
var planned:=false

func plan(layout:Layout)->void:
	waypoints.clear()
	for i in range(1,layout.path.size()):
		var c:Vector2i=layout.path[i]
		var cen:=layout.center(c)
		if i<layout.path.size()-1 and layout.center_hole_at(c):
			var d:Vector2i=c-layout.path[i-1]
			var out_d:Vector2i=layout.path[i+1]-c
			# Perpendicular sides of the travel direction; prefer the side the
			# path exits towards (then simply any opened side).
			var perps:Array[Vector2i]=[Vector2i(-d.y,d.x),Vector2i(d.y,-d.x)]
			var best:Vector2i=perps[0]
			var best_score:=-9
			for p in perps:
				var score:float=float(p.x*out_d.x+p.y*out_d.y)
				var di:=Layout.DIRS.find(p)
				if di>=0 and layout.is_open(c,di): score+=0.5
				if score>best_score:
					best_score=score
					best=p
			waypoints.append(cen+Vector3(best.x,0.0,best.y)*0.85)
		else:
			waypoints.append(cen)
	next=0
	planned=true

func input_for(ball:RigidBody3D,layout:Layout)->Vector2:
	if not planned or waypoints.is_empty(): plan(layout)
	var p:=ball.position
	var target:Vector3=waypoints[mini(next,waypoints.size()-1)]
	var error:=Vector2(target.x-p.x,target.z-p.z)
	var v:=Vector2(ball.linear_velocity.x,ball.linear_velocity.z)
	if error.length()<0.26 and next<waypoints.size()-1:
		next+=1
		target=waypoints[next]
		error=Vector2(target.x-p.x,target.z-p.z)
	return (error*0.92-v*0.53).limit_length(0.90)
