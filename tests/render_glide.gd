extends SceneTree
const Stage=preload("res://scripts/stage.gd")
const Catalog=preload("res://scripts/catalog.gd")
func _initialize()->void:
	call_deferred("run")
func capture(label:String,output:String)->bool:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	if image==null or image.is_empty(): return false
	var status:=image.save_png(output.path_join(label+".png"))
	print("RENDER ",label," ",image.get_size()," ",status)
	return status==OK
func run()->void:
	var output:=OS.get_environment("TILT_RENDER_DIR")
	if output.is_empty():output="user://glide_render"
	DirAccess.make_dir_recursive_absolute(output)
	for data in Catalog.GAMES:
		if data.id not in ["surf","ski"]:continue
		root.size=Vector2i(960,600) if data.land else Vector2i(540,900)
		var st:=Stage.new()
		root.add_child(st)
		st.setup(data,"high",123)
		st.set_active(true)
		for i in 85:
			var tilt:=Vector2(-0.17 if data.id=="surf" else 0.16,0.23)
			st.advance(1.0/60,tilt)
		if not await capture(data.id,output):
			push_error("Render failed "+data.id);quit(1);return
		if data.id=="surf":
			for i in 110:
				st.advance(1.0/60,Vector2(-0.95,0.15))
				if st.glide_sim.terminal: break
			for i in 36: st.advance(1.0/60,Vector2.ZERO)
			if not await capture("surf-wipeout",output):
				quit(1);return
		else:
			var jumped:=false
			for i in 500:
				var sim:=st.glide_sim
				var target:=sim.course_center(sim.s+7.0)
				if sim.course_index<sim.course.size():
					var o:=sim.course[sim.course_index]
					if float(o.s)-sim.s<20:
						target+=-1.75 if float(o.x)-sim.course_center(float(o.s))>=0 else 1.75
				st.advance(1.0/60,Vector2(clampf((target-sim.x)*0.42-sim.heading*0.46,-0.8,0.8),0.85))
				if sim.air and sim.ground_gap()>0.13:
					jumped=true;break
				if sim.terminal:break
			if not jumped:push_error("No ski jump");quit(1);return
			if not await capture("ski-air",output):quit(1);return
		root.remove_child(st);st.free()
		await process_frame
	quit()
