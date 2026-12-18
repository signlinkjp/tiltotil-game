extends Node3D
# Wave surf & snow ski visuals (v3): Minecraft-style voxel world.
# Blocky riders, cube islands / chalets / pines / mountains and sharp pixel
# textures. The heightfield terrain shaders stay for the rideable surface.
const Sim=preload("res://scripts/glide_sim.gd")
const Voxel=preload("res://scripts/voxel_style.gd")
const OCEAN=preload("res://assets/ocean_glide.gdshader")
const SNOW=preload("res://assets/snow_glide.gdshader")
const TEX={"board":"board","ski":"ski","rock":"stone","cloth":"cloth","bark":"log"}
const TINTED=["cloth","checker","stripe"]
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
	update(sim,0.0)

func mat(key:String,color:Color,rough:float=0.7,metallic:float=0.0,tex:String="",tile:float=1.0)->StandardMaterial3D:
	if not mats.has(key):
		var m:=StandardMaterial3D.new()
		m.roughness=rough
		m.metallic=metallic
		var tn:String=TEX.get(tex,tex)
		if tn!="" and Voxel.has_tex(tn):
			m.albedo_color=color if tn in TINTED else Color.WHITE
			Voxel.apply(m,tn,tile)
		else:
			m.albedo_color=color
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

func box(parent:Node3D,p:Vector3,sz:Vector3,m:Material,rot:=Vector3.ZERO)->MeshInstance3D:
	return shape(parent,"box",p,sz,m,rot)

func group(parent:Node3D,p:=Vector3.ZERO)->Node3D:
	var n:=Node3D.new();parent.add_child(n);n.position=p;return n

func glow(key:String,color:Color,energy:float,rough:=0.5,metal:=0.0,tex:String="")->StandardMaterial3D:
	var m:=mat(key,color,rough,metal,tex)
	m.emission_enabled=true
	m.emission=color
	m.emission_energy_multiplier=energy
	return m

func sky_clouds(level:float,depth:float,spread:float,count:int)->void:
	# Blocky wool clouds.
	var m:=mat("cloud_puff",Color("#f6fbff"),0.96,0.0,"cloth")
	m.emission_enabled=true
	m.emission=Color("#dceef9")
	m.emission_energy_multiplier=0.30
	for i in count:
		var g:=group(self,Vector3(rng.randf_range(-spread,spread),level+rng.randf_range(-1.5,2.5),depth-rng.randf_range(0.0,42.0)))
		var sf:=rng.randf_range(0.8,1.5)
		for item in [[-2.6,0.0,0.0,4.2,1.5,2.2],[0.0,0.35,0.2,5.0,2.0,2.6],[2.8,0.1,-0.1,3.8,1.4,2.0],[1.1,-0.25,0.5,3.2,1.2,1.9]]:
			var puff:=box(g,Vector3(item[0],item[1],item[2])*sf,Vector3(item[3],item[4],item[5])*sf,m)
			puff.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func sun_orb(at:Vector3,radius:float,color:=Color("#ffe9a8"))->void:
	# Square pixel sun with stacked glow blocks.
	var sun:=box(self,at,Vector3.ONE*radius,glow("sun_orb",color,1.5,0.5,0.0,"gold"))
	sun.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in 2:
		var halo:=box(self,at,Vector3.ONE*radius*(1.45+0.4*k),glow("sun_halo",color,0.16,0.6))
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
		far_plane.material_override=mat("far_ocean",Color("#1e77a0"),0.36,0.03,"water",90.0)
		add_child(far_plane)

func palm(at:Vector3,s:float)->void:
	var trunk:=mat("palm_trunk",Color.WHITE,0.9,0.0,"log")
	var leaf:=mat("palm_leaf",Color.WHITE,0.85,0.0,"leaf")
	var g:=group(self,at)
	g.scale=Vector3.ONE*s
	for k in 3:
		box(g,Vector3(0.14*k,0.5+k*0.9,0),Vector3(0.36,0.92,0.36),trunk)
	box(g,Vector3(0.42,2.95,0),Vector3(0.62,0.34,0.62),leaf)
	for side in [-1,1]:
		box(g,Vector3(0.42+side*1.0,2.78,0),Vector3(1.15,0.18,0.52),leaf)
		box(g,Vector3(0.42,2.78,side*1.0),Vector3(0.52,0.18,1.15),leaf)
	box(g,Vector3(0.42,3.22,0),Vector3(0.3,0.3,0.3),mat("coconut",Color("#6b4b2f"),0.9,0.0,"cloth"))

