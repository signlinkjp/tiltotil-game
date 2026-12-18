extends Node3D
# Original procedural assets (v3): Minecraft-style voxel / block world.
# Every character, prop, obstacle and natural object is built from cubes and
# square lit blocks with sharp 16x16 pixel textures (TEXTURE_FILTER_NEAREST).
# Shared meshes/materials stay bounded for mobile; zero per-frame allocations.
const Sim = preload("res://scripts/balance_sim.gd")
const Voxel = preload("res://scripts/voxel_style.gd")
const RIVER = preload("res://assets/river.gdshader")
const TEXMAP = {
	"bark": "log", "endgrain": "log_top", "iron": "iron", "pancake": "pancake",
	"toast": "toast", "wood": "plank", "stone": "stone", "cloth": "cloth",
	"rock": "stone", "board": "board", "ski": "ski", "alpine_rock": "stone"}
const TINTED = ["cloth", "checker", "stripe"]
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
var _mat_quality: Dictionary = {}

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
		var d:= primitive(self,"box",Vector3.ZERO,Vector3.ONE*0.07,mat("drop",Color("#a2e7f5"),0.19,0.10))
		d.visible=false
		particles.append({"node":d,"velocity":Vector3.ZERO,"life":0.0})
	update(sim,0.0)

func mat(key: String, color: Color, roughness: float=0.7, metallic: float=0.0, texture_id: String="", tile: float=1.0) -> StandardMaterial3D:
	if not mat_cache.has(key):
		var m:=StandardMaterial3D.new()
		m.roughness=roughness
		m.metallic=metallic
		var tex_name: String = TEXMAP.get(texture_id, texture_id)
		if tex_name!="" and Voxel.has_tex(tex_name):
			if tex_name in TINTED:
				m.albedo_color=color
			else:
				m.albedo_color=Color.WHITE
			Voxel.apply(m,tex_name,tile)
		else:
			m.albedo_color=color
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

func emissive(key: String, color: Color, energy: float, rough: float=0.45, texture_id: String="") -> StandardMaterial3D:
	if not mat_cache.has(key):
		var m:=mat(key,color,rough,0.0,texture_id)
		m.emission_enabled=true
		m.emission=color
		m.emission_energy_multiplier=energy
	return mat_cache[key]

# --- voxel sky & landscape helpers -----------------------------------------

func sun_disc(at: Vector3, radius: float, color: Color) -> void:
	# Square sun block with layered glow blocks (kept as a crisp Minecraft sun).
	var sun:=primitive(self,"box",at,Vector3.ONE*radius,emissive("sundisc"+str(color),color,1.4,0.5,"gold"))
	sun.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in 2:
		var halo:=primitive(self,"box",at,Vector3.ONE*radius*(1.35+0.35*k),emissive("sunhalo",color,0.16,0.6))
		halo.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func cloud(at: Vector3, scale_factor: float) -> void:
	# Stacked white wool cubes instead of soft spheres.
	var m:=mat("cloud_soft",Color("#f5fafc"),0.96,0.0,"cloth")
	m.emission_enabled=true
	m.emission=Color("#dcecf6")
	m.emission_energy_multiplier=0.26
	var c:=group(self,at)
	c.scale=Vector3.ONE*scale_factor
	for item in [[-2.4,0.0,0.0,3.2,1.2,1.9],[0.1,0.35,0.2,4.0,1.6,2.2],[2.6,0.05,-0.1,2.8,1.15,1.8],[0.9,0.7,0.5,2.4,1.0,1.6],[1.1,-0.15,0.6,2.6,0.95,1.5]]:
		var puff:=primitive(c,"box",Vector3(item[0],item[1],item[2]),Vector3(item[3],item[4],item[5]),m)
		puff.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func sky_decor(sun_at: Vector3, sun_size: float, cloud_level: float, cloud_depth: float) -> void:
	sun_disc(sun_at, sun_size*0.72, Color("#ffe9b0"))
	for i in 4:
		cloud(Vector3(-16.0+float(i)*11.0, cloud_level+float(i%2)*1.6, cloud_depth-float(i)*7.0), 1.0+float(i%2)*0.35)

func distant_ridges(z_far: float, base_y: float, tint: Color) -> void:
	# Stepped voxel hills on the horizon.
	var far:=mat("ridge_far"+str(tint),tint,0.96,0.0,"stone")
	for i in 6:
		var x:float=-30.0+float(i)*12.0
		var z:float=z_far-float(i%2)*8.0
		var h:float=6.0+float(i%3)*2.6
		primitive(self,"box",Vector3(x,base_y-2.0+h*0.5,z),Vector3(11.0,h,12.0),far)
		primitive(self,"box",Vector3(x+2.2-float(i%2)*4.0,base_y-2.0+h+h*0.2,z-1.0),Vector3(6.0,h*0.42,7.0),far)

# Square ring sampling (clockwise, +x -> +z) so lathed vessels look like blocky
# glass / pans while keeping ArrayMesh outputs and mesh_cache keys intact.
func _sq(a: float, r: float) -> Vector2:
	var sector:=int(floor(a)) % 4
	var t: float = a - floorf(a)
	match sector:
		0: return Vector2(r, lerpf(-r,r,t))
		1: return Vector2(lerpf(r,-r,t), r)
		2: return Vector2(-r, lerpf(r,-r,t))
		_: return Vector2(lerpf(-r,r,t), -r)

