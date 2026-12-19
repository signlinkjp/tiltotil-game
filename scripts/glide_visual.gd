extends Node3D
const Sim=preload("res://scripts/glide_sim.gd")
const Premium=preload("res://scripts/premium_material.gd")
const OCEAN=preload("res://assets/ocean_glide.gdshader")
const SNOW=preload("res://assets/snow_glide.gdshader")
const TEX={"board":"res://assets/textures/surf_glide.png","ski":"res://assets/textures/ski_glide.png","rock":"res://assets/textures/alpine_rock.png","cloth":"res://assets/textures/cloth.png","bark":"res://assets/textures/bark.png"}
var kind: String
var quality: String
var segments:=24
var meshes:={}
var mats:={}
var rng:=RandomNumberGenerator.new()
var terrain: MeshInstance3D
var terrain_mat: ShaderMaterial
var far_plane: MeshInstance3D
var frame_node: Node3D
var skis: Array[Node3D]=[]
var board: Node3D
var rider: Node3D
var torso: Node3D
var limbs: Array[Dictionary]=[]
var poles: Array[MeshInstance3D]=[]
var markers: Array[Dictionary]=[]
var forest: Array[Node3D]=[]
var boundary: Array[Node3D]=[]
var spray: Array[Dictionary]=[]
var trail: Array[Dictionary]=[]
var trail_cursor:=0
var trail_clock:=0.0
var spray_clock:=0.0
var crash_clock:=0.0
var crashed:=false
var cue:=""
var last_s:=0.0
var ref_y:=0.0
var last_visual_s:=0.0
var pose_updates:=0
var surface_updates:=0
var active:=true
var smoke: Array[Dictionary]=[]
var smoke_clock:=0.0
var effects_enabled:=true
# v4 gimmicks: ski ramps + wild animals, surf shark + shadow-to-turtle.
var ramp_nodes: Array[Node3D]=[]
var wild_rigs: Array[Dictionary]=[]
var shark_rig: Node3D
var turtle_rig: Node3D
var shadow_disc: MeshInstance3D
var shadow_blobs: Array[MeshInstance3D]=[]
var shadow_mat: StandardMaterial3D
var was_air:=false
var last_turtle_phase:="none"
var surf_hazard_updates:=0
var wild_updates:=0

func setup(sim:Sim,p_quality:String,seed_value:int)->void:
	kind=sim.kind
	quality=p_quality
	segments=40 if quality=="high" else 24 if quality=="medium" else 16
	rng.seed=seed_value
	build_surface()
	if kind=="surf": build_ocean_scene()
	else: build_alpine_scene()
	build_obstacles()
	build_rider()
	build_effects()
	build_v4(sim)
	update(sim,0.0)

func mat(key:String,color:Color,rough:float=0.7,metallic:float=0.0,tex:String="")->StandardMaterial3D:
	if not mats.has(key):
		var m:=StandardMaterial3D.new()
		m.albedo_color=color
		m.roughness=rough
		m.metallic=metallic
		if TEX.has(tex): Premium.apply(m,TEX[tex],quality)
		mats[key]=m
	return mats[key]

func primitive(name_key:String)->PrimitiveMesh:
	if not meshes.has(name_key):
		var mesh:PrimitiveMesh
		match name_key:
			"sphere":
				var m:=SphereMesh.new()
				m.radius=0.5;m.height=1.0;m.radial_segments=segments;m.rings=maxi(6,segments/2)
				mesh=m
			"cylinder","cone","pine":
				var c:=CylinderMesh.new()
				c.height=1.0;c.bottom_radius=0.5;c.top_radius=0.5 if name_key=="cylinder" else 0.06 if name_key=="pine" else 0.0
				c.radial_segments=8 if name_key=="pine" else segments
				c.rings=1
				mesh=c
			_:
				var b:=BoxMesh.new();b.size=Vector3.ONE;mesh=b
		meshes[name_key]=mesh
	return meshes[name_key]

func shape(parent:Node3D,k:String,p:Vector3,sz:Vector3,m:Material,rot:=Vector3.ZERO)->MeshInstance3D:
	var n:=MeshInstance3D.new()
	n.mesh=primitive(k);n.material_override=m
	n.position=p;n.scale=sz;n.rotation_degrees=rot
	parent.add_child(n)
	return n

func group(parent:Node3D,p:=Vector3.ZERO)->Node3D:
	var n:=Node3D.new();parent.add_child(n);n.position=p;return n

func glow(key:String,color:Color,energy:float,rough:=0.5,metal:=0.0)->StandardMaterial3D:
	var m:=mat(key,color,rough,metal)
	m.emission_enabled=true
	m.emission=color
	m.emission_energy_multiplier=energy
	return m

func sky_clouds(level:float,depth:float,spread:float,count:int)->void:
	var m:=mat("cloud_puff",Color("#f6fbff"),0.96)
	m.emission_enabled=true
	m.emission=Color("#dceef9")
	m.emission_energy_multiplier=0.32
	for i in count:
		var g:=group(self,Vector3(rng.randf_range(-spread,spread),level+rng.randf_range(-1.5,2.5),depth-rng.randf_range(0.0,42.0)))
		var sf:=rng.randf_range(0.8,1.5)
		for item in [[-3.0,0.0,0.0,4.6,1.8,2.4],[0.0,0.4,0.2,5.4,2.4,2.8],[3.0,0.1,-0.1,4.2,1.7,2.2],[1.1,-0.25,0.5,3.4,1.4,2.0]]:
			var puff:=shape(g,"sphere",Vector3(item[0],item[1],item[2])*sf,Vector3(item[3],item[4],item[5])*sf,m)
			puff.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func sun_orb(at:Vector3,radius:float,color:=Color("#ffe9a8"))->void:
	var sun:=shape(self,"sphere",at,Vector3.ONE*radius,glow("sun_orb",color,1.5,0.5))
	sun.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in 2:
		var halo:=shape(self,"sphere",at,Vector3.ONE*radius*(1.45+0.4*k),glow("sun_halo",color,0.16,0.6))
		halo.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func build_surface()->void:
	var mesh:=PlaneMesh.new()
	mesh.size=Vector2(58 if kind=="surf" else 42,128)
	mesh.subdivide_width=96 if quality=="high" else 60 if quality=="medium" else 44
	mesh.subdivide_depth=136 if quality=="high" else 84 if quality=="medium" else 64
	terrain=MeshInstance3D.new()
	terrain.mesh=mesh
	terrain.position.z=-49.0
	terrain_mat=ShaderMaterial.new()
	terrain_mat.shader=OCEAN if kind=="surf" else SNOW
	terrain_mat.set_shader_parameter("detail_quality",1.0 if quality=="high" else 0.45 if quality=="medium" else 0.0)
	terrain.material_override=terrain_mat
	add_child(terrain)
	if kind=="surf":
		var plane:=PlaneMesh.new()
		plane.size=Vector2(300,290)
		far_plane=MeshInstance3D.new();far_plane.mesh=plane
		far_plane.position=Vector3(0,-0.24,-70)
		far_plane.material_override=mat("far_ocean",Color("#1e77a0"),0.36,0.03)
		add_child(far_plane)

