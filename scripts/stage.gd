extends Node3D
const BalanceSim = preload("res://scripts/balance_sim.gd")
const BalanceVisual = preload("res://scripts/balance_visual.gd")
const BALANCE_IDS = ["log","glass","pan","tower"]
const GlideSim=preload("res://scripts/glide_sim.gd")
const GlideVisual=preload("res://scripts/glide_visual.gd")
const GLIDE_IDS=["surf","ski"]
const FlightSim=preload("res://scripts/flight_sim.gd")
const FlightVisual=preload("res://scripts/flight_visual.gd")
const FLIGHT_IDS=["bird","space","sky"]
const MazeVisual=preload("res://scripts/maze_visual.gd")
const MazeLayout=preload("res://scripts/maze_layout.gd")
const GuideArrow3D=preload("res://scripts/guide_arrow_3d.gd")
var maze_visual:MazeVisual
var flight_sim:FlightSim
var flight_visual:FlightVisual
var glide_sim: GlideSim
var glide_visual: GlideVisual
var balance_sim: BalanceSim
var balance_visual: BalanceVisual
var stage_events: Array[String] = []
var terminal_delay := 0.0
# One transient world per session. All primitives and materials are shared by shape/color.
var spec: Dictionary
var id := ""
var rng := RandomNumberGenerator.new()
var quality := "auto"
var camera: Camera3D
var guide3d: GuideArrow3D
var world: Node3D
var actor: Node3D
var platform: Node3D
var payload: Node3D
var ball: RigidBody3D
var goal := Vector3(3.6,0.4,-4.6)
var time := 0.0
var score := 0.0
var velocity := Vector2.ZERO
var position2 := Vector2.ZERO
var lean := 0.0
var height := 0.0
var launch_v := 0.0
var cooldown := 0.0
var water := 100.0
var count := 0
var done := false
var success := false
var items: Array[Dictionary] = []
var cache := {}
var materials := {}
var base_color := Color("#81d3c7")
var last_tilt := Vector2.ZERO
var effects_enabled := true
var tower_parts: Array[Node3D] = []
const DURATION := 35.0
const MAZE_GOAL_RADIUS := 0.48

