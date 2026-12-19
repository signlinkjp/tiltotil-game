extends Node3D
const Sim=preload("res://scripts/flight_sim.gd")
const Premium=preload("res://scripts/premium_material.gd")
const CANYON=preload("res://assets/canyon_flight.gdshader")
const DROPZONE=preload("res://assets/dropzone_flight.gdshader")
const NEBULA=preload("res://assets/nebula_flight.gdshader")
const PLANET=preload("res://assets/planet_flight.gdshader")
var kind:String
var quality:String
var rng:=RandomNumberGenerator.new()
var segments:=16
var meshes:={}
var mats:={}
var rig:Node3D
var wings:Array[Node3D]=[]
var tips:Array[Node3D]=[]
var tail:Node3D
var arms:Array[Node3D]=[]
var legs:Array[Node3D]=[]
var canopy:Node3D
var ropes:Array[MeshInstance3D]=[]
var engines:Array[Node3D]=[]
var terrain:MeshInstance3D
var terrain_mat:ShaderMaterial
var landing:Node3D
var markers:Array[Node3D]=[]
var forests:Array[Node3D]=[]
var clouds:Array[Dictionary]=[]
var buildings:Array[Dictionary]=[]
var particles:Array[Dictionary]=[]
var starfield:MultiMeshInstance3D
var planet_ring:MeshInstance3D
var planet:MeshInstance3D
var moon:MeshInstance3D
var backdrop:MeshInstance3D
var active:=true
var crashed:=false
var crash_clock:=0.0
var pose_updates:=0
var surface_updates:=0
var fx_clock:=0.0
var ref_y:=0.0
var effects_enabled:=true

func setup(s:Sim,q:String,seed_value:int)->void:
	kind=s.kind;quality=q;rng.seed=seed_value
	segments=40 if q=="high" else 24 if q=="medium" else 16
	rig=group(self)
	match kind:
		"bird":build_bird();build_canyon()
		"space":build_ship();build_space()
		"sky":build_diver();build_dropzone(s)
	build_markers()
	build_effects()
	update(s,0)

func group(parent:Node3D,p:=Vector3.ZERO)->Node3D:
	var n:=Node3D.new();parent.add_child(n);n.position=p;return n

func glow(key:String,col:Color,energy:float,rough:=0.5,metal:=0.0)->StandardMaterial3D:
	var m:=mat(key,col,rough,metal)
	m.emission_enabled=true
	m.emission=col
	m.emission_energy_multiplier=energy
	return m

func sun_orb(at:Vector3,radius:float,col:=Color("#ffe9a8"))->void:
	var sun:=shape(self,"sphere",at,Vector3.ONE*radius,glow("sun_orb",col,1.5))
	sun.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in 2:
		var halo:=shape(self,"sphere",at,Vector3.ONE*radius*(1.45+0.4*k),glow("sun_halo",col,0.16))
		halo.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func puff_clouds(level:float,depth:float,spread:float,count:int,scale_factor:float)->void:
	var m:=mat("cloud_soft",Color("#f7fbff"),0.96,0.0,0.25)
	for i in count:
		var c:=cloud(self)
		c.scale=Vector3.ONE*scale_factor*rng.randf_range(0.8,1.35)
		c.position=Vector3(rng.randf_range(-spread,spread),level+rng.randf_range(-3.0,4.0),depth-rng.randf_range(0.0,55.0))
		clouds.append({"node":c,"x":c.position.x,"y":c.position.y,"z":c.position.z})

func mat(key:String,col:Color,rough:=0.7,metal:=0.0,emission:=0.0)->StandardMaterial3D:
	if not mats.has(key):
		var m:=StandardMaterial3D.new()
		m.albedo_color=col;m.roughness=rough;m.metallic=metal
		if emission>0:
			m.emission_enabled=true;m.emission=col;m.emission_energy_multiplier=emission
		mats[key]=m
	return mats[key]

func mesh(key:String)->Mesh:
	if not meshes.has(key):
		match key:
			"sphere":
				var m:=SphereMesh.new();m.radius=0.5;m.height=1.0;m.radial_segments=segments;m.rings=maxi(6,segments/2);meshes[key]=m
			"cone","cylinder","pine":
				var m:=CylinderMesh.new();m.height=1.0;m.bottom_radius=0.5;m.top_radius=0.5 if key=="cylinder" else 0.06 if key=="pine" else 0.0;m.radial_segments=8 if key=="pine" else segments;meshes[key]=m
			"rock":
				meshes[key]=rock_mesh()
			"wing":
				meshes[key]=wing_mesh()
			_:
				var m:=BoxMesh.new();m.size=Vector3.ONE;meshes[key]=m
	return meshes[key]

func shape(parent:Node3D,key:String,p:Vector3,sz:Vector3,m:Material,rot:=Vector3.ZERO)->MeshInstance3D:
	var node:=MeshInstance3D.new();node.mesh=mesh(key);node.material_override=m;node.position=p;node.scale=sz;node.rotation_degrees=rot;parent.add_child(node);return node

func mesh_node(parent:Node3D,msh:Mesh,material:Material,p:=Vector3.ZERO)->MeshInstance3D:
	var n:=MeshInstance3D.new();n.mesh=msh;n.material_override=material;n.position=p;parent.add_child(n);return n

