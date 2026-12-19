extends PanelContainer
# Independent low-resolution World3D for the opponent: no local motion input,
# collisions, gameplay audio, score calculation or fake predictive gameplay.
const Stage=preload("res://scripts/stage.gd")
const Pose=preload("res://scripts/versus_pose.gd")
var remote:Node3D
var viewport:SubViewport
var name_label:Label
var state_label:Label
var texture_view:TextureRect
var has_pose:=false
var landscape_mode:=false
var elapsed:=0.0
var budget_tier:=0
var applied_tier:=0
var average_frame:=0.01667
var slow_time:=0.0
var recovery_time:=0.0
var warmup:=1.0
var was_fresh:=false
var pose_applications:=0
var render_requests:=0
var requested_pixels:=0

func target_size()->Vector2i:
	if landscape_mode:
		return [Vector2i(320,180),Vector2i(256,144),Vector2i(192,108)][budget_tier]
	return [Vector2i(180,232),Vector2i(144,186),Vector2i(108,140)][budget_tier]

func target_interval()->float:
	return [0.05,1.0/15.0,0.10][budget_tier]

# Use sustained real frame intervals, with hysteresis. Never reduce local-stage quality.
func observe_frame(dt:float)->void:
	if not is_finite(dt) or dt<=0.0 or dt>0.25:return
	if warmup>0.0:warmup-=dt;return
	average_frame=lerpf(average_frame,dt,0.08)
	if average_frame>0.025:
		slow_time+=dt;recovery_time=0.0
		if slow_time>=1.5 and budget_tier<2:
			budget_tier+=1;slow_time=0.0
	elif average_frame<0.020:
		recovery_time+=dt;slow_time=0.0
		if recovery_time>=4.0 and budget_tier>0:
			budget_tier-=1;recovery_time=0.0
	else:
		slow_time=0.0;recovery_time=0.0

func metrics()->Dictionary:
	return {"pose_applications":pose_applications,"render_requests":render_requests,"requested_pixels":requested_pixels,"budget_tier":budget_tier}

func setup(spec:Dictionary,seed:int,landscape:bool,opponent_title:String)->void:
	name="Opponent3D"
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	landscape_mode=landscape
	var style:=StyleBoxFlat.new()
	style.bg_color=Color("#101724")
	style.border_color=Color("#ffb76b")
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(7)
	style.shadow_color=Color(0,0,0,0.5)
	style.shadow_size=8
	add_theme_stylebox_override("panel",style)
	var stack:=VBoxContainer.new()
	stack.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation",3)
	add_child(stack)
	name_label=Label.new()
	name_label.text=opponent_title
	name_label.add_theme_color_override("font_color",Color("#ffd18e"))
	name_label.add_theme_font_size_override("font_size",16)
	name_label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stack.add_child(name_label)
	viewport=SubViewport.new()
	viewport.size=Vector2i(320,180) if landscape else Vector2i(180,232)
	viewport.own_world_3d=true
	viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	viewport.gui_disable_input=true
	viewport.msaa_3d=Viewport.MSAA_DISABLED
	add_child(viewport)
	texture_view=TextureRect.new()
	texture_view.mouse_filter=Control.MOUSE_FILTER_IGNORE
	texture_view.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	texture_view.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	texture_view.custom_minimum_size=Vector2(208,117) if landscape else Vector2(142,183)
	texture_view.texture=viewport.get_texture()
	texture_view.visible=false
	stack.add_child(texture_view)
	state_label=Label.new()
	state_label.add_theme_font_size_override("font_size",14)
	state_label.add_theme_color_override("font_color",Color("#c1cddd"))
	state_label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stack.add_child(state_label)
	remote=Stage.new()
	viewport.add_child(remote)
	remote.setup(spec,"low",seed)
	remote.set_active(false)
	remote.set_effects_enabled(false)
	remote.set_guide_options(false,false)

func update_remote(session:Object,dt:float,waiting:String,stale:String,live:String,ended:String)->void:
	if session==null:return
	if session.opp_pose.is_empty():
		if state_label.text!=waiting:state_label.text=waiting
		was_fresh=false
		return
	var fresh:bool=session.joined_ok and session.opp_pose_age<1.5
	var title:=ended if not session.opp_result.is_empty() else (live if fresh else stale)
	if state_label.text!=title:state_label.text=title
	if not fresh:
		was_fresh=false
		elapsed=0.0
		return
	elapsed+=maxf(0.0,dt)
	var interval:=target_interval()
	if was_fresh and has_pose and elapsed+0.000001<interval:return
	var alpha:=1.0 if not has_pose or not was_fresh else 1.0-exp(-18.0*elapsed)
	was_fresh=true
	has_pose=true
	texture_view.visible=true
	if applied_tier!=budget_tier:
		viewport.size=target_size()
		applied_tier=budget_tier
	Pose.apply(remote,session.opp_pose,alpha)
	pose_applications+=1
	elapsed=clampf(elapsed-interval,0.0,interval*0.5)
	# Submit only after applying the pose, never animate stale data or simulate twice.
	viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	render_requests+=1
	requested_pixels+=viewport.size.x*viewport.size.y
