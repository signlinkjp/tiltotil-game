extends Node3D
# Bird / space / skydiving visuals (v3): Minecraft-style voxel world.
# Blocky voxel bird, star-ship, sky-diver with a stepped cube parachute,
# cube clouds / sun / asteroids / planet + planets ring, and square block
# ring gates & landing zone. Pixel textures use TEXTURE_FILTER_NEAREST.
const Sim=preload("res://scripts/flight_sim.gd")
const Voxel=preload("res://scripts/voxel_style.gd")
const CANYON=preload("res://assets/canyon_flight.gdshader")
const DROPZONE=preload("res://assets/dropzone_flight.gdshader")
const NEBULA=preload("res://assets/nebula_flight.gdshader")
const PLANET=preload("res://assets/planet_flight.gdshader")
const TINTED=["cloth","checker","stripe"]
const FULLTEX=["gold","moon","planet","sky","stone","cobble","snow","leaf","log","plank","sand","water","brick","paving","board","ski","iron","metal","rock","grass_top","grass_side","dirt","lava"]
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
var planet_ring:Node3D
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

func glow(key:String,col:Color,energy:float,rough:=0.5,metal:=0.0,tex:String="")->StandardMaterial3D:
	var m:=mat(key,col,rough,metal,0.0,tex)
	m.emission_enabled=true
	m.emission=col
	m.emission_energy_multiplier=energy
	return m

func sun_orb(at:Vector3,radius:float,col:=Color("#ffe9a8"))->void:
	# Square pixel sun + stacked halo blocks.
	var sun:=box(self,at,Vector3.ONE*radius,glow("sun_orb",col,1.5,0.5,0.0,"gold"))
	sun.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in 2:
		var halo:=box(self,at,Vector3.ONE*radius*(1.45+0.4*k),glow("sun_halo",col,0.16))
		halo.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func puff_clouds(level:float,depth:float,spread:float,count:int,scale_factor:float)->void:
	var m:=mat("cloud_soft",Color("#f7fbff"),0.96,0.0,0.25,"cloth")
	for i in count:
		var c:=cloud(self)
		c.scale=Vector3.ONE*scale_factor*rng.randf_range(0.8,1.35)
		c.position=Vector3(rng.randf_range(-spread,spread),level+rng.randf_range(-3.0,4.0),depth-rng.randf_range(0.0,55.0))
		clouds.append({"node":c,"x":c.position.x,"y":c.position.y,"z":c.position.z})

func mat(key:String,col:Color,rough:=0.7,metal:=0.0,emission:=0.0,tex:String="")->StandardMaterial3D:
	if not mats.has(key):
		var m:=StandardMaterial3D.new()
		m.roughness=rough;m.metallic=metal
		if tex!="" and Voxel.has_tex(tex):
			m.albedo_color=col if tex in TINTED else Color.WHITE
			Voxel.apply(m,tex)
		else:
			m.albedo_color=col
		if emission>0:
			m.emission_enabled=true;m.emission=col;m.emission_energy_multiplier=emission
		mats[key]=m
	return mats[key]

func mesh(key:String)->Mesh:
	if not meshes.has(key):
		var b:=BoxMesh.new();b.size=Vector3.ONE;meshes[key]=b
	return meshes[key]

func shape(parent:Node3D,key:String,p:Vector3,sz:Vector3,m:Material,rot:=Vector3.ZERO)->MeshInstance3D:
	var node:=MeshInstance3D.new();node.mesh=mesh(key);node.material_override=m;node.position=p;node.scale=sz;node.rotation_degrees=rot;parent.add_child(node);return node

func box(parent:Node3D,p:Vector3,sz:Vector3,m:Material,rot:=Vector3.ZERO)->MeshInstance3D:
	return shape(parent,"box",p,sz,m,rot)

func mesh_node(parent:Node3D,msh:Mesh,material:Material,p:=Vector3.ZERO)->MeshInstance3D:
	var n:=MeshInstance3D.new();n.mesh=msh;n.material_override=material;n.position=p;parent.add_child(n);return n

