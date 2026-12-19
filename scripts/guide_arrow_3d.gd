extends Node3D
# v6: frameless 3D tilt-direction arrow floating directly in the play view.
# No panel, no frame: one large 3D arrow points in the direction the player must
# tilt. Colour = state:
#   level 0 stable  -> green
#   level 1 warning -> yellow
#   level 2 danger (wild / reversed tilt) -> red
# The node is a child of the stage camera, so it always faces the player; the
# arrow lies on a slightly tilted 3D plane so its thickness reads as real 3D.
# v6 changes:
#  - Every arrow mesh is paired with a black outline copy (inverted hull:
#    unshaded black, front-face culled, grown along the normals) for depth and
#    contrast on any background.
#  - Game modes: "maze" never shows an arrow (the board itself is the guide),
#    "log" shows only a left / right arrow plus a big coloured word
#    (左!! / 右!! / LEFT!! / RIGHT!!), "arrow" is the shared 8-direction arrow.
#  - Hints ON/OFF (Settings) hides every guide arrow.
const FONT=preload("res://assets/fonts/TiltUIJP.otf")
const COL_GREEN:=Color("#2fe04a")
const COL_YELLOW:=Color("#ffd21f")
const COL_RED:=Color("#ff3b30")
const OUTLINE:=Color(0.015,0.02,0.03)
const DIST:=1.45
const OUTLINE_GROW:=0.17
const LOG_TEXT_SIZE:=84
const LOG_OUTLINE_SIZE:=22
const LOG_TEXT_RIGHT:="右!!"
const LOG_TEXT_LEFT:="左!!"
const LOG_TEXT_RIGHT_EN:="RIGHT!!"
const LOG_TEXT_LEFT_EN:="LEFT!!"
var camera:Camera3D
var arrow_root:Node3D
var arrow:Node3D
var mat:StandardMaterial3D
var outline_mat:StandardMaterial3D
var command:=Vector2.ZERO
var level:=0
var tilt:=Vector2.ZERO
var phase:="run"
var active:=true
var visible_state:=false
var time:=0.0
var angle:=0.0
var has_angle:=false
var spin:=0.0
var pop:=0.0
var last_dir:=Vector2.ZERO
var base_scale:=1.0
var head_scale:=Vector3.ONE
var shaft_scale:=Vector3.ONE
var game_id:=""
var mode:="arrow"
var hints_enabled:=true
var english:=false
var text_node:Label3D
var text_font:FontVariation
var outline_meshes:Array[MeshInstance3D]=[]

func configure(cam:Camera3D, _quality:String, id:String="")->void:
	camera=cam
	game_id=id
	if id=="maze":
		mode="off"
	elif id=="log":
		mode="log"
	else:
		mode="arrow"
	mat=StandardMaterial3D.new()
	mat.albedo_color=COL_GREEN
	mat.roughness=0.30
	mat.metallic=0.05
	mat.emission_enabled=true
	mat.emission=COL_GREEN
	mat.emission_energy_multiplier=1.7
	mat.transparency=BaseMaterial3D.TRANSPARENCY_DISABLED
	mat.cull_mode=BaseMaterial3D.CULL_BACK
	# v6: inverted-hull outline. Expanding the mesh along its normals and
	# drawing only the front faces (which sit behind the coloured arrow) leaves
	# a crisp black rim around the whole silhouette.
	outline_mat=StandardMaterial3D.new()
	outline_mat.albedo_color=OUTLINE
	outline_mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	outline_mat.cull_mode=BaseMaterial3D.CULL_FRONT
	outline_mat.grow=true
	outline_mat.grow_amount=OUTLINE_GROW
	outline_mat.transparency=BaseMaterial3D.TRANSPARENCY_DISABLED
	outline_mat.disable_receive_shadows=true
	outline_mat.disable_ambient_light=true
	outline_mat.emission_enabled=false
	arrow_root=Node3D.new()
	add_child(arrow_root)
	arrow_root.position=Vector3(0,0,-DIST)
	arrow=Node3D.new()
	arrow_root.add_child(arrow)
	# Arrow built pointing +Y, centred around its own origin (length ~1.05).
	shaft_scale=Vector3(0.30,0.62,0.20)
	head_scale=Vector3(0.70,0.48,0.24)
	_mesh("box",Vector3(0,-0.18,0),shaft_scale)
	_mesh("cone",Vector3(0,0.32,0),head_scale)
	if mode=="log":
		_build_log_text()
	visible=false

func _mesh(kind:String, at:Vector3, sz:Vector3)->MeshInstance3D:
	var m:MeshInstance3D=MeshInstance3D.new()
	if kind=="cone":
		var c:=CylinderMesh.new()
		c.height=1.0;c.bottom_radius=0.5;c.top_radius=0.0;c.radial_segments=24
		m.mesh=c
	else:
		var b:=BoxMesh.new()
		b.size=Vector3.ONE
		m.mesh=b
	m.material_override=mat
	m.position=at
	m.scale=sz
	m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arrow.add_child(m)
	# Black outline twin: same mesh, slightly grown, back faces only.
	var o:MeshInstance3D=MeshInstance3D.new()
	o.name="Outline"
	o.mesh=m.mesh
	o.material_override=outline_mat
	o.position=at
	o.scale=sz
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arrow.add_child(o)
	outline_meshes.append(o)
	return m

