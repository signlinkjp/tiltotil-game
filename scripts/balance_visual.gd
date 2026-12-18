extends Node3D
# Original procedural assets: shared meshes, PBR materials, bounded props/particles.
const Sim = preload("res://scripts/balance_sim.gd")
const Premium=preload("res://scripts/premium_material.gd")
const RIVER = preload("res://assets/river.gdshader")
const TEXTURES = {
	"bark":"res://assets/textures/bark.png",
	"endgrain":"res://assets/textures/endgrain.png",
	"iron":"res://assets/textures/pan_iron.png",
	"pancake":"res://assets/textures/pancake.png",
	"toast":"res://assets/textures/pancake_toast.png",
	"wood":"res://assets/textures/wood.png",
	"stone":"res://assets/textures/stone.png",
	"cloth":"res://assets/textures/cloth.png"}
var kind := ""
var quality := "auto"
var segments := 24
var mesh_cache := {}
var mat_cache := {}
var rng := RandomNumberGenerator.new()
var rotor: Node3D
var rider: Dictionary
var tray: Node3D
var pan: Node3D
var food: Node3D
var glass_shell: MeshInstance3D
var liquid: MeshInstance3D
var liquid_mesh: ArrayMesh
var liquid_material: StandardMaterial3D
var river_material: ShaderMaterial
var rigs: Array[Dictionary] = []
var obstacles: Array[Node3D] = []
var tiles: Array[Node3D] = []
var foam: Array[Node3D] = []
var particles: Array[Dictionary] = []
var collapsed_bodies: Array[RigidBody3D] = []
var terminal_started := false
var end_clock := 0.0
var frame := 0
var liquid_updates := 0
var is_active := false
var last_liquid_level := -1.0
var last_surface := Vector2(999,999)
var last_tower_count := 0
var particle_clock := 0.0

func setup(sim: Sim, p_quality: String, seed_value: int) -> void:
	kind=sim.kind
	quality=p_quality
	segments=40 if quality=="high" else 24 if quality=="medium" else 16
	rng.seed=seed_value
	match kind:
		"log": build_log()
		"glass": build_glass(sim)
		"pan": build_pan()
		"tower": build_tower(sim)
	for i in (18 if quality=="high" else 10):
		var d:= primitive(self,"sphere",Vector3.ZERO,Vector3.ONE*0.07,mat("drop",Color("#a2e7f5"),0.19,0.10))
		d.visible=false
		particles.append({"node":d,"velocity":Vector3.ZERO,"life":0.0})
	update(sim,0.0)

func mat(key: String, color: Color, roughness: float=0.7, metallic: float=0.0, texture_id: String="") -> StandardMaterial3D:
	if not mat_cache.has(key):
		var m:=StandardMaterial3D.new()
		m.albedo_color=color
		m.roughness=roughness
		m.metallic=metallic
		if TEXTURES.has(texture_id): Premium.apply(m,TEXTURES[texture_id],quality)
		mat_cache[key]=m
	return mat_cache[key]

func mesh_for(kind_name: String) -> PrimitiveMesh:
	if not mesh_cache.has(kind_name):
		var m: PrimitiveMesh
		match kind_name:
			"sphere":
				var s:=SphereMesh.new()
				s.radius=0.5
				s.height=1.0
				s.radial_segments=segments
				s.rings=maxi(6,segments/2)
				m=s
			"cylinder","cone":
				var c:=CylinderMesh.new()
				c.top_radius=0.5 if kind_name=="cylinder" else 0.0
				c.bottom_radius=0.5
				c.height=1.0
				c.radial_segments=segments
				c.rings=1
				m=c
			_:
				var b:=BoxMesh.new()
				b.size=Vector3.ONE
				m=b
		mesh_cache[kind_name]=m
	return mesh_cache[kind_name]

func primitive(parent: Node3D, kind_name: String, at: Vector3, size: Vector3, material: Material, rot:=Vector3.ZERO) -> MeshInstance3D:
	var m:=MeshInstance3D.new()
	m.mesh=mesh_for(kind_name)
	m.material_override=material
	m.position=at
	m.scale=size
	m.rotation_degrees=rot
	parent.add_child(m)
	return m

func group(parent: Node3D, at:=Vector3.ZERO) -> Node3D:
	var g:=Node3D.new()
	parent.add_child(g)
	g.position=at
	return g

func emissive(key: String, color: Color, energy: float, rough: float=0.45) -> StandardMaterial3D:
	if not mat_cache.has(key):
		var m:=mat(key,color,rough)
		m.emission_enabled=true
		m.emission=color
		m.emission_energy_multiplier=energy
	return mat_cache[key]

func sun_disc(at: Vector3, radius: float, color: Color) -> void:
	var sun:=primitive(self,"sphere",at,Vector3.ONE*radius,emissive("sundisc"+str(color),color,1.4,0.5))
	sun.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in 2:
		var halo:=primitive(self,"sphere",at,Vector3.ONE*radius*(1.35+0.35*k),emissive("sunhalo",color,0.16,0.6))
		halo.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func cloud(at: Vector3, scale_factor: float) -> void:
	var m:=mat("cloud_soft",Color("#f5fafc"),0.96)
	m.emission_enabled=true
	m.emission=Color("#dcecf6")
	m.emission_energy_multiplier=0.3
	var c:=group(self,at)
	c.scale=Vector3.ONE*scale_factor
	for item in [[-2.6,0.0,0.0,3.4,1.5,1.9],[0.0,0.35,0.2,4.2,2.1,2.2],[2.7,0.05,-0.1,3.2,1.35,1.8],[0.9,-0.2,0.6,2.8,1.2,1.6]]:
		var puff:=primitive(c,"sphere",Vector3(item[0],item[1],item[2]),Vector3(item[3],item[4],item[5]),m)
		puff.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func sky_decor(sun_at: Vector3, sun_size: float, cloud_level: float, cloud_depth: float) -> void:
	sun_disc(sun_at, sun_size*0.72, Color("#ffe9b0"))
	for i in 4:
		cloud(Vector3(-16.0+float(i)*11.0, cloud_level+float(i%2)*1.6, cloud_depth-float(i)*7.0), 1.0+float(i%2)*0.35)

func distant_ridges(z_far: float, base_y: float, tint: Color) -> void:
	var far:=mat("ridge_far"+str(tint),tint,0.96)
	for i in 6:
		var x:float=-30.0+float(i)*12.0
		primitive(self,"sphere",Vector3(x,base_y,z_far-float(i%2)*8.0),Vector3(20.0,10.0+float(i%3)*3.0,16.0),far)

