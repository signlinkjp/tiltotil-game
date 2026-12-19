extends Node3D
# v6: frameless 3D tilt-direction arrow floating directly in the play view.
# v8: black outline rebuilt as its own continuous, closed, watertight solid
#     behind a continuous arrow-shaped coloured fill (no normal-inflation).
#     - One continuous 7-vertex arrow silhouette (shaft + head joined, no gap).
#     - The fill is an extruded prism of that silhouette.
#     - The outline is a separate extruded prism of the same silhouette offset
#       outward by a uniform margin (miter joins) and made slightly deeper to
#       the back. It is a solid black layer, so corners can never crack open
#       and oblique views show a clean even black rim instead of shifted shadows.
#     - Both prisms are generated once and share one uniform scale, so the rim
#       thickness is identical on every edge from any viewing angle.
# Colour = state: level 0 stable -> green, level 1 warning -> yellow,
# level 2 danger (wild / reversed tilt) -> red.
# Game modes: maze now shows contextual arrows, "log" shows only a left / right
# arrow plus a big coloured word, "arrow" is the shared 8-direction arrow.
# Hints ON/OFF (Settings) hides every guide arrow.
const I18n=preload("res://scripts/i18n.gd")
const FONT=preload("res://assets/fonts/TiltUIJP.otf")
const FALLBACK_PATHS=["res://assets/fonts/TiltUIFallbackCJK.otf","res://assets/fonts/TiltUIFallbackThai.otf","res://assets/fonts/TiltUIFallbackLatin.otf"]
const COL_GREEN:=Color("#2fe04a")
const COL_YELLOW:=Color("#ffd21f")
const COL_RED:=Color("#ff3b30")
const OUTLINE:=Color(0.015,0.02,0.03)
const DIST:=1.45
# v8: no normal inflation. Kept at 0 for compatibility; outline is explicit geometry.
const OUTLINE_GROW:=0.0
const OUTLINE_MARGIN:=0.075
const FILL_DEPTH:=0.06
const OUTLINE_BACK_PAD:=0.008
const OUTLINE_FRONT_INSET:=0.004
const LOG_TEXT_SIZE:=84
const LOG_OUTLINE_SIZE:=22
const LOG_TEXT_RIGHT:="右!!"
const LOG_TEXT_LEFT:="左!!"
const LOG_TEXT_RIGHT_EN:="RIGHT!!"
const LOG_TEXT_LEFT_EN:="LEFT!!"
# Arrow silhouette pointing +Y (clockwise when viewed from +Z, Godot front face).
const ARROW_SILHOUETTE:=[Vector2(0,0.56),Vector2(0.40,0.06),Vector2(0.15,0.06),Vector2(0.15,-0.47),Vector2(-0.15,-0.47),Vector2(-0.15,0.06),Vector2(-0.40,0.06)]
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
var lang_code:="ja"
var text_node:Label3D
var text_font:FontVariation
var outline_meshes:Array[MeshInstance3D]=[]
var fill_mesh:MeshInstance3D
var outline_mesh:MeshInstance3D
var fill_polygon:=PackedVector2Array()
var outline_polygon:=PackedVector2Array()
var fill_depth:=FILL_DEPTH
var outline_z_back:=-FILL_DEPTH*0.5-OUTLINE_BACK_PAD
var outline_z_front:=FILL_DEPTH*0.5-OUTLINE_FRONT_INSET

