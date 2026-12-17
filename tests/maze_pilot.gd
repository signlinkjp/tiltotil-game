extends RefCounted
# Verification-only tilt source. Not exported. Uses known cell centers to
# exercise actual native rigid body motion and the complete score path.
const Layout=preload("res://scripts/maze_layout.gd")
var next:=1
func input_for(ball:RigidBody3D,layout:Layout)->Vector2:
	var p:=ball.position
	var target:=layout.center(layout.path[next])
	var error:=Vector2(target.x-p.x,target.z-p.z)
	var v:=Vector2(ball.linear_velocity.x,ball.linear_velocity.z)
	if error.length()<0.24 and next<layout.path.size()-1:
		next+=1
		target=layout.center(layout.path[next])
		error=Vector2(target.x-p.x,target.z-p.z)
	return (error*0.92-v*0.53).limit_length(0.90)