func block_ring(parent:Node3D,r:float,m:Material,vertical:bool)->Node3D:
	# Square voxel ring gate: chunky cubes placed around a square perimeter.
	var g:=group(parent)
	var count:=clampi(int(round(r/1.6)),6,12)
	var cell:float=2.0*r/float(count)
	var block:float=maxf(0.44,cell*0.94)
	var depth:float=maxf(0.42,cell*0.42)
	for i in count:
		var t:float=-r+cell*(float(i)+0.5)
		if vertical:
			box(g,Vector3(t,r,0),Vector3(block,block,depth),m)
			box(g,Vector3(t,-r,0),Vector3(block,block,depth),m)
			if i>0 and i<count-1:
				box(g,Vector3(-r,t,0),Vector3(depth,block,depth),m)
				box(g,Vector3(r,t,0),Vector3(depth,block,depth),m)
		else:
			box(g,Vector3(t,0,r),Vector3(block,depth,block),m)
			box(g,Vector3(t,0,-r),Vector3(block,depth,block),m)
			if i>0 and i<count-1:
				box(g,Vector3(-r,0,t),Vector3(block,depth,block),m)
				box(g,Vector3(r,0,t),Vector3(block,depth,block),m)
	return g

func torus(parent:Node3D,r:float,m:Material,vertical:bool)->Node3D:
	return block_ring(parent,r,m,vertical)

# --- Bird -----------------------------------------------------------------

func build_bird()->void:
	var brown:=mat("bird_back",Color("#765034"),0.88,0.0,0.0,"cloth")
	var mid:=mat("bird_wing",Color("#a97b48"),0.9,0.0,0.0,"cloth")
	var dark:=mat("bird_feather",Color("#47382f"),0.86,0.0,0.0,"cloth")
	var light:=mat("bird_breast",Color("#d6ba80"),0.9,0.0,0.0,"cloth")
	var cream:=mat("bird_head",Color("#e1cba3"),0.87,0.0,0.0,"cloth")
	var beak:=mat("bird_beak",Color("#dba346"),0.58,0.0,0.0,"cloth")
	var eye:=mat("bird_eye",Color("#171b22"),0.3)
	# Cubic bird: body block, breast block, head cube, block beak, pixel eyes.
	box(rig,Vector3(0,0.02,0),Vector3(0.70,0.58,1.5),brown)
	box(rig,Vector3(0,-0.17,-0.08),Vector3(0.56,0.32,1.22),light)
	box(rig,Vector3(0,0.28,-0.84),Vector3(0.50,0.46,0.56),cream)
	box(rig,Vector3(0,0.26,-1.20),Vector3(0.20,0.18,0.40),beak)
	box(rig,Vector3(0,0.18,-1.42),Vector3(0.12,0.10,0.14),beak)
	box(rig,Vector3(0,0.50,-0.86),Vector3(0.28,0.12,0.30),mat("bird_crest",Color("#c9a25e"),0.86,0.0,0.0,"cloth"))
	for side in [-1,1]:
		box(rig,Vector3(side*0.258,0.34,-0.96),Vector3(0.06,0.11,0.11),eye)
		var w:=group(rig,Vector3(side*0.30,0.10,-0.14))
		box(w,Vector3(side*0.58,0,-0.02),Vector3(1.24,0.16,0.72),brown)
		box(w,Vector3(side*0.56,0.04,0.04),Vector3(1.04,0.15,0.60),mid)
		for i in 5:
			var dx:float=side*(0.22+i*0.22)
			box(w,Vector3(dx,-0.02,0.36+i*0.03),Vector3(0.22,0.10,0.80),dark,Vector3(0,side*14,0))
			box(w,Vector3(dx,0.065,0.22),Vector3(0.20,0.08,0.42),mid)
		var tip:=group(w,Vector3(side*1.30,0,0.08))
		for i in 5:
			var a:=float(i)/4.0
			box(tip,Vector3(side*(0.20+a*0.64),0,0.30-a*0.10),Vector3(0.20,0.09,0.84-a*0.13),dark,Vector3(0,side*(20+22*a),0))
		wings.append(w);tips.append(tip)
	tail=group(rig,Vector3(0,0.02,0.7))
	for i in 5:
		var k:=float(i-2)
		box(tail,Vector3(k*0.14,0,0.34),Vector3(0.22,0.10,0.90),dark,Vector3(0,k*9,0))
	for side in [-1,1]:
		box(rig,Vector3(side*0.17,-0.34,0.30),Vector3(0.14,0.16,0.36),beak)

