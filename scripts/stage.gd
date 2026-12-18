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
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#080f29") if id == "space" else Color("#203b3e") if id=="maze" else Color("#a9cbdb")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#e0f2ff")
	e.ambient_light_energy = 0.48 if id in BALANCE_IDS else 0.34 if id=="ski" else 0.52 if id in GLIDE_IDS else 0.35 if id=="space" else 0.54 if id=="bird" else 0.43 if id in FLIGHT_IDS else 0.8
	if id in BALANCE_IDS or id in GLIDE_IDS or id in ["bird","sky"]:
		var sky:=Sky.new()
		var sky_m:=ProceduralSkyMaterial.new()
		sky_m.sky_top_color=Color("#3f83c4")
		sky_m.sky_horizon_color=Color("#d6ecf5")
		sky_m.ground_bottom_color=Color("#4a6a6e")
		sky_m.ground_horizon_color=Color("#c4d6c8")
		sky_m.sun_angle_max=18.0
		sky_m.sky_curve=0.12
		sky_m.sky_energy_multiplier=1.05
		sky.sky_material=sky_m
		e.sky=sky
		e.background_mode=Environment.BG_SKY
		e.fog_enabled=id!="pan"
		e.fog_light_color=Color("#b6cdd6")
		e.fog_density=0.010
		if id in GLIDE_IDS:
			sky_m.sky_top_color=Color("#3f93cf") if id=="surf" else Color("#5488c4")
			sky_m.sky_horizon_color=Color("#dcf1f8") if id=="surf" else Color("#e2f1fb")
			sky_m.ground_bottom_color=Color("#5c8aa6")
			sky_m.ground_horizon_color=Color("#bfe0ec")
			e.fog_light_color=Color("#c2e0ec") if id=="surf" else Color("#d6e9f5")
			e.fog_density=0.0062 if id=="surf" else 0.0068
		if id in ["bird","sky"]:
			sky_m.sky_top_color=Color("#3d7fc0")
			sky_m.sky_horizon_color=Color("#c4e3f2")
			e.fog_light_color=Color("#b8d4e4")
			e.fog_density=0.0032 if id=="bird" else 0.00035
	if id=="maze":
		e.ambient_light_energy=0.52
		e.ambient_light_color=Color("#f1e8d6")
		var studio:=Sky.new()
		var studio_mat:=ProceduralSkyMaterial.new()
		studio_mat.sky_top_color=Color("#9eb9d0")
		studio_mat.sky_horizon_color=Color("#e2eced")
		studio_mat.ground_bottom_color=Color("#2a3b46")
		studio_mat.ground_horizon_color=Color("#8e8880")
		studio.sky_material=studio_mat
		e.sky=studio
		e.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
	# Balanced contrast, sky reflections and clearer sun/rim separation
	# are supported by the existing GL Compatibility mobile renderer.
	if quality!="low":
		e.adjustment_enabled=true
		e.adjustment_brightness=1.0
		e.adjustment_contrast=1.06 if quality=="high" else 1.03
		e.adjustment_saturation=1.07 if quality=="high" else 1.03
		if id!="maze" and e.sky!=null:e.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55,-35,0)
	sun.light_energy = 0.80 if id in BALANCE_IDS else 0.74 if id=="ski" else 0.95 if id in GLIDE_IDS else 0.98 if id in FLIGHT_IDS else 0.86 if id=="maze" else 1.1
	sun.light_color = Color("#fff2dc") if id in ["log","glass","ski","tower","surf","sky"] else Color("#fff7ec") if id=="pan" else Color("#eaf3ff") if id=="maze" else Color("#ffffff")
	sun.shadow_enabled = (quality == "high" or quality == "medium") and id!="space"
	if sun.shadow_enabled:
		sun.directional_shadow_max_distance=36.0 if id=="maze" or id in BALANCE_IDS else 70.0 if id in GLIDE_IDS else 85.0
		sun.shadow_bias=0.08
		sun.shadow_normal_bias=1.15
		sun.directional_shadow_split_1=0.12
		sun.directional_shadow_split_2=0.32
		sun.directional_shadow_split_3=0.62
	add_child(sun)
	# Cool rim light from the opposite side adds depth without moving with tilt.
	if id != "space":
		var rim := DirectionalLight3D.new()
		rim.rotation_degrees = Vector3(32, 142, 0)
		rim.light_energy = (0.20 if id=="maze" else 0.32) if quality=="high" else (0.14 if id=="maze" else 0.26)
		rim.light_color = Color("#cfe2f5") if id=="maze" else Color("#a9d8ff")
		rim.shadow_enabled = false
		add_child(rim)
	camera = Camera3D.new()
	camera.fov = 56
	camera.far = 1050 if id=="sky" else 650 if id=="space" else 370 if id in FLIGHT_IDS else 165 if id in GLIDE_IDS else 120
	add_child(camera)
	camera.current = true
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
	# Voxel block person: cube head, box torso and square limbs.
	var h := Node3D.new()
	parent.add_child(h)
	h.position = at
	shape(h,"box",Vector3(0,1.57,0),Vector3(0.44,0.44,0.44),Color("#e6b28d"))
	shape(h,"box",Vector3(0,1.76,0),Vector3(0.46,0.10,0.46),Color("#3a2f26"))
	shape(h,"box",Vector3(0,1.02,0),Vector3(0.56,0.66,0.30),color)
	for side in [-1,1]:
		shape(h,"box",Vector3(side*0.16,0.31,0),Vector3(0.22,0.66,0.22),Color("#243b58"))
		shape(h,"box",Vector3(side*0.46,1.12,0),Vector3(0.18,0.72,0.18),color,Vector3(0,0,side*14))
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

func resize_maze_camera()->void:
	if not is_instance_valid(camera):return
	var rect:=get_viewport().get_visible_rect()
	var aspect:=maxf(0.35,rect.size.x/maxf(1.0,rect.size.y))
	camera.size=maxf(MazeLayout.DEPTH+3.80,(MazeLayout.WIDTH+1.85)/aspect)

func set_active(active: bool) -> void:
	if is_instance_valid(maze_visual): maze_visual.set_active(active and not done)
	elif is_instance_valid(ball): ball.freeze = not active
	if is_instance_valid(balance_visual): balance_visual.set_active(active)
	if is_instance_valid(glide_visual): glide_visual.set_active(active)
	if is_instance_valid(flight_visual): flight_visual.set_active(active)

func finish(won: bool) -> void:
	if done:return
	done = true
	success = won
	set_active(false)

func result_ready()->bool:
	return done and (maze_visual==null or not maze_visual.clearing or maze_visual.clear_elapsed>=MazeVisual.CLEAR_DURATION-0.000001)

func advance(dt: float, tilt: Vector2) -> void:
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
		stage_events.append("maze_hit" if float(hit.strength)>=1.35 else "maze_tap")
	maze_visual.update(dt)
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
			target = Vector3(0,0.85,0.0)
			desired = Vector3(0,6.4,6.8)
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