# Closed/hollow revolved profiles. Each entry is radius, height (metres).
func lathe(parent: Node3D, profile: Array[Vector2], material: Material, name_key: String) -> MeshInstance3D:
	if not mesh_cache.has(name_key):
		var st:=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(profile.size()-1):
			for j in segments:
				var a:=TAU*float(j)/segments
				var b:=TAU*float(j+1)/segments
				var p:=profile[i]
				var q:=profile[i+1]
				var v0:=Vector3(cos(a)*p.x,p.y,sin(a)*p.x)
				var v1:=Vector3(cos(b)*p.x,p.y,sin(b)*p.x)
				var v2:=Vector3(cos(a)*q.x,q.y,sin(a)*q.x)
				var v3:=Vector3(cos(b)*q.x,q.y,sin(b)*q.x)
				var u0:=float(j)/segments
				var u1:=float(j+1)/segments
				var h0:=float(i)/(profile.size()-1)
				var h1:=float(i+1)/(profile.size()-1)
				for item in [[v0,Vector2(u0,h0)],[v1,Vector2(u1,h0)],[v2,Vector2(u0,h1)],[v1,Vector2(u1,h0)],[v3,Vector2(u1,h1)],[v2,Vector2(u0,h1)]]:
					st.set_uv(item[1])
					st.add_vertex(item[0])
		st.generate_normals()
		st.generate_tangents()
		mesh_cache[name_key]=st.commit()
	var m:=MeshInstance3D.new()
	m.mesh=mesh_cache[name_key]
	m.material_override=material
	parent.add_child(m)
	return m

func landscape(depth: float, color: Color, green: Color) -> void:
	var far:=mat("hills_far",color,0.96)
	var near:=mat("hills_near",green,0.96)
	primitive(self,"box",Vector3(0,-0.86,depth-2.0),Vector3(66,0.85,25),near)
	for i in 6:
		var x:float=-25.0+float(i)*10.0
		primitive(self,"sphere",Vector3(x,-2.0,depth-5.0),Vector3(15.0,7.0+float(i%3)*2.0,14.0),far)
		primitive(self,"sphere",Vector3(x+4,-2.0,depth+2),Vector3(13.0,4.0+float(i%2)*2,12.0),near)

func disc(parent: Node3D, radius: float, material: Material) -> MeshInstance3D:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in segments:
		var a:=TAU*float(j)/segments
		var b:=TAU*float(j+1)/segments
		var p:=Vector2(cos(a),sin(a))
		var q:=Vector2(cos(b),sin(b))
		for v in [Vector2.ZERO,p,q]:
			st.set_uv(Vector2(0.5,0.5)+v*0.5)
			st.add_vertex(Vector3(v.x*radius,v.y*radius,0))
	st.generate_normals()
	st.generate_tangents()
	var m:=MeshInstance3D.new()
	m.mesh=st.commit()
	m.material_override=material
	parent.add_child(m)
	return m

func tree(at: Vector3, height: float) -> void:
	var t:=group(self,at)
	primitive(t,"cylinder",Vector3(0,height*0.30,0),Vector3(0.28,height*0.60,0.28),mat("treebark",Color("#725742"),0.92))
	var green:=mat("forest",Color("#244e3e"),0.9)
	var green2:=mat("forest2",Color("#477859"),0.9)
	for tier in 3:
		var x:=sin(float(tier)+at.z)*height*0.022
		primitive(t,"cone",Vector3(x,height*(0.44+float(tier)*0.19),0),Vector3(height*(0.53-float(tier)*0.10),height*0.67,height*(0.48-float(tier)*0.08)),green if tier!=2 else green2,Vector3(0,tier*49,0))
		if quality=="high":
			for side in [-1,1]:
				primitive(t,"sphere",Vector3(side*height*(0.17-tier*0.025),height*(0.34+float(tier)*0.17),0),Vector3(height*0.20,height*0.14,height*0.25),green)