func build_ocean_scene()->void:
	# Voxel islands, cube palms, block boats, square sun and block clouds.
	sun_orb(Vector3(36,28,-132),8.0)
	sky_clouds(22.0,-88.0,76.0,6)
	var rock:=mat("islandstone",Color.WHITE,0.95,0.0,"stone")
	var green:=mat("islandgreen",Color.WHITE,0.94,0.0,"grass_top")
	var sand:=mat("islandsand",Color.WHITE,0.9,0.0,"sand")
	var green_hi:=mat("islandgreen_hi",Color.WHITE,0.94,0.0,"leaf")
	for i in 3:
		var center:=Vector3(19+i*12,-1,-74-i*9)
		# Stepped block island: beach plate -> stone cliff -> grass top -> hill.
		box(self,center+Vector3(0,-0.5,0),Vector3(16.8,1.6,11.4),sand)
		box(self,center+Vector3(0,1.2,0),Vector3(13.6,4.2+i*1.0,9.4),rock)
		box(self,center+Vector3(0,3.6+i*0.5,0),Vector3(11.6,1.2,7.6),green)
		box(self,center+Vector3(-3.5,5.0+i*0.5,0.8),Vector3(5.4,1.8+i*0.3,4.8),green_hi)
		for k in 3:
			palm(Vector3(center.x-4.0+float(k)*3.6,center.y+4.3+i*0.5,-74-i*9),1.0)
	# Blocky sailboats with square sails.
	for item in [[-16.0,-52.0,1.0],[7.5,-66.0,0.8]]:
		var bx:float=item[0]
		var bz:float=item[1]
		var bs:float=item[2]
		box(self,Vector3(bx,0.35,bz),Vector3(2.6,0.8,0.9)*bs,mat("boat_hull",Color.WHITE,0.6,0.0,"plank"))
		box(self,Vector3(bx,1.9,bz),Vector3(0.12,2.6,0.12)*bs,mat("boat_mast",Color("#c9b28a"),0.7,0.0,"log"))
		box(self,Vector3(bx+0.55,2.15,bz),Vector3(1.5,2.3,0.12)*bs,mat("boat_sail",Color.WHITE,0.75,0.0,"cloth"),Vector3(0,0,-18))
		box(self,Vector3(bx-0.55,1.5,bz),Vector3(0.9,1.0,0.12)*bs,mat("boat_sail",Color.WHITE,0.75,0.0,"cloth"),Vector3(0,0,14))
	# Voxel whitecap blocks above the crest.
	for i in 16:
		var f:=box(self,Vector3.ZERO,Vector3(0.52,0.10,2.0),mat("crestfoam",Color.WHITE,0.72,0.0,"cloth"))
		boundary.append(f)

func tree(parent:Node3D,scale_factor:float=1.0)->Node3D:
	# Blocky snow pine: square trunk + layered leaf blocks + snow blocks.
	var t:=group(parent)
	t.scale=Vector3.ONE*scale_factor
	var bark:=mat("trunk",Color.WHITE,0.92,0.0,"bark")
	var needles:=mat("needles",Color.WHITE,0.93,0.0,"leaf")
	var snow:=mat("pine_snow",Color.WHITE,0.91,0.0,"snow")
	box(t,Vector3(0,0.82,0),Vector3(0.34,1.64,0.34),bark)
	for j in 3:
		var hh:=1.30-float(j)*0.16
		var width:=1.86-float(j)*0.42
		var h:=1.20+float(j)*0.62
		box(t,Vector3(0,h,0),Vector3(width,hh,width),needles)
		box(t,Vector3(0,h+hh*0.5+0.08,0),Vector3(width+0.16,0.22,width+0.16),snow)
	return t

