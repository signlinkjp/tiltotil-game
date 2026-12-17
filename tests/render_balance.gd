extends SceneTree
const Stage = preload("res://scripts/stage.gd")
const Catalog = preload("res://scripts/catalog.gd")
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var output: String=OS.get_environment("TILT_RENDER_DIR")
	if output.is_empty(): output="user://render"
	DirAccess.make_dir_recursive_absolute(output)
	for data in Catalog.GAMES:
		if data.id not in ["log","glass","pan","tower"]: continue
		root.size=Vector2i(960,600) if data.land else Vector2i(540,900)
		var s=Stage.new()
		root.add_child(s)
		s.setup(data,"high",123)
		s.set_active(true)
		for i in (400 if data.id=="tower" else 35):
			var t=Vector2.ZERO
			if data.id=="log": t=Vector2(-s.balance_sim.player.x*1.4-s.balance_sim.player_vel.x*0.5,-s.balance_sim.player.y).limit_length(1)
			if data.id=="tower": t=-s.balance_sim.tower_com*0.7
			if data.id=="glass": t=Vector2(0.26,-0.08)
			if data.id=="pan" and i==5: t=Vector2(0,-0.8)
			s.advance(1.0/60,t)
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var im:=root.get_texture().get_image()
		if im==null or im.is_empty():
			push_error("No image "+data.id)
			quit(1)
			return
		var path:=output.path_join(data.id+".png")
		var result:=im.save_png(path)
		print("RENDER ",data.id," ",im.get_size()," ",result)
		if data.id=="tower":
			s.balance_sim.tower_com=Vector2(1.0,0.22)
			s.balance_sim.end_run(false,"collapse")
			for i in 43:
				s.advance(1.0/60,Vector2.ZERO)
				await physics_frame
			await process_frame
			await RenderingServer.frame_post_draw
			var collapse_img:=root.get_texture().get_image()
			print("RENDER tower-collapse ",collapse_img.get_size()," ",collapse_img.save_png(output.path_join("tower-collapse.png")))
		root.remove_child(s)
		s.free()
		await process_frame
	quit()