func build_log() -> void:
	var plane:=PlaneMesh.new()
	plane.size=Vector2(20,39)
	plane.subdivide_width=36 if quality=="high" else 10
	plane.subdivide_depth=52 if quality=="high" else 16
	var water_plane:=MeshInstance3D.new()
	water_plane.mesh=plane
	water_plane.position=Vector3(0,-0.25,-7)
	river_material=ShaderMaterial.new()
	river_material.shader=RIVER
	river_material.set_shader_parameter("detail_quality",1.0 if quality=="high" else 0.45 if quality=="medium" else 0.0)
	water_plane.material_override=river_material
	add_child(water_plane)
	var grass:=mat("bank",Color("#5f8352"),0.95)
	landscape(-34,Color("#7a9aa6"),Color("#4e7a63"))
	distant_ridges(-58.0,2.0,Color("#6e8ea6"))
	sky_decor(Vector3(-22,19,-88),8.5,13.5,-54.0)
	var stone:=mat("stone",Color.WHITE,0.92,0,"stone")
	# Layered riverbank with stones, wildflowers, reeds and staggered conifers.
	var bloom_colors:=[Color("#ffd166"),Color("#ff8fab"),Color("#f7f3ff"),Color("#ffb347")]
	for side in [-1,1]:
		primitive(self,"box",Vector3(side*8.3,-0.26,-6),Vector3(6.4,0.8,38),grass)
		primitive(self,"box",Vector3(side*6.0,-0.19,-6),Vector3(1.0,0.66,38),mat("bank_light",Color("#7ba263"),0.95))
		for i in (9 if quality=="high" else 6):
			var z:=2.0-i*4.0
			var x: float=side*(6.2+rng.randf_range(0.0,0.8))
			primitive(self,"sphere",Vector3(x,-0.02,z),Vector3(1.3,0.7,1.1),stone,Vector3(0,rng.randf_range(0,180),0))
			tree(Vector3(side*rng.randf_range(7.3,9.0),0.05,z-1.2),rng.randf_range(2.5,4.4))
		# Reeds and flowers along the water's edge (static decor).
		for i in 12:
			var zf:=3.0-float(i)*2.1
			var rx:float=side*(5.55+rng.randf_range(0.0,0.25))
			primitive(self,"cylinder",Vector3(rx,0.34,zf),Vector3(0.035,0.85,0.035),mat("reed",Color("#6f9a58"),0.9))
			primitive(self,"cylinder",Vector3(rx+0.09*side,0.42,zf+0.12),Vector3(0.03,0.7,0.03),mat("reed2",Color("#8bb56a"),0.9))
			var fc:Color=bloom_colors[i%bloom_colors.size()]
			primitive(self,"sphere",Vector3(rx-0.16*side,0.16,zf-0.2),Vector3(0.14,0.11,0.14),mat("bloom"+str(fc),fc,0.7))
		# Warm paper lanterns strung on short wooden posts.
		for i in 4:
			var zl:=1.0-float(i)*7.2
			var lx:float=side*6.75
			primitive(self,"cylinder",Vector3(lx,0.52,zl),Vector3(0.07,1.06,0.07),mat("post",Color("#6a4b31"),0.9))
			primitive(self,"sphere",Vector3(lx,1.16,zl),Vector3(0.26,0.34,0.26),emissive("lantern",Color("#ffd08a"),1.15,0.5))
	# A stone bridge gives the far river a clear destination.
	var bridge_mat:=mat("bridge",Color("#b9ad9c"),0.88,0,"stone")
	primitive(self,"box",Vector3(0,1.25,-17.0),Vector3(16.0,0.45,2.6),bridge_mat)
	for side in [-1,1]:
		primitive(self,"box",Vector3(side*5.2,0.35,-17.0),Vector3(1.5,2.1,2.2),bridge_mat)
		primitive(self,"box",Vector3(side*8.0,0.1,-17.0),Vector3(3.6,1.2,2.6),bridge_mat)
		for i in 3:
			var bx:float=side*(2.2+float(i)*2.3)
			primitive(self,"cylinder",Vector3(bx,1.72,-16.2),Vector3(0.11,0.55,0.11),bridge_mat)
			primitive(self,"sphere",Vector3(bx,2.06,-16.2),Vector3(0.22,0.26,0.22),emissive("lantern",Color("#ffd08a"),1.15,0.5))
	primitive(self,"box",Vector3(0,1.68,-16.2),Vector3(14.0,0.12,0.16),mat("bridge_rail",Color("#8e7a63"),0.85))
	# Lily pads drift near the banks.
	for i in 8:
		var side:=1 if i%2==0 else -1
		var pz:=2.5-float(i)*1.7
		primitive(self,"cylinder",Vector3(side*(4.5+rng.randf_range(0.0,0.8)),-0.215,pz),Vector3(0.62,0.03,0.62),mat("lily",Color("#3f7d55"),0.8))
		if i%3==0:
			primitive(self,"sphere",Vector3(side*4.6,-0.17,pz+0.08),Vector3(0.14,0.1,0.14),mat("lily_bloom",Color("#ffe6f0"),0.75))
	rotor=group(self,Vector3(0,0.17,0))
	var bark:=mat("bark",Color("#d9c9b6"),0.96,0.0,"bark")
	var grain:=mat("grain",Color("#e0c9a1"),0.96,0,"endgrain")
	grain.cull_mode=BaseMaterial3D.CULL_DISABLED
	primitive(rotor,"cylinder",Vector3.ZERO,Vector3(1.74,5.9,1.74),bark,Vector3(90,0,0))
	for side in [-1,1]:
		var cap:=disc(rotor,0.85,grain)
		cap.position=Vector3(0,0,side*2.975)
		if side<0: cap.rotation.y=PI
		primitive(rotor,"cylinder",Vector3(0,0,side*2.55),Vector3(1.79,0.09,1.79),mat("rope",Color("#a9916a"),0.95),Vector3(90,0,0))
	# A few elongated knots catch light as the log rotates.
	for i in 7:
		var a:=float(i)*2.399
		primitive(rotor,"sphere",Vector3(cos(a)*0.86,sin(a)*0.86,-2.2+float(i)*0.66),Vector3(0.13,0.11,0.39),mat("knot",Color("#6d462d"),0.88))
	rider=make_rig(self,Vector3(0,1.03,0),Color("#d06f3c"))
	var white:=mat("foam",Color("#c1e7e5"),0.52)
	for i in 8:
		var f:=primitive(self,"sphere",Vector3((1 if i%2==0 else -1)*1.05,-0.18,-3.3+i*0.92),Vector3(0.13,0.025,0.65),white)
		foam.append(f)