func setup(data: Dictionary, p_quality: String, seed_value: int = 42) -> void:
	spec = data
	id = data.id
	quality = p_quality
	rng.seed = seed_value
	base_color = Color(data.color)
	world = Node3D.new()
	add_child(world)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var look := _look(id)
	e.background_mode = Environment.BG_COLOR
	e.background_color = look.bg
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = look.ambient
	e.ambient_light_energy = look.ambient_energy
	if look.has("sky_top"):
		var sky:=Sky.new()
		var sky_m:=ProceduralSkyMaterial.new()
		sky_m.sky_top_color=look.sky_top
		sky_m.sky_horizon_color=look.sky_horizon
		sky_m.ground_bottom_color=look.ground_bottom
		sky_m.ground_horizon_color=look.ground_horizon
		sky_m.sky_curve=float(look.get("sky_curve",0.10))
		sky_m.ground_curve=float(look.get("ground_curve",0.09))
		sky_m.sky_energy_multiplier=float(look.get("sky_energy",1.0))
		sky_m.ground_energy_multiplier=float(look.get("ground_energy",0.9))
		sky_m.sun_angle_max=float(look.get("sun_angle",16.0))
		sky_m.sun_curve=float(look.get("sun_curve",0.09))
		sky_m.use_debanding=true
		sky.sky_material=sky_m
		e.sky=sky
		e.background_mode=Environment.BG_SKY
		e.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
		e.fog_enabled=look.get("fog",true)
		e.fog_light_color=look.get("fog_color",Color("#b6cdd6"))
		e.fog_light_energy=float(look.get("fog_energy",0.82))
		e.fog_density=float(look.get("fog_density",0.008))
		e.fog_sky_affect=float(look.get("fog_sky",0.08))
		e.fog_sun_scatter=float(look.get("sun_scatter",0.12))
		e.fog_aerial_perspective=float(look.get("aerial",0.22))
	# Cinematic filmic curve + per-game grade: rich contrast, warm/cool depth.
	if quality!="low":
		# Rich, saturated grade on the linear curve (filmic washed the pastel palette).
		e.adjustment_enabled=true
		e.adjustment_brightness=float(look.get("brightness",0.99))
		e.adjustment_contrast=float(look.get("contrast_high",1.10) if quality=="high" else look.get("contrast_med",1.05))
		e.adjustment_saturation=float(look.get("sat_high",1.16) if quality=="high" else look.get("sat_med",1.08))
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = look.sun_rot
	sun.light_energy = look.sun_energy
	sun.light_color = look.sun_color
	sun.light_specular = float(look.get("sun_specular",0.95))
	sun.shadow_enabled = (quality == "high" or quality == "medium") and id!="space"
	if sun.shadow_enabled:
		sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_max_distance=float(look.get("shadow_distance",70.0))
		sun.shadow_bias=0.065
		sun.shadow_normal_bias=1.0
		sun.shadow_blur=1.9 if quality=="high" else 1.0
		sun.shadow_opacity=0.86
		sun.directional_shadow_blend_splits = quality=="high"
		sun.directional_shadow_split_1=0.10
		sun.directional_shadow_split_2=0.28
		sun.directional_shadow_split_3=0.58
	add_child(sun)
	# Cool rim light from the opposite side adds depth without moving with tilt.
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = look.get("rim_rot",Vector3(32,142,0))
	rim.light_energy = float(look.get("rim_high",0.40) if quality=="high" else look.get("rim_low",0.28))
	rim.light_color = look.rim_color
	rim.light_specular=0.6
	rim.shadow_enabled = false
	add_child(rim)
	camera = Camera3D.new()
	camera.fov = 56
	camera.far = 1050 if id=="sky" else 650 if id=="space" else 370 if id in FLIGHT_IDS else 165 if id in GLIDE_IDS else 120
	add_child(camera)
	camera.current = true
	# v5: frameless 3D tilt arrow floating in the play view (v6: per-game mode,
	# black outline, hint switch; the gravity maze keeps no guide arrow).
	guide3d=GuideArrow3D.new()
	camera.add_child(guide3d)
	guide3d.configure(camera,quality,id)
	actor = Node3D.new()
	world.add_child(actor)
	platform = Node3D.new()
	world.add_child(platform)
	if id in BALANCE_IDS:
		balance_sim=BalanceSim.new()
		balance_sim.setup(id,seed_value)
		balance_visual=BalanceVisual.new()
		world.add_child(balance_visual)
		balance_visual.setup(balance_sim,quality,seed_value+17)
		score=balance_sim.score
		count=balance_sim.tower_count if id=="tower" else 0
	elif id in GLIDE_IDS:
		glide_sim=GlideSim.new()
		glide_sim.setup(id,seed_value)
		glide_visual=GlideVisual.new()
		world.add_child(glide_visual)
		glide_visual.setup(glide_sim,quality,seed_value+31)
		camera.fov=64 if id=="surf" else 59
	elif id in FLIGHT_IDS:
		flight_sim=FlightSim.new()
		flight_sim.setup(id,seed_value)
		flight_visual=FlightVisual.new()
		world.add_child(flight_visual)
		flight_visual.setup(flight_sim,quality,seed_value+53)
		camera.fov=70 if id=="sky" else 62
	else:
		build_maze(seed_value)
	update_camera(0.0)