func tree(parent:Node3D)->Node3D:
	var g:=group(parent)
	box(g,Vector3(0,0.8,0),Vector3(0.32,1.6,0.32),mat("trunk",Color("#6f4c30"),0.9,0.0,0.0,"cloth"))
	for j in 2:
		var w:float=1.8-j*0.5
		box(g,Vector3(0,1.55+j*0.85,0),Vector3(w,1.0,w),mat("canopy_tree"+str(j),Color("#32673a") if j==0 else Color("#4e8040"),0.9,0.0,0.0,"cloth"))
		box(g,Vector3(0,2.25+j*0.72,0),Vector3(w*0.8,0.5,w*0.8),mat("canopy_tree_hi",Color("#5b9550"),0.9,0.0,0.0,"cloth"))
	return g

func cloud(parent:Node3D)->Node3D:
	var n:=group(parent)
	var white:=mat("cloud",Color("#e0edf2"),1.0,0.0,0.08,"cloth")
	for i in 5:
		var p:=Vector3(i*1.8-3.6,rng.randf_range(-0.35,0.8),rng.randf_range(-0.8,0.8))
		var piece:=box(n,p,Vector3(rng.randf_range(3.4,4.6),rng.randf_range(1.4,2.0),rng.randf_range(2.8,3.6)),white)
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

# --- Space ship -----------------------------------------------------------

func build_ship()->void:
	var body:=mat("hull",Color.WHITE,0.32,0.58,0.0,"metal")
	var edge:=mat("edge",Color("#244968"),0.40,0.42,0.0,"cloth")
	var panel:=mat("panel",Color("#6b91a7"),0.42,0.35,0.0,"cloth")
	var accent:=mat("accent",Color("#e9a345"),0.39,0.38,0.0,"cloth")
	var cockpit:=mat("cockpit",Color("#225d76"),0.19,0.55,0.12,"cloth")
	var glow_m:=mat("engineglow",Color("#64dfff"),0.25,0.05,1.75,"checker")
	# Block-built star fighter.
	box(rig,Vector3(0,0,0),Vector3(0.92,0.56,2.5),body)
	box(rig,Vector3(0,0,-1.46),Vector3(0.60,0.42,0.56),body)
	box(rig,Vector3(0,0.32,-0.40),Vector3(0.56,0.28,1.0),cockpit)
	box(rig,Vector3(0,0.16,-0.42),Vector3(0.86,0.16,1.3),edge)
	box(rig,Vector3(0,-0.20,0.80),Vector3(0.5,0.2,1.0),panel)
	for side in [-1,1]:
		var g:=group(rig,Vector3(side*0.38,0,0.12))
		g.scale.x=side
		box(g,Vector3(1.0,0,0.2),Vector3(1.88,0.14,1.25),body)
		box(g,Vector3(1.02,0.09,0.24),Vector3(1.32,0.08,0.92),panel)
		box(g,Vector3(1.52,0.16,0.5),Vector3(0.14,0.30,0.92),edge)
		box(g,Vector3(0.92,0.0,1.04),Vector3(0.56,0.50,0.52),panel)
		box(g,Vector3(0.92,0.0,1.30),Vector3(0.44,0.40,0.06),glow_m)
		var ex:=group(g,Vector3(0.92,0,1.42))
		box(ex,Vector3.ZERO,Vector3(0.36,0.32,0.5),glow_m)
		engines.append(ex)
		box(g,Vector3(1.72,0.075,0.66),Vector3(0.42,0.09,0.14),accent)
		box(g,Vector3(0.72,0.12,0.30),Vector3(0.06,0.04,0.80),mat("hull_seam",Color("#283b49"),0.44,0.40,0.0,"cloth"))