func build_ocean_scene()->void:
	# Distant islands, sun, clouds and sailboats, beyond the rideable face.
	sun_orb(Vector3(36,28,-132),8.0)
	sky_clouds(22.0,-88.0,76.0,6)
	var rock:=mat("islandstone",Color("#5b6f76"),0.95,0.0,"rock")
	var green:=mat("islandgreen",Color("#3f7a5d"),0.94)
	var sand:=mat("islandsand",Color("#f2d9a4"),0.9)
	for i in 3:
		var center:=Vector3(19+i*12,-1,-74-i*9)
		shape(self,"sphere",center-Vector3(0,0.7,0),Vector3(16.8,2.0,11.4),sand)
		shape(self,"sphere",center,Vector3(15.5,6.0+i*1.4,10.0),rock)
		shape(self,"sphere",center+Vector3(0,1.5,0),Vector3(12.0,4.0+i,8.5),green)
		shape(self,"sphere",center+Vector3(-3.5,2.8+i*0.3,1.0),Vector3(6.5,3.0+i*0.4,6.0),mat("islandgreen_hi",Color("#5a9a6c"),0.94))
		# Palms on the island top: ringed trunks with drooping fronds and coconuts.
		for k in 3:
			var px:float=center.x-4.0+float(k)*3.6
			var py:float=center.y+3.6+i*0.6
			shape(self,"cylinder",Vector3(px,py,-74-i*9),Vector3(0.24,2.6,0.24),mat("palm_trunk",Color("#8a6544"),0.9))
			for r in 3:
				shape(self,"cylinder",Vector3(px,py+0.45+float(r)*0.7,-74-i*9),Vector3(0.28,0.10,0.28),mat("palm_ring",Color("#74533a"),0.9))
			for a in 5:
				var ang:=TAU*float(a)/5.0+float(k)
				shape(self,"sphere",Vector3(px+cos(ang)*0.82,py+1.28-0.05*float(a)*sin(ang*3.0),-74-i*9+sin(ang)*0.82),Vector3(2.15,0.26,0.62),mat("palm_leaf",Color("#3c8a5a"),0.85),Vector3(0,-rad_to_deg(ang),-16.0*cos(ang)))
			for q in 2:
				shape(self,"sphere",Vector3(px+(0.22 if q==0 else -0.20),py+1.16,-74-i*9+0.08*q),Vector3(0.24,0.24,0.24),mat("coconut",Color("#5b4028"),0.85))
	# A striped lighthouse with a warm lamp crowns the middle island.
	var lx:float=19.0+12.0
	var lz:float=-74.0-9.0
	shape(self,"cylinder",Vector3(lx,3.6,lz),Vector3(1.05,4.4,1.05),mat("light_house",Color("#f4efe4"),0.6))
	shape(self,"cylinder",Vector3(lx,4.4,lz),Vector3(1.12,0.55,1.12),mat("light_red",Color("#d9534f"),0.55))
	shape(self,"cylinder",Vector3(lx,5.9,lz),Vector3(1.16,0.9,1.16),glow("light_lamp",Color("#ffe3a0"),1.25,0.4))
	shape(self,"cone",Vector3(lx,6.6,lz),Vector3(1.5,0.85,1.5),mat("light_roof",Color("#c95b4e"),0.6))
	# A second sail and a painted hull stripe make the little boats readable.
	for item in [[-16.0,-52.0,1.0],[7.5,-66.0,0.8],[-4.0,-84.0,0.62]]:
		var bx:float=item[0]
		var bz:float=item[1]
		var bs:float=item[2]
		shape(self,"sphere",Vector3(bx,0.35,bz),Vector3(2.6,0.8,0.9)*bs,mat("boat_hull",Color("#f4efe4"),0.6))
		shape(self,"box",Vector3(bx,0.44,bz),Vector3(2.35,0.09,0.86)*bs,mat("boat_stripe",Color("#c95b4e"),0.55))
		shape(self,"cylinder",Vector3(bx,1.9,bz),Vector3(0.09,2.6,0.09)*bs,mat("boat_mast",Color("#c9b28a"),0.7))
		shape(self,"cone",Vector3(bx+0.55,2.15,bz),Vector3(1.5,2.3,0.12)*bs,mat("boat_sail",Color("#ffffff"),0.75),Vector3(0,0,-18))
		shape(self,"cone",Vector3(bx-0.42,1.65,bz),Vector3(0.95,1.55,0.10)*bs,mat("boat_sail2",Color("#ffd9a8"),0.75),Vector3(0,0,16))
	# Small whitecaps above crest, placed from the same analytic surface.
	for i in 16:
		var f:=shape(self,"sphere",Vector3.ZERO,Vector3(0.52,0.08,2.0),glow("crestfoam",Color("#f0fdff"),0.22,0.6))
		f.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		boundary.append(f)

func tree(parent:Node3D,scale_factor:float=1.0)->Node3D:
	var t:=group(parent)
	t.scale=Vector3.ONE*scale_factor
	var bark:=mat("trunk",Color("#675747"),0.92,0,"bark")
	var needles:=mat("needles",Color("#244f50"),0.93)
	var snow:=mat("pine_snow",Color("#dceaf1"),0.91)
	shape(t,"cylinder",Vector3(0,0.82,0),Vector3(0.26,1.64,0.26),bark)
	for j in 3:
		var hh:=1.58-float(j)*0.20
		var width:=1.82-float(j)*0.40
		var h:=1.24+float(j)*0.66
		shape(t,"pine",Vector3(0,h,0),Vector3(width,hh,width),needles,Vector3(0,12*j,0))
		shape(t,"cone",Vector3(0,h+0.23,0),Vector3(width*0.78,hh*0.79,width*0.78),snow,Vector3(0,12*j,0))
	return t

func mountain(at:Vector3,width:float,height:float)->void:
	var rock:=mat("mountainface",Color("#718b9e"),0.95,0,"rock")
	var snow:=mat("mountainsnow",Color("#c5d8e8"),0.96)
	var mountain:=group(self,at)
	shape(mountain,"cone",Vector3(0,height*0.5,0),Vector3(width,height,width*0.78),rock,Vector3(0,rng.randf_range(0,90),0))
	shape(mountain,"cone",Vector3(0,height*0.75,0),Vector3(width*0.54,height*0.52,width*0.43),snow,Vector3(0,rng.randf_range(0,90),0))
	shape(mountain,"cone",Vector3(-width*0.25,height*0.27,1.5),Vector3(width*0.70,height*0.60,width*0.56),rock)

