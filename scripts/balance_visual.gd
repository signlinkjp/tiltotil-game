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
# v9: log end-cap gauge material (colour follows sim.danger every frame).
var log_ring_mat: StandardMaterial3D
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
var effects_enabled := true
var last_liquid_level := -1.0
var last_surface := Vector2(999,999)
var last_tower_count := 0
var particle_clock := 0.0
var fireflies: Array[Dictionary] = []
var petals: Array[Dictionary] = []
var steam: Array[Dictionary] = []
var confetti: Array[Dictionary] = []
var flame_mat: StandardMaterial3D
var kitchen_lamp: OmniLight3D
var ambient_clock := 0.0
# v4 gimmicks: glass-carry critters, log 3D guide arrows.
var critters: Array[Dictionary] = []
var critter_clock := 1.2
var critter_cursor := 0
# v5: the glass (shell + rim + liquid) lives on its own root so a wild tilt can
# tip it over and turn it upside down; separate pooled droplets for the gush.
var glass_root: Node3D
var gush: Array[Dictionary] = []
var gush_clock := 0.0
var tip_burst_done := false
# v6: the v4 river-side 3D arrows were removed; Log Balance guidance is the
# single camera-space left/right arrow + big word (guide_arrow_3d.gd).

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
	# Match each splash droplet with a soft glow bead look.
	var drop_mat:StandardMaterial3D=mat("drop",Color("#a2e7f5"),0.19,0.10)
	drop_mat.emission_enabled=true
	drop_mat.emission=Color("#7fd8f0")
	drop_mat.emission_energy_multiplier=0.35
	# v5: larger pooled droplets for the upside-down glass gush (fixed pool).
	for i in (26 if quality=="high" else 18 if quality=="medium" else 12):
		var gd:=primitive(self,"sphere",Vector3.ZERO,Vector3.ONE*0.10,mat("drop",Color("#a2e7f5"),0.19,0.10))
		gd.visible=false
		gush.append({"node":gd,"velocity":Vector3.ZERO,"life":0.0,"size":0.10})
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

func _unshaded(key: String, color: Color) -> StandardMaterial3D:
	# Flat, brightly readable colour for gauge bands (no lighting tint).
	if not mat_cache.has(key):
		var m:=mat(key,color,0.5)
		m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		m.cull_mode=BaseMaterial3D.CULL_DISABLED
		m.disable_receive_shadows=true
		m.disable_ambient_light=true
	return mat_cache[key]

func _arc_mesh(parent: Node3D, r0: float, r1: float, a0: float, a1: float, z: float, material: Material) -> MeshInstance3D:
	# Flat ring sector on a log end cap (v9 gauge bands). Generated once, not cached in mesh_cache.
	var seg:=28 if quality=="high" else 18 if quality=="medium" else 12
	var verts:=PackedVector3Array()
	var idx:=PackedInt32Array()
	for i in seg+1:
		var a:=lerpf(a0,a1,float(i)/float(seg))
		var c:=cos(a); var s:=sin(a)
		verts.append(Vector3(c*r0,s*r0,z))
		verts.append(Vector3(c*r1,s*r1,z))
	for i in seg:
		var k:=i*2
		idx.append(k); idx.append(k+1); idx.append(k+2)
		idx.append(k+1); idx.append(k+3); idx.append(k+2)
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=verts
	arrays[Mesh.ARRAY_INDEX]=idx
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var node:=MeshInstance3D.new()
	node.mesh=mesh
	node.material_override=material
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

func emissive(key: String, color: Color, energy: float, rough: float=0.45) -> StandardMaterial3D:
	if not mat_cache.has(key):
		var m:=mat(key,color,rough)
		m.emission_enabled=true
		m.emission=color
		m.emission_energy_multiplier=energy
	return mat_cache[key]

func soft_glow(key: String, color: Color, alpha: float, unshaded := true) -> StandardMaterial3D:
	# Translucent glow sprite-like sphere for steam, petals and light haze.
	if not mat_cache.has(key):
		var m:=mat(key,Color(color.r,color.g,color.b,alpha),1.0)
		m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode=BaseMaterial3D.CULL_DISABLED
		m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED if unshaded else BaseMaterial3D.SHADING_MODE_PER_PIXEL
		m.disable_receive_shadows=true
	return mat_cache[key]

func add_fireflies(count: int) -> void:
	var glow:=emissive("firefly",Color("#ffe58a"),2.0,0.35)
	for i in count:
		var side:=1 if i%2==0 else -1
		var node:=primitive(self,"sphere",Vector3.ZERO,Vector3.ONE*0.075,glow)
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fireflies.append({"node":node,"base":Vector3(side*(5.2+rng.randf_range(0.0,3.2)),rng.randf_range(0.45,1.55),rng.randf_range(-14.0,3.0)),"phase":rng.randf_range(0.0,TAU)})

func add_petals(count: int) -> void:
	var colors:=[Color("#ffb7cf"),Color("#ffe6f0"),Color("#ffd9a8"),Color("#f7c9d8")]
	for i in count:
		var col:Color=colors[i%colors.size()]
		var node:=primitive(self,"sphere",Vector3.ZERO,Vector3(0.16,0.045,0.22),mat("petal"+str(i%4),col,0.72))
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		petals.append({"node":node,"x":rng.randf_range(-5.4,5.4),"y":rng.randf_range(0.45,3.2),"z":rng.randf_range(0.0,44.0),"phase":rng.randf_range(0.0,TAU)})