func rock_point(lat:float,lon:float)->Vector3:
	var p:=Vector3(sin(lat)*cos(lon),cos(lat),sin(lat)*sin(lon))
	var k:=0.86+0.10*sin(p.x*9.0+p.y*5.0)*cos(p.z*8.0)+0.12*sin(p.x*6.0-p.z*7.0)+0.08*cos(p.y*11.0+p.z*3.0)
	return p*k*0.5

func rock_mesh()->ArrayMesh:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n:=18 if quality=="high" else 10
	for i in n:
		for j in n*2:
			var a:=rock_point(PI*i/n,TAU*j/(n*2))
			var b:=rock_point(PI*(i+1)/n,TAU*j/(n*2))
			var c:=rock_point(PI*(i+1)/n,TAU*(j+1)/(n*2))
			var d:=rock_point(PI*i/n,TAU*(j+1)/(n*2))
			for p in [a,c,b,a,d,c]:
				st.add_vertex(p)
	st.generate_normals();return st.commit()

func wing_mesh()->ArrayMesh:
	# Original swept, tapered hard-surface panel with thickness.
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var points:=[Vector3(0,0.06,-0.8),Vector3(1.7,0.04,0.30),Vector3(1.85,0.02,1.0),Vector3(0,0.06,0.75),Vector3(0,-0.06,-0.8),Vector3(1.7,-0.04,0.30),Vector3(1.85,-0.02,1.0),Vector3(0,-0.06,0.75)]
	for i in [0,1,2,0,2,3,4,6,5,4,7,6,0,4,5,0,5,1,1,5,6,1,6,2,2,6,7,2,7,3,3,7,4,3,4,0]:st.add_vertex(points[i])
	st.generate_normals();return st.commit()

func torus(parent:Node3D,r:float,m:Material,vertical:bool)->MeshInstance3D:
	var key:="ring"+str(r)
	if not meshes.has(key):
		var t:=TorusMesh.new();t.inner_radius=r-0.22;t.outer_radius=r+0.22;t.rings=64 if quality=="high" else 32;t.ring_segments=10 if quality=="high" else 8;meshes[key]=t
	var node:=mesh_node(parent,meshes[key],m)
	if vertical:node.rotation_degrees.x=90
	return node

func build_bird()->void:
	var brown:=mat("bird_back",Color("#765034"),0.88)
	var mid:=mat("bird_wing",Color("#a97b48"),0.9)
	var dark:=mat("bird_feather",Color("#47382f"),0.86)
	var light:=mat("bird_breast",Color("#d6ba80"),0.9)
	var cream:=mat("bird_head",Color("#e1cba3"),0.87)
	var beak:=mat("bird_beak",Color("#dba346"),0.58)
	var eye:=mat("bird_eye",Color("#171b22"),0.3)
	shape(rig,"sphere",Vector3(0,0.02,0),Vector3(0.73,0.62,1.7),brown)
	shape(rig,"sphere",Vector3(0,-0.16,-0.08),Vector3(0.61,0.36,1.36),light)
	shape(rig,"sphere",Vector3(0,0.19,-0.78),Vector3(0.51,0.48,0.68),cream)
	shape(rig,"cone",Vector3(0,0.10,-1.20),Vector3(0.20,0.46,0.19),beak,Vector3(-90,0,0))
	# Feather crest and a lighter cheek patch frame the face.
	shape(rig,"sphere",Vector3(0,0.36,-0.78),Vector3(0.20,0.09,0.30),mid)
	shape(rig,"sphere",Vector3(0,0.20,-1.02),Vector3(0.13,0.10,0.16),light)
	shape(rig,"sphere",Vector3(0,0.02,-1.40),Vector3(0.11,0.10,0.12),mat("beak_tip",Color("#b97c2c"),0.5))
	for side in [-1,1]:
		shape(rig,"sphere",Vector3(side*0.23,0.28,-0.93),Vector3(0.105,0.105,0.105),eye)
		shape(rig,"sphere",Vector3(side*0.245,0.305,-0.975),Vector3(0.032,0.032,0.03),mat("eye_shine",Color("#f4fbff"),0.2))
		shape(rig,"sphere",Vector3(side*0.21,0.335,-0.88),Vector3(0.16,0.04,0.22),dark,Vector3(0,0,side*-14))
		var w:=group(rig,Vector3(side*0.29,0.08,-0.14))
		shape(w,"sphere",Vector3(side*0.64,0,-0.02),Vector3(1.55,0.20,0.72),brown)
		shape(w,"sphere",Vector3(side*0.61,0.02,0.04),Vector3(1.33,0.19,0.62),mid)
		# Rounded wing shoulder and a cream covert band add layered feather depth.
		shape(w,"sphere",Vector3(side*0.16,0.03,-0.04),Vector3(0.52,0.28,0.66),mid)
		shape(w,"sphere",Vector3(side*0.60,0.085,0.24),Vector3(0.42,0.075,0.48),cream)
		shape(w,"sphere",Vector3(side*(0.94)-side*0.29,0.095,0.06),Vector3(0.70,0.07,0.52),brown)
		for i in 5:
			var dx:float=side*(0.24+i*0.23)
			shape(w,"sphere",Vector3(dx,-0.015,0.36+i*0.028),Vector3(0.24,0.10,0.82),dark,Vector3(0,side*16,0))
			shape(w,"sphere",Vector3(dx,0.055,0.25),Vector3(0.22,0.09,0.42),mid)
		for i in 4:
			shape(w,"sphere",Vector3(side*(0.36+i*0.24),0.075,0.10+i*0.02),Vector3(0.21,0.085,0.34),light)
		var tip:=group(w,Vector3(side*1.30,0,0.08))
		shape(tip,"sphere",Vector3(side*0.41,0,0.0),Vector3(1.0,0.12,0.54),brown)
		for i in 6:
			var a:=float(i)/5.0
			shape(tip,"sphere",Vector3(side*(0.15+a*0.61),0.0,0.32-a*0.12),Vector3(0.19,0.075,0.80-a*0.13),dark,Vector3(0,side*(21+24*a),0))
		wings.append(w);tips.append(tip)
	tail=group(rig,Vector3(0,0.02,0.7))
	shape(tail,"sphere",Vector3(0,0.03,0.12),Vector3(0.42,0.16,0.46),mid)
	for i in 5:
		var k:=float(i-2)
		shape(tail,"sphere",Vector3(k*0.13,0,0.33),Vector3(0.20,0.09,0.86),dark,Vector3(0,k*9,0))
		shape(tail,"sphere",Vector3(k*0.13,0.02,0.48),Vector3(0.16,0.075,0.54),light,Vector3(0,k*9,0))
	for side in [-1,1]:
		shape(rig,"sphere",Vector3(side*0.15,-0.30,0.33),Vector3(0.13,0.16,0.34),beak)
		shape(rig,"sphere",Vector3(side*0.15,-0.36,0.20),Vector3(0.10,0.08,0.24),beak)
		shape(rig,"sphere",Vector3(side*0.15,-0.36,0.43),Vector3(0.10,0.08,0.24),beak)