func build_glass(sim: Sim) -> void:
	var floor_mat:=mat("path",Color("#cdbfa9"),0.66,0,"stone")
	# Individual repeating paving tiles and roadside grass are repositioned, not allocated per frame.
	primitive(self,"box",Vector3(0,-0.4,-16),Vector3(42,0.45,86),mat("park",Color("#4f8a62"),0.95))
	landscape(-55,Color("#88a7ad"),Color("#4e8062"))
	distant_ridges(-62.0,1.5,Color("#7393a8"))
	sky_decor(Vector3(23,18,-86),8.0,13.0,-52.0)
	# A park avenue of trees frames the course on both sides.
	for side in [-1,1]:
		for i in 9:
			var tz:=4.0-float(i)*6.6
			var tx:float=side*(8.6+float(i%2)*1.6)
			tree(Vector3(tx,0.0,tz),2.7+float((i*3)%3)*0.55)
			primitive(self,"box",Vector3(side*6.3,-0.1,tz),Vector3(1.3,0.3,2.4),mat("grass_verge",Color("#6aa173"),0.95))
	var bloom_palette:=[Color("#ff8fab"),Color("#ffd166"),Color("#f5f0ff"),Color("#ff9e6b")]
	for i in 9:
		var tile:=group(self,Vector3(0,-0.08,7-i*6.0))
		primitive(tile,"box",Vector3.ZERO,Vector3(9.1,0.24,5.94),floor_mat)
		for side in [-1,1]:
			primitive(tile,"box",Vector3(side*4.50,0.13,0),Vector3(0.16,0.16,5.9),mat("edge",Color("#efdfb0"),0.72))
			primitive(tile,"box",Vector3(side*1.52,0.13,0),Vector3(0.045,0.028,5.9),mat("lane",Color("#fff3cf"),0.88))
			primitive(tile,"box",Vector3(side*4.95,0.115,-0.02),Vector3(0.18,0.30,5.6),mat("curb",Color("#8d7b64"),0.82))
			primitive(tile,"cylinder",Vector3(side*5.2,0.23,-1.2),Vector3(0.74,0.48,0.74),mat("planter",Color("#c0946f"),0.84))
			primitive(tile,"sphere",Vector3(side*5.2,0.77,-1.2),Vector3(0.94,0.94,0.94),mat("hedge",Color("#3f8459"),0.93))
			var fc:Color=bloom_palette[(i+(0 if side<0 else 2))%bloom_palette.size()]
			primitive(tile,"sphere",Vector3(side*5.2,1.10,-1.45),Vector3(0.26,0.2,0.26),mat("p_bloom"+str(fc),fc,0.7))
			primitive(tile,"sphere",Vector3(side*5.05,1.06,-1.0),Vector3(0.2,0.16,0.2),mat("p_bloom2"+str(fc),bloom_palette[(i+1)%4],0.7))
			# Flower borders along the verge.
			for k in 3:
				var fx:float=side*(5.75+float(k)*0.42)
				var fz:float=-2.1+float((i+k)%5)*1.0
				primitive(tile,"sphere",Vector3(fx,0.14,fz),Vector3(0.16,0.14,0.16),mat("border_bloom"+str(k),bloom_palette[(i+k)%4],0.72))
		# A lamp post every other tile gives warm rhythm to the promenade.
		if i%2==0:
			var ls:float=-1.0 if (i/2)%2==0 else 1.0
			primitive(tile,"cylinder",Vector3(ls*4.72,1.25,0.4),Vector3(0.08,2.2,0.08),mat("lamppost",Color("#2f4658"),0.6,0.3))
			primitive(tile,"sphere",Vector3(ls*4.72,2.42,0.4),Vector3(0.34,0.42,0.34),emissive("lamp",Color("#ffe0a3"),1.25,0.5))
			primitive(tile,"cylinder",Vector3(ls*4.72,2.66,0.4),Vector3(0.46,0.09,0.46),mat("lampcap",Color("#2f4658"),0.6,0.3))
		# Park bench on the opposite side.
		if i%3==1:
			var bs:float=1.0 if (i%2)==0 else -1.0
			primitive(tile,"box",Vector3(bs*5.35,0.42,-0.6),Vector3(0.62,0.1,1.5),mat("bench",Color("#9d6b44"),0.8,0,"wood"))
			primitive(tile,"box",Vector3(bs*5.62,0.72,-0.6),Vector3(0.1,0.52,1.5),mat("bench",Color("#9d6b44"),0.8,0,"wood"))
			for zz in [-1.1,-0.1]:
				primitive(tile,"box",Vector3(bs*5.35,0.25,zz),Vector3(0.5,0.34,0.1),mat("bench_leg",Color("#3c3a3e"),0.7,0.2))
		tiles.append(tile)
	for i in sim.course.size():
		var o:=sim.course[i]
		var node:=group(self,Vector3(float(o.x),0,-float(o.distance)))
		if o.kind=="crate":
			primitive(node,"box",Vector3(0,0.41,0),Vector3(0.95,0.82,0.95),mat("crate",Color.WHITE,0.95,0,"wood"))
			for z in [-0.49,0.49]:
				primitive(node,"box",Vector3(0,0.42,z),Vector3(0.96,0.10,0.05),mat("brace",Color("#745236"),0.9))
		else:
			primitive(node,"box",Vector3(0,0.11,0),Vector3(1.09,0.22,0.75),mat("bump",Color("#cb9450"),0.75))
			for x in [-0.35,0.0,0.35]: primitive(node,"box",Vector3(x,0.225,0),Vector3(0.07,0.025,0.76),mat("bumpdark",Color("#4f5146"),0.9))
		obstacles.append(node)
	tray=group(self,Vector3(0,1.02,0.55))
	var tray_m:=mat("tray",Color("#b58c66"),0.5,0,"wood")
	var rim_m:=mat("trayrim",Color("#8a633f"),0.62,0,"wood")
	primitive(tray,"box",Vector3(0,-0.12,0),Vector3(2.72,0.19,2.02),tray_m)
	for z in [-1.0,1.0]: primitive(tray,"box",Vector3(0,0.005,z),Vector3(2.78,0.14,0.13),rim_m)
	for x in [-1.35,1.35]: primitive(tray,"box",Vector3(x,0.005,0),Vector3(0.14,0.14,1.95),rim_m)
	var glass_m:=mat("glass",Color(0.76,0.94,0.99,0.26),0.075,0.02)
	glass_m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_m.cull_mode=BaseMaterial3D.CULL_DISABLED
	glass_m.render_priority=2
	var rim_glass:=mat("glassrim",Color(0.75,0.93,0.97,0.58),0.1,0.03)
	rim_glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	rim_glass.cull_mode=BaseMaterial3D.CULL_DISABLED
	rim_glass.render_priority=3
	var profile:Array[Vector2]=[Vector2(0.01,0.02),Vector2(0.36,0.02),Vector2(0.42,0.08),Vector2(0.48,1.23),Vector2(0.48,1.31),Vector2(0.44,1.31),Vector2(0.42,1.24),Vector2(0.40,0.11),Vector2(0.01,0.10)]
	glass_shell=lathe(tray,profile,glass_m,"glass")
	lathe(tray,[Vector2(0.45,1.27),Vector2(0.49,1.27),Vector2(0.49,1.32),Vector2(0.44,1.32),Vector2(0.44,1.27),Vector2(0.45,1.27)],rim_glass,"glassrim")
	liquid_material=mat("liquid",Color(0.10,0.62,0.80,0.90),0.12,0.05)
	liquid_material.emission_enabled=true
	liquid_material.emission=Color(0.05,0.42,0.58)
	liquid_material.emission_energy_multiplier=0.35
	liquid_material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	liquid_material.cull_mode=BaseMaterial3D.CULL_DISABLED
	liquid_material.render_priority=1
	liquid_mesh=ArrayMesh.new()
	liquid=MeshInstance3D.new()
	liquid.mesh=liquid_mesh
	liquid.material_override=liquid_material
	tray.add_child(liquid)

func rebuild_liquid(sim: Sim) -> void:
	# Tilted top plane is clipped to the vessel. Bottom-to-top closed mesh.
	var level:=sim.liquid_height()
	var slope:=sim.slosh
	if absf(level-last_liquid_level)<0.002 and (slope-last_surface).length()<0.005: return
	last_liquid_level=level
	last_surface=slope
	liquid_updates+=1
	liquid.visible=sim.water>0.01
	if not liquid.visible: return
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n:=segments
	# A slight taper matches the glass inner wall; the top is updated at 20 Hz.
	var bottom_radius:=0.397
	var top_radius:=0.41
	for i in n:
		var a:=TAU*float(i)/n
		var b:=TAU*float(i+1)/n
		var xz0:=Vector2(cos(a),sin(a))*top_radius
		var xz1:=Vector2(cos(b),sin(b))*top_radius
		var p0:=Vector3(xz0.x,clampf(level+slope.dot(xz0),Sim.GLASS_BOTTOM,Sim.GLASS_RIM),xz0.y)
		var p1:=Vector3(xz1.x,clampf(level+slope.dot(xz1),Sim.GLASS_BOTTOM,Sim.GLASS_RIM),xz1.y)
		var q0:=Vector3(cos(a)*bottom_radius,Sim.GLASS_BOTTOM,sin(a)*bottom_radius)
		var q1:=Vector3(cos(b)*bottom_radius,Sim.GLASS_BOTTOM,sin(b)*bottom_radius)
		for v in [q0,q1,p0,q1,p1,p0,Vector3(0,clampf(level,Sim.GLASS_BOTTOM,Sim.GLASS_RIM),0),p0,p1]:
			st.add_vertex(v)
	st.generate_normals()
	liquid_mesh.clear_surfaces()
	st.commit(liquid_mesh)