func _look(game_id: String) -> Dictionary:
	# Per-game cinematic look: deep sky gradient, low ambient for real form shading,
	# strong key sun + cool rim, light depth fog and a rich saturated final grade.
	match game_id:
		"log":
			return {"bg":Color("#a9cbdb"),"sky_top":Color("#1c66bd"),"sky_horizon":Color("#a9d4f5"),"ground_bottom":Color("#2c5644"),"ground_horizon":Color("#86b89d"),"sky_curve":0.12,"ground_curve":0.09,"sky_energy":0.95,"ground_energy":0.85,"sun_angle":16.0,"sun_curve":0.08,"ambient":Color("#d8eeff"),"ambient_energy":0.30,"fog":true,"fog_color":Color("#a9cfe2"),"fog_energy":0.78,"fog_density":0.0042,"fog_sky":0.05,"sun_scatter":0.18,"aerial":0.20,"sun_rot":Vector3(-52,-38,0),"sun_color":Color("#fff0d2"),"sun_energy":0.98,"sun_specular":1.0,"rim_rot":Vector3(28,140,0),"rim_color":Color("#8ec8ff"),"rim_high":0.42,"rim_low":0.30,"shadow_distance":42.0,"brightness":0.96,"contrast_high":1.13,"contrast_med":1.06,"sat_high":1.22,"sat_med":1.10}
		"glass":
			return {"bg":Color("#a9cbdb"),"sky_top":Color("#1e63b4"),"sky_horizon":Color("#f0d3a4"),"ground_bottom":Color("#3b5c48"),"ground_horizon":Color("#98b691"),"sky_curve":0.11,"ground_curve":0.09,"sky_energy":0.95,"ground_energy":0.85,"sun_angle":16.0,"sun_curve":0.08,"ambient":Color("#e3edff"),"ambient_energy":0.31,"fog":true,"fog_color":Color("#dce2e6"),"fog_energy":0.76,"fog_density":0.0038,"fog_sky":0.05,"sun_scatter":0.18,"aerial":0.20,"sun_rot":Vector3(-50,-32,0),"sun_color":Color("#ffe8bf"),"sun_energy":1.02,"sun_specular":0.95,"rim_rot":Vector3(30,144,0),"rim_color":Color("#9bc1ff"),"rim_high":0.42,"rim_low":0.30,"shadow_distance":46.0,"brightness":0.96,"contrast_high":1.12,"contrast_med":1.06,"sat_high":1.20,"sat_med":1.10}
		"pan":
			return {"bg":Color("#a9cbdb"),"sky_top":Color("#7898bc"),"sky_horizon":Color("#ffdfb2"),"ground_bottom":Color("#3e3531"),"ground_horizon":Color("#c9a47a"),"sky_curve":0.10,"ground_curve":0.10,"sky_energy":0.90,"ground_energy":0.85,"sun_angle":16.0,"sun_curve":0.10,"ambient":Color("#ffe4c6"),"ambient_energy":0.36,"fog":false,"sun_rot":Vector3(-58,-28,0),"sun_color":Color("#ffedd4"),"sun_energy":0.95,"sun_specular":0.9,"rim_rot":Vector3(30,150,0),"rim_color":Color("#ffc68c"),"rim_high":0.34,"rim_low":0.26,"shadow_distance":22.0,"brightness":0.95,"contrast_high":1.12,"contrast_med":1.06,"sat_high":1.18,"sat_med":1.09}
		"tower":
			return {"bg":Color("#a9cbdb"),"sky_top":Color("#1f6ac0"),"sky_horizon":Color("#b6d8f8"),"ground_bottom":Color("#355c47"),"ground_horizon":Color("#8bb896"),"sky_curve":0.12,"ground_curve":0.09,"sky_energy":0.95,"ground_energy":0.85,"sun_angle":16.0,"sun_curve":0.08,"ambient":Color("#dfeeff"),"ambient_energy":0.31,"fog":true,"fog_color":Color("#b9d6e8"),"fog_energy":0.75,"fog_density":0.0038,"fog_sky":0.05,"sun_scatter":0.14,"aerial":0.18,"sun_rot":Vector3(-54,-36,0),"sun_color":Color("#fff0d4"),"sun_energy":1.04,"sun_specular":1.0,"rim_rot":Vector3(28,140,0),"rim_color":Color("#93c9ff"),"rim_high":0.42,"rim_low":0.30,"shadow_distance":40.0,"brightness":0.96,"contrast_high":1.12,"contrast_med":1.06,"sat_high":1.24,"sat_med":1.11}
		"surf":
			return {"bg":Color("#a9cbdb"),"sky_top":Color("#0e5fb8"),"sky_horizon":Color("#a8e2fb"),"ground_bottom":Color("#145d8c"),"ground_horizon":Color("#6cc4e0"),"sky_curve":0.11,"ground_curve":0.08,"sky_energy":1.0,"ground_energy":0.95,"sun_angle":17.0,"sun_curve":0.08,"ambient":Color("#dcf2ff"),"ambient_energy":0.33,"fog":true,"fog_color":Color("#b4e2f5"),"fog_energy":0.78,"fog_density":0.0030,"fog_sky":0.05,"sun_scatter":0.22,"aerial":0.26,"sun_rot":Vector3(-46,-42,0),"sun_color":Color("#fff5d6"),"sun_energy":1.08,"sun_specular":1.0,"rim_rot":Vector3(26,138,0),"rim_color":Color("#64c8ff"),"rim_high":0.46,"rim_low":0.32,"shadow_distance":70.0,"brightness":0.98,"contrast_high":1.12,"contrast_med":1.06,"sat_high":1.22,"sat_med":1.10}
		"ski":
			return {"bg":Color("#a9cbdb"),"sky_top":Color("#1659ae"),"sky_horizon":Color("#b4d8fb"),"ground_bottom":Color("#4a6f92"),"ground_horizon":Color("#9fc2e2"),"sky_curve":0.11,"ground_curve":0.09,"sky_energy":1.0,"ground_energy":0.95,"sun_angle":16.0,"sun_curve":0.08,"ambient":Color("#dcecff"),"ambient_energy":0.30,"fog":true,"fog_color":Color("#c2def5"),"fog_energy":0.76,"fog_density":0.0032,"fog_sky":0.05,"sun_scatter":0.16,"aerial":0.18,"sun_rot":Vector3(-48,-40,0),"sun_color":Color("#fff8e6"),"sun_energy":0.98,"sun_specular":0.95,"rim_rot":Vector3(28,140,0),"rim_color":Color("#8fc0ff"),"rim_high":0.42,"rim_low":0.30,"shadow_distance":70.0,"brightness":0.95,"contrast_high":1.11,"contrast_med":1.05,"sat_high":1.20,"sat_med":1.09}
		"bird":
			return {"bg":Color("#a9cbdb"),"sky_top":Color("#1c5aa8"),"sky_horizon":Color("#ffc98a"),"ground_bottom":Color("#4a3a30"),"ground_horizon":Color("#c79f74"),"sky_curve":0.11,"ground_curve":0.10,"sky_energy":1.0,"ground_energy":0.90,"sun_angle":18.0,"sun_curve":0.09,"ambient":Color("#ffe7cc"),"ambient_energy":0.34,"fog":true,"fog_color":Color("#e2c6a4"),"fog_energy":0.78,"fog_density":0.0018,"fog_sky":0.06,"sun_scatter":0.26,"aerial":0.28,"sun_rot":Vector3(-44,-52,0),"sun_color":Color("#ffe4b4"),"sun_energy":1.06,"sun_specular":1.0,"rim_rot":Vector3(30,146,0),"rim_color":Color("#ffd196"),"rim_high":0.40,"rim_low":0.30,"shadow_distance":85.0,"brightness":0.98,"contrast_high":1.12,"contrast_med":1.06,"sat_high":1.20,"sat_med":1.10}
		"space":
			return {"bg":Color("#04060f"),"ambient":Color("#93adff"),"ambient_energy":0.32,"fog":false,"sun_rot":Vector3(-50,-30,0),"sun_color":Color("#eaf1ff"),"sun_energy":1.05,"sun_specular":0.9,"rim_rot":Vector3(28,150,0),"rim_color":Color("#6888ff"),"rim_high":0.42,"rim_low":0.32,"brightness":0.98,"contrast_high":1.14,"contrast_med":1.07,"sat_high":1.22,"sat_med":1.10}
		"sky":
			return {"bg":Color("#a9cbdb"),"sky_top":Color("#1259b8"),"sky_horizon":Color("#b0dbfb"),"ground_bottom":Color("#35678c"),"ground_horizon":Color("#93c4e2"),"sky_curve":0.11,"ground_curve":0.09,"sky_energy":1.02,"ground_energy":0.95,"sun_angle":17.0,"sun_curve":0.08,"ambient":Color("#dbeaff"),"ambient_energy":0.32,"fog":true,"fog_color":Color("#c6e2f8"),"fog_energy":0.76,"fog_density":0.00018,"fog_sky":0.03,"sun_scatter":0.18,"aerial":0.20,"sun_rot":Vector3(-46,-40,0),"sun_color":Color("#fffbe4"),"sun_energy":1.05,"sun_specular":1.0,"rim_rot":Vector3(28,140,0),"rim_color":Color("#a4d2ff"),"rim_high":0.44,"rim_low":0.32,"shadow_distance":160.0,"brightness":0.97,"contrast_high":1.11,"contrast_med":1.05,"sat_high":1.20,"sat_med":1.10}
		_:
			return {"bg":Color("#203b3e"),"sky_top":Color("#7da5c8"),"sky_horizon":Color("#dbe6e8"),"ground_bottom":Color("#1b2c38"),"ground_horizon":Color("#857a6c"),"sky_curve":0.12,"ground_curve":0.10,"sky_energy":0.95,"ground_energy":0.90,"sun_angle":16.0,"sun_curve":0.10,"ambient":Color("#efe3cf"),"ambient_energy":0.42,"fog":false,"sun_rot":Vector3(-52,-30,0),"sun_color":Color("#fff1dc"),"sun_energy":0.95,"sun_specular":1.0,"rim_rot":Vector3(30,144,0),"rim_color":Color("#c4daf2"),"rim_high":0.36,"rim_low":0.28,"shadow_distance":34.0,"brightness":0.95,"contrast_high":1.12,"contrast_med":1.06,"sat_high":1.10,"sat_med":1.05}

