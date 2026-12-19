extends Node3D
const Layout=preload("res://scripts/maze_layout.gd")
const Ball=preload("res://scripts/maze_ball.gd")
const WOOD=preload("res://assets/maze_wood.gdshader")
const STEEL=preload("res://assets/maze_steel.gdshader")
const SHADOW=preload("res://assets/maze_shadow.gdshader")
const BACKDROP=preload("res://assets/maze_backdrop.gdshader")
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
var backdrop:MeshInstance3D
var goal_sparkles:Array[Dictionary]=[]
var goal_pos:=Vector3.ZERO
var effects_enabled:=true
const CLEAR_DURATION:=0.85
# v4 hazards: holes and wall-less edges.
const FALL_DURATION:=0.9
var falling:=false
var fall_kind:=""
var fall_elapsed:=0.0
var hole_nodes:Array[Node3D]=[]
var zone_nodes:Array[Node3D]=[]

func setup(seed_value:int,q:String)->void:
	quality=q;rng.seed=seed_value+611
	layout=Layout.new();layout.setup(seed_value)
	build_board()
	build_markers()
	build_hazards()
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
	m.set_shader_parameter("detail_quality",1.0 if quality=="high" else 0.45 if quality=="medium" else 0.0)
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
				s.radial_segments=56 if quality=="high" else 28 if quality=="medium" else 20
				s.rings=28 if quality=="high" else 14 if quality=="medium" else 10
				meshes[key]=s
			"bead":
				var s:=SphereMesh.new()
				s.radius=0.5;s.height=1.0;s.radial_segments=8;s.rings=4;meshes[key]=s
			"cylinder":
				var c:=CylinderMesh.new()
				c.height=1.0;c.bottom_radius=0.5;c.top_radius=0.5;c.radial_segments=32 if quality=="high" else 20
				meshes[key]=c
			"cone":
				var cn:=CylinderMesh.new()
				cn.height=1.0;cn.bottom_radius=0.5;cn.top_radius=0.0;cn.radial_segments=24 if quality=="high" else 14
				meshes[key]=cn
			_:
				var b:=BoxMesh.new();b.size=Vector3.ONE;meshes[key]=b
	return meshes[key]

func shape(parent:Node3D,key:String,p:Vector3,size:Vector3,m:Material)->MeshInstance3D:
	var n:=MeshInstance3D.new()
	n.mesh=mesh(key);n.material_override=m;n.position=p;n.scale=size
	parent.add_child(n);return n