func build_pan() -> void:
	primitive(self,"box",Vector3(0,-0.22,4.5),Vector3(17,0.44,18),mat("counter",Color("#cfa27e"),0.6,0,"wood"))
	var iron:=mat("iron",Color.WHITE,0.38,0.56,"iron")
	var outer:=mat("outer",Color("#303d43"),0.34,0.62)
	# Warm kitchen counter and a tiled backsplash.
	primitive(self,"box",Vector3(0,1.0,-4.2),Vector3(17,3.0,0.27),mat("backsplash",Color("#eadfc9"),0.62))
	for x in range(-5,6):
		primitive(self,"box",Vector3(x,1.0,-4.05),Vector3(0.03,2.0,0.03),mat("grout",Color("#cfbfa3"),0.90))
	for h in [0.5,1.0,1.5]:
		primitive(self,"box",Vector3(0,h,-4.05),Vector3(11,0.03,0.03),mat("grout",Color("#cfbfa3"),0.90))
	# A sunny window and a row of warm accent tiles.
	primitive(self,"box",Vector3(0,1.62,-4.04),Vector3(4.0,1.62,0.1),mat("win_frame",Color("#8a6a4a"),0.7,0.05,"wood"))
	primitive(self,"box",Vector3(0,1.62,-3.99),Vector3(3.56,1.2,0.05),emissive("win_sky",Color("#7fc4ee"),0.32,0.4))
	primitive(self,"box",Vector3(0,1.86,-3.95),Vector3(3.56,0.32,0.04),emissive("win_sunset",Color("#ffd58a"),0.45,0.4))
	primitive(self,"box",Vector3(0,1.62,-3.94),Vector3(0.09,1.24,0.06),mat("win_frame",Color("#8a6a4a"),0.7,0.05,"wood"))
	primitive(self,"box",Vector3(0,1.62,-3.94),Vector3(3.6,0.08,0.06),mat("win_frame",Color("#8a6a4a"),0.7,0.05,"wood"))
	for i in 6:
		var tc:Color=["#ef9a7a","#f6c56b","#8fd0c4","#e8b4c8","#a7c4e8","#f2d79e"][i]
		primitive(self,"box",Vector3(-3.9+float(i)*0.62,0.42,-4.04),Vector3(0.5,0.5,0.05),mat("accent_tile"+str(i),tc,0.55))
	# Hanging copper utensils beside the window.
	for i in 3:
		var ux:float=2.45+float(i)*0.42
		primitive(self,"cylinder",Vector3(ux,1.9,-3.92),Vector3(0.035,1.1,0.035),mat("utensil",Color("#3a3f46"),0.4,0.5))
		primitive(self,"sphere",Vector3(ux,1.3,-3.92),Vector3(0.22,0.3,0.06),mat("utensil_head",Color("#b9c2c8"),0.28,0.75))
	# Compact stove with a brass burner ring right under the pan.
	primitive(self,"box",Vector3(0,0.36,-0.1),Vector3(4.9,0.72,3.7),mat("stove_body",Color("#2b343b"),0.42,0.35))
	primitive(self,"box",Vector3(0,0.735,-0.1),Vector3(5.0,0.035,3.8),mat("cooktop",Color("#1e262c"),0.22,0.45))
	primitive(self,"cylinder",Vector3(0,0.755,0),Vector3(2.9,0.02,2.9),mat("burner_ring",Color("#4a3a30"),0.4,0.4))
	primitive(self,"cylinder",Vector3(0,0.762,0),Vector3(1.55,0.012,1.55),emissive("burner",Color("#ff8a3c"),0.30,0.6))
	for i in 4:
		primitive(self,"cylinder",Vector3(1.85+float(i)*0.38,0.50,1.62),Vector3(0.2,0.07,0.2),mat("knob",Color("#d8dde1"),0.4,0.3))
	# A copper kettle resting on the back burner.
	primitive(self,"sphere",Vector3(-2.0,1.08,-2.1),Vector3(1.15,0.9,1.15),mat("kettle",Color("#c46a3e"),0.32,0.55))
	primitive(self,"sphere",Vector3(-2.0,1.56,-2.1),Vector3(0.26,0.16,0.26),mat("kettle_knob",Color("#2a2f33"),0.4,0.3))
	primitive(self,"cylinder",Vector3(-2.0,1.36,-2.1),Vector3(0.08,1.15,0.08),mat("kettle_handle",Color("#2a2f33"),0.45,0.3),Vector3(0,0,0))
	primitive(self,"cone",Vector3(-1.35,1.18,-2.1),Vector3(0.32,0.5,0.32),mat("kettle_spout",Color("#c46a3e"),0.32,0.55),Vector3(0,0,70))
	iron.cull_mode=BaseMaterial3D.CULL_DISABLED
	# Concave revolved pan with shallow curved sides and rolled lip, open at the top.
	pan=group(self,Vector3(0,0.86,0))
	var profile:Array[Vector2]=[Vector2(0.01,-0.10),Vector2(1.08,-0.10),Vector2(1.30,-0.04),Vector2(1.48,0.12),Vector2(1.53,0.22),Vector2(1.48,0.25),Vector2(1.42,0.17),Vector2(1.27,0.03),Vector2(1.04,0.0),Vector2(0.01,0.0)]
	lathe(pan,profile,iron,"pan")
	primitive(pan,"box",Vector3(0,0.04,1.77),Vector3(0.28,0.15,0.65),outer)
	primitive(pan,"sphere",Vector3(0,0.045,2.43),Vector3(0.39,0.24,1.05),mat("handle",Color("#222c30"),0.59))
	for z in [1.40,1.58]: primitive(pan,"sphere",Vector3(0,0.15,z),Vector3(0.12,0.05,0.12),mat("rivets",Color("#a6b1b5"),0.26,0.75))
	food=group(self,Vector3(0,0.97,0))
	var edge:=mat("cake_edge",Color("#c98236"),0.62)
	var cake_top:=mat("cake_top",Color("#ffe3b0"),0.66,0,"pancake")
	var cake_back:=mat("cake_back",Color("#ffe9c2"),0.68,0,"toast")
	# Rounded pancake edges with individually toasted face materials.
	var side_profile:Array[Vector2]=[Vector2(0.57,-0.067),Vector2(0.65,-0.035),Vector2(0.67,0.0),Vector2(0.64,0.04),Vector2(0.57,0.069)]
	lathe(food,side_profile,edge,"cake_edge")
	primitive(food,"cylinder",Vector3(0,0.06,0),Vector3(1.18,0.035,1.18),cake_top)
	primitive(food,"cylinder",Vector3(0,-0.06,0),Vector3(1.18,0.035,1.18),cake_back)
	# Butter pat and berries make the stack look appetizing.
	primitive(food,"box",Vector3(0.12,0.125,0.06),Vector3(0.2,0.07,0.2),mat("butter",Color("#ffe27a"),0.42,0.0))
	primitive(food,"sphere",Vector3(-0.26,0.105,0.14),Vector3(0.13,0.1,0.13),mat("berry",Color("#c23852"),0.35,0.05))
	primitive(food,"sphere",Vector3(-0.12,0.10,0.26),Vector3(0.11,0.09,0.11),mat("berry2",Color("#8e2f5c"),0.35,0.05))
	# Kitchen details kept away from play area.
	for x in [-3.5,3.5]:
		primitive(self,"box",Vector3(x,0.04,-2.5),Vector3(1.4,0.18,0.95),mat("board",Color("#ad8258"),0.82,0,"wood"))
		for i in 3: primitive(self,"sphere",Vector3(x-0.42+i*0.40,0.29,-2.5),Vector3(0.39,0.48,0.36),mat("egg",Color("#f0d8b4"),0.65))
	# Stacked plates, a fruit bowl and a hanging striped towel.
	for i in 4:
		primitive(self,"cylinder",Vector3(3.6,0.08+float(i)*0.055,-1.6),Vector3(1.15,0.05,1.15),mat("plate",Color("#f4efe6"),0.35,0.05))
		primitive(self,"cylinder",Vector3(3.6,0.105+float(i)*0.055,-1.6),Vector3(0.82,0.005,0.82),mat("plate_rim",Color("#8fd0c4"),0.4))
	for item in [[-1.9,0.22,-1.7,0.42,"#f4b84a"],[-1.55,0.2,-1.55,0.36,"#e2603f"],[-1.85,0.22,-1.25,0.38,"#8fc45c"]]:
		primitive(self,"sphere",Vector3(item[0],item[1],item[2]),Vector3(item[3],item[3],item[3]),mat("fruit"+str(item[4]),Color(item[4]),0.55))
	primitive(self,"cylinder",Vector3(-1.75,0.08,-1.5),Vector3(1.25,0.16,1.25),mat("bowl",Color("#e8ddd0"),0.4,0.02))
	primitive(self,"box",Vector3(-2.9,0.62,-4.01),Vector3(0.72,0.95,0.05),mat("towel",Color("#e07a6a"),0.9,0,"cloth"))
	primitive(self,"box",Vector3(-2.9,0.78,-3.985),Vector3(0.72,0.12,0.04),mat("towel_stripe",Color("#fbe9dd"),0.9))
	# Warm overhead kitchen light.
	var lamp:=OmniLight3D.new()
	lamp.position=Vector3(0,2.9,1.6)
	lamp.light_color=Color("#ffd9ab")
	lamp.light_energy=1.15
	lamp.omni_range=9.5
	lamp.omni_attenuation=1.1
	add_child(lamp)