func lathe(parent: Node3D, profile: Array[Vector2], material: Material, name_key: String) -> MeshInstance3D:
	if not mesh_cache.has(name_key):
		var st:=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var steps:=maxi(2,segments/4)
		var m_count:=steps*4
		for i in range(profile.size()-1):
			var p:=profile[i]
			var q:=profile[i+1]
			# Horizontal rings (pan floor, glass foot) use planar block UVs so the
			# pixel texture tiles as squares instead of radial streaks.
			var flat_seg:=absf(p.y-q.y)<0.0001 and absf(p.x-q.x)>0.05
			for j in m_count:
				var a0:=4.0*float(j)/float(m_count)
				var a1:=4.0*float(j+1)/float(m_count)
				var d0:=_sq(a0,1.0)
				var d1:=_sq(a1,1.0)
				var v0:=Vector3(d0.x*p.x,p.y,d0.y*p.x)
				var v1:=Vector3(d1.x*p.x,p.y,d1.y*p.x)
				var v2:=Vector3(d0.x*q.x,q.y,d0.y*q.x)
				var v3:=Vector3(d1.x*q.x,q.y,d1.y*q.x)
				var u0:=float(j)/float(m_count)*4.0
				var u1:=float(j+1)/float(m_count)*4.0
				var h0:=float(i)/float(profile.size()-1)
				var h1:=float(i+1)/float(profile.size()-1)
				var uv0:=Vector2(v0.x,v0.z)*0.9 if flat_seg else Vector2(u0,h0)
				var uv1:=Vector2(v1.x,v1.z)*0.9 if flat_seg else Vector2(u1,h0)
				var uv2:=Vector2(v2.x,v2.z)*0.9 if flat_seg else Vector2(u0,h1)
				var uv3:=Vector2(v3.x,v3.z)*0.9 if flat_seg else Vector2(u1,h1)
				for item in [[v0,uv0],[v1,uv1],[v2,uv2],[v1,uv1],[v3,uv3],[v2,uv2]]:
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
	var far:=mat("hills_far",color,0.96,0.0,"stone")
	var near:=mat("hills_near",green,0.96,0.0,"grass_top")
	primitive(self,"box",Vector3(0,-0.86,depth-2.0),Vector3(66,0.85,25),near)
	for i in 6:
		var x:float=-25.0+float(i)*10.0
		var h:float=5.0+float(i%3)*1.8
		primitive(self,"box",Vector3(x,-2.0+h*0.5,depth-5.0),Vector3(10.0,h,11.0),far)
		primitive(self,"box",Vector3(x+3.0,-2.0+(h*0.5)*0.5,depth+2.0),Vector3(9.0,h*0.5,9.0),near)

func disc(parent: Node3D, radius: float, material: Material) -> MeshInstance3D:
	# Kept for compatibility: flat voxel cap square.
	return primitive(parent,"box",Vector3.ZERO,Vector3(radius*2.0,0.05,radius*2.0),material)

func tree(at: Vector3, height: float) -> void:
	# Chunky spruce: square log trunk + stacked leaf cubes.
	var t:=group(self,at)
	var log_m:=mat("treebark",Color.WHITE,0.92,0.0,"log")
	primitive(t,"box",Vector3(0,height*0.30,0),Vector3(0.42,height*0.60,0.42),log_m)
	var green:=mat("forest",Color.WHITE,0.9,0.0,"leaf")
	var green2:=mat("forest2",Color.WHITE,0.9,0.0,"leaf")
	for tier in 3:
		var x:=sin(float(tier)+at.z)*height*0.022
		var w:float=height*(0.56-float(tier)*0.13)
		var y:float=height*(0.48+float(tier)*0.18)
		primitive(t,"box",Vector3(x,y,0),Vector3(w,height*0.32,w),green if tier!=2 else green2)
		if quality=="high":
			for side in [-1,1]:
				primitive(t,"box",Vector3(x+side*w*0.36,y-height*0.02,0),Vector3(w*0.42,height*0.20,w*0.72),green)
				primitive(t,"box",Vector3(x,y-height*0.02,side*w*0.36),Vector3(w*0.72,height*0.20,w*0.42),green)