func build_alpine_scene()->void:
	# Framing valley peaks remain distant; terrain/obstacles scroll in course coordinates.
	sun_orb(Vector3(-34,28,-140),6.5)
	sky_clouds(25.0,-96.0,64.0,6)
	for i in 7:
		var side:float=-1 if i%2==0 else 1
		mountain(Vector3(side*(16+float(i/2)*13),-26,-104-float(i%3)*9),25.0+float(i%3)*5,31.0+float(i%2)*10)
	# Warm alpine chalet by the start gate.
	var wood:=mat("chalet_wood",Color("#9a6a46"),0.86,0.0,"bark")
	var plaster:=mat("chalet_plaster",Color("#f1e6d2"),0.88)
	shape(self,"box",Vector3(8.9,0.95,1.2),Vector3(3.4,2.2,2.9),plaster)
	shape(self,"box",Vector3(8.9,0.5,1.2),Vector3(3.55,1.0,3.05),wood)
	shape(self,"cone",Vector3(8.9,2.55,1.2),Vector3(4.5,1.5,3.9),mat("chalet_roof",Color("#e9f2f8"),0.9))
	shape(self,"sphere",Vector3(8.9,3.35,1.2),Vector3(0.9,0.55,0.7),mat("chalet_roof",Color("#e9f2f8"),0.9))
	for wx in [8.15,9.65]:
		shape(self,"box",Vector3(wx,1.15,2.67),Vector3(0.62,0.62,0.06),glow("chalet_window",Color("#ffcf7e"),1.05,0.5))
	shape(self,"box",Vector3(8.9,0.72,2.68),Vector3(0.56,1.15,0.06),mat("chalet_door",Color("#5e3f2b"),0.8,0.0,"wood"))
	shape(self,"box",Vector3(10.6,1.0,1.2),Vector3(0.42,1.7,0.42),mat("chimney",Color("#8c8078"),0.9))
	# Balcony, snow-laden roof lip, icicles and glowing window halos.
	shape(self,"box",Vector3(8.9,0.98,2.86),Vector3(3.5,0.12,0.75),wood)
	shape(self,"box",Vector3(8.9,1.28,3.18),Vector3(3.5,0.09,0.08),wood)
	for bx2 in [7.2,8.05,8.9,9.75,10.6]:
		shape(self,"box",Vector3(bx2,1.15,3.18),Vector3(0.07,0.32,0.07),wood)
	for wx2 in [8.15,9.65]:
		shape(self,"sphere",Vector3(wx2,1.15,2.72),Vector3(0.78,0.78,0.16),glow("chalet_halo",Color("#ffcf7e"),0.45,0.5))
	for ic in 5:
		var ixc:float=7.4+float(ic)*0.75
		shape(self,"cone",Vector3(ixc,2.52,2.42),Vector3(0.10,0.36+0.10*float(ic%2),0.10),mat("icicle",Color("#dff4ff"),0.25,0.05),Vector3(180,0,0))
	shape(self,"sphere",Vector3(8.9,2.34,1.2),Vector3(4.05,0.55,3.55),mat("chalet_roof",Color("#e9f2f8"),0.9))
	# Chimney smoke wisps (soft, slow, fixed pool).
	var smoke_mat:=StandardMaterial3D.new()
	smoke_mat.albedo_color=Color(0.92,0.95,0.98,0.34)
	smoke_mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke_mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	smoke_mat.disable_receive_shadows=true
	for si in (10 if quality=="high" else 6 if quality=="medium" else 3):
		var sn:=shape(self,"sphere",Vector3(10.6,2.1,1.2),Vector3.ONE*0.1,smoke_mat)
		sn.visible=false
		sn.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smoke.append({"node":sn,"life":0.0,"anchor":Vector3(10.6,2.0,1.2),"size":0.42,"drift":rng.randf_range(0.1,0.35)})
	for side in [-1,1]:
		for i in 12:
			var t:=tree(self,0.82+float((i*13+side+2)%7)*0.095)
			forest.append(t)
		for i in 10:
			var g:=group(self)
			shape(g,"cylinder",Vector3(0,0.40,0),Vector3(0.075,0.80,0.075),mat("piste_pole",Color("#ed7c43"),0.67))
			shape(g,"sphere",Vector3(0,0.83,0),Vector3(0.16,0.15,0.16),mat("piste_top",Color("#ffc76a"),0.75))
			shape(g,"box",Vector3(0.15,0.72,0),Vector3(0.26,0.16,0.025),mat("piste_flag",Color("#ffd166"),0.7))
			boundary.append(g)

func build_obstacles()->void:
	# Fixed-size pool covers the visibility range even at maximum course spacing.
	for i in 9:
		var g:=group(self)
		var a:=group(g);var b:=group(g)
		if kind=="surf":
			var red:=mat("buoy_red",Color("#ed7854"),0.43)
			var cream:=mat("buoy_cream",Color("#f8eee1"),0.55)
			shape(a,"sphere",Vector3(0,0.26,0),Vector3(1.02,0.70,1.02),red)
			shape(a,"cylinder",Vector3(0,0.62,0),Vector3(0.42,0.53,0.42),cream)
			shape(a,"sphere",Vector3(0,0.91,0),Vector3(0.42,0.20,0.42),red)
			shape(b,"cylinder",Vector3(0,0.15,0),Vector3(0.40,1.55,0.40),mat("driftwood",Color("#cdb18a"),0.96,0,"bark"),Vector3(0,0,86))
			for q in [-0.51,0.44]:
				shape(b,"cylinder",Vector3(q,0.20,-0.18),Vector3(0.16,0.52,0.16),mat("driftwood",Color("#cdb18a"),0.96,0,"bark"),Vector3(55,0,30))
		else:
			tree(a,1.05)
			shape(b,"sphere",Vector3(0,0.27,0),Vector3(1.06,0.65,1.03),mat("stone",Color.WHITE,0.94,0,"rock"),Vector3(7,22,12))
			shape(b,"sphere",Vector3(0,0.47,-0.06),Vector3(0.88,0.31,0.79),mat("stone_snow",Color("#e7eef4"),0.95),Vector3(0,0,9))
		markers.append({"root":g,"a":a,"b":b})
		g.visible=false