func tree(parent:Node3D)->Node3D:
	var g:=group(parent)
	shape(g,"cylinder",Vector3(0,0.8,0),Vector3(0.24,1.6,0.24),mat("trunk",Color("#6f4c30")))
	for j in 2:
		shape(g,"pine",Vector3(0,1.6+j*0.85,0),Vector3(1.8-j*0.45,2.0-j*0.2,1.8-j*0.45),mat("canopy_tree"+str(j),Color("#32673a") if j==0 else Color("#4e8040")))
	return g

func cloud(parent:Node3D)->Node3D:
	var n:=group(parent)
	var white:=mat("cloud",Color("#e0edf2"),1.0,0,0.08)
	for i in 5:
		var p:=Vector3(i*1.8-3.6,rng.randf_range(-0.35,0.8),rng.randf_range(-0.8,0.8))
		var piece:=shape(n,"sphere",p,Vector3(rng.randf_range(4.5,6.0),rng.randf_range(1.6,2.6),rng.randf_range(3.2,4.2)),white)
		piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n

func build_canyon()->void:
	var m:=PlaneMesh.new();m.size=Vector2(112,300);m.subdivide_width=112 if quality=="high" else 64 if quality=="medium" else 48;m.subdivide_depth=152 if quality=="high" else 88 if quality=="medium" else 64
	terrain_mat=ShaderMaterial.new();terrain_mat.shader=CANYON
	terrain_mat.set_shader_parameter("detail_quality",1.0 if quality=="high" else 0.45 if quality=="medium" else 0.0)
	terrain=mesh_node(self,m,terrain_mat,Vector3(0,0,-125))
	terrain.custom_aabb=AABB(Vector3(-56,-70,-150),Vector3(112,140,300))
	var n:=36 if quality=="high" else 24 if quality=="medium" else 16
	for i in n:
		var t:=tree(self);t.scale=Vector3.ONE*(0.8+float(i%5)*0.17);forests.append(t)
	for i in 7:
		var c:=cloud(self);c.scale=Vector3(2.3,2.0,2.3)
		clouds.append({"node":c,"x":rng.randf_range(-56,56),"y":rng.randf_range(50,65),"z":float(i)*40.0})
	sun_orb(Vector3(-48,46,-150),8.5)