func ring(parent:Node3D,rad:float,thick:float,p:Vector3,m:Material)->MeshInstance3D:
	var t:=TorusMesh.new()
	t.inner_radius=rad-thick*0.5;t.outer_radius=rad+thick*0.5;t.rings=64 if quality=="high" else 32;t.ring_segments=8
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
	# Studio floor gradient behind the wooden board keeps the whole frame rich,
	# steady and high-contrast under the fixed orthographic camera.
	var bp:=PlaneMesh.new();bp.size=Vector2(46,54)
	var bmat:=ShaderMaterial.new();bmat.shader=BACKDROP
	var bd:=MeshInstance3D.new();bd.mesh=bp;bd.material_override=bmat;bd.position=Vector3(0,-0.82,-1.0)
	bd.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bd)
	backdrop=bd
	var floor_wood:=wood("floor",Color("#a87b49"),Color("#62401f"),1.30,0.68)
	var edge_wood:=wood("frame",Color("#4c321b"),Color("#22130c"),1.0,0.46)
	var walnut:=wood("walls",Color("#6b3f1c"),Color("#2a1408"),1.40,0.50)
	var copper:=material("frame_brass",Color("#dcb468"),0.24,0.72,0.16)
	var brass:=material("brass_inlay",Color("#e8c477"),0.18,0.86,0.20)
	var cap_finish:=material("walnut_caps",Color("#3f2a1a"),0.36,0.30,0.05)
	var base:=material("base",Color("#16242d"),0.7,0.08)
	shape(self,"box",Vector3(0,-0.49,0),Vector3(Layout.WIDTH+0.88,0.26,Layout.DEPTH+0.88),base)
	shape(self,"box",Vector3(0,-0.34,0),Vector3(Layout.WIDTH+0.74,0.25,Layout.DEPTH+0.74),edge_wood)
	shape(self,"box",Vector3(0,-0.12,0),Vector3(Layout.WIDTH+0.48,0.24,Layout.DEPTH+0.48),floor_wood)
	# Slim warm metallic frame outside the wall, never in the rolling path.
	for side in [-1,1]:
		shape(self,"box",Vector3(side*(Layout.WIDTH*0.5+0.28),-0.01,0),Vector3(0.09,0.055,Layout.DEPTH+0.6),copper)
		shape(self,"box",Vector3(0,-0.01,side*(Layout.DEPTH*0.5+0.28)),Vector3(Layout.WIDTH+0.6,0.055,0.09),copper)
	# Decorative inner glow line and brass corner medallions.
	var trim:=material("frame_inlay",Color("#e8c98d"),0.3,0.55,0.35)
	for side in [-1,1]:
		shape(self,"box",Vector3(side*(Layout.WIDTH*0.5+0.44),-0.006,0),Vector3(0.035,0.03,Layout.DEPTH+0.72),trim)
		shape(self,"box",Vector3(0,-0.006,side*(Layout.DEPTH*0.5+0.44)),Vector3(Layout.WIDTH+0.72,0.03,0.035),trim)
	for x in [-1,1]:
		for z in [-1,1]:
			var cp:=Vector3(x*(Layout.WIDTH*0.5+0.28),0.012,z*(Layout.DEPTH*0.5+0.28))
			shape(self,"cylinder",cp,Vector3(0.30,0.06,0.30),copper)
			shape(self,"sphere",cp+Vector3(0,0.04,0),Vector3(0.18,0.10,0.18),brass)
	# Thin brass inlay strips frame the whole board on the wood ledge.
	var ins:float=Layout.WIDTH*0.5+0.115
	var inz:float=Layout.DEPTH*0.5+0.115
	for side in [-1,1]:
		shape(self,"box",Vector3(side*ins,0.008,0),Vector3(0.052,0.022,Layout.DEPTH+0.20),brass)
		shape(self,"box",Vector3(0,0.008,side*inz),Vector3(Layout.WIDTH+0.20,0.022,0.052),brass)
		# Second hairline inlay just inside the first for a jewellery-like edge.
		shape(self,"box",Vector3(side*(ins-0.075),0.006,0),Vector3(0.018,0.014,Layout.DEPTH+0.10),copper)
		shape(self,"box",Vector3(0,0.006,side*(inz-0.075)),Vector3(Layout.WIDTH+0.10,0.014,0.018),copper)
	# Brass corner brackets with rivets anchor the four corners.
	for x in [-1,1]:
		for z in [-1,1]:
			var cx:float=x*ins
			var cz:float=z*inz
			shape(self,"box",Vector3(cx,0.022,cz-z*0.14),Vector3(0.11,0.036,0.34),brass)
			shape(self,"box",Vector3(cx-x*0.14,0.022,cz),Vector3(0.34,0.036,0.11),brass)
			for rv in [Vector3(cx-x*0.10,0.045,cz),Vector3(cx,0.045,cz-z*0.10),Vector3(cx-x*0.24,0.045,cz),Vector3(cx,0.045,cz-z*0.24)]:
				shape(self,"sphere",rv,Vector3(0.055,0.03,0.055),copper)
	floor_body=StaticBody3D.new();floor_body.add_to_group("maze_floor");add_child(floor_body)
	# v5 tuner values: floor friction 1.2. Godot adds both colliders' bounce,
	# so the ball carries bounce 0.4 (maze_ball.gd) and surfaces add 0 to reach
	# the tuned wall restitution of 0.4.
	var fpm:=PhysicsMaterial.new();fpm.friction=1.2;fpm.bounce=0.0;floor_body.physics_material_override=fpm
	collision(floor_body,Vector3(0,-0.12,0),Vector3(Layout.WIDTH+0.48,0.24,Layout.DEPTH+0.48))
	walls_body=StaticBody3D.new();walls_body.add_to_group("maze_wall");add_child(walls_body)
	var wpm:=PhysicsMaterial.new();wpm.friction=0.45;wpm.bounce=0.0;walls_body.physics_material_override=wpm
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
	goal_pos=goal
	var base:=material("mark_dark",Color("#334c46"),0.73,0.12)
	var start_mat:=material("start",Color("#69a7a4"),0.5,0.15)
	shape(self,"cylinder",start,Vector3(1.03,0.024,1.03),base)
	ring(self,0.48,0.065,start+Vector3(0,0.022,0),start_mat)
	goal_material=material("goal",Color("#1fe096"),0.22,0.28,0.62)
	shape(self,"cylinder",goal,Vector3(1.15,0.022,1.15),base)
	goal_ring=Node3D.new();goal_ring.position=goal+Vector3(0,0.025,0);add_child(goal_ring)
	ring(goal_ring,0.52,0.085,Vector3.ZERO,goal_material)
	ring(goal_ring,0.31,0.035,Vector3.ZERO,goal_material)
	shape(goal_ring,"cylinder",Vector3(0,0.005,0),Vector3(0.22,0.025,0.22),goal_material)
	# Emerald gem studs and a faceted centre jewel catch the studio light.
	var gem:=material("goal_gem",Color("#5cffbe"),0.15,0.35,0.95)
	for q in 4:
		var a:=TAU*float(q)/4.0
		shape(goal_ring,"sphere",Vector3(cos(a)*0.52,0.05,sin(a)*0.52),Vector3(0.13,0.11,0.13),gem)
		shape(goal_ring,"sphere",Vector3(cos(a)*0.31,0.025,sin(a)*0.31),Vector3(0.075,0.06,0.075),gem)
	shape(goal_ring,"sphere",Vector3(0,0.06,0),Vector3(0.15,0.10,0.15),gem)
	# Slow orbiting sparkles above the goal (fixed pool, no flashing).
	for q in 10:
		var node:=shape(self,"sphere",Vector3.ZERO,Vector3.ONE*0.05,gem)
		node.visible=quality!="low"
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		goal_sparkles.append({"node":node,"phase":TAU*float(q)/10.0,"radius":0.36+0.12*float(q%3)})
	# Soft static halo around the goal; the bright pulse ring animates only on clear.
	var halo_mat:=material("goal_halo",Color("#7cf0c2"),0.4,0.1,0.55)
	ring(self,0.74,0.045,goal+Vector3(0,0.02,0),halo_mat)
	ring(self,0.86,0.02,goal+Vector3(0,0.018,0),halo_mat)
	# Goal pulse ring animates only on a real clear.
	clear_ring=Node3D.new();clear_ring.position=goal+Vector3(0,0.035,0);add_child(clear_ring)
	ring(clear_ring,0.64,0.085,Vector3.ZERO,material("clear",Color("#e6f5b1"),0.4,0.1,1.3))
	clear_ring.visible=false