func build_tower(sim: Sim) -> void:
	primitive(self,"box",Vector3(0,-0.35,-8),Vector3(42,0.68,48),mat("court",Color("#5f9b74"),0.9))
	landscape(-29,Color("#86a8b0"),Color("#4d8266"))
	distant_ridges(-44.0,1.2,Color("#7395a9"))
	sky_decor(Vector3(19,17,-70),7.6,12.5,-44.0)
	# Festival arena: concentric stage rings, flags, stands and floodlights.
	primitive(self,"cylinder",Vector3(0,0.01,0),Vector3(7.6,0.16,7.6),mat("stage_ring",Color("#3d8a80"),0.8))
	primitive(self,"cylinder",Vector3(0,0.04,0),Vector3(5.4,0.20,5.4),mat("mat",Color("#d6b27c"),0.78))
	primitive(self,"cylinder",Vector3(0,0.15,0),Vector3(1.25,0.02,1.25),mat("mat_center",Color("#49b9a5"),0.7))
	var boundary:=mat("matline",Color("#fff0cf"),0.85)
	for j in 24:
		var a:=TAU*j/24.0
		primitive(self,"box",Vector3(cos(a)*1.85,0.162,sin(a)*1.85),Vector3(0.11,0.012,0.22),boundary,Vector3(0,-rad_to_deg(a),0))
	var floor_body:=StaticBody3D.new()
	add_child(floor_body)
	floor_body.position=Vector3(0,-0.4,0)
	var cs:=CollisionShape3D.new()
	var sh:=BoxShape3D.new()
	sh.size=Vector3(22,0.8,18)
	cs.shape=sh
	floor_body.add_child(cs)
	for side in [-1,1]:
		for i in 4:
			var x: float=side*(5.2+i%2*1.25)
			tree(Vector3(x,0,-2.3-float(i)*2.0),3.2+float(i%2)*0.4)
	# Colourful flag banners around the stage.
	var flag_colors:=[Color("#ef7a62"),Color("#4db6d6"),Color("#f3c55a"),Color("#b88ae0")]
	for side in [-1,1]:
		for i in 3:
			var fx:float=side*(3.7+float(i)*0.4)
			var fz:float=-2.4-float(i)*1.6
			primitive(self,"cylinder",Vector3(fx,1.6,fz),Vector3(0.08,3.2,0.08),mat("flagpole",Color("#e8eef0"),0.5,0.2))
			var flag:=primitive(self,"box",Vector3(fx-0.32*side,2.55,fz),Vector3(0.56,0.72,0.04),mat("flag"+str(i)+str(side),flag_colors[(i+(0 if side<0 else 2))%4],0.8,0,"cloth"))
			flag.rotation.y=0.2*side
	# Spectator stands with a cheery crowd.
	for side in [-1,1]:
		for tier in 3:
			var zz:=float(tier)*1.3
			var yy:=0.35+float(tier)*0.55
			primitive(self,"box",Vector3(0,yy,-8.6-zz),Vector3(15.0,0.5,1.2),mat("stand"+str(tier),Color("#3d5f74").lerp(Color("#6e8ea3"),tier*0.3),0.85))
			for c in 9:
				if (c+tier+side)%2==0:
					var col:Color=flag_colors[(c+tier)%4]
					primitive(self,"sphere",Vector3(-6.4+float(c)*1.6,yy+0.62,-8.6-zz),Vector3(0.72,0.78,0.66),mat("crowd"+str(c%4),col,0.8))
	# Floodlight towers.
	for side in [-1,1]:
		for i in 2:
			var lx:float=side*6.6
			var lz:float=-5.4-float(i)*1.8
			primitive(self,"cylinder",Vector3(lx,1.9,lz),Vector3(0.12,3.8,0.12),mat("tower_pole",Color("#31495b"),0.55,0.3))
			primitive(self,"box",Vector3(lx,3.85,lz),Vector3(1.1,0.5,0.35),mat("tower_lamp",Color("#33495a"),0.5,0.3))
			primitive(self,"sphere",Vector3(lx,3.85,lz+0.2),Vector3(0.72,0.34,0.2),emissive("flood",Color("#fff2c4"),1.4,0.4))
	# Balloons drifting over the field.
	var balloon_colors:=[Color("#ff8a8a"),Color("#ffd166"),Color("#6fd6e8"),Color("#c79bff"),Color("#8ee6a8"),Color("#ffb07a")]
	for i in 7:
		var bx:float=-8.0+float(i)*2.7
		var by:float=5.2+float(i%3)*1.0
		primitive(self,"sphere",Vector3(bx,by,-10.5-float(i%2)*1.6),Vector3(1.1,1.35,1.1),mat("balloon"+str(i),balloon_colors[i%6],0.55))
		primitive(self,"cylinder",Vector3(bx,by-0.95,-10.5-float(i%2)*1.6),Vector3(0.02,1.0,0.02),mat("balloon_string",Color("#f4f7f8"),0.8))
	for i in sim.tower_count: append_rig(i)
	last_tower_count=sim.tower_count

