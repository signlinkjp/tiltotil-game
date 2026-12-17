extends Node3D
const Layout=preload("res://scripts/maze_layout.gd")
const Ball=preload("res://scripts/maze_ball.gd")
const WOOD=preload("res://assets/maze_wood.gdshader")
const STEEL=preload("res://assets/maze_steel.gdshader")
const SHADOW=preload("res://assets/maze_shadow.gdshader")
var layout:Layout
var ball:Ball
var floor_body:StaticBody3D
var walls_body:StaticBody3D
var wall_multimesh:MultiMeshInstance3D
var cap_multimesh:MultiMeshInstance3D
var goal_ring:Node3D
var goal_material:StandardMaterial3D
var clear_ring:Node3D
var shadow:MeshInstance3D
var beads:Array[Dictionary]=[]
var quality:String
var meshes:={}
var materials:={}
var rng:=RandomNumberGenerator.new()
var active:=false
var motion_time:=0.0
var clear_elapsed:=0.0
var clearing:=false
var pose_updates:=0
var impact_bursts:=0
var last_hit_strength:=0.0
var ball_mesh:MeshInstance3D
const CLEAR_DURATION:=0.85

func setup(seed_value:int,q:String)->void:
	quality=q;rng.seed=seed_value+611
	layout=Layout.new();layout.setup(seed_value)
	build_board()
	build_markers()
	build_ball()
	build_fx()

func material(key:String,col:Color,rough:=0.68,metal:=0.0,emission:=0.0)->StandardMaterial3D:
	if not materials.has(key):
		var m:=StandardMaterial3D.new()
		m.albedo_color=col;m.roughness=rough;m.metallic=metal
		if emission>0:
			m.emission_enabled=true;m.emission=col;m.emission_energy_multiplier=emission
		materials[key]=m
	return materials[key]

func wood(key:String,light:Color,dark:Color,grain:float,polish:float)->ShaderMaterial:
	var m:=ShaderMaterial.new()
	m.shader=WOOD
	m.set_shader_parameter("wood_light",light)
	m.set_shader_parameter("wood_dark",dark)
	m.set_shader_parameter("grain_scale",grain)
	m.set_shader_parameter("polish",polish)
	materials[key]=m
	return m

func mesh(key:String)->Mesh:
	if not meshes.has(key):
		match key:
			"sphere":
				var s:=SphereMesh.new()
				s.radius=0.5;s.height=1.0
				s.radial_segments=40 if quality=="high" else 28 if quality=="medium" else 20
				s.rings=20 if quality=="high" else 14 if quality=="medium" else 10
				meshes[key]=s
			"bead":
				var s:=SphereMesh.new()
				s.radius=0.5;s.height=1.0;s.radial_segments=8;s.rings=4;meshes[key]=s
			"cylinder":
				var c:=CylinderMesh.new()
				c.height=1.0;c.bottom_radius=0.5;c.top_radius=0.5;c.radial_segments=32 if quality=="high" else 20
				meshes[key]=c
			_:
				var b:=BoxMesh.new();b.size=Vector3.ONE;meshes[key]=b
	return meshes[key]

func shape(parent:Node3D,key:String,p:Vector3,size:Vector3,m:Material)->MeshInstance3D:
	var n:=MeshInstance3D.new()
	n.mesh=mesh(key);n.material_override=m;n.position=p;n.scale=size
	parent.add_child(n);return n

func ring(parent:Node3D,rad:float,thick:float,p:Vector3,m:Material)->MeshInstance3D:
	var t:=TorusMesh.new()
	t.inner_radius=rad-thick*0.5;t.outer_radius=rad+thick*0.5;t.rings=48 if quality=="high" else 32;t.ring_segments=8
	var n:=MeshInstance3D.new();n.mesh=t;n.material_override=m;n.position=p;n.scale.y=0.34
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;parent.add_child(n);return n

func collision(parent:StaticBody3D,p:Vector3,size:Vector3)->void:
	var c:=CollisionShape3D.new();var b:=BoxShape3D.new()
	b.size=size;c.shape=b;c.position=p;parent.add_child(c)