func configure(cam:Camera3D, _quality:String, id:String="")->void:
	camera=cam
	game_id=id
	if id=="maze":
		mode="arrow"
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
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	# v8: explicit solid black outline layer. No shader growth and no inverted
	# hull: the black prism is simply larger in width/height and slightly deeper
	# toward the back, so it wraps the coloured fill cleanly at every corner.
	outline_mat=StandardMaterial3D.new()
	outline_mat.albedo_color=OUTLINE
	outline_mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	outline_mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	outline_mat.grow=false
	outline_mat.grow_amount=0.0
	outline_mat.transparency=BaseMaterial3D.TRANSPARENCY_DISABLED
	outline_mat.disable_receive_shadows=true
	outline_mat.disable_ambient_light=true
	outline_mat.emission_enabled=false
	arrow_root=Node3D.new()
	add_child(arrow_root)
	arrow_root.position=Vector3(0,0,-DIST)
	arrow=Node3D.new()
	arrow_root.add_child(arrow)
	fill_polygon=PackedVector2Array(ARROW_SILHOUETTE)
	outline_polygon=offset_polygon(fill_polygon,OUTLINE_MARGIN)
	head_scale=Vector3(0.80,0.56,1.0)
	shaft_scale=Vector3(0.30,0.62,1.0)
	# Outline first (drawn behind), then the coloured fill in front.
	outline_mesh=MeshInstance3D.new()
	outline_mesh.name="Outline"
	outline_mesh.mesh=build_frame_mesh(fill_polygon,outline_polygon,outline_z_back,outline_z_front)
	outline_mesh.material_override=outline_mat
	outline_mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arrow.add_child(outline_mesh)
	outline_meshes.append(outline_mesh)
	fill_mesh=MeshInstance3D.new()
	fill_mesh.name="Fill"
	fill_mesh.mesh=build_prism_mesh(fill_polygon,-FILL_DEPTH*0.5,FILL_DEPTH*0.5)
	fill_mesh.material_override=mat
	fill_mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arrow.add_child(fill_mesh)
	_build_log_text()
	visible=false

# ---------------------------------------------------------------- v8 geometry builders
static func polygon_signed_area(poly:PackedVector2Array)->float:
	var a:=0.0
	for i in poly.size():
		var p:=poly[i]
		var q:=poly[(i+1)%poly.size()]
		a+=p.x*q.y-q.x*p.y
	return a*0.5

# Outward offset with miter joins. The arrow silhouette is clockwise, so the
# outward normal of edge (a->b) is (-e.y, e.x).
static func offset_polygon(poly:PackedVector2Array,margin:float)->PackedVector2Array:
	var n:=poly.size()
	var out:=PackedVector2Array()
	var pts:Array[Vector2]=[]
	var dirs:Array[Vector2]=[]
	for i in n:
		var a:=poly[i]
		var b:=poly[(i+1)%n]
		var e:=(b-a).normalized()
		var nrm:=Vector2(-e.y,e.x)
		pts.append(a+nrm*margin)
		dirs.append(e)
	for i in n:
		var pi:=(i-1+n)%n
		var d1:=dirs[pi]
		var d2:=dirs[i]
		var den:=d1.cross(d2)
		var v:Vector2
		if absf(den)<1e-8:
			v=pts[i]
		else:
			var t:=((pts[i]-pts[pi]).cross(d2))/den
			v=pts[pi]+d1*t
		var from_vertex:=(poly[i]+offset_normal_at(poly,i)*margin)
		var lim:=margin*2.6
		if v.distance_to(from_vertex)>lim:
			v=from_vertex+(v-from_vertex).normalized()*lim
		out.append(v)
	return out

static func offset_normal_at(poly:PackedVector2Array,i:int)->Vector2:
	var n:=poly.size()
	var a:=poly[(i-1+n)%n]
	var b:=poly[i]
	var c:=poly[(i+1)%n]
	var e1:=(b-a).normalized()
	var e2:=(c-b).normalized()
	var n1:=Vector2(-e1.y,e1.x)
	var n2:=Vector2(-e2.y,e2.x)
	var r:=(n1+n2)
	if r.length()<1e-6: return n1
	return r.normalized()

# Ear clipping for a simple clockwise polygon. Returns triangle indices in the
# same winding as the input (clockwise = front facing in Godot).
static func triangulate_polygon(poly:PackedVector2Array)->PackedInt32Array:
	# Geometry2D ear-clips simple polygons robustly (handles the arrow's notches).
	return Geometry2D.triangulate_polygon(poly)

static func point_in_triangle(p:Vector2,a:Vector2,b:Vector2,c:Vector2)->bool:
	var d1:=(b-a).cross(p-a)
	var d2:=(c-b).cross(p-b)
	var d3:=(a-c).cross(p-c)
	var neg:=d1< -1e-9 or d2< -1e-9 or d3< -1e-9
	var pos:=d1>1e-9 or d2>1e-9 or d3>1e-9
	return not (neg and pos)