func material(color: Color, rough: float = 0.7) -> StandardMaterial3D:
	var key := str(color)+str(rough)
	if not materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = rough
		materials[key] = m
	return materials[key]

func shape(parent: Node3D, kind: String, pos: Vector3, size: Vector3, color: Color, rot := Vector3.ZERO, rough := 0.7) -> MeshInstance3D:
	if not cache.has(kind):
		var mesh: PrimitiveMesh
		match kind:
			"sphere":
				var s := SphereMesh.new()
				s.radial_segments = 16
				s.rings = 8
				s.radius = 0.5
				s.height = 1.0
				mesh = s
			"cylinder":
				var c := CylinderMesh.new()
				c.radial_segments = 20
				c.rings = 1
				c.top_radius = 0.5
				c.bottom_radius = 0.5
				c.height = 1.0
				mesh = c
			"cone":
				var c := CylinderMesh.new()
				c.radial_segments = 12
				c.rings = 1
				c.top_radius = 0
				c.bottom_radius = 0.5
				c.height = 1
				mesh = c
			_:
				var b := BoxMesh.new()
				b.size = Vector3.ONE
				mesh = b
		cache[kind] = mesh
	var instance := MeshInstance3D.new()
	instance.mesh = cache[kind]
	instance.material_override = material(color, rough)
	instance.position = pos
	instance.scale = size
	instance.rotation_degrees = rot
	parent.add_child(instance)
	return instance