func multi_wall(m:Material,cap:bool)->MultiMeshInstance3D:
	var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=mesh("box");mm.instance_count=layout.wall_runs.size()
	for i in layout.wall_runs.size():
		var d:=layout.wall_runs[i]
		var p:Vector3=d.p
		var sz:Vector3=d.size
		if cap:
			p.y=Layout.HEIGHT+0.017
			sz=Vector3(sz.x+0.025,0.04,sz.z+0.025)
		mm.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(sz),p))
	var n:=MultiMeshInstance3D.new()
	n.multimesh=mm;n.material_override=m;add_child(n)
	return n

func build_board()->void:
	var floor_wood:=wood("floor",Color("#b6a180"),Color("#987c59"),1.4,0.76)
	var edge_wood:=wood("frame",Color("#553d29"),Color("#281a14"),1.0,0.5)
	var walnut:=wood("walls",Color("#76502c"),Color("#422819"),1.4,0.58)
	var copper:=material("frame_brass",Color("#ad8b57"),0.38,0.52)
	var cap_finish:=material("walnut_caps",Color("#49382c"),0.48,0.14)
	var base:=material("base",Color("#202e34"),0.74,0.05)
	shape(self,"box",Vector3(0,-0.49,0),Vector3(Layout.WIDTH+0.88,0.26,Layout.DEPTH+0.88),base)
	shape(self,"box",Vector3(0,-0.34,0),Vector3(Layout.WIDTH+0.74,0.25,Layout.DEPTH+0.74),edge_wood)
	shape(self,"box",Vector3(0,-0.12,0),Vector3(Layout.WIDTH+0.48,0.24,Layout.DEPTH+0.48),floor_wood)
	# Slim warm metallic frame outside the wall, never in the rolling path.
	for side in [-1,1]:
		shape(self,"box",Vector3(side*(Layout.WIDTH*0.5+0.28),-0.01,0),Vector3(0.07,0.045,Layout.DEPTH+0.55),copper)
		shape(self,"box",Vector3(0,-0.01,side*(Layout.DEPTH*0.5+0.28)),Vector3(Layout.WIDTH+0.55,0.045,0.07),copper)
	floor_body=StaticBody3D.new();floor_body.add_to_group("maze_floor");add_child(floor_body)
	var fpm:=PhysicsMaterial.new();fpm.friction=0.82;fpm.bounce=0.03;floor_body.physics_material_override=fpm
	collision(floor_body,Vector3(0,-0.12,0),Vector3(Layout.WIDTH+0.48,0.24,Layout.DEPTH+0.48))
	walls_body=StaticBody3D.new();walls_body.add_to_group("maze_wall");add_child(walls_body)
	var wpm:=PhysicsMaterial.new();wpm.friction=0.45;wpm.bounce=0.18;walls_body.physics_material_override=wpm
	for d in layout.wall_runs:collision(walls_body,d.p,d.size)
	wall_multimesh=multi_wall(walnut,false)
	cap_multimesh=multi_wall(cap_finish,true)
	# Four recessed frame fasteners (no physics bodies).
	var steel:=material("screws",Color("#aaabb1"),0.34,0.78)
	var groove:=material("groove",Color("#4a4540"),0.85)
	for x in [-1,1]:
		for z in [-1,1]:
			var p:=Vector3(x*(Layout.WIDTH*0.5+0.27),-0.015,z*(Layout.DEPTH*0.5+0.27))
			shape(self,"cylinder",p,Vector3(0.12,0.04,0.12),steel)
			shape(self,"box",p+Vector3(0,0.022,0),Vector3(0.085,0.008,0.018),groove).rotation.y=0.55

func build_markers()->void:
	var start:=layout.center(Layout.START);start.y=0.012
	var goal:=layout.center(Layout.GOAL);goal.y=0.012
	var base:=material("mark_dark",Color("#334c46"),0.73,0.12)
	var start_mat:=material("start",Color("#69a7a4"),0.5,0.15)
	shape(self,"cylinder",start,Vector3(1.03,0.024,1.03),base)
	ring(self,0.48,0.065,start+Vector3(0,0.022,0),start_mat)
	goal_material=material("goal",Color("#72e5bd"),0.28,0.25,0.65)
	shape(self,"cylinder",goal,Vector3(1.15,0.022,1.15),base)
	goal_ring=Node3D.new();goal_ring.position=goal+Vector3(0,0.025,0);add_child(goal_ring)
	ring(goal_ring,0.55,0.085,Vector3.ZERO,goal_material)
	ring(goal_ring,0.31,0.035,Vector3.ZERO,goal_material)
	shape(goal_ring,"cylinder",Vector3(0,0.005,0),Vector3(0.22,0.025,0.22),goal_material)
	# Goal pulse ring animates only on a real clear.
	clear_ring=Node3D.new();clear_ring.position=goal+Vector3(0,0.035,0);add_child(clear_ring)
	ring(clear_ring,0.64,0.085,Vector3.ZERO,material("clear",Color("#e6f5b1"),0.4,0.1,1.3))
	clear_ring.visible=false