# Closed extruded prism: front face at z_front, back face at z_back, side walls
# on every edge. The mesh is watertight so adjacent faces can never separate.
static func build_prism_mesh(poly:PackedVector2Array,z_back:float,z_front:float)->ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tris:=triangulate_polygon(poly)
	for i in range(0,tris.size(),3):
		for k in 3:
			var p:=poly[tris[i+k]]
			st.set_normal(Vector3(0,0,1))
			st.add_vertex(Vector3(p.x,p.y,z_front))
	for i in range(0,tris.size(),3):
		for k in [2,1,0]:
			var p:=poly[tris[i+k]]
			st.set_normal(Vector3(0,0,-1))
			st.add_vertex(Vector3(p.x,p.y,z_back))
	var n:=poly.size()
	for i in n:
		var a:=poly[i]
		var b:=poly[(i+1)%n]
		var e:=(b-a).normalized()
		# For a clockwise polygon outward is (-e.y, e.x); flip if the polygon is counter-clockwise.
		var out:=Vector2(-e.y,e.x)
		if polygon_signed_area(poly)>0.0: out=-out
		var nrm:=Vector3(out.x,out.y,0)
		var af:=Vector3(a.x,a.y,z_front)
		var bf:=Vector3(b.x,b.y,z_front)
		var ab:=Vector3(a.x,a.y,z_back)
		var bb:=Vector3(b.x,b.y,z_back)
		for v in [af,bf,bb, af,bb,ab]:
			st.set_normal(nrm)
			st.add_vertex(v)
	var mesh:=st.commit()
	return mesh

# Solid black frame around the coloured prism: the ring between the fill
# silhouette and its outward offset, with front/back caps and inner/outer walls.
# The frame surrounds the fill on every side with a constant width, so the rim
# stays even from front, side and oblique angles (unlike an inverted hull or a
# normal-grown copy, whose corners separate).
static func build_frame_mesh(inner:PackedVector2Array,outer:PackedVector2Array,z_back:float,z_front:float)->ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n:=inner.size()
	var cw:=polygon_signed_area(inner)<0.0
	for i in n:
		var a:=inner[i]
		var b:=inner[(i+1)%n]
		var oa:=outer[i]
		var ob:=outer[(i+1)%n]
		var af:=Vector3(a.x,a.y,z_front); var bf:=Vector3(b.x,b.y,z_front)
		var ofa:=Vector3(oa.x,oa.y,z_front); var ofb:=Vector3(ob.x,ob.y,z_front)
		var ab:=Vector3(a.x,a.y,z_back); var bb:=Vector3(b.x,b.y,z_back)
		var oba:=Vector3(oa.x,oa.y,z_back); var obb:=Vector3(ob.x,ob.y,z_back)
		# Front ring quad (+Z normal)
		for v in [af,bf,ofb, af,ofb,ofa]:
			st.set_normal(Vector3(0,0,1)); st.add_vertex(v)
		# Back ring quad (-Z normal)
		for v in [ab,obb,bb, ab,oba,obb]:
			st.set_normal(Vector3(0,0,-1)); st.add_vertex(v)
		# Outer wall (outward normal)
		var e:=(ob-oa).normalized()
		var outn:=Vector3(-e.y,e.x,0)
		if not cw: outn=-outn
		for v in [ofa,ofb,obb, ofa,obb,oba]:
			st.set_normal(outn); st.add_vertex(v)
		# Inner wall (normal faces the coloured fill)
		var ei:=(b-a).normalized()
		var inn:=Vector3(ei.y,-ei.x,0)
		if not cw: inn=-inn
		for v in [af,ab,bb, af,bb,bf]:
			st.set_normal(inn); st.add_vertex(v)
	return st.commit()