func limb(parent: Node3D, material: Material, thickness: float) -> MeshInstance3D:
	return primitive(parent,"cylinder",Vector3.ZERO,Vector3(thickness,1.0,thickness),material)
func link(node: MeshInstance3D, a: Vector3,b: Vector3,thick: float) -> void:
	var d:=b-a
	node.position=(a+b)*0.5
	node.quaternion=Quaternion(Vector3.UP,d.normalized()) if d.length()>0.001 else Quaternion.IDENTITY
	node.scale=Vector3(thick,maxf(0.01,d.length()),thick)

func make_rig(parent: Node3D, at: Vector3, shirt_color: Color) -> Dictionary:
	var g:=group(parent,at)
	var skin:=mat("skin",Color("#d7a27e"),0.83)
	var shirt:=mat("shirt"+str(shirt_color),shirt_color,0.89,0,"cloth")
	var pants:=mat("pants",Color("#273c50"),0.87,0,"cloth")
	var hair:=mat("hair",Color("#302c29"),0.94)
	var shoe:=mat("shoe",Color("#e3e7e8"),0.7)
	var upper:=group(g)
	primitive(upper,"sphere",Vector3(0,1.04,0),Vector3(0.52,0.67,0.29),shirt)
	primitive(upper,"sphere",Vector3(0,0.78,0),Vector3(0.40,0.27,0.30),pants)
	primitive(upper,"cylinder",Vector3(0,1.36,0),Vector3(0.16,0.18,0.16),skin)
	primitive(upper,"sphere",Vector3(0,1.58,0),Vector3(0.34,0.40,0.32),skin)
	primitive(upper,"sphere",Vector3(0,1.69,-0.025),Vector3(0.35,0.25,0.33),hair)
	primitive(upper,"sphere",Vector3(0,1.56,0.158),Vector3(0.052,0.065,0.052),skin)
	primitive(upper,"sphere",Vector3(0,1.50,0.151),Vector3(0.065,0.018,0.022),mat("mouth",Color("#875b4e"),0.85))
	for side in [-1,1]:
		primitive(upper,"sphere",Vector3(side*0.17,1.58,0),Vector3(0.065,0.11,0.075),skin)
		primitive(upper,"sphere",Vector3(side*0.065,1.60,0.147),Vector3(0.035,0.033,0.02),hair)
	var arms:Array=[]
	var legs:Array=[]
	var hands:Array=[]
	var shoes:Array=[]
	for side in [-1,1]:
		arms.append([limb(g,shirt,0.17),limb(g,skin,0.135)])
		legs.append([limb(g,pants,0.21),limb(g,pants,0.17)])
		hands.append(primitive(g,"sphere",Vector3.ZERO,Vector3(0.14,0.17,0.13),skin))
		shoes.append(primitive(g,"sphere",Vector3(side*0.27,0.085,0.065),Vector3(0.22,0.15,0.40),shoe))
	var rig:Dictionary={"root":g,"upper":upper,"arms":arms,"legs":legs,"hands":hands,"shoes":shoes}
	pose_rig(rig,Vector2.ZERO,0.0,0.0)
	return rig

func pose_rig(rig: Dictionary, lean: Vector2, phase: float, crouch: float, support: bool=false) -> void:
	var l:=lean.limit_length(0.45)
	var hips:=Vector3(l.x*0.18,0.82-crouch*0.10,l.y*0.14)
	var shift:=Vector3(l.x*0.37,-crouch*0.10,l.y*0.26)
	var upper:Node3D=rig.upper
	upper.position=shift
	upper.rotation=Vector3(l.y*0.13,0,-l.x*0.20)
	for idx in 2:
		var side:=float(-1 if idx==0 else 1)
		var foot:=Vector3(side*0.27,0.11,0.06)
		var hip:=hips+Vector3(side*0.135,0,0)
		var knee:=hip.lerp(foot,0.51)+Vector3(0,0,0.06+crouch*0.11)
		link(rig.legs[idx][0],hip,knee,0.21)
		link(rig.legs[idx][1],knee,foot,0.17)
		var shoulder:=Vector3(side*0.24,1.22,0)+shift
		var elbow:=shoulder+Vector3(side*0.27,0.04+sin(phase*2.0+side)*0.06-l.x*side*0.15,0.06)
		var hand:=elbow+Vector3(side*0.26,0.10-l.x*side*0.30,0.06+l.y*0.24)
		if support:
			elbow=shoulder+Vector3(side*0.24,0.05,0.06)
			hand=shoulder+Vector3(side*0.09,0.24,0.07)
		link(rig.arms[idx][0],shoulder,elbow,0.17)
		link(rig.arms[idx][1],elbow,hand,0.135)
		rig.hands[idx].position=hand