# --- 1. Log balance -------------------------------------------------------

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
	var grass:=mat("bank",Color.WHITE,0.95,0.0,"grass_side",4.0)
	landscape(-34,Color("#7a9aa6"),Color("#4e7a63"))
	distant_ridges(-58.0,2.0,Color("#6e8ea6"))
	sky_decor(Vector3(-22,19,-88),8.5,13.5,-54.0)
	var stone:=mat("stone",Color.WHITE,0.92,0.0,"stone")
	var cobble:=mat("cobble_low",Color.WHITE,0.92,0.0,"cobble")
	var bloom_colors:=[Color("#ffd166"),Color("#ff8fab"),Color("#f7f3ff"),Color("#ffb347")]
	for side in [-1,1]:
		# Blocky riverbank terraces: grass blocks stepping down into stone.
		primitive(self,"box",Vector3(side*8.3,-0.26,-6),Vector3(6.4,0.8,38),grass)
		primitive(self,"box",Vector3(side*6.0,-0.19,-6),Vector3(1.0,0.66,38),mat("bank_light",Color.WHITE,0.95,0.0,"grass_top",4.0))
		primitive(self,"box",Vector3(side*5.48,-0.32,-6),Vector3(0.5,0.58,38),cobble)
		for i in (9 if quality=="high" else 6):
			var z:=2.0-i*4.0
			var x:float=side*(6.2+rng.randf_range(0.0,0.8))
			# Voxel rocks (cubes of varying size).
			primitive(self,"box",Vector3(x,-0.02,z),Vector3(1.05,0.62,0.95),stone,Vector3(0,rng.randf_range(-20,20),0))
			primitive(self,"box",Vector3(x+side*0.25,-0.02,z+0.45),Vector3(0.62,0.42,0.58),cobble,Vector3(0,rng.randf_range(-25,25),0))
			tree(Vector3(side*rng.randf_range(7.3,9.0),0.05,z-1.2),rng.randf_range(2.5,4.4))
		# Block reeds and cube wildflowers along the water's edge.
		var reed_m:=mat("reed",Color("#6f9a58"),0.9,0.0,"cloth")
		var reed2_m:=mat("reed2",Color("#8bb56a"),0.9,0.0,"cloth")
		for i in 12:
			var zf:=3.0-float(i)*2.1
			var rx:float=side*(5.55+rng.randf_range(0.0,0.25))
			primitive(self,"box",Vector3(rx,0.34,zf),Vector3(0.075,0.85,0.075),reed_m)
			primitive(self,"box",Vector3(rx+0.09*side,0.42,zf+0.12),Vector3(0.06,0.7,0.06),reed2_m)
			primitive(self,"box",Vector3(rx,0.83,zf),Vector3(0.11,0.2,0.11),mat("cattail",Color("#6b4a2a"),0.9,0.0,"cloth"))
			var fc:Color=bloom_colors[i%bloom_colors.size()]
			primitive(self,"box",Vector3(rx-0.16*side,0.20,zf-0.2),Vector3(0.15,0.16,0.15),mat("bloom"+str(fc),fc,0.7,0.0,"cloth"))
			primitive(self,"box",Vector3(rx-0.16*side,0.09,zf-0.2),Vector3(0.05,0.12,0.05),reed_m)
		# Wooden posts with glowing voxel lanterns.
		var post_m:=mat("post",Color("#6a4b31"),0.9,0.0,"log")
		for i in 4:
			var zl:=1.0-float(i)*7.2
			var lx:float=side*6.75
			primitive(self,"box",Vector3(lx,0.55,zl),Vector3(0.16,1.1,0.16),post_m)
			primitive(self,"box",Vector3(lx,1.22,zl),Vector3(0.30,0.34,0.30),emissive("lantern",Color("#ffd08a"),1.15,0.5,"checker"))
			primitive(self,"box",Vector3(lx,1.42,zl),Vector3(0.36,0.06,0.36),mat("lantern_cap",Color("#4d3421"),0.8,0.0,"log"))
	# Blocky stone bridge at the far river end.
	var bridge_mat:=mat("bridge",Color.WHITE,0.88,0.0,"cobble",2.5)
	primitive(self,"box",Vector3(0,1.25,-17.0),Vector3(16.0,0.45,2.6),bridge_mat)
	for side in [-1,1]:
		primitive(self,"box",Vector3(side*5.2,0.35,-17.0),Vector3(1.5,2.1,2.2),bridge_mat)
		primitive(self,"box",Vector3(side*8.0,0.1,-17.0),Vector3(3.6,1.2,2.6),bridge_mat)
		for i in 3:
			var bx:float=side*(2.2+float(i)*2.3)
			primitive(self,"box",Vector3(bx,1.62,-16.2),Vector3(0.14,0.62,0.14),bridge_mat)
			primitive(self,"box",Vector3(bx,2.02,-16.2),Vector3(0.24,0.26,0.24),emissive("lantern",Color("#ffd08a"),1.15,0.5,"checker"))
	primitive(self,"box",Vector3(0,1.68,-16.2),Vector3(14.0,0.14,0.16),mat("bridge_rail",Color("#8e7a63"),0.85,0.0,"plank"))
	# Square lily pads with cube blossoms.
	for i in 8:
		var side:=1 if i%2==0 else -1
		var pz:=2.5-float(i)*1.7
		primitive(self,"box",Vector3(side*(4.5+rng.randf_range(0.0,0.8)),-0.215,pz),Vector3(0.62,0.04,0.62),mat("lily",Color.WHITE,0.8,0.0,"leaf"),Vector3(0,fmod(float(i)*23.0,90.0),0))
		if i%3==0:
			primitive(self,"box",Vector3(side*4.6,-0.12,pz+0.08),Vector3(0.16,0.12,0.16),mat("lily_bloom",Color("#ffe6f0"),0.75,0.0,"cloth"))
	# Square timber log: box beam + log-top end caps + rope collars + knots.
	rotor=group(self,Vector3(0,0.17,0))
	var bark:=mat("bark",Color.WHITE,0.96,0.0,"bark")
	var grain:=mat("grain",Color.WHITE,0.96,0.0,"endgrain")
	grain.cull_mode=BaseMaterial3D.CULL_DISABLED
	primitive(rotor,"box",Vector3.ZERO,Vector3(1.74,1.74,5.9),bark)
	var rope_m:=mat("rope",Color("#a9916a"),0.95,0.0,"stripe")
	for side in [-1,1]:
		primitive(rotor,"box",Vector3(0,0,side*2.97),Vector3(1.74,1.74,0.12),grain)
		primitive(rotor,"box",Vector3(0,0,side*2.55),Vector3(1.86,1.86,0.16),rope_m)
	var knot:=mat("knot",Color("#6d462d"),0.88,0.0,"cloth")
	for i in 7:
		var kz:float=-2.15+float(i)*0.7
		var face:=i%4
		var wob:=0.08*sin(float(i)*1.7)
		match face:
			0: primitive(rotor,"box",Vector3(0.875,wob,kz),Vector3(0.04,0.24,0.34),knot)
			1: primitive(rotor,"box",Vector3(-0.875,wob,kz),Vector3(0.04,0.24,0.34),knot)
			2: primitive(rotor,"box",Vector3(wob,0.875,kz),Vector3(0.34,0.04,0.24),knot)
			_: primitive(rotor,"box",Vector3(wob,-0.875,kz),Vector3(0.34,0.04,0.24),knot)
	rider=make_rig(self,Vector3(0,1.03,0),Color("#d06f3c"))
	# Blocky foam squares drifting past the log.
	var white:=mat("foam",Color("#c1e7e5"),0.52,0.0,"cloth")
	for i in 8:
		var f:=primitive(self,"box",Vector3((1 if i%2==0 else -1)*1.05,-0.18,-3.3+i*0.92),Vector3(0.26,0.06,0.65),white)
		foam.append(f)