func ground(color: Color) -> void:
	shape(world,"box",Vector3(0,-0.65,-16),Vector3(70,0.5,84),color)

func human(parent: Node3D, at: Vector3, color: Color) -> Node3D:
	var h := Node3D.new()
	parent.add_child(h)
	h.position = at
	shape(h,"sphere",Vector3(0,1.57,0),Vector3(0.46,0.48,0.46),Color("#e6b28d"))
	shape(h,"box",Vector3(0,1.02,0),Vector3(0.62,0.68,0.32),color)
	for side in [-1,1]:
		shape(h,"cylinder",Vector3(side*0.2,0.31,0),Vector3(0.24,0.67,0.24),Color("#243b58"))
		shape(h,"cylinder",Vector3(side*0.55,1.12,0),Vector3(0.19,0.74,0.19),color,Vector3(0,0,side*65))
	return h

func collider(pos: Vector3,size: Vector3,color: Color) -> void:
	var b := StaticBody3D.new()
	world.add_child(b)
	b.position = pos
	var c := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	c.shape = sh
	b.add_child(c)
	shape(b,"box",Vector3.ZERO,size,color)

func build_maze(seed_value:int)->void:
	maze_visual=MazeVisual.new()
	world.add_child(maze_visual)
	maze_visual.setup(seed_value,quality)
	ball=maze_visual.ball
	goal=maze_visual.layout.center(MazeLayout.GOAL)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect=Camera3D.KEEP_HEIGHT
	camera.far=80.0
	# Frame the entire board in portrait, including tall/narrow phones.
	resize_maze_camera()
	get_viewport().size_changed.connect(resize_maze_camera)