func _build_log_text()->void:
	text_font=FontVariation.new()
	text_font.base_font=FONT
	text_font.variation_embolden=0.85
	text_node=Label3D.new()
	text_node.name="ArrowText"
	text_node.font=text_font
	text_node.font_size=LOG_TEXT_SIZE
	text_node.outline_size=LOG_OUTLINE_SIZE
	text_node.outline_modulate=OUTLINE
	text_node.modulate=COL_GREEN
	text_node.shaded=false
	text_node.double_sided=false
	text_node.no_depth_test=true
	text_node.fixed_size=false
	text_node.billboard=BaseMaterial3D.BILLBOARD_DISABLED
	text_node.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	text_node.render_priority=10
	text_node.outline_render_priority=9
	text_node.text=""
	text_node.visible=false
	add_child(text_node)

func set_state(cmd:Vector2, lv:int, tilt_vec:Vector2, cue_phase:String)->void:
	command=cmd if cmd.is_finite() else Vector2.ZERO
	level=clampi(lv,0,2)
	tilt=tilt_vec if tilt_vec.is_finite() else Vector2.ZERO
	phase=cue_phase

func set_active(value:bool)->void:
	active=value

func set_hints_enabled(value:bool)->void:
	hints_enabled=value
	if not value:
		_hide_now()
	if is_instance_valid(text_node) and not value:
		text_node.visible=false

func set_language(is_english:bool)->void:
	english=is_english

func _hide_now()->void:
	visible=false
	visible_state=false
	if is_instance_valid(text_node):
		text_node.visible=false

func _layout()->Vector2:
	# Half height / half width of the camera view at the arrow plane.
	var vp:=Vector2(540,960)
	if is_inside_tree(): vp=get_viewport().get_visible_rect().size
	var aspect:=clampf(vp.x/maxf(1.0,vp.y),0.2,3.0)
	if camera!=null and camera.projection==Camera3D.PROJECTION_ORTHOGONAL:
		var hh:=camera.size*0.5
		return Vector2(hh,hh*aspect)
	var hh2:=DIST*tan(deg_to_rad((camera.fov if camera!=null else 56.0)*0.5))
	return Vector2(hh2,hh2*aspect)

func _color_for(lv:int)->Color:
	if lv>=2: return COL_RED
	if lv==1: return COL_YELLOW
	return COL_GREEN

static func log_text_for(dir:int, is_english:bool)->String:
	if dir>0: return LOG_TEXT_RIGHT_EN if is_english else LOG_TEXT_RIGHT
	return LOG_TEXT_LEFT_EN if is_english else LOG_TEXT_LEFT

func advance(dt:float)->void:
	var step:=clampf(dt,0.0001,0.05)
	time+=step
	var show:=active and hints_enabled and phase!="end" and mode!="off"
	var dir:=Vector2.ZERO
	if show:
		if mode=="log":
			# Log Balance only ever asks for a left / right tilt.
			if command.x>0.08: dir=Vector2(1,0)
			elif command.x<-0.08: dir=Vector2(-1,0)
			else: show=false
		else:
			if command.length()>0.08: dir=command.normalized()
			elif tilt.length()>0.16: dir=-tilt.normalized()
	if not show:
		if visible_state:
			_hide_now()
		elif is_instance_valid(text_node) and text_node.visible:
			text_node.visible=false
		return
	if not visible_state:
		visible=true
		visible_state=true
		has_angle=false
	var he:=_layout()
	var hh:=he.x
	if dir!=Vector2.ZERO:
		var target:=atan2(-dir.x,dir.y)
		if not has_angle:
			angle=target
			has_angle=true
		else:
			angle=lerp_angle(angle,target,1.0-exp(-20.0*step))
		spin=0.0
		if last_dir.distance_to(dir)>0.5:
			pop=1.0
		last_dir=dir
	else:
		if level==0:
			spin=0.85
		else:
			spin=0.0
	pop=maxf(0.0,pop-step*3.0)
	var sz_factor:float=1.0 if level==0 else 1.08 if level==1 else 1.20
	var scale_px:float=hh*0.43*sz_factor*(1.0+0.05*sin(time*(11.0 if level>=2 else 6.0)))*(1.0+0.12*pop)
	base_scale=scale_px
	arrow_root.position=Vector3(0.0,-hh*0.58+sin(time*4.6)*hh*0.024,-DIST)
	arrow_root.scale=Vector3.ONE*base_scale
	# 3D pose: slight backward lean so thickness is visible, plus urgency motion.
	var jitter:=0.0
	if dir==Vector2.ZERO:
		if level==0:
			angle+=step*spin
		else:
			jitter=sin(time*36.0)*0.11
	elif level>=2:
		jitter=sin(time*30.0)*0.05
	elif level==1:
		jitter=sin(time*12.0)*0.025
	arrow.rotation=Vector3(0.40+0.07*sin(time*5.0),0.20*sin(time*2.3),angle+jitter)
	var col:=_color_for(level)
	mat.albedo_color=col
	mat.emission=col
	mat.emission_energy_multiplier=1.40+0.20*sin(time*(11.0 if level>=2 else 6.0))+0.50*pop
	if mode=="log" and is_instance_valid(text_node):
		var vp:=Vector2(540,960)
		if is_inside_tree(): vp=get_viewport().get_visible_rect().size
		var px_world:=2.0*hh/maxf(1.0,vp.y)
		text_node.pixel_size=px_world
		var word:=log_text_for(1 if dir.x>0 else -1,english)
		if text_node.text!=word: text_node.text=word
		text_node.modulate=col
		text_node.outline_modulate=OUTLINE
		text_node.position=Vector3(0.0,-hh*0.58+hh*0.30+sin(time*4.6)*hh*0.024,-DIST+0.02)
		text_node.visible=true
	else:
		if is_instance_valid(text_node) and text_node.visible:
			text_node.visible=false