# --- 2. Glass carry -------------------------------------------------------

func build_glass(sim: Sim) -> void:
	var floor_mat:=mat("path",Color.WHITE,0.66,0.0,"paving",5.5)
	primitive(self,"box",Vector3(0,-0.4,-16),Vector3(42,0.45,86),mat("park",Color.WHITE,0.95,0.0,"grass_top",22.0))
	landscape(-55,Color("#88a7ad"),Color("#4e8062"))
	distant_ridges(-62.0,1.5,Color("#7393a8"))
	sky_decor(Vector3(23,18,-86),8.0,13.0,-52.0)
	for side in [-1,1]:
		for i in 9:
			var tz:=4.0-float(i)*6.6
			var tx:float=side*(8.6+float(i%2)*1.6)
			tree(Vector3(tx,0.0,tz),2.7+float((i*3)%3)*0.55)
			primitive(self,"box",Vector3(side*6.3,-0.1,tz),Vector3(1.3,0.3,2.4),mat("grass_verge",Color.WHITE,0.95,0.0,"grass_top"))
	var bloom_palette:=[Color("#ff8fab"),Color("#ffd166"),Color("#f5f0ff"),Color("#ff9e6b")]
	var wood_m:=mat("tray",Color.WHITE,0.5,0.0,"wood")
	var rim_m:=mat("trayrim",Color("#8a633f"),0.62,0.0,"plank")
	var planter_m:=mat("planter",Color("#c0946f"),0.84,0.0,"cloth")
	var hedge_m:=mat("hedge",Color.WHITE,0.93,0.0,"leaf")
	var curb_m:=mat("curb",Color.WHITE,0.82,0.0,"cobble")
	for i in 9:
		var tile:=group(self,Vector3(0,-0.08,7-i*6.0))
		# Paving blocks with chunky kerbs, planters, lamps and benches.
		primitive(tile,"box",Vector3(0,0.0,0),Vector3(9.1,0.24,5.94),floor_mat)
		for side in [-1,1]:
			primitive(tile,"box",Vector3(side*4.50,0.13,0),Vector3(0.16,0.16,5.9),mat("edge",Color("#efdfb0"),0.72,0.0,"plank"))
			primitive(tile,"box",Vector3(side*1.52,0.125,0),Vector3(0.08,0.02,5.9),mat("lane",Color("#fff3cf"),0.88,0.0,"stripe"))
			primitive(tile,"box",Vector3(side*4.95,0.115,-0.02),Vector3(0.20,0.30,5.6),curb_m)
			primitive(tile,"box",Vector3(side*5.2,0.23,-1.2),Vector3(0.74,0.48,0.74),planter_m)
			primitive(tile,"box",Vector3(side*5.2,0.77,-1.2),Vector3(0.86,0.72,0.86),hedge_m)
			var fc:Color=bloom_palette[(i+(0 if side<0 else 2))%bloom_palette.size()]
			primitive(tile,"box",Vector3(side*5.2,1.21,-1.28),Vector3(0.34,0.22,0.34),mat("p_bloom"+str(fc),fc,0.7,0.0,"cloth"))
			primitive(tile,"box",Vector3(side*5.08,1.18,-0.96),Vector3(0.24,0.18,0.24),mat("p_bloom2"+str(fc),bloom_palette[(i+1)%4],0.7,0.0,"cloth"))
			for k in 3:
				var fx:float=side*(5.75+float(k)*0.42)
				var fz:float=-2.1+float((i+k)%5)*1.0
				primitive(tile,"box",Vector3(fx,0.16,fz),Vector3(0.16,0.18,0.16),mat("border_bloom"+str(k),bloom_palette[(i+k)%4],0.72,0.0,"cloth"))
		if i%2==0:
			var ls:float=-1.0 if (i/2)%2==0 else 1.0
			primitive(tile,"box",Vector3(ls*4.72,1.25,0.4),Vector3(0.16,2.2,0.16),mat("lamppost",Color("#2f4658"),0.6,0.3,"metal"))
			primitive(tile,"box",Vector3(ls*4.72,2.46,0.4),Vector3(0.38,0.40,0.38),emissive("lamp",Color("#ffe0a3"),1.25,0.5,"checker"))
			primitive(tile,"box",Vector3(ls*4.72,2.70,0.4),Vector3(0.50,0.10,0.50),mat("lampcap",Color("#2f4658"),0.6,0.3,"metal"))
		if i%3==1:
			var bs:float=1.0 if (i%2)==0 else -1.0
			primitive(tile,"box",Vector3(bs*5.35,0.42,-0.6),Vector3(0.62,0.10,1.5),mat("bench",Color("#9d6b44"),0.8,0.0,"wood"))
			primitive(tile,"box",Vector3(bs*5.62,0.72,-0.6),Vector3(0.10,0.52,1.5),mat("bench",Color("#9d6b44"),0.8,0.0,"wood"))
			for zz in [-1.1,-0.1]:
				primitive(tile,"box",Vector3(bs*5.35,0.25,zz),Vector3(0.5,0.34,0.1),mat("bench_leg",Color("#3c3a3e"),0.7,0.2))
		tiles.append(tile)
	for i in sim.course.size():
		var o:=sim.course[i]
		var node:=group(self,Vector3(float(o.x),0,-float(o.distance)))
		if o.kind=="crate":
			primitive(node,"box",Vector3(0,0.41,0),Vector3(0.95,0.82,0.95),mat("crate",Color.WHITE,0.95,0.0,"wood"))
			for z in [-0.49,0.49]:
				primitive(node,"box",Vector3(0,0.42,z),Vector3(0.96,0.10,0.05),mat("brace",Color("#745236"),0.9,0.0,"plank"))
		else:
			primitive(node,"box",Vector3(0,0.11,0),Vector3(1.09,0.22,0.75),mat("bump",Color("#cb9450"),0.75,0.0,"cloth"))
			for x in [-0.35,0.0,0.35]: primitive(node,"box",Vector3(x,0.225,0),Vector3(0.07,0.025,0.76),mat("bumpdark",Color("#4f5146"),0.9))
		obstacles.append(node)
	tray=group(self,Vector3(0,1.02,0.55))
	primitive(tray,"box",Vector3(0,-0.12,0),Vector3(2.72,0.19,2.02),wood_m)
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
	# Square block-glass vessel with square water (ArrayMesh lathes, square rings).
	var profile:Array[Vector2]=[Vector2(0.01,0.02),Vector2(0.36,0.02),Vector2(0.42,0.08),Vector2(0.48,1.23),Vector2(0.48,1.31),Vector2(0.44,1.31),Vector2(0.42,1.24),Vector2(0.40,0.11),Vector2(0.01,0.10)]
	glass_shell=lathe(tray,profile,glass_m,"glass")
	lathe(tray,[Vector2(0.45,1.27),Vector2(0.49,1.27),Vector2(0.49,1.32),Vector2(0.44,1.32),Vector2(0.44,1.27),Vector2(0.45,1.27)],rim_glass,"glassrim")
	liquid_material=mat("liquid",Color(0.10,0.62,0.80,0.90),0.12,0.05)
	Voxel.apply(liquid_material,"water")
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
	# Tilted square water surface clipped to the square vessel; top fan + sides.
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
	var steps:=maxi(2,segments/4)
	var m_count:=steps*4
	var bottom_radius:=0.397
	var top_radius:=0.41
	for j in m_count:
		var a0:=4.0*float(j)/float(m_count)
		var a1:=4.0*float(j+1)/float(m_count)
		var d0:=_sq(a0,1.0)*top_radius
		var d1:=_sq(a1,1.0)*top_radius
		var p0:=Vector3(d0.x,clampf(level+slope.dot(Vector2(d0.x,d0.y)),Sim.GLASS_BOTTOM,Sim.GLASS_RIM),d0.y)
		var p1:=Vector3(d1.x,clampf(level+slope.dot(Vector2(d1.x,d1.y)),Sim.GLASS_BOTTOM,Sim.GLASS_RIM),d1.y)
		var q0:=Vector3(d0.x*bottom_radius/top_radius,Sim.GLASS_BOTTOM,d0.y*bottom_radius/top_radius)
		var q1:=Vector3(d1.x*bottom_radius/top_radius,Sim.GLASS_BOTTOM,d1.y*bottom_radius/top_radius)
		for v in [q0,q1,p0,q1,p1,p0,Vector3(0,clampf(level,Sim.GLASS_BOTTOM,Sim.GLASS_RIM),0),p0,p1]:
			st.add_vertex(v)
	st.generate_normals()
	liquid_mesh.clear_surfaces()
	st.commit(liquid_mesh)

