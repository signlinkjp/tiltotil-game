extends Node3D
# v5: frameless 3D tilt-direction arrow floating directly in the play view.
# No panel, no frame, no text: one large glowing 3D arrow points in the direction
# the player must tilt. Colour = state:
#   level 0 stable  -> green
#   level 1 warning -> yellow
#   level 2 danger (wild / reversed tilt) -> red
# The node is a child of the stage camera, so it always faces the player; the
# arrow lies on a slightly tilted 3D plane so its thickness reads as real 3D.
const COL_GREEN:=Color("#2fe04a")
const COL_YELLOW:=Color("#ffd21f")
const COL_RED:=Color("#ff3b30")
const DIST:=1.45
var camera:Camera3D
var arrow_root:Node3D
var arrow:Node3D
var mat:StandardMaterial3D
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

func configure(cam:Camera3D, _quality:String)->void:
	camera=cam
	mat=StandardMaterial3D.new()
	mat.albedo_color=COL_GREEN
	mat.roughness=0.30
	mat.metallic=0.05
	mat.emission_enabled=true
	mat.emission=COL_GREEN
	mat.emission_energy_multiplier=1.7
	mat.transparency=BaseMaterial3D.TRANSPARENCY_DISABLED
	mat.cull_mode=BaseMaterial3D.CULL_BACK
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
	return m

func set_state(cmd:Vector2, lv:int, tilt_vec:Vector2, cue_phase:String)->void:
	command=cmd if cmd.is_finite() else Vector2.ZERO
	level=clampi(lv,0,2)
	tilt=tilt_vec if tilt_vec.is_finite() else Vector2.ZERO
	phase=cue_phase

func set_active(value:bool)->void:
	active=value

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

func advance(dt:float)->void:
	var step:=clampf(dt,0.0001,0.05)
	time+=step
	var show:=active and phase!="end"
	if not show:
		if visible_state:
			visible=false
			visible_state=false
		return
	if not visible_state:
		visible=true
		visible_state=true
		has_angle=false
	var he:=_layout()
	var hh:=he.x
	# Direction to show: commanded tilt; otherwise tilt back against the current
	# (wild) tilt; if level and calm, the arrow slowly turns as a "steady" emblem.
	var dir:=Vector2.ZERO
	if command.length()>0.08: dir=command.normalized()
	elif tilt.length()>0.16: dir=-tilt.normalized()
	if dir!=Vector2.ZERO:
		var target:=atan2(-dir.x,dir.y)
		if not has_angle:
			angle=target
			has_angle=true
		else:
			angle=lerp_angle(angle,target,1.0-exp(-16.0*step))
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