func append_rig(index: int) -> void:
	var colors: Array[Color]=[Color("#d66e4d"),Color("#497e9b"),Color("#ceab58"),Color("#568b70"),Color("#a96a91")]
	rigs.append(make_rig(self,Vector3(0,0.16+index*Sim.PERSON_H,0),colors[index%colors.size()]))

func set_active(active: bool) -> void:
	is_active=active
	for b in collapsed_bodies:
		if is_instance_valid(b): b.freeze=not active

func begin_collapse(sim: Sim) -> void:
	terminal_started=true
	end_clock=0.0
	if kind=="tower":
		# Only collapse bodies activate Godot's real rigidbody solver. During balance,
		# analytic coupled links keep control responsive and deterministic.
		for i in rigs.size():
			var g:Node3D=rigs[i].root
			var b:=RigidBody3D.new()
			b.mass=1.0
			b.linear_damp=0.35
			b.angular_damp=0.45
			b.continuous_cd=true
			b.freeze=not is_active
			add_child(b)
			b.global_position=g.global_position+Vector3.UP*0.68
			var cs:=CollisionShape3D.new()
			var sh:=CapsuleShape3D.new()
			sh.radius=0.28
			sh.height=1.20
			cs.shape=sh
			b.add_child(cs)
			g.reparent(b,true)
			b.linear_velocity=Vector3(sim.tower_com.x*1.1+sim.tower_vels[i].x,0.1,sim.tower_com.y*1.1+sim.tower_vels[i].y)
			b.angular_velocity=Vector3(sim.tower_com.y,0.25,-sim.tower_com.x)*1.5
			collapsed_bodies.append(b)
	elif kind=="log":
		spawn_particles(rotor.position+Vector3(sim.player.x,0.1,sim.player.y),14,1.6,Color("#d6f6f8"))

func spawn_particles(at: Vector3, n: int, strength: float, tint: Color) -> void:
	var started:=0
	for p in particles:
		if started>=n: break
		if float(p.life)>0: continue
		var node:Node3D=p.node
		node.position=at
		node.visible=true
		node.material_override=mat("p_"+str(tint),tint,0.42)
		p.velocity=Vector3(rng.randf_range(-1.0,1.0)*strength,rng.randf_range(0.8,1.6)*strength,rng.randf_range(-1.0,1.0)*strength)
		p.life=rng.randf_range(0.35,0.65)
		started+=1

func tick_particles(dt: float) -> void:
	for p in particles:
		if float(p.life)<=0: continue
		p.life=float(p.life)-dt
		var node:Node3D=p.node
		var vel:Vector3=p.velocity
		vel.y-=9.81*dt
		p.velocity=vel
		node.position+=vel*dt
		node.visible=float(p.life)>0.0

func update(sim: Sim, dt: float) -> void:
	frame+=1
	if sim.terminal and not sim.won and not terminal_started: begin_collapse(sim)
	if terminal_started: end_clock+=dt
	match kind:
		"log":
			river_material.set_shader_parameter("t",sim.elapsed+end_clock)
			rotor.position.y=0.17+sim.log_heave
			rotor.rotation=Vector3(sim.log_pitch,0,-sim.log_roll)
			var g:Node3D=rider.root
			var x:=clampf(sim.player.x,-0.85,0.85)
			var y:=rotor.position.y+sqrt(maxf(0.02,0.87*0.87-x*x))
			var at:=Vector3(sim.player.x,y,sim.player.y)
			if terminal_started:
				at+=Vector3(signf(sim.player.x+0.001)*end_clock*0.8,-end_clock*end_clock*2.2,0.0)
				g.rotation.z=-signf(sim.player.x+0.001)*minf(end_clock*2.5,1.6)
			else: g.rotation=Vector3.ZERO
			g.position=at
			pose_rig(rider,Vector2(-sim.log_roll*0.7-sim.player_vel.x*0.12,-sim.player_vel.y*0.15),sim.elapsed,sim.danger)
			for i in foam.size():
				foam[i].position.z=fposmod(float(i)*0.92+sim.elapsed*1.7,7.1)-3.55
				foam[i].position.x=(1 if i%2==0 else -1)*(1.05+0.16*sin(sim.elapsed*3+i))
		"glass":
			tray.position.x=sim.player.x
			tray.rotation=Vector3(sim.tray_angle.y,0,sim.tray_angle.x)
			if frame%3==1 or dt==0: rebuild_liquid(sim)
			for i in tiles.size():
				tiles[i].position.z=fposmod(sim.distance+float(i)*6.0,54.0)-47.0
			for i in obstacles.size():
				var z:=sim.distance-float(sim.course[i].distance)
				obstacles[i].position.z=z
				obstacles[i].visible=z>-46.0 and z<8.0
			particle_clock-=dt
			if sim.spill>0.06 and particle_clock<=0.0:
				particle_clock=0.09
				var direction:=sim.slosh.normalized() if sim.slosh.length()>0.01 else Vector2.RIGHT
				var at:=tray.to_global(Vector3(direction.x*0.44,Sim.GLASS_RIM,direction.y*0.44))
				spawn_particles(to_local(at),2,0.85,Color("#7bd3ec"))
		"pan":
			pan.position=Vector3(sim.pan_offset.x,0.86,sim.pan_offset.y)
			pan.rotation=Vector3(-sim.pan_angle.y,0,-sim.pan_angle.x)
			food.position=Vector3(sim.food.x,sim.food.y+0.86,sim.food.z)
			food.rotation=Vector3(sim.food_angle,0,0)
			if not sim.airborne: food.rotation+=Vector3(-sim.pan_angle.y,0,-sim.pan_angle.x)
			if terminal_started: 
				food.position.y=maxf(0.12,food.position.y-end_clock*end_clock*2.0)
				food.rotation.x+=end_clock*2.0
		"tower":
			if not terminal_started:
				while rigs.size()<sim.tower_count: append_rig(rigs.size())
				var offset:=Vector2.ZERO
				for i in rigs.size():
					var rig:Dictionary=rigs[i]
					var g:Node3D=rig.root
					var d:Vector2=sim.tower_offsets[i]
					g.position=Vector3(offset.x,0.16+i*Sim.PERSON_H,offset.y)
					g.rotation=Vector3(d.y/Sim.PERSON_H,0,-d.x/Sim.PERSON_H)
					pose_rig(rig,d*0.45,sim.elapsed+i*0.33,sim.danger*0.45,i<rigs.size()-1)
					offset+=d
				last_tower_count=sim.tower_count
	tick_particles(dt)