# --- 3. Pan flip ----------------------------------------------------------

func build_pan() -> void:
	primitive(self,"box",Vector3(0,-0.22,4.5),Vector3(17,0.44,18),mat("counter",Color.WHITE,0.6,0.0,"plank",8.0))
	var iron:=mat("iron",Color.WHITE,0.38,0.56,"iron")
	var outer:=mat("outer",Color("#303d43"),0.34,0.62,"cloth")
	# Pixel brick backsplash wall built from five square brick panels (1:1 bricks).
	var brick_m:=mat("backsplash",Color.WHITE,0.62,0.0,"brick")
	for i in 5:
		primitive(self,"box",Vector3(-6.8+float(i)*3.4,1.0,-4.2),Vector3(3.4,3.0,0.27),brick_m)
	for x in range(-5,6):
		primitive(self,"box",Vector3(x,1.0,-4.05),Vector3(0.035,2.0,0.03),mat("grout",Color("#cfbfa3"),0.90))
	for h in [0.5,1.0,1.5]:
		primitive(self,"box",Vector3(0,h,-4.05),Vector3(11,0.035,0.03),mat("grout",Color("#cfbfa3"),0.90))
	# Window: pixel sky blocks with a golden sunset row.
	primitive(self,"box",Vector3(0,1.62,-4.04),Vector3(4.0,1.62,0.1),mat("win_frame",Color.WHITE,0.7,0.05,"plank"))
	primitive(self,"box",Vector3(0,1.62,-3.99),Vector3(3.56,1.2,0.05),emissive("win_sky",Color("#7fc4ee"),0.32,0.4,"sky"))
	primitive(self,"box",Vector3(0,1.86,-3.95),Vector3(3.56,0.32,0.04),emissive("win_sunset",Color("#ffd58a"),0.45,0.4,"gold"))
	primitive(self,"box",Vector3(0,1.62,-3.94),Vector3(0.09,1.24,0.06),mat("win_frame",Color.WHITE,0.7,0.05,"plank"))
	primitive(self,"box",Vector3(0,1.62,-3.94),Vector3(3.6,0.08,0.06),mat("win_frame",Color.WHITE,0.7,0.05,"plank"))
	for i in 6:
		var tc:Color=["#ef9a7a","#f6c56b","#8fd0c4","#e8b4c8","#a7c4e8","#f2d79e"][i]
		primitive(self,"box",Vector3(-3.9+float(i)*0.62,0.42,-4.04),Vector3(0.5,0.5,0.06),mat("accent_tile"+str(i),tc,0.55,0.0,"checker"))
	for i in 3:
		var ux:float=2.45+float(i)*0.42
		primitive(self,"box",Vector3(ux,1.9,-3.92),Vector3(0.07,1.1,0.07),mat("utensil",Color("#3a3f46"),0.4,0.5,"metal"))
		primitive(self,"box",Vector3(ux,1.3,-3.92),Vector3(0.24,0.30,0.07),mat("utensil_head",Color.WHITE,0.28,0.75,"iron"))
	# Blocky stove with a glowing pixel burner.
	primitive(self,"box",Vector3(0,0.36,-0.1),Vector3(4.9,0.72,3.7),mat("stove_body",Color.WHITE,0.42,0.35,"iron"))
	primitive(self,"box",Vector3(0,0.735,-0.1),Vector3(5.0,0.035,3.8),mat("cooktop",Color.WHITE,0.22,0.45,"metal"))
	primitive(self,"box",Vector3(0,0.755,0),Vector3(2.9,0.02,2.9),mat("burner_ring",Color.WHITE,0.4,0.4,"iron"))
	primitive(self,"box",Vector3(0,0.766,0),Vector3(1.55,0.02,1.55),emissive("burner",Color("#ff8a3c"),0.30,0.6,"lava"))
	for i in 4:
		primitive(self,"box",Vector3(1.85+float(i)*0.38,0.50,1.62),Vector3(0.22,0.09,0.22),mat("knob",Color.WHITE,0.4,0.3,"metal"))
	# Copper kettle made of stacked blocks.
	primitive(self,"box",Vector3(-2.0,1.02,-2.1),Vector3(0.95,0.62,0.95),mat("kettle",Color("#c46a3e"),0.32,0.55,"cloth"))
	primitive(self,"box",Vector3(-2.0,1.42,-2.1),Vector3(0.72,0.22,0.72),mat("kettle",Color("#c46a3e"),0.32,0.55,"cloth"))
	primitive(self,"box",Vector3(-2.0,1.60,-2.1),Vector3(0.28,0.18,0.28),mat("kettle_knob",Color("#2a2f33"),0.4,0.3,"metal"))
	primitive(self,"box",Vector3(-2.0,1.42,-2.1),Vector3(0.10,0.62,0.10),mat("kettle_handle",Color("#2a2f33"),0.45,0.3,"metal"))
	primitive(self,"box",Vector3(-1.35,1.18,-2.1),Vector3(0.42,0.2,0.2),mat("kettle_spout",Color("#c46a3e"),0.32,0.55,"cloth"),Vector3(0,0,44))
	iron.cull_mode=BaseMaterial3D.CULL_DISABLED
	# Square voxel pan with stepped rim (square lathe keeps the "pan" mesh key).
	pan=group(self,Vector3(0,0.86,0))
	var profile:Array[Vector2]=[Vector2(0.01,-0.10),Vector2(1.08,-0.10),Vector2(1.30,-0.04),Vector2(1.48,0.12),Vector2(1.53,0.22),Vector2(1.48,0.25),Vector2(1.42,0.17),Vector2(1.27,0.03),Vector2(1.04,0.0),Vector2(0.01,0.0)]
	lathe(pan,profile,iron,"pan")
	primitive(pan,"box",Vector3(0,0.04,1.77),Vector3(0.28,0.15,0.65),outer)
	primitive(pan,"box",Vector3(0,0.045,2.43),Vector3(0.42,0.20,0.98),mat("handle",Color("#222c30"),0.59))
	for z in [1.40,1.58]: primitive(pan,"box",Vector3(0,0.15,z),Vector3(0.14,0.06,0.14),mat("rivets",Color.WHITE,0.26,0.75,"iron"))
	# Pancake stack: square voxel edges + pixel top/bottom faces.
	food=group(self,Vector3(0,0.97,0))
	var edge:=mat("cake_edge",Color("#c98236"),0.62)
	var cake_top:=mat("cake_top",Color.WHITE,0.66,0.0,"pancake")
	var cake_back:=mat("cake_back",Color.WHITE,0.68,0.0,"toast")
	var side_profile:Array[Vector2]=[Vector2(0.57,-0.067),Vector2(0.65,-0.035),Vector2(0.67,0.0),Vector2(0.64,0.04),Vector2(0.57,0.069)]
	lathe(food,side_profile,edge,"cake_edge")
	primitive(food,"box",Vector3(0,0.06,0),Vector3(1.34,0.035,1.34),cake_top)
	primitive(food,"box",Vector3(0,-0.06,0),Vector3(1.34,0.035,1.34),cake_back)
	primitive(food,"box",Vector3(0.12,0.125,0.06),Vector3(0.2,0.07,0.2),mat("butter",Color("#ffe27a"),0.42,0.0,"cloth"))
	primitive(food,"box",Vector3(-0.26,0.105,0.14),Vector3(0.14,0.12,0.14),mat("berry",Color("#c23852"),0.35,0.05,"cloth"))
	primitive(food,"box",Vector3(-0.12,0.10,0.26),Vector3(0.12,0.10,0.12),mat("berry2",Color("#8e2f5c"),0.35,0.05,"cloth"))
	for x in [-3.5,3.5]:
		primitive(self,"box",Vector3(x,0.04,-2.5),Vector3(1.4,0.18,0.95),mat("board",Color.WHITE,0.82,0.0,"wood"))
		for i in 3: primitive(self,"box",Vector3(x-0.42+i*0.40,0.29,-2.5),Vector3(0.30,0.36,0.30),mat("egg",Color("#f0d8b4"),0.65,0.0,"cloth"))
	for i in 4:
		primitive(self,"box",Vector3(3.6,0.08+float(i)*0.055,-1.6),Vector3(1.05,0.05,1.05),mat("plate",Color("#f4efe6"),0.35,0.05,"stripe"))
		primitive(self,"box",Vector3(3.6,0.105+float(i)*0.055,-1.6),Vector3(0.76,0.005,0.76),mat("plate_rim",Color("#8fd0c4"),0.4,0.0,"cloth"))
	for item in [[-1.9,0.22,-1.7,0.38,"#f4b84a"],[-1.55,0.2,-1.55,0.34,"#e2603f"],[-1.85,0.22,-1.25,0.36,"#8fc45c"]]:
		primitive(self,"box",Vector3(item[0],item[1],item[2]),Vector3(item[3],item[3],item[3]),mat("fruit"+str(item[4]),Color(item[4]),0.55,0.0,"cloth"))
	primitive(self,"box",Vector3(-1.75,0.08,-1.5),Vector3(1.25,0.16,1.25),mat("bowl",Color("#e8ddd0"),0.4,0.02,"cloth"))
	primitive(self,"box",Vector3(-2.9,0.62,-4.01),Vector3(0.72,0.95,0.05),mat("towel",Color("#e07a6a"),0.9,0.0,"stripe"))
	primitive(self,"box",Vector3(-2.9,0.78,-3.985),Vector3(0.72,0.12,0.04),mat("towel_stripe",Color("#fbe9dd"),0.9))
	var lamp:=OmniLight3D.new()
	lamp.position=Vector3(0,2.9,1.6)
	lamp.light_color=Color("#ffd9ab")
	lamp.light_energy=1.15
	lamp.omni_range=9.5
	lamp.omni_attenuation=1.1
	add_child(lamp)