func add_steam(count: int) -> void:
	var m:=soft_glow("steam",Color("#f6fbff"),0.13)
	for i in count:
		var node:=primitive(self,"sphere",Vector3.ZERO,Vector3.ONE*0.2,m)
		node.visible=false
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		steam.append({"node":node,"life":0.0,"pos":Vector3.ZERO,"vel":Vector3.ZERO,"size":0.2,"max":1.5})

func add_confetti(count: int) -> void:
	var colors:=[Color("#ff7a7a"),Color("#ffd166"),Color("#6fd6e8"),Color("#c79bff"),Color("#8ee6a8"),Color("#ffb07a")]
	for i in count:
		var col:Color=colors[i%colors.size()]
		var node:=primitive(self,"box",Vector3.ZERO,Vector3(0.11,0.022,0.075),mat("confetti"+str(i%6),col,0.6))
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		confetti.append({"node":node,"x":rng.randf_range(-5.8,5.8),"y":rng.randf_range(2.4,7.2),"z":rng.randf_range(-6.0,1.5),"phase":rng.randf_range(0.0,TAU),"speed":rng.randf_range(0.35,0.9)})

func tick_ambient(dt: float, elapsed: float) -> void:
	if not effects_enabled: return
	ambient_clock+=dt
	for f in fireflies:
		var node:Node3D=f.node
		var b:Vector3=f.base
		var ph:float=float(f.phase)
		node.position=b+Vector3(sin(elapsed*0.85+ph)*0.42,sin(elapsed*1.35+ph*1.7)*0.20,cos(elapsed*0.62+ph)*0.36)
		node.scale=Vector3.ONE*(0.065+0.025*sin(elapsed*2.6+ph))
	for p in petals:
		var node:Node3D=p.node
		var ph:float=float(p.phase)
		var travel:float=fposmod(float(p.z)-elapsed*1.15,44.0)
		node.position=Vector3(float(p.x)+sin(elapsed*0.9+ph)*0.55,float(p.y)+sin(elapsed*1.4+ph)*0.28,travel-39.0)
		node.rotation=Vector3(sin(elapsed*1.1+ph)*0.8,elapsed*0.7+ph,cos(elapsed*0.9+ph)*0.6)
	for c in confetti:
		var node:Node3D=c.node
		var ph:float=float(c.phase)
		var fall:float=fposmod(1.6-elapsed*float(c.speed),4.9)
		node.position=Vector3(float(c.x)+sin(elapsed*0.7+ph)*0.35,2.3+fall,float(c.z)+cos(elapsed*0.55+ph)*0.2)
		node.rotation=Vector3(elapsed*1.6+ph,elapsed*1.1+ph*0.7,sin(elapsed+ph)*0.9)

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
	# v9: warmer, richer wood grain — bark streaks along the log, brighter end grain.
	var bark:=mat("bark",Color("#f0dcc4"),0.88,0.0,"bark")
	var grain:=mat("grain",Color("#fff0d2"),0.92,0,"endgrain")
	grain.cull_mode=BaseMaterial3D.CULL_DISABLED
	primitive(rotor,"cylinder",Vector3.ZERO,Vector3(1.74,5.9,1.74),bark,Vector3(90,0,0))
	for side in [-1,1]:
		var cap:=disc(rotor,0.85,grain)
		cap.position=Vector3(0,0,side*2.975)
		if side<0: cap.rotation.y=PI
		primitive(rotor,"cylinder",Vector3(0,0,side*2.55),Vector3(1.79,0.09,1.79),mat("rope",Color("#9a7f56"),0.95),Vector3(90,0,0))
	# Longitudinal wood-grain streaks (alternating light / dark) make the rolling readable.
	var grain_hi:=mat("grain_hi",Color("#b9804c"),0.9)
	var grain_lo:=mat("grain_lo",Color("#6f4728"),0.92)
	for i in 8:
		var ga:=TAU*float(i)/8.0+0.22
		var gcol:Material=grain_hi if i%2==0 else grain_lo
		primitive(rotor,"box",Vector3(cos(ga)*0.862,sin(ga)*0.862,0.0),Vector3(0.055,0.034,5.35),gcol,Vector3(0,0,rad_to_deg(ga)))
	# A few elongated knots catch light as the log rotates.
	for i in 7:
		var a:=float(i)*2.399
		primitive(rotor,"sphere",Vector3(cos(a)*0.86,sin(a)*0.86,-2.2+float(i)*0.66),Vector3(0.13,0.11,0.39),mat("knot",Color("#6d462d"),0.88))
	# v9: end-cap gauge, same idea as the log balance web simulator: a green safe
	# band around the top, red fall arcs at the sides, a white centre tick, and
	# an outer ring whose colour follows the live danger (green→yellow→red).
	var zc:=2.985
	var top_ang:=PI*0.5
	var fall_ang:=asin(clampf(0.86/0.87,0.0,1.0))
	var safe_mat:=_unshaded("log_band_safe",Color("#24c04a"))
	var fall_mat:=_unshaded("log_band_fall",Color("#e03a30"))
	_arc_mesh(rotor,0.67,0.845,top_ang-fall_ang,top_ang+fall_ang,zc,safe_mat)
	_arc_mesh(rotor,0.67,0.845,top_ang+fall_ang,top_ang+PI,zc,fall_mat)
	_arc_mesh(rotor,0.67,0.845,top_ang-PI,top_ang-fall_ang,zc,fall_mat)
	primitive(rotor,"box",Vector3(0.0,0.765,zc+0.004),Vector3(0.05,0.26,0.012),_unshaded("log_tick",Color("#fff6d8")))
	log_ring_mat=_unshaded("log_ring",Color("#2fe04a"))
	log_ring_mat.emission_enabled=true
	log_ring_mat.emission=Color("#2fe04a")
	log_ring_mat.emission_energy_multiplier=1.15
	_arc_mesh(rotor,0.865,0.945,0.0,TAU,zc+0.006,log_ring_mat)
	rider=make_rig(self,Vector3(0,1.03,0),Color("#d06f3c"))
	var white:=mat("foam",Color("#c1e7e5"),0.52)
	for i in 8:
		var f:=primitive(self,"sphere",Vector3((1 if i%2==0 else -1)*1.05,-0.18,-3.3+i*0.92),Vector3(0.13,0.025,0.65),white)
		foam.append(f)
	# Warm fireflies drift above the reeds and lantern posts.
	add_fireflies(12 if quality=="high" else 8 if quality=="medium" else 5)
	# Mossy stones and drifting lilies give the banks one more layer of depth.
	for i in (6 if quality!="low" else 3):
		var side:float=-1.0 if i%2==0 else 1.0
		var mz:=1.5-float(i)*3.4
		primitive(self,"sphere",Vector3(side*(5.35+rng.randf_range(0.0,0.4)),0.04,mz),Vector3(0.85,0.42,0.72),mat("moss_stone",Color("#6c7d70"),0.92))
		primitive(self,"sphere",Vector3(side*(5.38+rng.randf_range(0.0,0.3)),0.20,mz-0.05),Vector3(0.70,0.20,0.60),mat("moss_cap",Color("#4f8a52"),0.9))