static func mesh_edge_counts(mesh:ArrayMesh)->Dictionary:
	# Counts edges by quantized endpoint pairs; a closed manifold has count 2 for every edge.
	var counts:={}
	if mesh==null or mesh.get_surface_count()==0: return counts
	var arr:=mesh.surface_get_arrays(0)
	var verts:Array=arr[Mesh.ARRAY_VERTEX]
	var idx:Array=arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX]!=null else []
	var tri_count:=(idx.size() if idx.size()>0 else verts.size())/3
	for t in tri_count:
		var v:Array=[]
		for k in 3:
			var vi:int=idx[t*3+k] if idx.size()>0 else t*3+k
			var p:Vector3=verts[vi]
			v.append("%.4f,%.4f,%.4f"%[p.x,p.y,p.z])
		for k in 3:
			var p0:String=v[k]
			var p1:String=v[(k+1)%3]
			var key:=p0+"|"+p1 if p0<p1 else p1+"|"+p0
			counts[key]=int(counts.get(key,0))+1
	return counts

static func mesh_is_watertight(mesh:ArrayMesh)->bool:
	var counts:=mesh_edge_counts(mesh)
	if counts.is_empty(): return false
	for key in counts:
		if int(counts[key])!=2: return false
	return true

func _build_log_text()->void:
	text_font=FontVariation.new()
	text_font.base_font=FONT
	text_font.variation_embolden=0.85
	var fbs:Array[Font]=[]
	for path in FALLBACK_PATHS:
		if ResourceLoader.exists(path): fbs.append(load(path))
	text_font.fallbacks=fbs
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

func set_language(value:Variant)->void:
	# Accepts a language code ("ko", "th", ...) or the legacy is_english bool.
	if value is bool:
		lang_code="en" if bool(value) else "ja"
	else:
		lang_code=I18n.normalize(String(value))
	english=lang_code=="en"

func _hide_now()->void:
	visible=false
	visible_state=false
	if is_instance_valid(text_node):
		text_node.visible=false

func _layout()->Vector2:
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

static func log_text_for_lang(dir:int, lang:String)->String:
	if dir>0: return I18n.t(LOG_TEXT_RIGHT,LOG_TEXT_RIGHT_EN,lang)
	return I18n.t(LOG_TEXT_LEFT,LOG_TEXT_LEFT_EN,lang)

static func depth_text(y:float,lang:String)->String:
	return I18n.t("手前に傾けて！","Tilt toward you!",lang) if y<0.0 else I18n.t("奥に傾けて！","Tilt away from you!",lang)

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
			else: show=false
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
	# A camera optical offset reframes a world (e.g. versus maze) without
	# moving camera-child nodes. Compensate it for screen-fixed guide geometry.
	var optical_x:=camera.h_offset if camera!=null else 0.0
	var optical_y:=camera.v_offset if camera!=null else 0.0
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
	var scale_px:float=hh*(0.24 if game_id=="maze" else 0.31)*sz_factor*(1.0+0.05*sin(time*(11.0 if level>=2 else 6.0)))*(1.0+0.12*pop)
	base_scale=scale_px
	arrow_root.position=Vector3(optical_x,optical_y-hh*0.58+sin(time*4.6)*hh*0.024,-DIST)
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
	arrow.rotation=Vector3(0.18+0.03*sin(time*5.0),0.10*sin(time*2.3),angle+jitter)
	var col:=_color_for(level)
	mat.albedo_color=col
	mat.emission=col
	mat.emission_energy_multiplier=1.40+0.20*sin(time*(11.0 if level>=2 else 6.0))+0.50*pop
	if is_instance_valid(text_node) and (mode=="log" or absf(dir.y)>absf(dir.x)):
		var vp:=Vector2(540,960)
		if is_inside_tree(): vp=get_viewport().get_visible_rect().size
		var px_world:=2.0*hh/maxf(1.0,vp.y)
		text_node.pixel_size=px_world
		var word:=log_text_for_lang(1 if dir.x>0 else -1,lang_code) if mode=="log" else depth_text(dir.y,lang_code)
		if mode!="log":
			text_node.font_size=32
			text_node.outline_size=9
		if text_node.text!=word: text_node.text=word
		text_node.modulate=col
		text_node.outline_modulate=OUTLINE
		text_node.position=Vector3(optical_x,optical_y-hh*0.58+hh*0.30+sin(time*4.6)*hh*0.024,-DIST+0.02)
		text_node.visible=true
	else:
		if is_instance_valid(text_node) and text_node.visible:
			text_node.visible=false