# --- 4. Human tower -------------------------------------------------------

func build_tower(sim: Sim) -> void:
	primitive(self,"box",Vector3(0,-0.35,-8),Vector3(42,0.68,48),mat("court",Color.WHITE,0.9,0.0,"grass_top",12.0))
	landscape(-29,Color("#86a8b0"),Color("#4d8266"))
	distant_ridges(-44.0,1.2,Color("#7395a9"))
	sky_decor(Vector3(19,17,-70),7.6,12.5,-44.0)
	# Square festival arena: block stage, pixel mat and dotted boundary blocks.
	primitive(self,"box",Vector3(0,0.01,0),Vector3(7.6,0.16,7.6),mat("stage_ring",Color("#3d8a80"),0.8,0.0,"cloth"))
	primitive(self,"box",Vector3(0,0.04,0),Vector3(5.4,0.20,5.4),mat("mat",Color("#d6b27c"),0.78,0.0,"checker"))
	primitive(self,"box",Vector3(0,0.15,0),Vector3(1.25,0.02,1.25),mat("mat_center",Color("#49b9a5"),0.7,0.0,"checker"))
	var boundary:=mat("matline",Color("#fff0cf"),0.85,0.0,"cloth")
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
	var flag_colors:=[Color("#ef7a62"),Color("#4db6d6"),Color("#f3c55a"),Color("#b88ae0")]
	for side in [-1,1]:
		for i in 3:
			var fx:float=side*(3.7+float(i)*0.4)
			var fz:float=-2.4-float(i)*1.6
			primitive(self,"box",Vector3(fx,1.6,fz),Vector3(0.10,3.2,0.10),mat("flagpole",Color.WHITE,0.5,0.2,"metal"))
			var flag:=primitive(self,"box",Vector3(fx-0.32*side,2.55,fz),Vector3(0.56,0.72,0.05),mat("flag"+str(i)+str(side),flag_colors[(i+(0 if side<0 else 2))%4],0.8,0.0,"cloth"))
			flag.rotation.y=0.2*side
	# Block spectator stands with cube-headed crowd (two stacked cubes each).
	for side in [-1,1]:
		for tier in 3:
			var zz:=float(tier)*1.3
			var yy:=0.35+float(tier)*0.55
			primitive(self,"box",Vector3(0,yy,-8.6-zz),Vector3(15.0,0.5,1.2),mat("stand"+str(tier),Color("#3d5f74").lerp(Color("#6e8ea3"),tier*0.3),0.85,0.0,"cloth"))
			for c in 9:
				if (c+tier+side)%2==0:
					var col:Color=flag_colors[(c+tier)%4]
					var cx:float=-6.4+float(c)*1.6
					primitive(self,"box",Vector3(cx,yy+0.42,-8.6-zz),Vector3(0.56,0.34,0.5),mat("crowd"+str(c%4),col,0.8,0.0,"cloth"))
					primitive(self,"box",Vector3(cx,yy+0.74,-8.6-zz),Vector3(0.44,0.34,0.44),mat("crowd_skin",Color("#e3a983"),0.85,0.0,"cloth"))
	# Floodlight towers made of metal blocks.
	for side in [-1,1]:
		for i in 2:
			var lx:float=side*6.6
			var lz:float=-5.4-float(i)*1.8
			primitive(self,"box",Vector3(lx,1.9,lz),Vector3(0.20,3.8,0.20),mat("tower_pole",Color.WHITE,0.55,0.3,"metal"))
			primitive(self,"box",Vector3(lx,3.85,lz),Vector3(1.1,0.5,0.35),mat("tower_lamp",Color("#33495a"),0.5,0.3,"cloth"))
			primitive(self,"box",Vector3(lx,3.85,lz+0.2),Vector3(0.9,0.36,0.1),emissive("flood",Color("#fff2c4"),1.4,0.4,"checker"))
	# Cube balloons floating above the field.
	var balloon_colors:=[Color("#ff8a8a"),Color("#ffd166"),Color("#6fd6e8"),Color("#c79bff"),Color("#8ee6a8"),Color("#ffb07a")]
	for i in 7:
		var bx:float=-8.0+float(i)*2.7
		var by:float=5.2+float(i%3)*1.0
		primitive(self,"box",Vector3(bx,by,-10.5-float(i%2)*1.6),Vector3(1.1,1.35,1.1),mat("balloon"+str(i),balloon_colors[i%6],0.55,0.0,"cloth"))
		primitive(self,"box",Vector3(bx,by-0.95,-10.5-float(i%2)*1.6),Vector3(0.05,1.0,0.05),mat("balloon_string",Color("#f4f7f8"),0.8))
	for i in sim.tower_count: append_rig(i)
	last_tower_count=sim.tower_count