func build_critters() -> void:
	# v4: cute 3D critters (rabbit, squirrel, puppy) that dash across the park
	# path from the side. Fixed pool, purely presentational.
	for kind_name in ["rabbit","squirrel","puppy"]:
		critters.append(make_critter(kind_name))

func make_critter(kind_name: String) -> Dictionary:
	var root:=group(self)
	root.visible=false
	var body:=group(root)
	var fur_col:=Color("#f2ece2")
	var belly_col:=Color("#ffffff")
	match kind_name:
		"rabbit":
			fur_col=Color("#f4efe6"); belly_col=Color("#ffffff")
		"squirrel":
			fur_col=Color("#cf7f3f"); belly_col=Color("#f6dfb8")
		_:
			fur_col=Color("#d9a468"); belly_col=Color("#f8ead0")
	var fur:=mat("critter_"+kind_name,fur_col,0.9)
	var belly:=mat("critter_belly",belly_col,0.9)
	var dark:=mat("critter_eye",Color("#1e1a18"),0.32)
	var pink:=mat("critter_nose",Color("#f08ca0"),0.6)
	# Torso and soft chest fur.
	primitive(body,"sphere",Vector3(0,0.34,0),Vector3(0.42,0.40,0.58),fur)
	primitive(body,"sphere",Vector3(0,0.30,0.14),Vector3(0.30,0.29,0.32),belly)
	# Head, muzzle, nose, bright eyes with highlights.
	primitive(body,"sphere",Vector3(0,0.56,0.25),Vector3(0.36,0.33,0.36),fur)
	primitive(body,"sphere",Vector3(0,0.51,0.41),Vector3(0.19,0.15,0.16),belly)
	primitive(body,"sphere",Vector3(0,0.535,0.49),Vector3(0.065,0.05,0.05),pink)
	for side in [-1,1]:
		primitive(body,"sphere",Vector3(side*0.095,0.60,0.385),Vector3(0.075,0.085,0.05),dark)
		primitive(body,"sphere",Vector3(side*0.095+0.015,0.625,0.408),Vector3(0.026,0.028,0.02),mat("critter_eye_hi",Color("#ffffff"),0.3))
	match kind_name:
		"rabbit":
			for side in [-1,1]:
				primitive(body,"sphere",Vector3(side*0.10,0.90,0.19),Vector3(0.095,0.40,0.07),fur,Vector3(-8,0,side*9))
				primitive(body,"sphere",Vector3(side*0.10,0.90,0.215),Vector3(0.05,0.29,0.045),pink,Vector3(-8,0,side*9))
			primitive(body,"sphere",Vector3(0,0.34,-0.315),Vector3(0.18,0.18,0.16),belly)
		"squirrel":
			for side in [-1,1]:
				primitive(body,"sphere",Vector3(side*0.115,0.745,0.22),Vector3(0.095,0.15,0.07),fur,Vector3(0,0,side*10))
			# Big bushy tail curling up behind.
			primitive(body,"sphere",Vector3(0,0.52,-0.36),Vector3(0.24,0.58,0.26),fur,Vector3(-24,0,0))
			primitive(body,"sphere",Vector3(0,0.80,-0.44),Vector3(0.20,0.24,0.19),mat("critter_tailtip",Color("#f1c38c"),0.9),Vector3(-24,0,0))
		_:
			for side in [-1,1]:
				primitive(body,"sphere",Vector3(side*0.195,0.555,0.20),Vector3(0.11,0.26,0.09),mat("critter_floppy",Color("#9c6a3c"),0.9),Vector3(0,0,side*18))
			primitive(body,"cylinder",Vector3(0,0.47,-0.32),Vector3(0.085,0.28,0.085),fur,Vector3(-40,0,0))
	# Four little paws.
	for sx in [-1,1]:
		for sz in [0.19,-0.19]:
			primitive(body,"sphere",Vector3(sx*0.155,0.10,sz),Vector3(0.125,0.20,0.13),belly if sz>0 else fur)
	root.set_meta("kind",kind_name)
	return {"root":root,"body":body,"kind":kind_name,"active":false,"t":0.0,"dir":1.0,"z":-9.0,"speed":4.8,"hop":2.6}