var maze_hud_reserve:=0.0

func set_maze_hud_reserve(fraction:float)->void:
	maze_hud_reserve=clampf(fraction,0.0,0.40)
	resize_maze_camera()

func resize_maze_camera()->void:
	if not is_instance_valid(camera):return
	var rect:=get_viewport().get_visible_rect()
	var aspect:=maxf(0.35,rect.size.x/maxf(1.0,rect.size.y))
	camera.size=maxf(MazeLayout.DEPTH+3.80,(MazeLayout.WIDTH+1.85)/aspect)/(1.0-maze_hud_reserve)
	camera.v_offset=camera.size*maze_hud_reserve*0.5

func set_active(active: bool) -> void:
	if is_instance_valid(guide3d): guide3d.set_active(active)
	if is_instance_valid(maze_visual): maze_visual.set_active(active and not done)
	elif is_instance_valid(ball): ball.freeze = not active
	if is_instance_valid(balance_visual): balance_visual.set_active(active)
	if is_instance_valid(glide_visual): glide_visual.set_active(active)
	if is_instance_valid(flight_visual): flight_visual.set_active(active)

func set_guide_state(cmd: Vector2, lv: int, tilt_vec: Vector2, cue_phase: String) -> void:
	if is_instance_valid(guide3d): guide3d.set_state(cmd,lv,tilt_vec,cue_phase)

func set_guide_options(is_english: bool, hints_on: bool) -> void:
	if is_instance_valid(guide3d):
		guide3d.set_language(is_english)
		guide3d.set_hints_enabled(hints_on)

func set_guide_language(lang_code: String) -> void:
	if is_instance_valid(guide3d):
		guide3d.set_language(lang_code)

# v7: Settings > Effects (particles / flashy extras) ON/OFF.
func set_effects_enabled(on: bool) -> void:
	effects_enabled = on
	if is_instance_valid(balance_visual): balance_visual.set_effects_enabled(on)
	if is_instance_valid(glide_visual): glide_visual.set_effects_enabled(on)
	if is_instance_valid(flight_visual): flight_visual.set_effects_enabled(on)
	if is_instance_valid(maze_visual): maze_visual.set_effects_enabled(on)