# --- Voxel humanoid rig (log rider & tower stack) --------------------------

func limb(parent: Node3D, material: Material, thickness: float) -> MeshInstance3D:
	return primitive(parent,"box",Vector3.ZERO,Vector3(thickness,1.0,thickness),material)

func link(node: MeshInstance3D, a: Vector3,b: Vector3,thick: float) -> void:
	var d:=b-a
	node.position=(a+b)*0.5
	node.quaternion=Quaternion(Vector3.UP,d.normalized()) if d.length()>0.001 else Quaternion.IDENTITY
	node.scale=Vector3(thick,maxf(0.01,d.length()),thick)

func make_rig(parent: Node3D, at: Vector3, shirt_color: Color) -> Dictionary:
	# Blocky Minecraft-like person: cube head with pixel face, box torso/limbs.
	var g:=group(parent,at)
	var skin:=mat("skin",Color.WHITE,0.83,0.0,"skin")
	var face:=mat("face",Color.WHITE,0.83,0.0,"face")
	var shirt:=mat("shirt"+str(shirt_color),shirt_color,0.89,0.0,"cloth")
	var pants:=mat("pants",Color("#273c50"),0.87,0.0,"cloth")
	var hair:=mat("hair",Color.WHITE,0.94,0.0,"hair")
	var shoe:=mat("shoe",Color("#e3e7e8"),0.7,0.0,"cloth")
	var upper:=group(g)
	# Torso / pelvis block.
	primitive(upper,"box",Vector3(0,1.02,0),Vector3(0.50,0.62,0.26),shirt)
	primitive(upper,"box",Vector3(0,1.10,0.132),Vector3(0.28,0.16,0.02),mat("shirt_badge"+str(shirt_color),shirt_color.lightened(0.35),0.9,0.0,"cloth"))
	primitive(upper,"box",Vector3(0,0.68,0),Vector3(0.48,0.16,0.28),pants)
	# Neck + cube head + front face panel + hair blocks.
	primitive(upper,"box",Vector3(0,1.35,0),Vector3(0.16,0.08,0.16),skin)
	primitive(upper,"box",Vector3(0,1.56,0),Vector3(0.38,0.38,0.38),skin)
	primitive(upper,"box",Vector3(0,1.56,0.192),Vector3(0.36,0.36,0.02),face)
	primitive(upper,"box",Vector3(0,1.77,0),Vector3(0.42,0.07,0.42),hair)
	primitive(upper,"box",Vector3(0,1.60,-0.192),Vector3(0.40,0.32,0.05),hair)
	for side in [-1,1]:
		primitive(upper,"box",Vector3(side*0.20,1.62,-0.03),Vector3(0.05,0.24,0.32),hair)
	var arms:Array=[]
	var legs:Array=[]
	var hands:Array=[]
	var shoes:Array=[]
	for side in [-1,1]:
		arms.append([limb(g,shirt,0.17),limb(g,skin,0.14)])
		legs.append([limb(g,pants,0.21),limb(g,pants,0.17)])
		hands.append(primitive(g,"box",Vector3.ZERO,Vector3(0.15,0.16,0.15),skin))
		shoes.append(primitive(g,"box",Vector3(side*0.27,0.085,0.065),Vector3(0.23,0.15,0.40),shoe))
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
		var shoulder:=Vector3(side*0.30,1.22,0)+shift
		var elbow:=shoulder+Vector3(side*0.27,0.04+sin(phase*2.0+side)*0.06-l.x*side*0.15,0.06)
		var hand:=elbow+Vector3(side*0.26,0.10-l.x*side*0.30,0.06+l.y*0.24)
		if support:
			elbow=shoulder+Vector3(side*0.24,0.05,0.06)
			hand=shoulder+Vector3(side*0.09,0.24,0.07)
		link(rig.arms[idx][0],shoulder,elbow,0.17)
		link(rig.arms[idx][1],elbow,hand,0.14)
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
			var y:=rotor.position.y+0.87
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