func build_ship()->void:
	var body:=mat("hull",Color("#d0dbe3"),0.32,0.58)
	var edge:=mat("edge",Color("#244968"),0.40,0.42)
	var panel:=mat("panel",Color("#6b91a7"),0.42,0.35)
	var accent:=mat("accent",Color("#e9a345"),0.39,0.38)
	var cockpit:=mat("cockpit",Color("#225d76"),0.19,0.55,0.12)
	var glow:=mat("engineglow",Color("#64dfff"),0.25,0.05,1.75)
	shape(rig,"sphere",Vector3(0,0,0),Vector3(1.05,0.66,2.8),body)
	shape(rig,"cone",Vector3(0,0,-1.52),Vector3(0.82,1.4,0.50),body,Vector3(-90,0,0))
	shape(rig,"sphere",Vector3(0,0.33,-0.40),Vector3(0.66,0.43,1.14),cockpit)
	shape(rig,"sphere",Vector3(0,0.19,-0.42),Vector3(0.78,0.25,1.4),edge)
	# Canopy frame, dorsal racing stripe, nose cap and tail thruster.
	shape(rig,"sphere",Vector3(0,0.415,-0.40),Vector3(0.10,0.10,1.02),panel)
	shape(rig,"box",Vector3(0,0.30,0.42),Vector3(0.13,0.055,1.45),accent)
	shape(rig,"sphere",Vector3(0,0.12,-1.72),Vector3(0.30,0.22,0.42),accent)
	shape(rig,"cylinder",Vector3(0,0.10,1.86),Vector3(0.30,0.22,0.30),edge,Vector3(90,0,0))
	shape(rig,"cylinder",Vector3(0.18,0.42,0.28),Vector3(0.03,0.60,0.03),panel,Vector3(0,0,-16))
	shape(rig,"sphere",Vector3(0.23,0.70,0.28),Vector3(0.08,0.08,0.08),glow("beacon",Color("#ff9e78"),1.5))
	for side in [-1,1]:
		var g:=group(rig,Vector3(side*0.38,0,0.12))
		g.scale.x=side
		shape(g,"wing",Vector3.ZERO,Vector3(1,1,1),body)
		shape(g,"wing",Vector3(0.20,0.075,0.0),Vector3(0.78,0.15,0.78),panel)
		shape(g,"sphere",Vector3(0.70,0.03,0.43),Vector3(0.68,0.59,1.62),edge)
		shape(g,"cylinder",Vector3(0.7,0,1.04),Vector3(0.54,0.40,0.54),panel,Vector3(90,0,0))
		shape(g,"cylinder",Vector3(0.7,0,1.26),Vector3(0.39,0.07,0.39),glow,Vector3(90,0,0))
		var ex:=group(g,Vector3(0.7,0,1.43))
		shape(ex,"cone",Vector3.ZERO,Vector3(0.36,0.55,0.36),glow,Vector3(90,0,0))
		engines.append(ex)
		shape(g,"wing",Vector3(0.2,0.35,0.44),Vector3(0.52,0.8,0.50),edge,Vector3(0,0,65))
		shape(g,"box",Vector3(1.50,0.075,0.63),Vector3(0.13,0.10,0.59),accent)
		if quality!="low":
			# Intake vents and wingtip pods keep the silhouette rich in every tier.
			var vent:=mat("vent",Color("#1d2a36"),0.42,0.4)
			shape(g,"box",Vector3(1.18,0.085,0.42),Vector3(0.44,0.04,0.06),vent)
			shape(g,"box",Vector3(1.18,0.085,0.56),Vector3(0.34,0.04,0.06),vent)
			shape(g,"sphere",Vector3(1.62,0.075,0.76),Vector3(0.22,0.16,0.66),edge)
			shape(g,"sphere",Vector3(1.70,0.075,0.95),Vector3(0.10,0.10,0.18),nav_dot(side))
		if quality=="high":
			var seam:=mat("hull_seam",Color("#283b49"),0.44,0.40)
			var nav:=mat("nav"+str(side),Color("#ff9e78") if side<0 else Color("#8df5de"),0.24,0.10,1.7)
			shape(g,"box",Vector3(0.86,0.115,0.22),Vector3(0.64,0.025,0.035),seam)
			shape(g,"box",Vector3(1.31,0.11,0.56),Vector3(0.03,0.025,0.64),seam)
			shape(g,"sphere",Vector3(1.75,0.07,0.86),Vector3.ONE*0.12,nav)
			shape(g,"cylinder",Vector3(0.7,0,1.15),Vector3(0.61,0.055,0.61),body,Vector3(90,0,0))

func nav_dot(side:int)->StandardMaterial3D:
	return mat("nav_dot"+str(side),Color("#ff9e78") if side<0 else Color("#8df5de"),0.24,0.10,1.7)

func build_space()->void:
	var quad:=QuadMesh.new();quad.size=Vector2(1800,1300)
	var neb:=ShaderMaterial.new();neb.shader=NEBULA;neb.set_shader_parameter("detail_quality",1.0 if quality=="high" else 0.45 if quality=="medium" else 0.0)
	backdrop=mesh_node(self,quad,neb,Vector3(0,0,-320))
	var pa:=ShaderMaterial.new();pa.shader=PLANET;pa.set_shader_parameter("detail_quality",1.0 if quality=="high" else 0.45 if quality=="medium" else 0.0)
	planet=shape(self,"sphere",Vector3(-63,33,-200),Vector3.ONE*70,pa)
	var atmo:=StandardMaterial3D.new()
	atmo.albedo_color=Color(0.35,0.74,1.0,0.20)
	atmo.emission_enabled=true
	atmo.emission=Color(0.30,0.68,1.0)
	atmo.emission_energy_multiplier=0.9
	atmo.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	atmo.cull_mode=BaseMaterial3D.CULL_FRONT
	atmo.roughness=0.9
	atmo.disable_receive_shadows=true
	var halo:=shape(self,"sphere",Vector3(-63,33,-200),Vector3.ONE*77.0,atmo)
	halo.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	moon=shape(self,"rock",Vector3(73,-22,-170),Vector3.ONE*24,mat("moon",Color("#b8c4cc"),0.95))
	sun_orb(Vector3(92,-64,-290),5.5,Color("#ffe9b8"))
	# Distant second planet adds depth to the backdrop.
	var far_planet:=shape(self,"sphere",Vector3(40,60,-280),Vector3.ONE*18,glow("far_planet",Color("#7f6ad8"),0.55,0.9))
	far_planet.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var band:=TorusMesh.new();band.inner_radius=39.0;band.outer_radius=49.0;band.rings=64;band.ring_segments=10
	planet_ring=mesh_node(self,band,glow("planet_ring",Color("#d9c9a4"),0.35,0.9,0.1))
	planet_ring.position=planet.position;planet_ring.rotation_degrees=Vector3(12,0,-18);planet_ring.scale=Vector3(1,0.045,1)
	# Thin outer gold band and dusty inner ring give the planet layered depth.
	for spec in [[43.6,45.6,Color("#ffe4a8"),0.55,0.95],[32.0,33.4,Color("#bca87e"),0.30,0.8]]:
		var rt:=TorusMesh.new()
		rt.inner_radius=float(spec[0]);rt.outer_radius=float(spec[1]);rt.rings=96;rt.ring_segments=8
		var rn:=mesh_node(self,rt,glow("ringband"+str(spec[0]),spec[2],float(spec[3]),0.8,0.25))
		rn.position=planet.position;rn.rotation_degrees=Vector3(12,0,-18);rn.scale=Vector3(1,0.045,1)
		rn.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Outer atmosphere shell adds a soft blue halo around the planet limb.
	var atmo2:=StandardMaterial3D.new()
	atmo2.albedo_color=Color(0.40,0.72,1.0,0.10)
	atmo2.emission_enabled=true
	atmo2.emission=Color(0.25,0.55,0.95)
	atmo2.emission_energy_multiplier=0.55
	atmo2.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	atmo2.cull_mode=BaseMaterial3D.CULL_BACK
	atmo2.disable_receive_shadows=true
	var halo2:=shape(self,"sphere",Vector3(-63,33,-200),Vector3.ONE*84.0,atmo2)
	halo2.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# A small icy moon adds scale next to the giant planet.
	var moon2:=shape(self,"rock",Vector3(52,44,-232),Vector3.ONE*7.5,mat("moon2",Color("#cfd8e0"),0.9))
	moon2.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# One MultiMesh draw call for the independent star field.
	# Stars cover tiny screen areas; keep this dense field a single cheap batch.
	var point_mesh:=SphereMesh.new()
	point_mesh.radius=0.5;point_mesh.height=1.0
	point_mesh.radial_segments=8;point_mesh.rings=4
	var multi:=MultiMesh.new();multi.transform_format=MultiMesh.TRANSFORM_3D;multi.mesh=point_mesh
	multi.instance_count=220 if quality=="high" else 100 if quality=="medium" else 65
	for i in multi.instance_count:
		var p:=Vector3(rng.randf_range(-122,122),rng.randf_range(-85,85),rng.randf_range(-275,-25))
		var sz:=rng.randf_range(0.08,0.33)
		multi.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*sz),p))
	starfield=MultiMeshInstance3D.new();starfield.multimesh=multi;starfield.material_override=mat("star",Color("#d7eaff"),0.8,0,2.6);add_child(starfield)