func finish(won: bool) -> void:
	if done:return
	done = true
	success = won
	set_active(false)

func result_ready()->bool:
	return done and (maze_visual==null or not maze_visual.clearing or maze_visual.clear_elapsed>=MazeVisual.CLEAR_DURATION-0.000001)

func advance(dt: float, tilt: Vector2) -> void:
	if is_instance_valid(guide3d): guide3d.advance(dt)
	if done:
		if is_instance_valid(maze_visual) and maze_visual.clearing:maze_visual.animate_clear(dt)
		return
	if maze_visual!=null:
		advance_maze(dt,tilt)
		return
	if balance_sim != null:
		advance_balance(dt,tilt)
		return
	if glide_sim != null:
		advance_glide(dt,tilt)
		return
	if flight_sim!=null:
		advance_flight(dt,tilt)
		return
func advance_maze(dt:float,tilt:Vector2)->void:
	time+=clampf(dt,0.0,0.10)
	last_tilt=tilt if tilt.is_finite() else Vector2.ZERO
	maze_visual.ball.set_tilt(last_tilt)
	var hit:=maze_visual.ball.take_impact()
	if not hit.is_empty():
		maze_visual.impact(hit.position,float(hit.strength))
		stage_events.append("maze_hit" if float(hit.strength)>=0.85 else "maze_tap")
	maze_visual.update(dt)
	if not maze_visual.falling:
		var bp:=ball.position
		if bp.is_finite() and maze_visual.in_hole(bp):
			maze_visual.start_fall("hole")
			stage_events.append("maze_fall")
		elif bp.is_finite() and maze_visual.out_of_bounds(bp):
			maze_visual.start_fall("edge")
			stage_events.append("maze_fall")
	if maze_visual.falling:
		# Drop animation plays out before the failure result appears.
		if maze_visual.fall_elapsed>=maze_visual.FALL_DURATION:
			finish(false)
		return
	if Vector2(ball.position.x-goal.x,ball.position.z-goal.z).length()<MAZE_GOAL_RADIUS and absf(ball.position.y-goal.y)<0.28:
		score=maxf(1.0,1000.0-time*12.0)
		maze_visual.start_clear()
		stage_events.append("maze_clear")
		finish(true)
	elif time>=DURATION:
		time=DURATION
		finish(false)

func advance_balance(dt: float,tilt: Vector2) -> void:
	if not balance_sim.terminal:
		balance_sim.step(dt,tilt)
		time=balance_sim.elapsed
		score=balance_sim.score
		water=balance_sim.water
		count=balance_sim.tower_count if id=="tower" else balance_sim.flip_count
		last_tilt=tilt
		if time+0.00001>=DURATION and not balance_sim.terminal:
			balance_sim.end_run(true,"time")
	for event in balance_sim.drain_events():
		stage_events.append(event)
	balance_visual.update(balance_sim,dt)
	update_camera(dt)
	if balance_sim.terminal:
		if balance_sim.won:
			finish(true)
		else:
			terminal_delay+=dt
			if terminal_delay>=1.15: finish(false)

func advance_glide(dt:float,tilt:Vector2)->void:
	if not glide_sim.terminal:
		glide_sim.step(dt,tilt)
		time=glide_sim.elapsed
		score=glide_sim.score
		position2.x=glide_sim.x
		last_tilt=tilt
		if time+0.00001>=DURATION and not glide_sim.terminal:
			glide_sim.end_run(true,"time")
	for event in glide_sim.drain_events():
		stage_events.append(event)
	glide_visual.update(glide_sim,dt)
	update_camera(dt)
	if glide_sim.terminal:
		if glide_sim.won:
			finish(true)
		else:
			terminal_delay+=dt
			if terminal_delay>=1.15:finish(false)