func mountain(at:Vector3,width:float,height:float)->void:
	var rock:=mat("mountainface",Color.WHITE,0.95,0.0,"rock")
	var snow:=mat("mountainsnow",Color.WHITE,0.96,0.0,"snow")
	var mountain:=group(self,at)
	# 4 stacked block tiers with a snowy voxel cap.
	for tier in 4:
		var tw:float=width*(1.0-float(tier)*0.21)
		var th:float=height*0.27
		var ty:float=height*(0.135+float(tier)*0.25)
		box(mountain,Vector3(sin(float(tier)*1.9)*width*0.05,ty,0),Vector3(tw,th,tw*0.82),snow if tier>=3 else rock)
	box(mountain,Vector3(-width*0.25,height*0.17,1.5),Vector3(width*0.55,height*0.34,width*0.48),rock)

func build_alpine_scene()->void:
	sun_orb(Vector3(-34,28,-140),6.5)
	sky_clouds(25.0,-96.0,64.0,6)
	for i in 7:
		var side:float=-1 if i%2==0 else 1
		mountain(Vector3(side*(16+float(i/2)*13),-26,-104-float(i%3)*9),25.0+float(i%3)*5,31.0+float(i%2)*10)
	# Block alpine chalet with snow roof steps, glowing pixel windows and chimney.
	var wood:=mat("chalet_wood",Color.WHITE,0.86,0.0,"bark")
	var plaster:=mat("chalet_plaster",Color("#f1e6d2"),0.88,0.0,"cloth")
	var roof:=mat("chalet_roof",Color.WHITE,0.9,0.0,"snow")
	box(self,Vector3(8.9,0.95,1.2),Vector3(3.4,2.2,2.9),plaster)
	box(self,Vector3(8.9,0.5,1.2),Vector3(3.55,1.0,3.05),wood)
	box(self,Vector3(8.9,2.25,1.2),Vector3(4.5,0.75,3.9),roof)
	box(self,Vector3(8.9,2.95,1.2),Vector3(3.0,0.70,2.7),roof)
	box(self,Vector3(8.9,3.45,1.2),Vector3(1.5,0.42,1.4),roof)
	for wx in [8.15,9.65]:
		box(self,Vector3(wx,1.15,2.67),Vector3(0.62,0.62,0.06),glow("chalet_window",Color("#ffcf7e"),1.05,0.5,0.0,"gold"))
	box(self,Vector3(8.9,0.72,2.68),Vector3(0.56,1.15,0.06),mat("chalet_door",Color.WHITE,0.8,0.0,"wood"))
	box(self,Vector3(10.6,1.0,1.2),Vector3(0.42,1.7,0.42),mat("chimney",Color.WHITE,0.9,0.0,"brick"))
	for side in [-1,1]:
		for i in 12:
			var t:=tree(self,0.82+float((i*13+side+2)%7)*0.095)
			forest.append(t)
		for i in 10:
			var g:=group(self)
			box(g,Vector3(0,0.40,0),Vector3(0.12,0.80,0.12),mat("piste_pole",Color.WHITE,0.67,0.0,"stripe"))
			box(g,Vector3(0,0.86,0),Vector3(0.20,0.18,0.20),mat("piste_top",Color("#ffc76a"),0.75,0.0,"cloth"))
			boundary.append(g)