func update_critters(dt: float, sim: Sim) -> void:
	critter_clock-=dt
	if dt>0.0 and critter_clock<=0.0 and not critters.is_empty():
		critter_clock=3.6
		var c:Dictionary=critters[critter_cursor%critters.size()]
		critter_cursor+=1
		if not bool(c.active):
			c.active=true
			c.t=0.0
			c.dir=-float(c.dir)
			c.z=-8.6-rng.randf_range(0.0,4.6)
			c.speed=rng.randf_range(4.2,5.4)
			c.hop=rng.randf_range(2.4,3.1)
			var root:Node3D=c.root
			root.visible=true
	for c in critters:
		if not bool(c.active): continue
		c.t=float(c.t)+dt
		var dir:float=float(c.dir)
		var travel:=float(c.speed)*float(c.t)
		var x:=dir*(6.6-travel)
		var hop:=absf(sin(float(c.t)*float(c.hop)*PI*0.5))
		var root:Node3D=c.root
		var body:Node3D=c.body
		root.position=Vector3(x,0.06+hop*0.44,float(c.z))
		# v5: the critter model faces +Z; dir=+1 runs toward -X, so the yaw is
		# -dir*PI/2 (was +dir*PI/2, which made every critter run backwards).
		root.rotation.y=-dir*PI*0.5+sin(float(c.t)*float(c.hop)*PI)*0.14*dir
		var squash:=1.0-hop*0.12
		body.scale=Vector3(1.0+hop*0.08,squash,1.0+hop*0.08)
		body.rotation.x=-0.10+hop*0.22
		if travel>13.4:
			c.active=false
			root.visible=false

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
	# Glassy fresnel sheen makes the rounded vessel pop against the park.
	glass_m.rim_enabled=true
	glass_m.rim=0.65
	glass_m.rim_tint=0.25
	rim_glass.rim_enabled=true
	rim_glass.rim=0.5
	rim_glass.rim_tint=0.2
	var profile:Array[Vector2]=[Vector2(0.01,0.02),Vector2(0.36,0.02),Vector2(0.42,0.08),Vector2(0.48,1.23),Vector2(0.48,1.31),Vector2(0.44,1.31),Vector2(0.42,1.24),Vector2(0.40,0.11),Vector2(0.01,0.10)]
	glass_root=group(tray)
	glass_shell=lathe(glass_root,profile,glass_m,"glass")
	lathe(glass_root,[Vector2(0.45,1.27),Vector2(0.49,1.27),Vector2(0.49,1.32),Vector2(0.44,1.32),Vector2(0.44,1.27),Vector2(0.45,1.27)],rim_glass,"glassrim")
	liquid_material=mat("liquid",Color(0.05,0.56,0.78,0.94),0.08,0.08)
	liquid_material.emission_enabled=true
	liquid_material.emission=Color(0.04,0.38,0.54)
	liquid_material.emission_energy_multiplier=0.30
	liquid_material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	liquid_material.cull_mode=BaseMaterial3D.CULL_DISABLED
	liquid_material.render_priority=1
	liquid_material.rim_enabled=true
	liquid_material.rim=0.45
	liquid_material.rim_tint=0.15
	# Tray handles add a finished wooden silhouette.
	var handle_m:=mat("trayrim",Color("#8a633f"),0.62,0,"wood")
	for side in [-1,1]:
		primitive(tray,"box",Vector3(side*1.46,0.01,0),Vector3(0.10,0.09,0.94),handle_m)
		primitive(tray,"sphere",Vector3(side*1.50,0.02,0),Vector3(0.14,0.12,0.24),handle_m)
	add_petals(20 if quality=="high" else 12 if quality=="medium" else 7)
	build_critters()
	liquid_mesh=ArrayMesh.new()
	liquid=MeshInstance3D.new()
	liquid.mesh=liquid_mesh
	liquid.material_override=liquid_material
	glass_root.add_child(liquid)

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

const PAN_Y := 1.42