func build_rider()->void:
	frame_node=group(self)
	board=group(frame_node)
	if kind=="surf":
		var rails:=mat("boardrail",Color("#f2dbb0"),0.5)
		var deck:=mat("boarddeck",Color.WHITE,0.45,0,"board")
		# Elliptic rounded board with layered rails and individual fins.
		shape(board,"sphere",Vector3(0,0,0),Vector3(0.91,0.13,2.45),rails)
		shape(board,"sphere",Vector3(0,0.025,0),Vector3(0.86,0.10,2.38),deck)
		shape(board,"box",Vector3(0,0.079,0),Vector3(0.085,0.012,1.75),mat("boardstripe",Color("#ffb469"),0.42))
		shape(board,"box",Vector3(0.16,0.078,0.15),Vector3(0.035,0.012,1.15),mat("boardstripe2",Color("#f7f1e4"),0.42))
		shape(board,"box",Vector3(-0.16,0.078,0.15),Vector3(0.035,0.012,1.15),mat("boardstripe2",Color("#f7f1e4"),0.42))
		for side in [-1,0,1]:
			shape(board,"cone",Vector3(side*0.23,-0.12,0.73),Vector3(0.10,0.29,0.20),mat("fin",Color("#225d69"),0.5),Vector3(180,0,0))
	else:
		for side in [-1,1]:
			var ski:=group(board,Vector3(side*0.25,0,0))
			var top:=mat("skitop",Color.WHITE,0.44,0.05,"ski")
			shape(ski,"box",Vector3(0,0.02,0),Vector3(0.17,0.066,1.79),top)
			shape(ski,"box",Vector3(0,0.058,0.0),Vector3(0.05,0.012,1.62),mat("skistripe",Color("#e07a4a"),0.4))
			shape(ski,"sphere",Vector3(0,0.075,-0.96),Vector3(0.178,0.12,0.44),top,Vector3(-14,0,0))
			shape(ski,"box",Vector3(0,0.085,0.06),Vector3(0.195,0.11,0.36),mat("binding",Color("#273947"),0.6,0.16))
			skis.append(ski)
	rider=group(frame_node)
	torso=group(rider)
	var suit:=mat("jacket",Color("#dc7544") if kind=="surf" else Color("#f0b43f"),0.86,0,"cloth")
	var trim:=mat("trim",Color("#243b50"),0.86,0,"cloth")
	var skin:=mat("skin",Color("#dca782"),0.8)
	var gear:=mat("helmet",Color("#263e4b"),0.49,0.08)
	shape(torso,"sphere",Vector3(0,0.20,0),Vector3(0.53,0.64,0.32),suit)
	shape(torso,"sphere",Vector3(0,-0.025,0),Vector3(0.43,0.31,0.32),trim)
	# Collar, zipper and chest trim give the jacket tailored shading.
	shape(torso,"sphere",Vector3(0,0.48,0),Vector3(0.32,0.14,0.28),mat("collar",Color("#f7efe0"),0.8))
	shape(torso,"box",Vector3(0,0.21,0.165),Vector3(0.028,0.37,0.02),mat("zipper",Color("#2a3b4a"),0.45,0.4))
	shape(torso,"box",Vector3(0.14,0.30,0.158),Vector3(0.09,0.06,0.018),mat("chest_patch",Color("#f7efe0"),0.7))
	shape(torso,"cylinder",Vector3(0,0.54,0),Vector3(0.15,0.15,0.15),skin)
	shape(torso,"sphere",Vector3(0,0.70,-0.02),Vector3(0.35,0.38,0.32),skin)
	shape(torso,"sphere",Vector3(0,0.80,0.02),Vector3(0.38,0.28,0.36),gear)
	# Glossy helmet ridge and goggle strap.
	shape(torso,"sphere",Vector3(0,0.865,0.03),Vector3(0.20,0.09,0.32),mat("helmet_hi",Color("#4c6b7c"),0.28,0.25))
	shape(torso,"cylinder",Vector3(0,0.75,0),Vector3(0.375,0.05,0.355),mat("strap",Color("#1f2c37"),0.6))
	if kind=="ski":
		shape(torso,"sphere",Vector3(0,0.72,-0.16),Vector3(0.37,0.16,0.13),mat("goggle_frame",Color("#e8eef2"),0.35,0.25))
		shape(torso,"sphere",Vector3(0,0.72,-0.20),Vector3(0.31,0.115,0.10),glow("goggles",Color("#2f9ab5"),0.28,0.12,0.55))
		shape(torso,"box",Vector3(0,0.19,0.168),Vector3(0.32,0.085,0.026),mat("jacket_stripe",Color("#f7efe0"),0.68))
	else:
		shape(torso,"sphere",Vector3(0,0.64,-0.176),Vector3(0.06,0.067,0.063),skin)
		shape(torso,"sphere",Vector3(0,0.90,-0.04),Vector3(0.28,0.11,0.24),mat("hair",Color("#3a2d25"),0.9))
	for i in 2:
		var leg_upper:=shape(rider,"cylinder",Vector3.ZERO,Vector3(0.20,1,0.20),trim)
		var leg_lower:=shape(rider,"cylinder",Vector3.ZERO,Vector3(0.16,1,0.16),trim if kind=="ski" else skin)
		var arm_upper:=shape(rider,"cylinder",Vector3.ZERO,Vector3(0.162,1,0.162),suit)
		var arm_lower:=shape(rider,"cylinder",Vector3.ZERO,Vector3(0.129,1,0.129),trim if kind=="ski" else skin)
		var boot:=shape(rider,"sphere",Vector3.ZERO,Vector3(0.20,0.15,0.36),gear if kind=="ski" else skin)
		var hand:=shape(rider,"sphere",Vector3.ZERO,Vector3(0.15,0.18,0.14),mat("glove",Color("#243b50"),0.7))
		var knee:=shape(rider,"sphere",Vector3.ZERO,Vector3(0.19,0.19,0.19),trim)
		var elbow:=shape(rider,"sphere",Vector3.ZERO,Vector3(0.14,0.14,0.14),suit)
		limbs.append({"lu":leg_upper,"ll":leg_lower,"au":arm_upper,"al":arm_lower,"boot":boot,"hand":hand,"knee":knee,"elbow":elbow})
		if kind=="ski":
			poles.append(shape(rider,"cylinder",Vector3.ZERO,Vector3(0.045,1,0.045),mat("pole",Color("#b9cbd4"),0.38,0.62)))

func link(n:MeshInstance3D,a:Vector3,b:Vector3,width:float)->void:
	var delta:=b-a
	n.position=(a+b)*0.5
	n.quaternion=Quaternion(Vector3.UP,delta.normalized()) if delta.length()>0.0001 else Quaternion.IDENTITY
	n.scale=Vector3(width,maxf(0.015,delta.length()),width)

func pose(sim:Sim)->void:
	pose_updates+=1
	var crouch:=0.13+absf(sim.bank)*0.40+maxf(0.0,sim.last_tilt.y)*0.14
	var hip_y:=0.79-crouch
	var lean_x:=-sim.bank*0.60
	var body_yaw:=0.30 if kind=="ski" else PI*0.5+0.20
	torso.position=Vector3(lean_x*0.17,hip_y,-0.08-0.15*crouch)
	torso.rotation=Vector3(-0.17-crouch*0.48 if kind=="ski" else -0.10,body_yaw,-sim.bank*0.58)
	for i in 2:
		var side:float=-1 if i==0 else 1
		var l:=limbs[i]
		var hip:Vector3
		var foot:Vector3
		var shoulder:Vector3
		var elbow:Vector3
		var hand:Vector3
		if kind=="surf":
			foot=Vector3(side*0.12,0.13,side*0.58)
			hip=Vector3(lean_x*0.17,hip_y,side*0.16-0.08)
			shoulder=Vector3(lean_x*0.17,hip_y+0.40,side*0.25-0.08)
			elbow=shoulder+Vector3(0.17+sim.bank*0.14,0.04+side*sim.bank*0.22,side*0.29)
			hand=elbow+Vector3(0.05,side*sim.bank*0.18-0.02,side*0.28)
		else:
			foot=Vector3(side*0.25,0.15,0.04)
			hip=Vector3(side*0.13+lean_x*0.17,hip_y,0.04)
			shoulder=Vector3(side*0.24+lean_x*0.18,hip_y+0.40,-0.12)
			elbow=shoulder+Vector3(side*0.19,-0.20,0.04)
			hand=elbow+Vector3(side*0.04,-0.11,-0.26)
			skis[i].rotation.y=sim.heading*0.16+side*0.018
			link(poles[i],hand,Vector3(side*0.50,0.08,0.70),0.045)
		var knee:=hip.lerp(foot,0.52)+Vector3(0.0,0,-0.06-crouch*0.18)
		link(l.lu,hip,knee,0.20);link(l.ll,knee,foot,0.16)
		link(l.au,shoulder,elbow,0.162);link(l.al,elbow,hand,0.129)
		l.boot.position=foot;l.hand.position=hand;l.knee.position=knee;l.elbow.position=elbow
		if kind=="surf": l.boot.rotation.y=PI*0.5

