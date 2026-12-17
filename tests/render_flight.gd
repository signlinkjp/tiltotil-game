extends SceneTree
const Stage=preload("res://scripts/stage.gd")
const Catalog=preload("res://scripts/catalog.gd")
const Sim=preload("res://scripts/flight_sim.gd")
const Pilot=preload("res://tests/flight_pilot.gd")
func _initialize()->void:call_deferred("run")
func capture(name:String,output:String)->bool:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	if im==null or im.is_empty():return false
	var result:=im.save_png(output.path_join(name+".png"))
	print("RENDER ",name," ",im.get_size()," ",result)
	return result==OK
func run()->void:
	var output:=OS.get_environment("TILT_RENDER_DIR")
	if output.is_empty():output="user://flight_render"
	DirAccess.make_dir_recursive_absolute(output)
	for g in Catalog.GAMES:
		if g.id not in ["bird","space","sky"]:continue
		root.size=Vector2i(960,600) if g.land else Vector2i(540,900)
		var st:=Stage.new();root.add_child(st);st.setup(g,"high",123);st.set_active(true)
		for i in 90:st.advance(1.0/60,Pilot.pilot(st.flight_sim))
		if not await capture(g.id,output):quit(1);return
		match g.id:
			"bird":
				for i in 140:st.advance(1.0/60,Pilot.pilot(st.flight_sim))
				if not await capture("bird-ring",output):quit(1);return
			"space":
				for i in 180:st.advance(1.0/60,Pilot.pilot(st.flight_sim))
				if not await capture("space-asteroids",output):quit(1);return
			"sky":
				for i in 2100:
					st.advance(1.0/60,Pilot.pilot(st.flight_sim))
					if st.flight_sim.chute_open>=0.99 or st.done:break
				if st.flight_sim.chute_open<0.99:push_error("Chute did not open");quit(1);return
				if not await capture("sky-chute",output):quit(1);return
				for i in 1000:
					st.advance(1.0/60,Pilot.pilot(st.flight_sim))
					if st.flight_sim.pos.y<17 or st.done:break
				if not await capture("sky-landing",output):quit(1);return
		root.remove_child(st);st.free();await process_frame
	quit()