func build_space()->void:
	var quad:=QuadMesh.new();quad.size=Vector2(1800,1300)
	var neb:=ShaderMaterial.new();neb.shader=NEBULA;neb.set_shader_parameter("detail_quality",1.0 if quality=="high" else 0.45 if quality=="medium" else 0.0)
	backdrop=mesh_node(self,quad,neb,Vector3(0,0,-320))
	# Cube planet with pixel ocean/land/cloud texture + voxel block ring.
	planet=box(self,Vector3(-63,33,-200),Vector3.ONE*52.0,glow("planet",Color.WHITE,0.16,0.9,0.0,"planet"))
	moon=box(self,Vector3(73,-22,-170),Vector3.ONE*20.0,glow("moon",Color.WHITE,0.14,0.95,0.0,"moon"))
	sun_orb(Vector3(92,-64,-290),5.5,Color("#ffe9b8"))
	var far_planet:=box(self,Vector3(40,60,-280),Vector3.ONE*16.0,glow("far_planet",Color("#7f6ad8"),0.55,0.9,0.0,"cloth"))
	far_planet.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	planet_ring=torus(self,44.0,glow("planet_ring",Color("#d9c9a4"),0.35,0.9,0.1,"cloth"),false)
	planet_ring.position=planet.position;planet_ring.rotation_degrees=Vector3(12,0,-18);planet_ring.scale=Vector3(1,0.30,1)
	# One MultiMesh draw call for the independent cube star field.
	var point_mesh:=BoxMesh.new()
	point_mesh.size=Vector3.ONE
	var multi:=MultiMesh.new();multi.transform_format=MultiMesh.TRANSFORM_3D;multi.mesh=point_mesh
	multi.instance_count=220 if quality=="high" else 100 if quality=="medium" else 65
	for i in multi.instance_count:
		var p:=Vector3(rng.randf_range(-122,122),rng.randf_range(-85,85),rng.randf_range(-275,-25))
		var sz:=rng.randf_range(0.08,0.33)
		multi.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*sz),p))
	starfield=MultiMeshInstance3D.new();starfield.multimesh=multi;starfield.material_override=mat("star",Color("#d7eaff"),0.8,0.0,2.6);add_child(starfield)

# --- Skydiver --------------------------------------------------------------

func build_diver()->void:
	var suit:=mat("jumpsuit",Color("#f28b36"),0.76,0.0,0.0,"cloth")
	var trim:=mat("knees",Color("#28435b"),0.82,0.0,0.0,"cloth")
	var helmet:=mat("helmet",Color("#e4e9e9"),0.40,0.20,0.0,"cloth")
	var visor:=mat("visor",Color("#28718e"),0.24,0.38,0.28,"cloth")
	var harness:=mat("harness",Color("#293747"),0.85,0.0,0.0,"cloth")
	# Voxel skydiver lying prone: block torso, cube helmet, block limbs.
	box(rig,Vector3(0,0,-0.1),Vector3(0.68,0.42,1.0),suit)
	box(rig,Vector3(0,0,0.46),Vector3(0.60,0.38,0.46),trim)
	box(rig,Vector3(0,0.02,-0.80),Vector3(0.46,0.42,0.46),helmet)
	box(rig,Vector3(0,-0.02,-1.05),Vector3(0.36,0.22,0.06),visor)
	box(rig,Vector3(0,0.28,0.08),Vector3(0.47,0.16,0.72),harness)
	box(rig,Vector3(0,-0.23,0.06),Vector3(0.3,0.06,0.5),mat("chute_handle",Color("#d94f3d"),0.6,0.0,0.0,"cloth"))
	for side in [-1,1]:
		box(rig,Vector3(side*0.25,0.19,-0.06),Vector3(0.09,0.12,0.78),trim,Vector3(0,side*12,0))
		var arm:=group(rig,Vector3(side*0.35,0,-0.40))
		box(arm,Vector3(side*0.26,0,0),Vector3(0.55,0.20,0.22),suit)
		box(arm,Vector3(side*0.50,0,-0.04),Vector3(0.22,0.21,0.21),trim)
		box(arm,Vector3(side*0.55,0,-0.27),Vector3(0.20,0.21,0.49),suit)
		box(arm,Vector3(side*0.57,0,-0.52),Vector3(0.19,0.19,0.21),harness)
		arms.append(arm)
		var leg:=group(rig,Vector3(side*0.18,0,0.52))
		box(leg,Vector3(side*0.10,0,0.30),Vector3(0.27,0.25,0.65),suit,Vector3(0,side*20,0))
		box(leg,Vector3(side*0.21,0.06,0.62),Vector3(0.24,0.27,0.25),trim)
		box(leg,Vector3(side*0.24,0.18,0.86),Vector3(0.22,0.25,0.54),suit,Vector3(35,0,0))
		box(leg,Vector3(side*0.24,0.32,1.08),Vector3(0.23,0.27,0.34),harness)
		legs.append(leg)
	canopy=group(self)
	# Stepped voxel-wool parachute canopy (single colored ArrayMesh).
	var cloth:=StandardMaterial3D.new()
	cloth.vertex_color_use_as_albedo=true
	cloth.cull_mode=BaseMaterial3D.CULL_DISABLED
	cloth.roughness=0.82
	Voxel.apply(cloth,"cloth")
	mesh_node(canopy,canopy_mesh(),cloth)
	for side in [-1,1]:
		for i in 4:
			var line:=box(self,Vector3.ZERO,Vector3(0.036,1,0.036),mat("line",Color("#cddbe0"),0.9,0.0,0.0,"cloth"))
			ropes.append(line)
	canopy.visible=false