func build_effects()->void:
	var spray_m:=mat("spray",Color("#d6f5fa") if kind=="surf" else Color("#f0f8ff"),0.62)
	spray_m.emission_enabled=true
	spray_m.emission=Color("#9fe4f4") if kind=="surf" else Color("#cfe4ff")
	spray_m.emission_energy_multiplier=0.18
	var n:=40 if quality=="high" else 26 if quality=="medium" else 18
	for i in n:
		var node:=shape(self,"sphere",Vector3.ZERO,Vector3.ONE*0.08,spray_m)
		node.visible=false
		spray.append({"node":node,"p":Vector3.ZERO,"v":Vector3.ZERO,"life":0.0,"size":0.09})
	var wake_m:=mat("wake",Color("#e2f7f8") if kind=="surf" else Color("#9cc0db"),0.80)
	wake_m.emission_enabled=true
	wake_m.emission=Color("#bfeef5") if kind=="surf" else Color("#a9c9e6")
	wake_m.emission_energy_multiplier=0.16
	for i in 26:
		var g:=group(self)
		if kind=="surf":
			shape(g,"sphere",Vector3.ZERO,Vector3(0.34,0.012,0.87),wake_m)
		else:
			for side in [-1,1]: shape(g,"box",Vector3(side*0.24,0.0,0),Vector3(0.085,0.008,1.05),wake_m)
		g.visible=false
		trail.append({"node":g,"x":0.0,"s":0.0,"heading":0.0,"length":1.0,"life":0.0})

func stamp(sim:Sim)->void:
	if not effects_enabled:return
	var t:=trail[trail_cursor]
	trail_cursor=(trail_cursor+1)%trail.size()
	t.x=sim.x-sin(sim.heading)*0.70
	t.s=sim.s-cos(sim.heading)*0.70
	t.heading=sim.heading
	t.length=clampf(sim.speed*0.075/1.05,0.40,1.70)
	t.life=1.60

func burst(sim:Sim,n:int,strength:float)->void:
	if not effects_enabled:return
	var made:=0
	for q in spray:
		if made>=n:break
		if float(q.life)>0:continue
		q.p=Vector3(sim.x,sim.y+0.06,sim.s-0.78)
		q.v=Vector3(rng.randf_range(-1.1,1.1)*strength,rng.randf_range(0.55,1.8)*strength,-rng.randf_range(1.2,3.0)*strength)
		q.life=rng.randf_range(0.30,0.65)
		q.size=rng.randf_range(0.045,0.12)*strength
		made+=1

func build_v4(sim:Sim)->void:
	if kind=="ski":
		build_ramps(sim)
		build_wild_animals()
	elif kind=="surf":
		build_surf_hazards()

func build_ramps(sim:Sim)->void:
	# v4 ski jump ramps: bright snow deck with amber rails and glowing chevrons.
	var snow_m:=mat("ramp_snow",Color("#f7fcff"),0.82)
	var ice_m:=mat("ramp_ice",Color("#bfe6fa"),0.30,0.05)
	ice_m.emission_enabled=true
	ice_m.emission=Color("#7fc9f0")
	ice_m.emission_energy_multiplier=0.25
	var rail_m:=glow("ramp_rail",Color("#ffb347"),0.85,0.45)
	var chev_m:=glow("ramp_chev",Color("#ffe066"),1.05,0.4)
	for r in sim.ramps:
		var g:=group(self)
		var half:=float(r.half)
		var length:=float(r.len)
		var deck:=shape(g,"box",Vector3(0,0.30,0),Vector3(half*2.0,0.16,length),snow_m)
		deck.rotation_degrees=Vector3(16,0,0)
		shape(g,"box",Vector3(0,0.10,0.10),Vector3(half*2.02,0.26,length*0.84),ice_m)
		for side in [-1,1]:
			var rail:=shape(g,"box",Vector3(side*half,0.34,0),Vector3(0.12,0.14,length),rail_m)
			rail.rotation_degrees=Vector3(16,0,0)
			shape(g,"cylinder",Vector3(side*half,0.86,-length*0.48),Vector3(0.08,0.9,0.08),mat("ramp_post",Color("#e8eef2"),0.5,0.25))
			shape(g,"sphere",Vector3(side*half,1.33,-length*0.48),Vector3(0.20,0.20,0.20),rail_m)
		for k in 3:
			var cz:=0.75-float(k)*0.75
			var cy:=0.44-0.287*cz
			var ch:=shape(g,"cone",Vector3(0,cy,cz),Vector3(0.52,0.46,0.14),chev_m,Vector3(-90,0,0))
			ch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.visible=false
		ramp_nodes.append(g)

func build_wild_animals()->void:
	# v4 alpine animals that dash across the piste from the side.
	for kind_name in ["fox","rabbit","deer"]:
		wild_rigs.append(make_wild_animal(kind_name))