func build_diver()->void:
	var suit:=mat("jumpsuit",Color("#f28b36"),0.76)
	if quality=="high":Premium.apply(suit,"res://assets/textures/cloth.png",quality)
	var trim:=mat("knees",Color("#28435b"),0.82)
	var helmet:=mat("helmet",Color("#e4e9e9"),0.40,0.20)
	var visor:=mat("visor",Color("#28718e"),0.24,0.38)
	var harness:=mat("harness",Color("#293747"),0.85)
	shape(rig,"sphere",Vector3(0,0,-0.1),Vector3(0.72,0.43,1.09),suit)
	shape(rig,"sphere",Vector3(0,0,0.48),Vector3(0.62,0.41,0.48),trim)
	shape(rig,"sphere",Vector3(0,0,-0.82),Vector3(0.47,0.44,0.51),helmet)
	shape(rig,"sphere",Vector3(0,-0.025,-1.03),Vector3(0.40,0.28,0.22),visor)
	shape(rig,"box",Vector3(0,0.25,0.10),Vector3(0.49,0.32,0.74),harness)
	# Racing stripe over the helmet, visor shine, harness buckles and altimeter.
	shape(rig,"box",Vector3(0,0.225,-0.82),Vector3(0.11,0.045,0.50),mat("helmet_stripe",Color("#e8573f"),0.6))
	shape(rig,"sphere",Vector3(-0.10,0.04,-1.15),Vector3(0.14,0.055,0.05),mat("visor_hi",Color("#9fe4fa"),0.15,0.2))
	shape(rig,"box",Vector3(0.325,0.05,0.12),Vector3(0.035,0.30,0.06),mat("buckle",Color("#e6c36a"),0.3,0.65))
	shape(rig,"box",Vector3(-0.325,0.05,0.12),Vector3(0.035,0.30,0.06),mat("buckle",Color("#e6c36a"),0.3,0.65))
	shape(rig,"sphere",Vector3(0,0.275,-0.02),Vector3(0.17,0.07,0.20),mat("altimeter",Color("#1c2830"),0.35,0.3))
	shape(rig,"sphere",Vector3(0,0.305,-0.035),Vector3(0.085,0.025,0.10),glow("alt_screen",Color("#8ff5d6"),0.5,0.3))
	for side in [-1,1]:
		shape(rig,"box",Vector3(side*0.25,0.19,-0.06),Vector3(0.09,0.12,0.78),trim,Vector3(0,side*12,0))
		var arm:=group(rig,Vector3(side*0.35,0,-0.40))
		shape(arm,"sphere",Vector3(side*0.26,0,0),Vector3(0.57,0.19,0.21),suit)
		shape(arm,"sphere",Vector3(side*0.49,0,-0.04),Vector3(0.21,0.20,0.20),trim)
		shape(arm,"sphere",Vector3(side*0.54,0,-0.27),Vector3(0.19,0.20,0.49),suit)
		shape(arm,"sphere",Vector3(side*0.56,0,-0.51),Vector3(0.18,0.18,0.20),harness)
		shape(arm,"sphere",Vector3(side*0.56,0.0,-0.40),Vector3(0.155,0.16,0.075),trim)
		arms.append(arm)
		var leg:=group(rig,Vector3(side*0.18,0,0.52))
		shape(leg,"sphere",Vector3(side*0.10,0,0.30),Vector3(0.26,0.24,0.65),suit,Vector3(0,side*20,0))
		shape(leg,"sphere",Vector3(side*0.20,0.06,0.60),Vector3(0.23,0.26,0.24),trim)
		shape(leg,"sphere",Vector3(side*0.23,0.18,0.84),Vector3(0.21,0.24,0.54),suit,Vector3(35,0,0))
		shape(leg,"sphere",Vector3(side*0.23,0.32,1.06),Vector3(0.22,0.26,0.33),harness)
		shape(leg,"sphere",Vector3(side*0.23,0.24,1.10),Vector3(0.235,0.08,0.36),mat("boot_sole",Color("#141c22"),0.8))
		legs.append(leg)
	canopy=group(self)
	# Elliptic fabric cells; the visible canopy and lines unfurl with chute_open.
	var cloth:=StandardMaterial3D.new()
	cloth.vertex_color_use_as_albedo=true
	cloth.cull_mode=BaseMaterial3D.CULL_DISABLED
	cloth.roughness=0.82
	if quality=="high":Premium.apply(cloth,"res://assets/textures/cloth.png",quality)
	mesh_node(canopy,canopy_mesh(),cloth)

	for side in [-1,1]:
		for i in 4:
			var line:=shape(self,"cylinder",Vector3.ZERO,Vector3(0.018,1,0.018),mat("line",Color("#cddbe0"),0.9))
			ropes.append(line)
	canopy.visible=false