func build_pan() -> void:
	primitive(self,"box",Vector3(0,-0.22,4.5),Vector3(17,0.44,18),mat("counter",Color("#cfa27e"),0.6,0,"wood"))
	var iron:=mat("iron",Color(0.94,0.95,0.96),0.30,0.68,"iron")
	# v4 pan fix: the iron pan is a solid, fully opaque cast-iron mesh. Explicit
	# depth/blend/cull settings guarantee it can never be alpha-blended, drawn
	# without depth or show back faces through itself.
	iron.transparency=BaseMaterial3D.TRANSPARENCY_DISABLED
	iron.blend_mode=BaseMaterial3D.BLEND_MODE_MIX
	iron.depth_draw_mode=BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
	iron.no_depth_test=false
	iron.cull_mode=BaseMaterial3D.CULL_BACK
	iron.render_priority=0
	iron.disable_receive_shadows=false
	iron.normal_scale=1.05
	var outer:=mat("outer",Color("#343f46"),0.28,0.66)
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
	flame_mat=emissive("burner",Color("#ff8a3c"),0.30,0.6)
	for i in 4:
		primitive(self,"cylinder",Vector3(1.85+float(i)*0.38,0.50,1.62),Vector3(0.2,0.07,0.2),mat("knob",Color("#d8dde1"),0.4,0.3))
	# A copper kettle resting on the back burner.
	primitive(self,"sphere",Vector3(-2.0,1.08,-2.1),Vector3(1.15,0.9,1.15),mat("kettle",Color("#c46a3e"),0.32,0.55))
	primitive(self,"sphere",Vector3(-2.0,1.56,-2.1),Vector3(0.26,0.16,0.26),mat("kettle_knob",Color("#2a2f33"),0.4,0.3))
	primitive(self,"cylinder",Vector3(-2.0,1.36,-2.1),Vector3(0.08,1.15,0.08),mat("kettle_handle",Color("#2a2f33"),0.45,0.3),Vector3(0,0,0))
	primitive(self,"cone",Vector3(-1.35,1.18,-2.1),Vector3(0.32,0.5,0.32),mat("kettle_spout",Color("#c46a3e"),0.32,0.55),Vector3(0,0,70))
	# Concave revolved pan with shallow curved sides and rolled lip, open at the top.
	# v4: raised so even the hardest tilt clears the cooktop and counter completely
	# (no surface can slice through the pan), and the centre is capped solid so
	# the burner can never peek through a pinhole.
	pan=group(self,Vector3(0,PAN_Y,0))
	var profile:Array[Vector2]=[Vector2(0.01,-0.10),Vector2(1.08,-0.10),Vector2(1.30,-0.04),Vector2(1.48,0.12),Vector2(1.53,0.22),Vector2(1.48,0.25),Vector2(1.42,0.17),Vector2(1.27,0.03),Vector2(1.04,0.0),Vector2(0.01,0.0)]
	lathe(pan,profile,iron,"pan")
	var pan_cap:=disc(pan,0.16,iron)
	pan_cap.rotation=Vector3(-PI*0.5,0,0)
	pan_cap.position=Vector3(0,0.0012,0)
	pan_cap.name="PanFloorCap"
	var pan_cap_bottom:=disc(pan,0.16,iron)
	pan_cap_bottom.rotation=Vector3(PI*0.5,0,0)
	pan_cap_bottom.position=Vector3(0,-0.099,0)
	pan_cap_bottom.name="PanBottomCap"
	# Polished rim highlight around the rolled iron lip.
	lathe(pan,[Vector2(1.49,0.225),Vector2(1.535,0.248),Vector2(1.55,0.23),Vector2(1.505,0.20)],mat("pan_lip",Color("#7d8d95"),0.20,0.78),"pan_lip")
	primitive(pan,"box",Vector3(0,0.04,1.77),Vector3(0.28,0.15,0.65),outer)
	primitive(pan,"sphere",Vector3(0,0.045,2.43),Vector3(0.39,0.24,1.05),mat("handle",Color("#222c30"),0.59))
	for z in [1.40,1.58]: primitive(pan,"sphere",Vector3(0,0.15,z),Vector3(0.12,0.05,0.12),mat("rivets",Color("#a6b1b5"),0.26,0.75))
	food=group(self,Vector3(0,PAN_Y+0.11,0))
	var edge:=mat("cake_edge",Color("#c98236"),0.58)
	var cake_top:=mat("cake_top",Color("#f2c98f"),0.72,0,"pancake")
	cake_top.normal_scale=1.15
	var cake_back:=mat("cake_back",Color("#f4d3a4"),0.70,0,"toast")
	# Rounded, fluffy pancake: curved golden edge, domed toasted faces and a
	# crisp toasted ring around the circumference.
	var side_profile:Array[Vector2]=[Vector2(0.55,-0.075),Vector2(0.63,-0.05),Vector2(0.665,-0.01),Vector2(0.665,0.02),Vector2(0.63,0.055),Vector2(0.55,0.075)]
	lathe(food,side_profile,edge,"cake_edge")
	lathe(food,[Vector2(0.555,-0.068),Vector2(0.60,-0.050),Vector2(0.60,0.050),Vector2(0.555,0.068)],mat("cake_toast",Color("#b5692c"),0.55),"cake_toast")
	primitive(food,"sphere",Vector3(0,0.03,0),Vector3(1.18,0.115,1.18),cake_top)
	primitive(food,"sphere",Vector3(0,-0.045,0),Vector3(1.16,0.095,1.16),cake_back)
	# Glossy syrup pool with a warm amber sheen.
	var syrup:=mat("syrup",Color("#c9791f"),0.18,0.05)
	syrup.emission_enabled=true
	syrup.emission=Color("#7a3d08")
	syrup.emission_energy_multiplier=0.25
	primitive(food,"sphere",Vector3(0.02,0.095,0.02),Vector3(0.78,0.045,0.78),syrup)
	# Butter pat with melting drips and juicy berries with tiny highlights.
	var butter:=mat("butter",Color("#ffe27a"),0.32,0.0)
	primitive(food,"box",Vector3(0.12,0.155,0.06),Vector3(0.21,0.075,0.21),butter)
	primitive(food,"sphere",Vector3(0.12,0.20,0.06),Vector3(0.15,0.04,0.15),butter)
	for d in [[0.25,0.10,0.14,0.07],[0.02,0.10,-0.03,0.06],[0.18,0.10,0.17,0.055]]:
		primitive(food,"sphere",Vector3(d[0],d[1],d[2]),Vector3(d[3],d[3]*0.6,d[3]),butter)
	var berry:=mat("berry",Color("#c23852"),0.28,0.05)
	var berry2:=mat("berry2",Color("#8e2f5c"),0.30,0.05)
	var berry3:=mat("berry3",Color("#3d4fa8"),0.26,0.05)
	primitive(food,"sphere",Vector3(-0.26,0.125,0.14),Vector3(0.15,0.12,0.15),berry)
	primitive(food,"sphere",Vector3(-0.12,0.12,0.26),Vector3(0.13,0.105,0.13),berry2)
	primitive(food,"sphere",Vector3(-0.33,0.11,0.30),Vector3(0.11,0.09,0.11),berry3)
	primitive(food,"sphere",Vector3(-0.27,0.175,0.165),Vector3(0.035,0.025,0.035),mat("berry_shine",Color("#ffd9e2"),0.15,0.0))
	primitive(food,"sphere",Vector3(-0.13,0.165,0.28),Vector3(0.03,0.02,0.03),mat("berry_shine",Color("#ffd9e2"),0.15,0.0))
	primitive(food,"sphere",Vector3(-0.10,0.115,0.18),Vector3(0.16,0.03,0.10),mat("mint_leaf",Color("#4a9a5c"),0.6))
	# Rising steam wisps from the hot pancake.
	add_steam(12 if quality=="high" else 7 if quality=="medium" else 4)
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
	# Warm overhead kitchen light with a hanging pendant shade.
	var lamp:=OmniLight3D.new()
	lamp.position=Vector3(0,2.9,1.6)
	lamp.light_color=Color("#ffd9ab")
	lamp.light_energy=1.15
	lamp.omni_range=9.5
	lamp.omni_attenuation=1.1
	add_child(lamp)
	kitchen_lamp=lamp
	primitive(self,"cylinder",Vector3(-1.55,4.15,0.3),Vector3(0.03,0.9,0.03),mat("pendant_cord",Color("#2a3036"),0.7))
	primitive(self,"cone",Vector3(-1.55,3.62,0.3),Vector3(0.78,0.40,0.78),mat("pendant",Color("#c9683f"),0.36,0.45))
	primitive(self,"sphere",Vector3(-1.55,3.44,0.3),Vector3(0.18,0.20,0.18),emissive("pendant_bulb",Color("#ffe3b0"),1.6,0.4))
	# Open shelves with colourful jars complete the warm kitchen backdrop.
	for side in [-1,1]:
		primitive(self,"box",Vector3(side*4.45,1.95,-4.02),Vector3(2.2,0.10,0.42),mat("shelf",Color("#a4754d"),0.66,0.0,"wood"))
		for j in 3:
			var jc:Color=["#e9a15a","#8fc4a8","#e4c368"][j]
			primitive(self,"cylinder",Vector3(side*(3.6+float(j)*0.72),2.18,-4.02),Vector3(0.34,0.40,0.34),mat("jar"+str(j)+str(side),jc,0.32,0.05))
			primitive(self,"cylinder",Vector3(side*(3.6+float(j)*0.72),2.40,-4.02),Vector3(0.36,0.06,0.36),mat("jar_lid",Color("#6b5a48"),0.4,0.4))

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
	# Slow-drifting festive confetti above the arena plus a bunting garland.
	add_confetti(28 if quality=="high" else 16 if quality=="medium" else 9)
	for i in 12:
		var fx:float=-4.6+float(i)*0.84
		var sag:float=-0.22*sin(PI*float(i)/11.0)
		var fc:Color=flag_colors[i%4]
		primitive(self,"sphere",Vector3(fx,3.28+sag,-3.2),Vector3(0.26,0.34,0.04),mat("bunting"+str(i%4),fc,0.75))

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
	var shoe:=mat("shoe",Color("#eef2f3"),0.62)
	var sole:=mat("sole",Color("#27323a"),0.85)
	var pupil:=mat("pupil",Color("#1c1a1a"),0.35)
	var eye_white:=mat("eye_white",Color("#f8fbfc"),0.5)
	var trim:=mat("trim"+str(shirt_color),shirt_color.lightened(0.32),0.8)
	var band:=mat("band"+str(shirt_color),shirt_color.darkened(0.28),0.8)
	var upper:=group(g)
	primitive(upper,"sphere",Vector3(0,1.04,0),Vector3(0.52,0.67,0.29),shirt)
	primitive(upper,"sphere",Vector3(0,1.24,0),Vector3(0.64,0.22,0.30),shirt)
	# Sporty collar, chest stripe and belt give the shirt real shading layers.
	primitive(upper,"sphere",Vector3(0,1.32,0),Vector3(0.34,0.14,0.27),trim)
	primitive(upper,"box",Vector3(0,1.08,0.131),Vector3(0.34,0.045,0.02),trim)
	primitive(upper,"box",Vector3(0.145,1.13,0.128),Vector3(0.075,0.09,0.02),band)
	primitive(upper,"sphere",Vector3(0,0.80,0),Vector3(0.43,0.09,0.315),band)
	primitive(upper,"box",Vector3(0,0.80,0.150),Vector3(0.075,0.075,0.025),mat("buckle",Color("#e6c36a"),0.3,0.65))
	primitive(upper,"sphere",Vector3(0,0.78,0),Vector3(0.40,0.27,0.30),pants)
	primitive(upper,"cylinder",Vector3(0,1.36,0),Vector3(0.16,0.18,0.16),skin)
	primitive(upper,"sphere",Vector3(0,1.58,0),Vector3(0.34,0.40,0.32),skin)
	primitive(upper,"sphere",Vector3(0,1.69,-0.025),Vector3(0.35,0.25,0.33),hair)
	primitive(upper,"sphere",Vector3(0,1.56,0.158),Vector3(0.052,0.065,0.052),skin)
	primitive(upper,"sphere",Vector3(0,1.48,0.155),Vector3(0.07,0.018,0.022),mat("mouth",Color("#875b4e"),0.85))
	# Friendly eyes with whites, pupils and eyebrows.
	for side in [-1,1]:
		primitive(upper,"sphere",Vector3(side*0.068,1.60,0.150),Vector3(0.062,0.062,0.035),eye_white)
		primitive(upper,"sphere",Vector3(side*0.068,1.60,0.166),Vector3(0.032,0.036,0.028),pupil)
		primitive(upper,"sphere",Vector3(side*0.072,1.648,0.150),Vector3(0.062,0.016,0.022),hair)
		primitive(upper,"sphere",Vector3(side*0.17,1.58,0),Vector3(0.065,0.11,0.075),skin)
		primitive(upper,"sphere",Vector3(side*0.24,1.24,0),Vector3(0.20,0.20,0.20),shirt)
	# Sporty headband.
	primitive(upper,"cylinder",Vector3(0,1.665,0),Vector3(0.352,0.045,0.335),band)
	var arms:Array=[]
	var legs:Array=[]
	var hands:Array=[]
	var shoes:Array=[]
	for side in [-1,1]:
		arms.append([limb(g,shirt,0.17),limb(g,skin,0.135)])
		legs.append([limb(g,pants,0.21),limb(g,pants,0.17)])
		hands.append(primitive(g,"sphere",Vector3.ZERO,Vector3(0.15,0.18,0.14),skin))
		# Socks, plimsolls and dark soles ground the character.
		primitive(g,"cylinder",Vector3(side*0.27,0.15,0.045),Vector3(0.15,0.10,0.15),mat("sock",Color("#f4f6f7"),0.82))
		shoes.append(primitive(g,"sphere",Vector3(side*0.27,0.085,0.065),Vector3(0.22,0.15,0.40),shoe))
		primitive(g,"box",Vector3(side*0.27,0.022,0.065),Vector3(0.225,0.036,0.40),sole)
		primitive(g,"box",Vector3(side*0.27,0.105,0.145),Vector3(0.19,0.025,0.05),trim)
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