func make_wild_animal(kind_name:String)->Dictionary:
	var root:=group(self)
	root.visible=false
	var fur_col:=Color("#e0762e")
	var belly_col:=Color("#fff4e4")
	match kind_name:
		"fox":
			fur_col=Color("#e0762e"); belly_col=Color("#fff4e4")
		"rabbit":
			fur_col=Color("#eef0f2"); belly_col=Color("#ffffff")
		_:
			fur_col=Color("#9a6a44"); belly_col=Color("#f2e2c4")
	var fur:=mat("wild_"+kind_name,fur_col,0.9)
	var belly:=mat("wild_belly",belly_col,0.9)
	var dark:=mat("wild_eye",Color("#1d1a18"),0.32)
	var body:=group(root)
	match kind_name:
		"fox":
			shape(body,"sphere",Vector3(0,0.50,0),Vector3(0.42,0.38,0.92),fur)
			shape(body,"sphere",Vector3(0,0.44,0.10),Vector3(0.32,0.28,0.62),belly)
			shape(body,"sphere",Vector3(0,0.68,0.44),Vector3(0.36,0.32,0.36),fur)
			shape(body,"cone",Vector3(0,0.63,0.68),Vector3(0.20,0.28,0.18),fur,Vector3(78,0,0))
			shape(body,"sphere",Vector3(0,0.61,0.80),Vector3(0.07,0.06,0.06),dark)
			for side in [-1,1]:
				shape(body,"cone",Vector3(side*0.13,0.90,0.38),Vector3(0.14,0.24,0.09),fur,Vector3(0,0,side*-10))
				shape(body,"sphere",Vector3(side*0.13,0.92,0.415),Vector3(0.07,0.14,0.05),dark,Vector3(0,0,side*-10))
				shape(body,"sphere",Vector3(side*0.09,0.74,0.585),Vector3(0.06,0.07,0.04),dark)
			shape(body,"sphere",Vector3(0,0.50,-0.60),Vector3(0.28,0.28,0.72),fur,Vector3(18,0,0))
			shape(body,"sphere",Vector3(0,0.44,-0.94),Vector3(0.20,0.20,0.24),belly,Vector3(18,0,0))
			for sx in [-1,1]:
				for sz in [-0.30,0.30]:
					shape(body,"cylinder",Vector3(sx*0.15,0.20,sz),Vector3(0.09,0.42,0.09),dark if sz>0 else fur)
		"rabbit":
			shape(body,"sphere",Vector3(0,0.42,0),Vector3(0.40,0.44,0.56),fur)
			shape(body,"sphere",Vector3(0,0.36,0.12),Vector3(0.28,0.30,0.34),belly)
			shape(body,"sphere",Vector3(0,0.70,0.20),Vector3(0.32,0.30,0.32),fur)
			shape(body,"sphere",Vector3(0,0.66,0.34),Vector3(0.14,0.11,0.12),belly)
			for side in [-1,1]:
				shape(body,"sphere",Vector3(side*0.09,1.02,0.16),Vector3(0.09,0.38,0.07),fur,Vector3(-8,0,side*8))
				shape(body,"sphere",Vector3(side*0.09,1.02,0.185),Vector3(0.05,0.27,0.04),mat("wild_pink",Color("#f08ca0"),0.65),Vector3(-8,0,side*8))
				shape(body,"sphere",Vector3(side*0.095,0.72,0.33),Vector3(0.06,0.07,0.04),dark)
			shape(body,"sphere",Vector3(0,0.50,-0.30),Vector3(0.17,0.17,0.15),belly)
			for sx in [-1,1]:
				shape(body,"sphere",Vector3(sx*0.16,0.10,0.20),Vector3(0.14,0.18,0.30),fur)
				shape(body,"sphere",Vector3(sx*0.16,0.11,-0.16),Vector3(0.14,0.18,0.26),fur)
		_:
			shape(body,"sphere",Vector3(0,0.78,0),Vector3(0.44,0.42,1.02),fur)
			shape(body,"sphere",Vector3(0,0.70,0.14),Vector3(0.34,0.28,0.66),belly)
			shape(body,"cylinder",Vector3(0,0.98,0.42),Vector3(0.20,0.52,0.20),fur,Vector3(-24,0,0))
			shape(body,"sphere",Vector3(0,1.18,0.54),Vector3(0.32,0.30,0.40),fur)
			shape(body,"sphere",Vector3(0,1.12,0.74),Vector3(0.16,0.13,0.16),belly)
			shape(body,"sphere",Vector3(0,1.13,0.83),Vector3(0.06,0.05,0.05),dark)
			for side in [-1,1]:
				shape(body,"sphere",Vector3(side*0.20,1.26,0.56),Vector3(0.16,0.09,0.07),fur,Vector3(0,0,side*18))
				shape(body,"sphere",Vector3(side*0.10,1.22,0.735),Vector3(0.055,0.06,0.04),dark)
				shape(body,"cylinder",Vector3(side*0.10,1.52,0.50),Vector3(0.04,0.46,0.04),mat("wild_antler",Color("#d9c39c"),0.8),Vector3(-8,0,side*20))
				shape(body,"cylinder",Vector3(side*0.20,1.60,0.48),Vector3(0.035,0.26,0.035),mat("wild_antler",Color("#d9c39c"),0.8),Vector3(0,0,side*58))
				shape(body,"sphere",Vector3(side*0.16,0.06,0.36),Vector3(0.11,0.12,0.13),mat("wild_hoof",Color("#3a2c22"),0.7))
				shape(body,"sphere",Vector3(side*0.16,0.06,-0.36),Vector3(0.11,0.12,0.13),mat("wild_hoof",Color("#3a2c22"),0.7))
			for sx in [-1,1]:
				for sz in [-1,1]:
					shape(body,"cylinder",Vector3(sx*0.16,0.40,sz*0.36),Vector3(0.09,0.72,0.09),fur)
			shape(body,"sphere",Vector3(0,0.90,-0.54),Vector3(0.15,0.18,0.14),belly)
	return {"root":root,"body":body,"kind":kind_name}

func build_surf_hazards()->void:
	# v4 shark rig.
	shark_rig=group(self)
	shark_rig.visible=false
	var grey:=mat("shark_grey",Color("#6b7f8c"),0.55,0.05)
	var dark_grey:=mat("shark_dark",Color("#3e4f5b"),0.5,0.05)
	var white:=mat("shark_white",Color("#f1f5f7"),0.6)
	var eye:=mat("shark_eye",Color("#141414"),0.3)
	shape(shark_rig,"sphere",Vector3(0,0.05,0),Vector3(0.72,0.62,2.0),grey)
	shape(shark_rig,"sphere",Vector3(0,-0.10,0.05),Vector3(0.58,0.34,1.62),white)
	shape(shark_rig,"cone",Vector3(0,0.56,-0.10),Vector3(0.56,0.95,0.16),dark_grey,Vector3(0,0,0))
	shape(shark_rig,"cone",Vector3(0,0.05,-1.08),Vector3(0.74,0.86,0.15),dark_grey,Vector3(90,0,0))
	shape(shark_rig,"cone",Vector3(0,0.14,-1.05),Vector3(0.48,0.6,0.13),dark_grey,Vector3(-62,0,0))
	for side in [-1,1]:
		shape(shark_rig,"sphere",Vector3(side*0.52,0.0,0.22),Vector3(0.62,0.07,0.46),dark_grey,Vector3(0,0,side*-24))
		shape(shark_rig,"sphere",Vector3(side*0.20,0.14,0.82),Vector3(0.075,0.075,0.05),eye)
		shape(shark_rig,"sphere",Vector3(side*0.24,0.12,0.80),Vector3(0.12,0.10,0.05),white)
	# v4 turtle rig.
	turtle_rig=group(self)
	turtle_rig.visible=false
	var shell:=mat("turtle_shell",Color("#6fa05c"),0.55)
	var shell_hi:=mat("turtle_shell_hi",Color("#9cc06f"),0.5)
	var shell_dark:=mat("turtle_shell_dark",Color("#4a7050"),0.6)
	var skin:=mat("turtle_skin",Color("#a9cc93"),0.65)
	shell.emission_enabled=true; shell.emission=Color("#3c6a3a"); shell.emission_energy_multiplier=0.22
	shell_hi.emission_enabled=true; shell_hi.emission=Color("#5c8a4a"); shell_hi.emission_energy_multiplier=0.20
	skin.emission_enabled=true; skin.emission=Color("#527a48"); skin.emission_energy_multiplier=0.16
	var t_eye:=mat("turtle_eye",Color("#181512"),0.3)
	shape(turtle_rig,"sphere",Vector3(0,0.10,0),Vector3(1.10,0.60,1.22),shell)
	shape(turtle_rig,"sphere",Vector3(0,0.00,0),Vector3(1.34,0.22,1.46),shell_dark)
	for px in [-0.28,0.28]:
		for pz in [-0.34,0.0,0.34]:
			shape(turtle_rig,"sphere",Vector3(px,0.36-absf(px)*0.25, pz),Vector3(0.40,0.14,0.40),shell_hi)
	shape(turtle_rig,"sphere",Vector3(0,0.24,0.70),Vector3(0.36,0.32,0.40),skin)
	shape(turtle_rig,"sphere",Vector3(0,0.20,0.90),Vector3(0.20,0.15,0.16),skin)
	for side in [-1,1]:
		shape(turtle_rig,"sphere",Vector3(side*0.13,0.30,0.885),Vector3(0.07,0.075,0.05),t_eye)
		shape(turtle_rig,"sphere",Vector3(side*0.62,0.04,0.40),Vector3(0.52,0.09,0.30),skin,Vector3(0,side*-32,side*-14))
		shape(turtle_rig,"sphere",Vector3(side*0.56,0.04,-0.44),Vector3(0.40,0.08,0.26),skin,Vector3(0,side*26,side*-10))
	shape(turtle_rig,"sphere",Vector3(0,0.04,-0.72),Vector3(0.22,0.10,0.24),skin)
	turtle_rig.scale=Vector3.ONE*1.32
	shark_rig.scale=Vector3.ONE*1.22
	# v4 deep round shadow laid on the wave surface.
	shadow_mat=StandardMaterial3D.new()
	shadow_mat.albedo_color=Color(0.01,0.05,0.10,0.0)
	shadow_mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow_mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow_mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	shadow_mat.disable_receive_shadows=true
	shadow_mat.render_priority=1
	# The shadow is a cluster of soft dark blobs that each hug the local wave
	# surface (so steep wave faces never cut a flat disc into a rectangle).
	shadow_disc=shape(self,"cylinder",Vector3.ZERO,Vector3(2,0.02,2),shadow_mat)
	shadow_disc.visible=false
	shadow_disc.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadow_blobs.append(shadow_disc)
	for k in 10:
		var blob:=shape(self,"cylinder",Vector3.ZERO,Vector3(1.2,0.02,1.2),shadow_mat)
		blob.visible=false
		blob.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shadow_blobs.append(blob)

