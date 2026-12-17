extends SceneTree
const Stage=preload("res://scripts/stage.gd")
const Catalog=preload("res://scripts/catalog.gd")
const Pilot=preload("res://tests/maze_pilot.gd")
func _initialize()->void:call_deferred("run")
func capture(name:String,output:String)->bool:
	RenderingServer.render_loop_enabled=true
	await process_frame;await process_frame
	await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	if im==null or im.is_empty():return false
	var result:=im.save_png(output.path_join(name+".png"))
	print("RENDER ",name," ",im.get_size()," ",result," draw_calls=",int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))," primitives=",int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
	return result==OK
func run()->void:
	var output:=OS.get_environment("TILT_RENDER_DIR")
	if output.is_empty():output="user://maze_render"
	DirAccess.make_dir_recursive_absolute(output)
	root.size=Vector2i(540,960)
	await process_frame
	var st:=Stage.new();root.add_child(st);st.setup(Catalog.GAMES[9],"high",123);st.set_active(true)
	if not await capture("maze-start",output):quit(1);return
	RenderingServer.render_loop_enabled=false
	var hit:=false
	for i in 140:
		st.advance(1.0/60,Vector2(-1,0))
		await physics_frame
		if st.maze_visual.impact_bursts>0:
			hit=true
			for j in 3:st.advance(1.0/60,Vector2(-1,0));await physics_frame
			break
	if not hit:push_error("No collision effect");quit(1);return
	if not await capture("maze-impact",output):quit(1);return
	root.remove_child(st);st.free();await process_frame
	st=Stage.new();root.add_child(st);st.setup(Catalog.GAMES[9],"high",123);st.set_active(true)
	var pilot:=Pilot.new()
	RenderingServer.render_loop_enabled=false
	for i in 2100:
		st.advance(1.0/60,pilot.input_for(st.ball,st.maze_visual.layout))
		await physics_frame
		if st.done:break
	if not st.success:push_error("Pilot failed");quit(1);return
	for i in 12:st.advance(1.0/60,Vector2.ZERO);await physics_frame
	if not await capture("maze-clear",output):quit(1);return
	root.remove_child(st);st.free();await process_frame
	# Same seed/resolution as High start for comparable GPU draw monitoring.
	for q in ["medium","low"]:
		st=Stage.new();root.add_child(st);st.setup(Catalog.GAMES[9],q,123);st.set_active(true)
		if not await capture("maze-start-"+q,output):quit(1);return
		root.remove_child(st);st.free();await process_frame
	root.size=Vector2i(540,1150);await process_frame
	st=Stage.new();root.add_child(st);st.setup(Catalog.GAMES[9],"low",5);st.set_active(true)
	if not await capture("maze-layout-low",output):quit(1);return
	root.remove_child(st);st.free();await process_frame;quit()