# v7: Settings > Effects. OFF hides and stops every particle pool.
func set_effects_enabled(on: bool) -> void:
	effects_enabled = on
	if on: return
	for p in particles:
		p.life = 0.0
		if is_instance_valid(p.node): p.node.visible = false
	for q in gush:
		q.life = 0.0
		if is_instance_valid(q.node): q.node.visible = false
	for s in steam:
		s.life = 0.0
		if is_instance_valid(s.node): s.node.visible = false
	for c in confetti:
		if is_instance_valid(c.node): c.node.visible = false
	for f in fireflies:
		if is_instance_valid(f.node): f.node.visible = false
	for pe in petals:
		if is_instance_valid(pe.node): pe.node.visible = false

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
	if not effects_enabled: return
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
	if not effects_enabled: return
	for p in particles:
		if float(p.life)<=0: continue
		p.life=float(p.life)-dt
		var node:Node3D=p.node
		var vel:Vector3=p.velocity
		vel.y-=9.81*dt
		p.velocity=vel
		node.position+=vel*dt
		node.visible=float(p.life)>0.0

func spawn_gush(at: Vector3, out_dir: Vector3, n: int, strength: float) -> void:
	# v5: droplets burst out of the overturned glass mouth and rain down.
	if not effects_enabled: return
	var started:=0
	for q in gush:
		if started>=n: break
		if float(q.life)>0.0: continue
		var node:Node3D=q.node
		var sz:float=rng.randf_range(0.07,0.145)
		q.size=sz
		node.position=at+Vector3(rng.randf_range(-0.20,0.20),rng.randf_range(-0.04,0.10),rng.randf_range(-0.20,0.20))
		node.scale=Vector3.ONE*sz
		node.visible=true
		# mostly downward + sideways; keep z small so no drop flies into the camera
		q.velocity=Vector3(out_dir.x*rng.randf_range(0.2,1.5)*strength,rng.randf_range(-1.1,0.15)*strength,rng.randf_range(-0.25,0.45)*strength+out_dir.z*0.4*strength)
		q.life=rng.randf_range(0.32,0.62)
		started+=1