func canopy_point(x:float,v:float)->Vector3:
	var z:=(v-0.5)*2.75*(1.0-0.10*absf(x)/3.3)
	var y:=0.82-0.073*x*x+0.45*sin(v*PI)+0.025*cos(x*TAU/0.74)
	return Vector3(x,y,z)

func canopy_mesh()->ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Nine connected fabric cells with smoothly curved cross-section.
	var cross_steps:=5 if quality=="high" else 3
	var chord_steps:=12 if quality=="high" else 8
	for cell in 9:
		var col:=Color("#ed8439") if cell%3!=1 else Color("#edece6")
		for i in cross_steps:
			for j in chord_steps:
				var x0:=-3.33+(float(cell)+float(i)/cross_steps)*0.74
				var x1:=x0+0.74/cross_steps
				var v0:=float(j)/chord_steps
				var v1:=float(j+1)/chord_steps
				for p in [canopy_point(x0,v0),canopy_point(x1,v1),canopy_point(x1,v0),canopy_point(x0,v0),canopy_point(x0,v1),canopy_point(x1,v1)]:
					st.set_color(col);st.set_uv(Vector2((p.x+3.33)/6.66,p.z/2.75+0.5));st.add_vertex(p)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()

func build_dropzone(s:Sim)->void:
	var m:=PlaneMesh.new();m.size=Vector2(2500,2500)
	terrain_mat=ShaderMaterial.new();terrain_mat.shader=DROPZONE
	terrain_mat.set_shader_parameter("detail_quality",1.0 if quality=="high" else 0.45 if quality=="medium" else 0.0)
	terrain=mesh_node(self,m,terrain_mat)
	landing=group(self)
	var gold:=glow("landing_mark",Color("#ffd067"),0.55,0.55)
	var ring:=torus(landing,Sim.LANDING_RADIUS,gold,false);ring.scale.y=0.24
	var ring2:=torus(landing,9.0,gold,false);ring2.scale.y=0.24
	for k in 3:
		var beam:=shape(landing,"cylinder",Vector3(0,10.0+k*5.0,0),Vector3(2.4-k*0.6,10.0,2.4-k*0.6),glow("landing_glow",Color("#ffe08a"),0.28))
		beam.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shape(landing,"cylinder",Vector3(0,0.025,0),Vector3(3.0,0.05,3.0),gold)
	for side in [-1,1]:
		shape(landing,"box",Vector3(side*5.5,0.05,0),Vector3(5.0,0.08,1.2),gold)
		shape(landing,"box",Vector3(0,0.05,side*5.5),Vector3(1.2,0.08,5.0),gold)
	# Landing beacons, arrow chevrons and a checkered windsock.
	var beacon:=glow("landing_beacon",Color("#ffe08a"),1.5,0.4)
	for q in 8:
		var ang:=TAU*float(q)/8.0
		var bp:=Vector3(cos(ang)*11.5,0.45,sin(ang)*11.5)
		shape(landing,"cylinder",Vector3(bp.x,0.25,bp.z),Vector3(0.10,0.5,0.10),mat("beacon_pole",Color("#3a4a55"),0.6))
		var bc:=shape(landing,"sphere",Vector3(bp.x,0.58,bp.z),Vector3(0.26,0.26,0.26),beacon)
		bc.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for q in 4:
		var ang:=TAU*float(q)/4.0+0.4
		shape(landing,"box",Vector3(cos(ang)*7.2,0.06,sin(ang)*7.2),Vector3(1.5,0.05,0.42),gold,Vector3(0,-rad_to_deg(ang),0))
		shape(landing,"box",Vector3(cos(ang)*6.4,0.06,sin(ang)*6.4),Vector3(0.5,0.05,0.42),gold,Vector3(0,-rad_to_deg(ang),0))
		shape(landing,"box",Vector3(cos(ang-0.18)*6.7,0.06,sin(ang-0.18)*6.7),Vector3(0.9,0.05,0.38),gold,Vector3(0,-rad_to_deg(ang-0.5),0))
	shape(landing,"cylinder",Vector3(12.0,1.3,4.0),Vector3(0.07,2.6,0.07),mat("windsock_pole",Color("#dfe7ea"),0.5))
	for q in 4:
		var wc:Color=Color("#e8573f") if q%2==0 else Color("#f7f1e4")
		shape(landing,"cone",Vector3(12.0+0.55+float(q)*0.62,2.55-float(q)*0.06,4.0),Vector3(0.36-float(q)*0.045,0.60,0.36-float(q)*0.045),mat("windsock"+str(q%2),wc,0.75),Vector3(0,0,-78))
	for i in 16:
		var b:=group(self)
		shape(b,"box",Vector3(0,1.7,0),Vector3(5.5,3.4,6.4),mat("building",Color("#c6c3ad"),0.92))
		shape(b,"box",Vector3(0,3.5,0),Vector3(6.0,0.38,6.9),mat("roof",Color("#934e36"),0.9))
		var x:=float(i%4)*16-85
		var z:=s.landing_target.y+float(i/4)*15-30
		buildings.append({"node":b,"x":x,"z":z})
	for i in 14:
		var c:=cloud(self);c.scale=Vector3(3.6,2.6,3.6)
		clouds.append({"node":c,"x":(-1 if i%2==0 else 1)*rng.randf_range(20,72),"y":rng.randf_range(90,470),"z":rng.randf_range(20,260)})
	sun_orb(Vector3(-130,240,-360),15.0)
	for i in (24 if quality=="high" else 14):
		var t:=tree(self);t.scale=Vector3.ONE*2.3;forests.append(t)