func build_obstacles()->void:
	# Fixed-size pool covers the visibility range even at maximum course spacing.
	for i in 9:
		var g:=group(self)
		var a:=group(g);var b:=group(g)
		if kind=="surf":
			var red:=mat("buoy_red",Color("#ed7854"),0.43,0.0,"cloth")
			var cream:=mat("buoy_cream",Color("#f8eee1"),0.55,0.0,"checker")
			# Voxel buoy: red block base, cream block band, red block cap.
			box(a,Vector3(0,0.26,0),Vector3(1.02,0.52,1.02),red)
			box(a,Vector3(0,0.64,0),Vector3(0.72,0.26,0.72),cream)
			box(a,Vector3(0,0.90,0),Vector3(0.44,0.26,0.44),red)
			# Voxel driftwood: square log beam with short branch blocks.
			var drift:=mat("driftwood",Color.WHITE,0.96,0.0,"bark")
			box(b,Vector3(0,0.20,0),Vector3(1.55,0.32,0.32),drift,Vector3(0,0,-8))
			box(b,Vector3(-0.30,0.36,0.14),Vector3(0.56,0.18,0.18),drift,Vector3(0,0,34))
			box(b,Vector3(0.40,0.32,-0.16),Vector3(0.48,0.16,0.16),drift,Vector3(0,0,-28))
		else:
			tree(a,1.05)
			var stone:=mat("stone",Color.WHITE,0.94,0.0,"rock")
			var snow:=mat("stone_snow",Color.WHITE,0.95,0.0,"snow")
			box(b,Vector3(0,0.27,0),Vector3(1.06,0.54,1.03),stone,Vector3(0,22,0))
			box(b,Vector3(0.16,0.24,0.12),Vector3(0.62,0.48,0.60),stone,Vector3(0,-16,0))
			box(b,Vector3(0,0.60,-0.04),Vector3(0.92,0.22,0.84),snow,Vector3(0,8,0))
		markers.append({"root":g,"a":a,"b":b})
		g.visible=false