func tick_gush(dt: float) -> void:
	if not effects_enabled: return
	for q in gush:
		if float(q.life)<=0.0: continue
		q.life=float(q.life)-dt
		var node:Node3D=q.node
		var vel:Vector3=q.velocity
		vel.y-=9.81*dt
		q.velocity=vel
		node.position+=vel*dt
		node.visible=float(q.life)>0.0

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
				foam[i].scale=Vector3(0.14+0.05*sin(sim.elapsed*4.2+i),0.025,0.55+0.22*sin(sim.elapsed*2.8+i))
			# Fine water spray lifts off the passing river surface (extra at danger).
			if log_ring_mat != null:
				var dg:=clampf(sim.danger,0.0,1.0)
				var rc:=Color("#2fe04a")
				if dg>=0.86: rc=Color("#ff3b30")
				elif dg>=0.68: rc=Color("#ffd21f")
				else: rc=Color("#2fe04a").lerp(Color("#9be14a"),clampf(dg/0.68,0.0,1.0)*0.35)
				log_ring_mat.albedo_color=rc
				log_ring_mat.emission=rc
				log_ring_mat.emission_energy_multiplier=1.15+(0.6*(0.5+0.5*sin(sim.elapsed*18.0)) if dg>=0.86 else 0.0)
			particle_clock-=dt
			if dt>0 and particle_clock<=0.0:
				particle_clock=0.14
				var spray_at:=rotor.position+Vector3(rng.randf_range(-1.15,1.15),-0.02,rng.randf_range(-1.7,1.3))
				var danger_spray:=sim.danger>=0.86
				spawn_particles(spray_at,2 if danger_spray else 1,0.72 if danger_spray else 0.52,Color("#d6f5fb"))
			tick_ambient(dt,sim.elapsed)
		"glass":
			tray.position.x=sim.player.x
			tray.rotation=Vector3(sim.tray_angle.y,0,sim.tray_angle.x)
			# v5: upside-down tip-over + gush
			if sim.glass_tipped:
				var te:=clampf(sim.glass_tip,0.0,1.0)
				var se:=te*te*(3.0-2.0*te)
				var ang:=se*PI*1.04
				var td:=sim.glass_tip_dir
				glass_root.rotation=Vector3(td.y*ang,0.0,-td.x*ang)
				glass_root.position=Vector3(td.x*0.30*se,1.50*se,td.y*0.30*se)
				var mouth_world:Vector3=glass_root.to_global(Vector3(0,Sim.GLASS_RIM,0))
				var mouth:=to_local(mouth_world)
				var outw:=Vector3(td.x,0.0,td.y)
				gush_clock-=dt
				if not tip_burst_done:
					tip_burst_done=true
					spawn_gush(mouth,outw,16,2.2)
				if sim.water>0.4 and gush_clock<=0.0:
					gush_clock=0.035
					spawn_gush(mouth,outw,4+int(se*3.0),1.5)
			else:
				glass_root.rotation=Vector3.ZERO
				glass_root.position=Vector3.ZERO
				tip_burst_done=false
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
				spawn_particles(to_local(at),2+int(clampf(sim.spill*3.0,0.0,3.0)),0.85+sim.spill*0.4,Color("#7bd3ec"))
			update_critters(dt,sim)
			tick_ambient(dt,sim.elapsed)
		"pan":
			pan.position=Vector3(sim.pan_offset.x,PAN_Y,sim.pan_offset.y)
			pan.rotation=Vector3(-sim.pan_angle.y,0,-sim.pan_angle.x)
			food.position=Vector3(sim.food.x,PAN_Y+sim.food.y,sim.food.z)
			food.rotation=Vector3(sim.food_angle,0,0)
			if not sim.airborne: food.rotation+=Vector3(-sim.pan_angle.y,0,-sim.pan_angle.x)
			if terminal_started: 
				food.position.y=maxf(0.12,food.position.y-end_clock*end_clock*2.0)
				food.rotation.x+=end_clock*2.0
			# Warm flame flicker and lamp breathing (slow, no flashing).
			if is_instance_valid(flame_mat): flame_mat.emission_energy_multiplier=0.30+0.07*sin(sim.elapsed*7.5)
			if is_instance_valid(kitchen_lamp): kitchen_lamp.light_energy=1.15+0.05*sin(sim.elapsed*4.2)
			# Gentle steam rises off the hot pancake.
			particle_clock-=dt
			if dt>0 and particle_clock<=0.0 and not steam.is_empty() and effects_enabled:
				particle_clock=0.15
				for s in steam:
					if float(s.life)>0: continue
					var sn:Node3D=s.node
					sn.visible=true
					s.pos=food.position+Vector3(rng.randf_range(-0.28,0.28),0.14,rng.randf_range(-0.28,0.28))
					s.vel=Vector3(rng.randf_range(-0.10,0.10),rng.randf_range(0.32,0.58),rng.randf_range(-0.06,0.06))
					s.life=1.7
					s.size=rng.randf_range(0.24,0.40)
					s.max=1.7
					break
			tick_ambient(dt,sim.elapsed)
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
			tick_ambient(dt,sim.elapsed)
	# Steam wisps expand, drift and fade using scale.
	for s in steam:
		if float(s.life)<=0.0: continue
		s.life=maxf(0.0,float(s.life)-dt)
		var sn:Node3D=s.node
		sn.visible=float(s.life)>0.0
		if sn.visible:
			var sv:Vector3=s.vel
			sv.x+=sin(float(s.life)*3.1+float(s.size)*20.0)*0.12*dt
			s.vel=sv
			s.pos=Vector3(s.pos)+sv*dt
			sn.position=s.pos
			var age:=1.0-float(s.life)/maxf(0.01,float(s.max))
			var k:=sin(PI*clampf(age,0.0,1.0))
			sn.scale=Vector3.ONE*float(s.size)*(0.30+1.25*k)+Vector3(0.05,0.05,0.05)*k
	tick_particles(dt)
	tick_gush(dt)