func advance_flight(dt:float,tilt:Vector2)->void:
	if not flight_sim.terminal:
		flight_sim.step(dt,tilt)
	time=flight_sim.elapsed
	score=flight_sim.score
	count=flight_sim.count
	last_tilt=tilt
	for event in flight_sim.drain_events():stage_events.append(event)
	flight_visual.update(flight_sim,dt)
	update_camera(dt)
	if flight_sim.terminal:
		if flight_sim.won:finish(true)
		else:
			terminal_delay+=dt
			if terminal_delay>=1.15:finish(false)

func drain_events() -> Array[String]:
	var result:=stage_events.duplicate()
	stage_events.clear()
	return result

func feedback_key() -> String:
	if maze_visual!=null:
		if done:return "maze_clear" if success else "failed"
		if maze_visual.falling:return "maze_fall"
		return ""
	if flight_sim!=null:
		if flight_sim.terminal and not flight_sim.won:return "failed"
		if flight_sim.danger>0.78:return "air_edge"
		if id=="sky" and flight_sim.chute:return "chute"
		return ""
	if glide_sim!=null:
		if glide_sim.terminal and not glide_sim.won:return "failed"
		if glide_sim.danger>0.78:return "wave_edge" if id=="surf" else "piste_edge"
		if glide_sim.air:return "flight"
		return ""
	if balance_sim==null: return ""
	if balance_sim.terminal and not balance_sim.won: return "failed"
	if id=="pan": return "flight" if balance_sim.airborne else "ready" if balance_sim.armed else "release"
	if id=="glass" and balance_sim.spill>0.18: return "spill"
	if balance_sim.danger>0.73: return "risk"
	return ""

func update_camera(dt: float) -> void:
	var target := Vector3.ZERO
	var desired := Vector3(0,6.5,9)
	match id:
		"maze":
			target = Vector3(0,0.0,-0.28)
			desired = Vector3(0,23.5,4.0)
		"log":
			target = Vector3(0,0.85,-0.25)
			desired = Vector3(0,5.6,9.2)
		"pan":
			target = Vector3(0,1.12,0.0)
			desired = Vector3(0,6.7,6.9)
		"tower":
			target.y = (float(maxi(0,count-1))*BalanceSim.PERSON_H+1.75)*0.5
			desired = Vector3(0,target.y+1.8,5.8+float(count)*1.1)
		"glass":
			var x:=balance_sim.player.x
			target = Vector3(x,0.92,-2.8)
			desired = Vector3(x,4.6,6.3)
		"surf":
			var gx:=glide_sim.x
			target=Vector3(gx-0.8+sin(glide_sim.heading)*2.2,0.7,-7.5)
			desired=Vector3(gx+2.40,3.35+glide_sim.ground_gap()*0.2,7.65)
		"ski":
			var gx:=glide_sim.x
			target=Vector3(gx+sin(glide_sim.heading)*2.5,0.45,-8.0)
			desired=Vector3(gx+0.4,3.5+glide_sim.ground_gap()*0.44,7.6)
		"bird":
			var fx:=flight_sim.pos.x
			target=Vector3(fx+flight_sim.vel.x*0.35,-2.0,-12.0)
			desired=Vector3(fx+flight_sim.vel.x*0.10,4.4,9.8)
		"space":
			var fx:=flight_sim.pos.x
			target=Vector3(fx+flight_sim.vel.x*0.23,flight_sim.vel.y*0.22,-14)
			desired=Vector3(fx+flight_sim.vel.x*0.07,3.3,10.0)
		"sky":
			var fx:=flight_sim.pos.x
			var c:=flight_sim.chute_open
			target=Vector3(fx+flight_sim.vel.x*0.25,lerpf(-10.5,-4.0,c),lerpf(-8.0,-8.0,c))
			desired=Vector3(fx+0.9,lerpf(6.9,6.7,c),lerpf(6.6,12.5,c))

	camera.position = desired if dt==0 else camera.position.lerp(desired,1.0-exp(-4*dt))
	camera.look_at(target,Vector3.UP)