func build_markers()->void:
	var gold:=mat("gate_gold",Color("#ffce63"),0.58,0.15,0.72)
	var rock:=mat("asteroid",Color("#827b7a"),0.96)
	var rock2:=mat("asteroid_dark",Color("#514c56"),0.98)
	for i in 9:
		var n:=group(self)
		if kind=="space":
			shape(n,"rock",Vector3.ZERO,Vector3.ONE*1.9,rock)
			shape(n,"rock",Vector3(0.46,-0.18,0.2),Vector3(0.88,0.76,0.82),rock2,Vector3(15,42,21))
			shape(n,"rock",Vector3(-0.44,0.29,-0.2),Vector3(0.72,0.58,0.68),rock2,Vector3(18,3,7))
		else:
			var gate:=torus(n,Sim.BIRD_RING_RADIUS if kind=="bird" else Sim.SKY_RING_RADIUS,gold,kind=="bird")
			gate.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.visible=false;markers.append(n)

func build_effects()->void:
	var m:=mat("wind_particle",Color("#d9f2fc") if kind!="space" else Color("#6fd9ff"),0.85,0,0.6)
	m.emission_enabled=true
	m.emission=Color("#d9f2fc") if kind!="space" else Color("#6fd9ff")
	m.emission_energy_multiplier=0.55 if kind!="space" else 0.8
	var n:=36 if quality=="high" else 24 if quality=="medium" else 14
	for i in n:
		var p:=shape(self,"sphere",Vector3.ZERO,Vector3(0.045,0.045,0.3),m)
		p.visible=false
		particles.append({"node":p,"life":0.0,"pos":Vector3.ZERO,"vel":Vector3.ZERO})

func spawn_fx(s:Sim,n:int,crash:bool=false)->void:
	if not effects_enabled:return
	var made:=0
	for q in particles:
		if made>=n:break
		if float(q.life)>0:continue
		var p:=s.pos+Vector3(rng.randf_range(-1.6,1.6),rng.randf_range(-0.6,0.7),-0.65 if kind=="sky" else -1.25)
		var v:=Vector3(rng.randf_range(-2,2),rng.randf_range(-1,1),-5.0)
		if crash:v=Vector3(rng.randf_range(-6,6),rng.randf_range(-6,6),rng.randf_range(-5,5))
		q.pos=p;q.vel=v;q.life=rng.randf_range(0.28,0.62);made+=1

func link_line(n:MeshInstance3D,a:Vector3,b:Vector3)->void:
	var d:=b-a;n.position=(a+b)*0.5
	n.quaternion=Quaternion(Vector3.UP,d.normalized()) if d.length()>0.00001 else Quaternion.IDENTITY
	n.scale=Vector3(0.022,maxf(0.001,d.length()),0.022)

func local_pos(p:Vector3,s:Sim)->Vector3:
	return Vector3(p.x,p.y-ref_y,s.pos.z-p.z)

