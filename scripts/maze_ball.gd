extends RigidBody3D
# Native RigidBody3D sphere. Gravity components represent a tilting plane
# in board-local coordinates; native friction produces angular rolling.
const G:=9.81
# v5: user-confirmed Safari gravity-maze tuner values (2026-12-19):
# TILT_LIMIT_DEG=30 / sensitivity=1.5 (see motion.gd maze profile),
# MAX_ANGLE=1.3, MAX_SPEED=12, ROLL_RESIST=0.16, tilt_response=40,
# linear_damp=0.12, angular_damp=0.085, friction=1.2, bounce=0.4.
const MAX_ANGLE:=1.3
const MAX_SPEED:=12.0
const ROLL_RESIST:=0.16
const TILT_RESPONSE:=40.0
var tilt:=Vector2.ZERO
var requested_tilt:=Vector2.ZERO
var drive:=Vector3.ZERO
var grounded:=false
var impact_strength:=0.0
var impact_position:=Vector3.ZERO
var impact_wait:=0.0
var total_impacts:=0
var physics_ticks:=0
var rolling_speed:=0.0
var active:=false
var falling:=false

func configure(radius:float)->void:
	mass=0.82
	gravity_scale=1.0
	linear_damp=0.12
	angular_damp=0.085
	linear_damp_mode=RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode=RigidBody3D.DAMP_MODE_REPLACE
	continuous_cd=true
	contact_monitor=true
	max_contacts_reported=8
	can_sleep=false
	freeze=true
	var pm:=PhysicsMaterial.new()
	pm.friction=1.2;pm.bounce=0.4
	physics_material_override=pm
	var c:=CollisionShape3D.new()
	var sphere:=SphereShape3D.new();sphere.radius=radius;c.shape=sphere
	add_child(c)

func set_tilt(t:Vector2)->void:
	requested_tilt=t.limit_length(1.0) if t.is_finite() else Vector2.ZERO

func start_fall()->void:
	# Holes / board edges: stop driving forces so native gravity drops the ball.
	falling=true
	active=true
	freeze=false
	tilt=Vector2.ZERO
	requested_tilt=Vector2.ZERO
	sleeping=false

func set_running(value:bool)->void:
	active=value
	falling=false
	freeze=not value
	requested_tilt=Vector2.ZERO
	tilt=Vector2.ZERO
	drive=Vector3.ZERO
	impact_strength=0.0
	if value:sleeping=false

func _integrate_forces(state:PhysicsDirectBodyState3D)->void:
	if not active or falling:return
	var dt:=state.step
	physics_ticks+=1
	tilt=tilt.lerp(requested_tilt,1.0-exp(-TILT_RESPONSE*dt))
	var magnitude:=tilt.length()
	var angle:=MAX_ANGLE*magnitude
	var horizontal:=Vector2.ZERO
	if magnitude>0.0001:horizontal=tilt/magnitude*G*sin(angle)
	# The world's vertical gravity is replaced by its normal component;
	# default force integration still resolves all native contacts.
	drive=Vector3(horizontal.x,G*(1.0-cos(angle)),horizontal.y)
	var v:=state.linear_velocity
	var flat:=Vector2(v.x,v.z)
	rolling_speed=flat.length()
	grounded=false
	var strongest:=0.0
	var hit_at:=Vector3.ZERO
	for i in state.get_contact_count():
		var other:=state.get_contact_collider_object(i)
		if other is Node and other.is_in_group("maze_floor"):
			grounded=true
		if other is Node and other.is_in_group("maze_wall"):
			var impulse:=state.get_contact_impulse(i).length()/mass
			if impulse>strongest:
				strongest=impulse
				hit_at=state.get_contact_collider_position(i)
	# Wheel-like rolling resistance; no hard stop when a tilt is held.
	if grounded and rolling_speed>0.005:
		var resist:=minf(ROLL_RESIST,rolling_speed/maxf(0.001,dt))
		var f:=flat.normalized()*resist
		drive.x-=f.x;drive.z-=f.y
	# Apply acceleration as a force integrated by the engine.
	state.apply_central_force(drive*mass)
	if rolling_speed>MAX_SPEED:
		var cap:=flat.limit_length(MAX_SPEED)
		state.linear_velocity=Vector3(cap.x,v.y,cap.y)
	impact_wait=maxf(0,impact_wait-dt)
	if strongest>0.42 and impact_wait<=0:
		impact_strength=strongest
		impact_position=hit_at
		total_impacts+=1
		impact_wait=0.15

func take_impact()->Dictionary:
	if impact_strength<=0:return {}
	var result:={"strength":impact_strength,"position":impact_position}
	impact_strength=0.0
	return result