func set_shadow(shown:bool,alpha:float)->void:
	shadow_mat.albedo_color=Color(0.01,0.05,0.10,alpha)
	for b in shadow_blobs:
		b.visible=shown and alpha>0.01

func burst_at(sim:Sim,wx:float,rel_y:float,ws:float,n:int,strength:float)->void:
	var made:=0
	for q in spray:
		if made>=n: break
		if float(q.life)>0: continue
		q.p=Vector3(wx+rng.randf_range(-0.75,0.75),rel_y,ws+rng.randf_range(-0.75,0.75))
		q.v=Vector3(rng.randf_range(-1.4,1.4)*strength,rng.randf_range(0.9,2.7)*strength,rng.randf_range(-1.0,1.0)*strength)
		q.life=rng.randf_range(0.35,0.72)
		q.size=rng.randf_range(0.07,0.16)*strength
		made+=1

func update_v4(sim:Sim,dt:float)->void:
	if kind=="ski":
		for i in ramp_nodes.size():
			var r:Dictionary=sim.ramps[i]
			var g:Node3D=ramp_nodes[i]
			var z:=sim.s-float(r.s)
			g.visible=z<10.0 and z>-98.0
			if g.visible:
				g.position=Vector3(float(r.x),sim.height_at(float(r.x),float(r.s))-ref_y,z)
		for rig in wild_rigs:
			var node:Node3D=rig.root
			var found:Dictionary={}
			for c in sim.crossings:
				if int(c.state)==1 and String(c.kind)==String(rig.kind):
					found=c
					break
			if found.is_empty():
				node.visible=false
				continue
			var cx:=float(found.x)
			var cs:=float(found.s)
			var hop:=absf(sin(float(found.t)*9.0))*0.17
			node.visible=true
			node.position=Vector3(cx,sim.height_at(cx,cs)-ref_y+hop,sim.s-cs)
			node.rotation.y=-float(found.side)*PI*0.5
			node.rotation.x=sin(float(found.t)*18.0)*0.06
		wild_updates+=1
	elif kind=="surf":
		if is_instance_valid(shark_rig):
			var shark_z:=sim.s-sim.shark_s
			var show_shark:=sim.shark_active and shark_z>-44.0 and shark_z<9.0
			shark_rig.visible=show_shark
			if show_shark:
				var wave_y:=sim.height_at(sim.shark_x,sim.shark_s,sim.elapsed)
				shark_rig.position=Vector3(sim.shark_x,wave_y-ref_y-0.12+0.10*sin(sim.elapsed*5.0),sim.s-sim.shark_s)
				shark_rig.rotation.y=sin(sim.elapsed*3.4+sim.phase*3.0)*0.28
				shark_rig.rotation.z=sin(sim.elapsed*4.1)*0.14
		var tphase:=sim.turtle_phase
		var turtle_z:=sim.s-sim.turtle_s
		if tphase!="none" and turtle_z>-48.0 and turtle_z<9.0:
			var tx:=sim.turtle_x
			var ts:=sim.turtle_s
			var surf_y:=sim.height_at(tx,ts,sim.elapsed)-ref_y
			var n:=sim.normal_at(tx,ts,sim.elapsed)
			var rad:=0.5
			var alpha:=0.0
			match tphase:
				"shadow":
					var k:=clampf(sim.turtle_t/1.15,0.0,1.0)
					rad=lerpf(0.50,1.55,sqrt(k))
					alpha=lerpf(0.12,0.64,k)
				"up":
					rad=1.68+0.10*sin(sim.elapsed*6.0)
					alpha=0.60
				_:
					var k2:=clampf(sim.turtle_t/0.55,0.0,1.0)
					rad=lerpf(1.68,0.7,k2)
					alpha=lerpf(0.60,0.0,k2)
			set_shadow(tphase!="none",alpha)
			# Centre blob (shadow_disc) + six ring blobs conforming to the wave face.
			var centre_normal:=sim.normal_at(tx,ts,sim.elapsed)
			shadow_disc.position=Vector3(tx,surf_y+0.07,sim.s-ts)
			shadow_disc.quaternion=Quaternion(Vector3.UP,centre_normal)
			shadow_disc.scale=Vector3(rad*1.75,0.02,rad*1.75)
			for bi in range(1,shadow_blobs.size()):
				var a2:=TAU*float(bi-1)/float(shadow_blobs.size()-1)+0.25
				var ox:=cos(a2)*rad*0.52
				var oz:=sin(a2)*rad*0.52
				var wx:=tx+ox
				var ws:=ts+oz
				var blob:MeshInstance3D=shadow_blobs[bi]
				blob.position=Vector3(wx,sim.height_at(wx,ws,sim.elapsed)-ref_y+0.075,sim.s-ws)
				blob.quaternion=Quaternion(Vector3.UP,sim.normal_at(wx,ws,sim.elapsed))
				blob.scale=Vector3(rad*1.12,0.02,rad*1.12)
			var show_t:=tphase=="up" or tphase=="dive"
			turtle_rig.visible=show_t
			if show_t:
				var rise:=1.0
				if tphase=="up":
					rise=clampf(sim.turtle_t/0.30,0.0,1.0)
				else:
					rise=1.0-clampf(sim.turtle_t/0.55,0.0,1.0)
				var ease:=rise*rise*(3.0-2.0*rise)
				turtle_rig.position=Vector3(tx,surf_y+lerpf(-1.6,0.02,ease)+0.05*sin(sim.elapsed*4.0),sim.s-ts)
				turtle_rig.rotation.y=0.35*sin(sim.elapsed*1.6+sim.phase*5.0)
				turtle_rig.rotation.z=sin(sim.elapsed*2.4)*0.10
			if tphase=="up" and last_turtle_phase=="shadow" and dt>0.0:
				burst_at(sim,tx,surf_y+0.15,ts,18,1.9)
		else:
			set_shadow(false,0.0)
			turtle_rig.visible=false
		last_turtle_phase=tphase
		surf_hazard_updates+=1
	if dt>0.0 and was_air and not sim.air:
		# v4: snowy landing burst after crest hops and ramp jumps.
		burst(sim,16,1.75)
	was_air=sim.air