func canopy_mesh()->ArrayMesh:
	# 9 x 5 quilt of flat square canvas blocks in a stepped dome (blocky parafoil).
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols:=9
	var rows:=5
	for col in cols:
		var x0:float=-3.33+float(col)*0.74
		var x1:float=x0+0.74
		var xc:float=(x0+x1)*0.5
		var color_r:=Color("#ed8439") if col%3!=1 else Color("#edece6")
		for row in rows:
			var z0:float=-1.375+float(row)*0.55
			var z1:float=z0+0.55
			var zc:float=(z0+z1)*0.5
			# Stepped voxel canopy height per tile (flat top + shaded side skirt).
			var y:float=0.30+0.55*(1.0-absf(xc)/3.6)+0.18*(1.0-absf(zc)/1.4)
			var top:Color=color_r.lightened(0.06+(1.0-absf(zc)/1.4)*0.08)
			var side_c:Color=color_r.darkened(0.16)
			var u0:float=(float(col))/float(cols)
			var u1:float=(float(col)+1.0)/float(cols)
			var v0:float=(float(row))/float(rows)
			var v1:float=(float(row)+1.0)/float(rows)
			var a:=Vector3(x0,y,z0);var b:=Vector3(x1,y,z0);var c:=Vector3(x1,y,z1);var d:=Vector3(x0,y,z1)
			var lift:float=0.16
			for item in [[a,Vector2(u0,v0)],[b,Vector2(u1,v0)],[c,Vector2(u1,v1)],[a,Vector2(u0,v0)],[c,Vector2(u1,v1)],[d,Vector2(u0,v1)]]:
				st.set_color(top);st.set_uv(item[1]);st.add_vertex(item[0])
			# Small vertical skirt blocks give the quilt thickness.
			var yl:float=y-lift
			var s0:=Vector3(x0,yl,z0);var s1:=Vector3(x1,yl,z0);var s2:=Vector3(x1,yl,z1);var s3:=Vector3(x0,yl,z1)
			for tri in [[a,b,s1],[a,s1,s0],[b,c,s2],[b,s2,s1],[c,d,s3],[c,s3,s2],[d,a,s0],[d,s0,s3]]:
				for p in tri:
					st.set_color(side_c);st.set_uv(Vector2(0.5,0.5));st.add_vertex(p)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()