func build_hazards()->void:
	# v5: dark falling holes (offset holes + the widened-room centre hole) and
	# wall-less cliff zones. A cliff zone is NOT a red guardrail any more: the
	# floor ends at the boundary with a bright cut edge, a pitch-black abyss lies
	# beyond it, a yellow/black hazard band marks the floor and flat amber arrows
	# point outward into the drop. Static nodes, fixed count.
	var pit:=material("hole_pit",Color("#05080b"),0.98,0.0)
	var deep:=material("hole_deep",Color("#000000"),1.0,0.0)
	var rim:=material("hole_rim",Color("#ff6a1a"),0.35,0.12,0.42)
	var center_ring:=material("hole_center_ring",Color("#ffb020"),0.4,0.1,0.48)
	var abyss:=material("cliff_abyss",Color("#04070c"),0.98,0.0)
	var abyss_deep:=material("cliff_deep",Color("#000000"),1.0,0.0)
	var edge:=material("cliff_edge",Color("#ffe0a0"),0.35,0.1,0.95)
	var haz_a:=material("cliff_hazard_a",Color("#ffcf33"),0.5,0.05,0.5)
	var haz_b:=material("cliff_hazard_b",Color("#1a1d22"),0.8,0.05,0.0)
	var arrow:=material("cliff_arrow",Color("#ff9d1c"),0.4,0.1,0.85)
	for h in layout.holes:
		var hp:Vector3=h.pos
		var hr:float=h.radius
		var well:=shape(self,"cylinder",Vector3(hp.x,0.004,hp.z),Vector3(hr*2.0,0.008,hr*2.0),pit)
		well.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var shaft:=shape(self,"cylinder",Vector3(hp.x,0.006,hp.z),Vector3(hr*1.15,0.008,hr*1.15),deep)
		shaft.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var rg:=ring(self,hr+0.035,0.075,Vector3(hp.x,0.012,hp.z),rim)
		rg.name="HoleRim"
		hole_nodes.append(well)
		if bool(h.get("center",false)):
			# Widened-room centre hole: add an amber warning halo around the rim.
			var cr:=ring(self,hr+0.155,0.036,Vector3(hp.x,0.011,hp.z),center_ring)
			cr.name="HoleCenterRing"
	for z in layout.no_wall_zones:
		var zone:=Node3D.new()
		add_child(zone)
		var side:String=z.side
		var a:=int(z.from)
		var b:=int(z.to)
		if side in ["left","right"]:
			var out:=1.0 if side=="right" else -1.0
			var x:float=out*Layout.WIDTH*0.5
			var za:float=float(a)*Layout.CELL-Layout.DEPTH*0.5
			var zb:float=float(b+1)*Layout.CELL-Layout.DEPTH*0.5
			var zc:float=(za+zb)*0.5
			var zl:float=zb-za
			# Pitch-black abyss beyond the cut (covers the frame lip there).
			var slab:=shape(zone,"box",Vector3(x+out*0.78,0.014,zc),Vector3(1.7,0.03,zl+0.22),abyss)
			slab.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var core:=shape(zone,"box",Vector3(x+out*1.02,0.032,zc),Vector3(0.6,0.02,zl-0.08),abyss_deep)
			core.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# The floor is cut exactly at the boundary: a thin bright edge line.
			var el:=shape(zone,"box",Vector3(x,0.036,zc),Vector3(0.075,0.03,zl+0.08),edge)
			el.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# Yellow/black hazard band on the floor just inside the edge.
			var band_w:=0.32
			var n:=maxi(2,int(round(zl/0.17)))
			for k in n:
				var z0:float=lerpf(za,zb,float(k)/float(n))
				var z1:float=lerpf(za,zb,float(k+1)/float(n))
				var hb:=shape(zone,"box",Vector3(x-out*(band_w*0.5+0.04),0.03,(z0+z1)*0.5),Vector3(band_w,0.022,maxf(0.04,(z1-z0)*0.94)),haz_a if k%2==0 else haz_b)
				hb.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# Flat amber arrows pointing outward into the abyss (visible from above).
			var cnt:=3 if zl>2.2 else 2
			for k in cnt:
				var cz:float=lerpf(za+0.24,zb-0.24,(float(k)+0.5)/float(cnt)) if zl>0.7 else zc
				var sh:=shape(zone,"box",Vector3(x+out*0.30,0.048,cz),Vector3(0.30,0.028,0.085),arrow)
				sh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var hd:=shape(zone,"cone",Vector3(x+out*0.60,0.048,cz),Vector3(0.36,0.42,0.085),arrow)
				hd.rotation_degrees=Vector3(0,0,-out*90.0)
				hd.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			zone_nodes.append(zone)
		else:
			var outz:=1.0 if side=="bottom" else -1.0
			var zn:float=outz*Layout.DEPTH*0.5
			var xa:float=float(a)*Layout.CELL-Layout.WIDTH*0.5
			var xb:float=float(b+1)*Layout.CELL-Layout.WIDTH*0.5
			var xc:float=(xa+xb)*0.5
			var xl:float=xb-xa
			var slab2:=shape(zone,"box",Vector3(xc,0.014,zn+outz*0.78),Vector3(xl+0.22,0.03,1.7),abyss)
			slab2.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var core2:=shape(zone,"box",Vector3(xc,0.032,zn+outz*1.02),Vector3(xl-0.08,0.02,0.6),abyss_deep)
			core2.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var el2:=shape(zone,"box",Vector3(xc,0.036,zn),Vector3(xl+0.08,0.03,0.075),edge)
			el2.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var band_w2:=0.32
			var n2:=maxi(2,int(round(xl/0.17)))
			for k in n2:
				var x0:float=lerpf(xa,xb,float(k)/float(n2))
				var x1:float=lerpf(xa,xb,float(k+1)/float(n2))
				var hb2:=shape(zone,"box",Vector3((x0+x1)*0.5,0.03,zn-outz*(band_w2*0.5+0.04)),Vector3(maxf(0.04,(x1-x0)*0.94),0.022,band_w2),haz_a if k%2==0 else haz_b)
				hb2.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var cnt2:=3 if xl>2.2 else 2
			for k in cnt2:
				var cx:float=lerpf(xa+0.24,xb-0.24,(float(k)+0.5)/float(cnt2)) if xl>0.7 else xc
				var sh2:=shape(zone,"box",Vector3(cx,0.048,zn+outz*0.30),Vector3(0.085,0.028,0.30),arrow)
				sh2.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var hd2:=shape(zone,"cone",Vector3(cx,0.048,zn+outz*0.60),Vector3(0.36,0.42,0.085),arrow)
				hd2.rotation_degrees=Vector3(outz*90.0,0,0)
				hd2.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			zone_nodes.append(zone)