func update_world(sim:Sim)->void:
	ref_y=sim.height_at(sim.x,sim.s)
	terrain_mat.set_shader_parameter("progress",sim.s)
	terrain_mat.set_shader_parameter("phase",sim.phase)
	terrain_mat.set_shader_parameter("reference_y",ref_y)
	if kind=="surf":
		terrain_mat.set_shader_parameter("elapsed",sim.elapsed)
		far_plane.position.y=-0.28-ref_y
		for i in boundary.size():
			var d:=sim.s+float(i)*5.6-4.0
			var px:=sim.wave_crest(d,sim.elapsed)+0.16+0.12*sin(sim.elapsed*3.7+i)
			boundary[i].position=Vector3(px,sim.height_at(px,d)-ref_y+0.06,sim.s-d)
	else:
		terrain_mat.set_shader_parameter("elapsed",sim.elapsed)
		var base:=floori(sim.s/8.0)
		for i in forest.size():
			var side:float=-1 if i<12 else 1
			var k:=base+i%12-1
			var d:=float(k)*8.0+float((k*13+89)%5)*0.44
			var px:=sim.course_center(d)+side*(7.5+float(posmod(k*7,5))*0.46)
			forest[i].position=Vector3(px,sim.height_at(px,d)-ref_y,sim.s-d)
		var post_base:=floori(sim.s/9.0)
		for i in boundary.size():
			var side:float=-1 if i<10 else 1
			var d:=float(post_base+i%10-1)*9.0
			var px:=sim.course_center(d)+side*5.30
			boundary[i].position=Vector3(px,sim.height_at(px,d)-ref_y,sim.s-d)
	for i in markers.size():
		var m:=markers[i]
		var g:Node3D=m.root
		var j:=maxi(0,sim.course_index-1)+i
		if j>=sim.course.size():
			g.visible=false
			continue
		var o:=sim.course[j]
		var d:=float(o.s)
		var z:=sim.s-d
		g.visible=z<=8 and z>=-104
		if g.visible:
			var px:=float(o.x)
			g.position=Vector3(px,sim.height_at(px,d)-ref_y,z)
			g.scale=Vector3(Sim.OBSTACLE_SCALE,1.0,Sim.OBSTACLE_SCALE)
			m.a.visible=o.kind in ["buoy","tree"]
			m.b.visible=not m.a.visible
	surface_updates+=1

func surface_basis(sim:Sim)->Basis:
	var normal:=sim.normal_at(sim.x,sim.s)
	if sim.air: normal=normal.lerp(Vector3.UP,0.72).normalized()
	var f:=Vector3(sin(sim.heading),0,-cos(sim.heading))
	f=(f-normal*normal.dot(f)).normalized()
	var b:=Basis.looking_at(f,normal)
	return b.rotated(f,sim.bank*0.40).orthonormalized()

func update(sim:Sim,dt:float)->void:
	if not active and dt>0:return
	update_world(sim)
	update_v4(sim,dt)
	frame_node.basis=surface_basis(sim)
	frame_node.position=Vector3(sim.x,sim.y-ref_y,0)
	pose(sim)
	if sim.terminal and not sim.won and not crashed:
		crashed=true
		burst(sim,18,1.8)
	if crashed:
		crash_clock+=dt
		rider.position=Vector3(signf(sim.bank+0.001)*crash_clock*0.9,0.2*sin(crash_clock*4.4)-0.30*crash_clock,crash_clock*0.6)
		rider.rotation=Vector3(crash_clock*1.8,0,-signf(sim.bank+0.001)*minf(1.50,crash_clock*2.9))
		board.rotation.z=minf(1.15,crash_clock*2.1)
	else:
		trail_clock-=dt
		spray_clock-=dt
		if dt>0 and not sim.air and sim.speed>5.0 and trail_clock<=0:
			stamp(sim)
			trail_clock=0.075
		if dt>0 and not sim.air and spray_clock<=0 and sim.speed>6:
			var strength:=0.55+absf(sim.bank)*1.5+sim.speed*0.018
			burst(sim,2 if absf(sim.bank)<0.17 else 4,strength)
			spray_clock=0.105
		elif dt>0 and sim.air and spray_clock<=0 and sim.speed>5.0:
			# Light snow powder trails under the skis during jumps.
			if kind=="ski": burst(sim,1,0.8)
			spray_clock=0.14
	# Chalet chimney smoke drifts slowly upward (surf keeps the pool idle).
	if kind=="ski" and not smoke.is_empty() and effects_enabled:
		smoke_clock-=dt
		if dt>0 and smoke_clock<=0:
			smoke_clock=0.34
			for sm in smoke:
				if float(sm.life)>0: continue
				sm.life=2.6
				sm.node.visible=true
				break
		for sm in smoke:
			if float(sm.life)<=0: continue
			sm.life=maxf(0.0,float(sm.life)-dt)
			var sn:Node3D=sm.node
			sn.visible=float(sm.life)>0.0
			if sn.visible:
				var age:=1.0-float(sm.life)/2.6
				var base:Vector3=sm.anchor
				sn.position=Vector3(base.x+sin(age*4.0+float(sm.size)*7.0)*0.35+float(sm.drift)*age*2.4,base.y+age*3.4,base.z+0.15*age)
				sn.scale=Vector3.ONE*float(sm.size)*(0.35+1.9*sin(PI*clampf(age,0.0,1.0)))
	for t in trail:
		var node:Node3D=t.node
		t.life=maxf(0.0,float(t.life)-dt)
		node.visible=float(t.life)>0.0
		if node.visible:
			var px:=float(t.x)
			var d:=float(t.s)
			node.position=Vector3(px,sim.height_at(px,d)-ref_y+0.012,sim.s-d)
			var up:=sim.normal_at(px,d)
			var f:=Vector3(sin(float(t.heading)),0,-cos(float(t.heading)))
			f=(f-up*up.dot(f)).normalized()
			node.basis=Basis.looking_at(f,up).scaled(Vector3(clampf(float(t.life)/0.5,0.1,1.0),1.0,float(t.length)))
	for q in spray:
		var node:Node3D=q.node
		q.life=maxf(0.0,float(q.life)-dt)
		node.visible=float(q.life)>0
		if node.visible:
			var v:Vector3=q.v
			v.y-=Sim.GRAVITY*dt*0.60
			q.v=v
			q.p=Vector3(q.p)+v*dt
			var p:Vector3=q.p
			node.position=Vector3(p.x,p.y-ref_y,sim.s-p.z)
			node.scale=Vector3.ONE*float(q.size)*clampf(float(q.life)/0.23,0.1,1)
	last_s=sim.s

func set_active(value:bool)->void:
	active=value

# v7: Settings > Effects. OFF hides and stops spray / wake / smoke pools.
func set_effects_enabled(on:bool)->void:
	effects_enabled=on
	if on:return
	for q in spray:
		q.life=0.0
		if is_instance_valid(q.node): q.node.visible=false
	for t in trail:
		t.life=0.0
		if is_instance_valid(t.node): t.node.visible=false
	for sm in smoke:
		sm.life=0.0
		if is_instance_valid(sm.node): sm.node.visible=false