func update_world(s:Sim)->void:
	ref_y=s.pos.y
	match kind:
		"bird":
			terrain_mat.set_shader_parameter("progress",s.pos.z);terrain_mat.set_shader_parameter("phase",s.phase);terrain_mat.set_shader_parameter("reference_y",ref_y)
			var base:=floori(s.pos.z/12)
			for i in forests.size():
				var side:float=-1 if i<forests.size()/2 else 1
				var k:=base+i%maxi(1,forests.size()/2)-1
				var at:=float(k)*12.0
				var x:=s.center(at)+side*(7.0+float(posmod(k*11,5))*1.7)
				forests[i].position=local_pos(Vector3(x,s.ground_height(x,at),at),s)
			for c in clouds:
				var d:=float(c.z)+floorf(s.pos.z/280)*280
				if d<s.pos.z-50:d+=280
				c.node.position=local_pos(Vector3(c.x,c.y,d),s)
		"space":
			backdrop.position=Vector3(s.pos.x*0.23,0,-320)
			planet.rotation.y=s.elapsed*0.035
			planet.position=Vector3(-63+s.pos.x*0.13,33-s.pos.y*0.13,-200)
			planet_ring.position=planet.position
			moon.rotation.y=s.elapsed*0.07
			starfield.position=Vector3(-s.pos.x*0.18,-s.pos.y*0.18,fmod(s.pos.z*0.08,16.0))
		"sky":
			terrain.position=Vector3(0,-ref_y,0)
			terrain_mat.set_shader_parameter("landing",s.landing_target)
			terrain_mat.set_shader_parameter("progress",s.pos.z)
			# Shift plane to track world s while its pattern remains stable.
			terrain.position.z=s.pos.z
			landing.position=Vector3(s.landing_target.x,-ref_y+0.09,s.pos.z-s.landing_target.y)
			for b in buildings:b.node.position=local_pos(Vector3(b.x,0,b.z),s)
			for c in clouds:c.node.position=local_pos(Vector3(c.x,c.y,c.z),s)
			for i in forests.size():
				var x:float=(-1 if i%2==0 else 1)*(25+float(i%4)*5)
				var at:=s.landing_target.y+float(i/2)*12-72
				forests[i].position=local_pos(Vector3(s.landing_target.x+x,0,at),s)
	for i in markers.size():
		var n:=markers[i];var j:=maxi(0,s.course_index-1)+i
		if j>=s.course.size():n.visible=false;continue
		var o:=s.course[j];var p:Vector3=o.p
		n.position=local_pos(p,s)
		n.visible=(p.z-s.pos.z>=-12 and p.z-s.pos.z<280) if kind!="sky" else (s.pos.y-p.y>=-15 and s.pos.y-p.y<280)
		if kind=="space":
			n.scale=Vector3.ONE*float(o.radius)
			n.rotation=Vector3(s.elapsed*float(o.spin)*0.71,float(j)*1.3+s.elapsed*float(o.spin),float(j)*0.63)
		else:
			n.scale=Vector3.ONE
	surface_updates+=1

func pose(s:Sim)->void:
	rig.position=Vector3(s.pos.x,0,0)
	match kind:
		"bird":
			rig.rotation=Vector3(s.pitch,-s.yaw,s.bank)
			var flutter:=sin(s.wing_phase)*(0.18+0.60*s.flap)
			for i in 2:
				var side:float=-1 if i==0 else 1
				wings[i].rotation.z=side*(flutter+0.06)
				tips[i].rotation.z=side*sin(s.wing_phase-0.55)*s.flap*0.45
			tail.rotation=Vector3(s.pitch*0.50,0,-s.bank*0.18)
		"space":
			rig.rotation=Vector3(s.pitch,-s.yaw,s.bank)
			for i in engines.size():engines[i].scale=Vector3(1,1,1+0.28*sin(s.elapsed*27+i)+s.last_tilt.length()*0.45)
		"sky":
			rig.rotation=Vector3(lerpf(-0.17+s.pitch,-1.19,s.chute_open),-s.yaw,s.bank)
			for i in 2:
				var side:float=-1 if i==0 else 1
				arms[i].rotation=Vector3(-s.chute_open*0.60,side*s.pitch*0.65,side*(0.10+0.55*s.chute_open))
				legs[i].rotation.x=0.10*sin(s.elapsed*4+i)+s.chute_open*0.4
			canopy.visible=s.chute_open>0.01
			canopy.position=rig.position+Vector3(s.bank*1.4,3.5+1.5*s.chute_open,0.35)
			canopy.scale=Vector3.ONE*maxf(0.01,s.chute_open)
			canopy.rotation.z=s.bank*0.52
			for i in ropes.size():
				var side:float=-1 if i<4 else 1
				ropes[i].visible=canopy.visible
				if canopy.visible:
					var a:=rig.position+Vector3(side*0.24,0.18,0)
					var b:=canopy.position+Vector3(side*(1.0+float(i%4)*0.64)*s.chute_open,0.1,(float(i%2)-0.5)*1.5*s.chute_open)
					link_line(ropes[i],a,b)
	pose_updates+=1

func update(s:Sim,dt:float)->void:
	if not active and dt>0:return
	update_world(s);pose(s)
	if s.terminal and not s.won and not crashed:
		crashed=true;spawn_fx(s,particles.size(),true)
	if crashed:
		crash_clock+=dt
		rig.rotation.z+=crash_clock*2.8
		rig.rotation.x+=crash_clock*0.9
		rig.position.y=-minf(2.5,crash_clock*1.7)
	else:
		fx_clock-=dt
		if dt>0 and fx_clock<=0 and not s.terminal:
			spawn_fx(s,2 if kind!="space" else 3)
			fx_clock=0.12 if kind!="space" else 0.075
	for q in particles:
		q.life=maxf(0.0,float(q.life)-dt)
		q.node.visible=float(q.life)>0
		if q.node.visible:
			q.pos=Vector3(q.pos)+Vector3(q.vel)*dt
			q.node.position=local_pos(q.pos,s)
			q.node.scale=Vector3(0.05,0.05,0.42 if kind!="sky" else 0.15)*clampf(float(q.life)/0.2,0.1,1.0)

func set_active(value:bool)->void:
	active=value

# v7: Settings > Effects. OFF hides and stops the wind/particle pool.
func set_effects_enabled(on:bool)->void:
	effects_enabled=on
	if on:return
	for q in particles:
		q.life=0.0
		if is_instance_valid(q.node): q.node.visible=false