func build_dropzone(s:Sim)->void:
	var m:=PlaneMesh.new();m.size=Vector2(2500,2500)
	terrain_mat=ShaderMaterial.new();terrain_mat.shader=DROPZONE
	terrain_mat.set_shader_parameter("detail_quality",1.0 if quality=="high" else 0.45 if quality=="medium" else 0.0)
	terrain=mesh_node(self,m,terrain_mat)
	landing=group(self)
	# Golden landing zone: square voxel block rings + block light pillar + cross.
	var gold:=glow("landing_mark",Color("#ffd067"),0.55,0.55,0.0,"gold")
	var ring:=torus(landing,Sim.LANDING_RADIUS,gold,false);ring.scale.y=0.42
	var ring2:=torus(landing,9.0,gold,false);ring2.scale.y=0.42
	for k in 3:
		var beam:=box(landing,Vector3(0,10.0+k*5.0,0),Vector3(2.4-k*0.6,10.0,2.4-k*0.6),glow("landing_glow",Color("#ffe08a"),0.28,0.5,0.0,"gold"))
		beam.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	box(landing,Vector3(0,0.05,0),Vector3(3.0,0.10,3.0),gold)
	for side in [-1,1]:
		box(landing,Vector3(side*5.5,0.08,0),Vector3(2.0,0.16,1.2),gold)
		box(landing,Vector3(side*3.5,0.08,0),Vector3(2.0,0.16,1.2),gold)
		box(landing,Vector3(0,0.08,side*5.5),Vector3(1.2,0.16,2.0),gold)
		box(landing,Vector3(0,0.08,side*3.5),Vector3(1.2,0.16,2.0),gold)
	# Cube houses with stepped roofs and lit pixel windows.
	for i in 16:
		var b:=group(self)
		box(b,Vector3(0,1.7,0),Vector3(5.5,3.4,6.4),mat("building",Color("#c6c3ad"),0.92,0.0,0.0,"cloth"))
		box(b,Vector3(0,3.5,0),Vector3(6.0,0.38,6.9),mat("roof",Color.WHITE,0.9,0.0,0.0,"brick"))
		box(b,Vector3(0,3.85,0),Vector3(4.2,0.34,5.0),mat("roof",Color.WHITE,0.9,0.0,0.0,"brick"))
		box(b,Vector3(0,1.9,-3.22),Vector3(1.3,1.3,0.08),mat("house_window",Color("#ffd88a"),0.4,0.0,0.5,"gold"))
		box(b,Vector3(2.79,1.6,0),Vector3(0.08,1.6,1.1),mat("house_door",Color("#6b4b2f"),0.8,0.0,0.0,"plank"))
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
	var gold:=mat("gate_gold",Color("#ffce63"),0.58,0.15,0.72,"gold")
	var rock:=mat("asteroid",Color.WHITE,0.96,0.0,0.0,"rock")
	var rock2:=mat("asteroid_dark",Color.WHITE,0.98,0.0,0.0,"cobble")
	for i in 9:
		var n:=group(self)
		if kind=="space":
			# Voxel asteroid: chunky cube cluster.
			box(n,Vector3.ZERO,Vector3.ONE*1.9,rock)
			box(n,Vector3(0.52,-0.18,0.2),Vector3(1.05,0.85,0.90),rock2,Vector3(15,42,21))
			box(n,Vector3(-0.50,0.32,-0.2),Vector3(0.82,0.66,0.76),rock2,Vector3(18,3,7))
			box(n,Vector3(0.1,0.62,0.42),Vector3(0.62,0.5,0.58),rock,Vector3(5,30,14))
		else:
			var gate:=torus(n,Sim.BIRD_RING_RADIUS if kind=="bird" else Sim.SKY_RING_RADIUS,gold,kind=="bird")
			for c in gate.get_children():
				if c is GeometryInstance3D: c.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.visible=false;markers.append(n)

func build_effects()->void:
	var m:=mat("wind_particle",Color("#d9f2fc") if kind!="space" else Color("#6fd9ff"),0.85,0.0,0.6,"checker")
	var n:=36 if quality=="high" else 24 if quality=="medium" else 14
	for i in n:
		var p:=box(self,Vector3.ZERO,Vector3(0.055,0.055,0.34),m)
		p.visible=false
		particles.append({"node":p,"life":0.0,"pos":Vector3.ZERO,"vel":Vector3.ZERO})

func spawn_fx(s:Sim,n:int,crash:bool=false)->void:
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
	n.scale=Vector3(0.036,maxf(0.001,d.length()),0.036)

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
		var o:Dictionary=s.course[j];var p:Vector3=o.p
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
			q.node.scale=Vector3(0.055,0.055,0.46 if kind!="sky" else 0.18)*clampf(float(q.life)/0.2,0.1,1.0)

func set_active(value:bool)->void:
	active=value