func build_ball()->void:
	ball=Ball.new()
	add_child(ball);ball.position=layout.center(Layout.START);ball.configure(Layout.RADIUS)
	var steel:=ShaderMaterial.new();steel.shader=STEEL
	ball_mesh=shape(ball,"sphere",Vector3.ZERO,Vector3.ONE*(2.0*Layout.RADIUS),steel)
	# A fixed soft contact shadow gives Low quality a readable sphere.
	var p:=PlaneMesh.new();p.size=Vector2(0.78,0.78)
	var sm:=ShaderMaterial.new();sm.shader=SHADOW
	shadow=MeshInstance3D.new();shadow.mesh=p;shadow.material_override=sm;shadow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(shadow)
	update_shadow()

func build_fx()->void:
	var n:=24 if quality=="high" else 16 if quality=="medium" else 10
	var gold:=material("fxgold",Color("#f8cf84"),0.35,0.12,0.8)
	var mint:=material("fxmint",Color("#99f3d5"),0.45,0.1,0.8)
	for i in n:
		var node:=shape(self,"bead",Vector3.ZERO,Vector3.ONE*0.045,gold if i%2==0 else mint)
		node.visible=false;node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beads.append({"node":node,"life":0.0,"p":Vector3.ZERO,"v":Vector3.ZERO,"size":0.06})

func spawn(at:Vector3,n:int,strength:float,is_clear:bool)->void:
	var made:=0
	for q in beads:
		if made>=n:break
		if float(q.life)>0:continue
		var a:=rng.randf_range(0,TAU)
		q.p=at
		q.v=Vector3(cos(a)*strength,rng.randf_range(0.7,1.6)*strength,sin(a)*strength)
		q.life=rng.randf_range(0.42,0.72) if is_clear else rng.randf_range(0.22,0.40)
		q.size=rng.randf_range(0.055,0.10)*(1.55 if is_clear else 1)
		made+=1

func impact(at:Vector3,strength:float)->void:
	last_hit_strength=strength
	if strength>=0.85:
		impact_bursts+=1
		spawn(Vector3(at.x,clampf(at.y,0.12,0.7),at.z),8 if quality=="high" else 4,clampf(strength*0.65,0.6,2.4),false)

func update_shadow()->void:
	shadow.position=Vector3(ball.position.x+0.06,0.006,ball.position.z+0.04)

func update_fx(dt:float)->void:
	for q in beads:
		q.life=maxf(0,float(q.life)-dt)
		q.node.visible=float(q.life)>0
		if q.node.visible:
			q.v=Vector3(q.v)+Vector3(0,-5.2*dt,0)
			q.p=Vector3(q.p)+Vector3(q.v)*dt
			q.node.position=q.p
			q.node.scale=Vector3.ONE*float(q.size)*clampf(float(q.life)/0.20,0.1,1)

func update(dt:float)->void:
	if not active:return
	motion_time+=dt
	pose_updates+=1
	update_shadow()
	goal_material.emission_energy_multiplier=0.60+0.16*sin(motion_time*3.2)
	update_fx(dt)

func start_clear()->void:
	if clearing:return
	clearing=true;clear_elapsed=0.0
	for q in beads:q.life=0.0
	clear_ring.visible=true
	spawn(layout.center(Layout.GOAL)+Vector3(0,0.1,0),beads.size(),2.5,true)

func animate_clear(dt:float)->void:
	if not clearing:return
	clear_elapsed=minf(CLEAR_DURATION,clear_elapsed+dt)
	var f:=clear_elapsed/CLEAR_DURATION
	var s:=1.0+f*1.8
	clear_ring.scale=Vector3(s,1,s)
	clear_ring.visible=f<0.98
	goal_material.emission_energy_multiplier=1.30-0.48*f
	update_shadow()
	update_fx(dt)

func set_active(value:bool)->void:
	active=value
	ball.set_running(value)