func build_rider()->void:
	frame_node=group(self)
	board=group(frame_node)
	var skin:=mat("skin",Color.WHITE,0.8,0.0,"skin")
	if kind=="surf":
		var deck:=mat("boarddeck",Color.WHITE,0.45,0.0,"board")
		var rails:=mat("boardrail",Color("#f2dbb0"),0.5,0.0,"plank")
		# Flat voxel surfboard with stepped nose and three block fins.
		box(board,Vector3(0,0,0),Vector3(0.86,0.10,2.38),rails)
		box(board,Vector3(0,0.075,0),Vector3(0.82,0.05,2.30),deck)
		box(board,Vector3(0,0.075,-1.18),Vector3(0.56,0.05,0.24),deck)
		for side in [-1,0,1]:
			box(board,Vector3(side*0.23,-0.14,0.73),Vector3(0.10,0.26,0.20),mat("fin",Color("#225d69"),0.5,0.0,"cloth"))
	else:
		for side in [-1,1]:
			var ski:=group(board,Vector3(side*0.25,0,0))
			var top:=mat("skitop",Color.WHITE,0.44,0.05,"ski")
			box(ski,Vector3(0,0.02,0),Vector3(0.17,0.066,1.79),top)
			box(ski,Vector3(0,0.075,-0.96),Vector3(0.178,0.10,0.40),top,Vector3(-14,0,0))
			box(ski,Vector3(0,0.085,0.06),Vector3(0.195,0.11,0.36),mat("binding",Color("#273947"),0.6,0.16))
			skis.append(ski)
	rider=group(frame_node)
	torso=group(rider)
	var suit:=mat("jacket",Color("#dc7544") if kind=="surf" else Color("#f0b43f"),0.86,0.0,"cloth")
	var trim:=mat("trim",Color("#243b50"),0.86,0.0,"cloth")
	var face:=mat("face",Color.WHITE,0.8,0.0,"face")
	var hair:=mat("hair",Color.WHITE,0.9,0.0,"hair")
	var gear:=mat("helmet",Color("#263e4b"),0.49,0.08,"cloth")
	# Blocky torso, hips, neck, cube head (pixel face on the -z front) and cap.
	box(torso,Vector3(0,0.20,0),Vector3(0.50,0.60,0.28),suit)
	box(torso,Vector3(0,-0.025,0),Vector3(0.44,0.28,0.30),trim)
	box(torso,Vector3(0,0.53,0),Vector3(0.16,0.14,0.16),skin)
	box(torso,Vector3(0,0.72,-0.02),Vector3(0.36,0.38,0.34),skin)
	box(torso,Vector3(0,0.72,-0.195),Vector3(0.34,0.34,0.02),face)
	if kind=="ski":
		box(torso,Vector3(0,0.80,0),Vector3(0.38,0.24,0.36),gear)
		box(torso,Vector3(0,0.74,-0.21),Vector3(0.30,0.10,0.05),mat("goggles",Color("#2f8299"),0.17,0.55,"cloth"))
		box(torso,Vector3(0,0.19,0.164),Vector3(0.32,0.08,0.026),mat("jacket_stripe",Color("#f7efe0"),0.68,0.0,"stripe"))
	else:
		box(torso,Vector3(0,0.87,0.0),Vector3(0.38,0.12,0.36),hair)
		box(torso,Vector3(0,0.76,0.155),Vector3(0.36,0.26,0.04),hair)
	for i in 2:
		var leg_upper:=shape(rider,"box",Vector3.ZERO,Vector3(0.20,1,0.20),trim)
		var leg_lower:=shape(rider,"box",Vector3.ZERO,Vector3(0.16,1,0.16),trim if kind=="ski" else skin)
		var arm_upper:=shape(rider,"box",Vector3.ZERO,Vector3(0.162,1,0.162),suit)
		var arm_lower:=shape(rider,"box",Vector3.ZERO,Vector3(0.129,1,0.129),trim if kind=="ski" else skin)
		var boot:=shape(rider,"box",Vector3.ZERO,Vector3(0.20,0.15,0.36),gear if kind=="ski" else skin)
		var hand:=shape(rider,"box",Vector3.ZERO,Vector3(0.13,0.17,0.13),gear if kind=="ski" else skin)
		var knee:=shape(rider,"box",Vector3.ZERO,Vector3(0.19,0.19,0.19),trim)
		var elbow:=shape(rider,"box",Vector3.ZERO,Vector3(0.15,0.15,0.15),suit)
		limbs.append({"lu":leg_upper,"ll":leg_lower,"au":arm_upper,"al":arm_lower,"boot":boot,"hand":hand,"knee":knee,"elbow":elbow})
		if kind=="ski":
			poles.append(shape(rider,"box",Vector3.ZERO,Vector3(0.045,1,0.045),mat("pole",Color.WHITE,0.38,0.62,"metal")))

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
	var spray_m:=mat("spray",Color("#d6f5fa") if kind=="surf" else Color("#f0f8ff"),0.70,0.0,"cloth")
	var n:=40 if quality=="high" else 26 if quality=="medium" else 18
	for i in n:
		var node:=box(self,Vector3.ZERO,Vector3.ONE*0.09,spray_m)
		node.visible=false
		spray.append({"node":node,"p":Vector3.ZERO,"v":Vector3.ZERO,"life":0.0,"size":0.09})
	var wake_m:=mat("wake",Color("#e2f7f8") if kind=="surf" else Color("#9cc0db"),0.88,0.0,"cloth")
	for i in 26:
		var g:=group(self)
		if kind=="surf":
			box(g,Vector3.ZERO,Vector3(0.34,0.03,0.87),wake_m)
		else:
			for side in [-1,1]: box(g,Vector3(side*0.24,0.0,0),Vector3(0.085,0.02,1.05),wake_m)
		g.visible=false
		trail.append({"node":g,"x":0.0,"s":0.0,"heading":0.0,"length":1.0,"life":0.0})

func stamp(sim:Sim)->void:
	var t:=trail[trail_cursor]
	trail_cursor=(trail_cursor+1)%trail.size()
	t.x=sim.x-sin(sim.heading)*0.70
	t.s=sim.s-cos(sim.heading)*0.70
	t.heading=sim.heading
	t.length=clampf(sim.speed*0.075/1.05,0.40,1.70)
	t.life=1.60

func burst(sim:Sim,n:int,strength:float)->void:
	var made:=0
	for q in spray:
		if made>=n:break
		if float(q.life)>0:continue
		q.p=Vector3(sim.x,sim.y+0.06,sim.s-0.78)
		q.v=Vector3(rng.randf_range(-1.1,1.1)*strength,rng.randf_range(0.55,1.8)*strength,-rng.randf_range(1.2,3.0)*strength)
		q.life=rng.randf_range(0.30,0.65)
		q.size=rng.randf_range(0.045,0.12)*strength
		made+=1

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