func in_hole(p:Vector3)->bool:
	for h in layout.holes:
		var hp:Vector3=h.pos
		if Vector2(p.x-hp.x,p.z-hp.z).length()<Layout.HOLE_TRIGGER:
			return true
	return false

func out_of_bounds(p:Vector3)->bool:
	return absf(p.x)>Layout.WIDTH*0.5+0.02 or absf(p.z)>Layout.DEPTH*0.5+0.02

func start_fall(kind_name:String)->void:
	if falling:return
	falling=true
	fall_kind=kind_name
	fall_elapsed=0.0
	ball.start_fall()
	floor_body.set_deferred("collision_layer",0)
	walls_body.set_deferred("collision_layer",0)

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
	if not effects_enabled:return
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
	shadow.position=Vector3(ball.position.x+0.06,0.006+minf(0.0,ball.position.y-0.32),ball.position.z+0.04)
	shadow.visible=ball.position.y>-0.05

func update_fx(dt:float)->void:
	if not effects_enabled:return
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
	if falling: fall_elapsed+=dt
	goal_material.emission_energy_multiplier=0.56+0.10*sin(motion_time*2.6)
	if materials.has("hole_rim"): materials.hole_rim.emission_energy_multiplier=0.42+0.20*sin(motion_time*5.2)
	if materials.has("hole_center_ring"): materials.hole_center_ring.emission_energy_multiplier=0.48+0.22*sin(motion_time*4.8+0.6)
	if materials.has("cliff_edge"): materials.cliff_edge.emission_energy_multiplier=0.95+0.20*sin(motion_time*4.4+1.2)
	if materials.has("cliff_arrow"): materials.cliff_arrow.emission_energy_multiplier=0.85+0.30*sin(motion_time*5.0+0.4)
	# Sparkles orbit and bob gently above the emerald goal.
	for sp in goal_sparkles:
		var node:Node3D=sp.node
		if not node.visible: continue
		var ang:float=float(sp.phase)+motion_time*0.9
		var rad:float=float(sp.radius)
		node.position=Vector3(goal_pos.x+cos(ang)*rad,0.30+0.14*sin(motion_time*1.7+ang*1.3),goal_pos.z+sin(ang)*rad)
		node.scale=Vector3.ONE*(0.045+0.015*sin(motion_time*2.1+ang*2.0))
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

# v7: Settings > Effects. OFF hides goal sparkles and impact beads.
func set_effects_enabled(on:bool)->void:
	effects_enabled=on
	for sp in goal_sparkles:
		if is_instance_valid(sp.node): sp.node.visible=on
	if not on:
		for q in beads:
			q.life=0.0
			if is_instance_valid(q.node): q.node.visible=false
