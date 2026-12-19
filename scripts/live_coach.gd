extends RefCounted
# Read-only, locale-independent game-state commentary. No input is ever injected.
# The cue is refreshed by the HUD at 10 Hz, not by the physics solver.
const Flight=preload("res://scripts/flight_sim.gd")
const Glide=preload("res://scripts/glide_sim.gd")
const Layout=preload("res://scripts/maze_layout.gd")
var current: Dictionary={}
var changed_at:=-10.0
var last_phase:=""
const HOLD:=0.65

func reset()->void:
	current={}
	changed_at=-10.0
	last_phase=""

static func cue(key:String,ja:String,en:String,command:=Vector2.ZERO,priority:=0,phase:="run",level:=-1)->Dictionary:
	# level: 0 calm (cyan), 1 careful (yellow), 2 danger (red, extra large).
	# A priority warning defaults to level 1; update() may raise it to 2.
	var lvl:=level if level>=0 else (1 if priority>0 else 0)
	return {"key":key,"ja":ja,"en":en,"command":command,"priority":priority,"phase":phase,"level":lvl}

static func steer(key:String,ja:String,en:String,desired:Vector2,priority:=0,phase:="run")->Dictionary:
	# Show one dominant instruction at a time. The next HUD sample follows the state.
	var axis:=Vector2.ZERO
	if absf(desired.x)>=absf(desired.y):
		if absf(desired.x)>0.12:axis.x=signf(desired.x)
	elif absf(desired.y)>0.12:axis.y=signf(desired.y)
	return cue(key,ja,en,axis,priority,phase)

static func evaluate(st)->Dictionary:
	if st.maze_visual!=null and st.maze_visual.falling:
		return cue("maze_fall","落下！","Falling!",Vector2.ZERO,2,"end")
	if st.done or (st.balance_sim!=null and st.balance_sim.terminal) or (st.glide_sim!=null and st.glide_sim.terminal) or (st.flight_sim!=null and st.flight_sim.terminal):
		var won:bool=st.success if st.done else st.balance_sim.won if st.balance_sim!=null else st.glide_sim.won if st.glide_sim!=null else st.flight_sim.won
		return cue("end","クリア！" if won else "チャレンジ終了","Complete!" if won else "Run ended",Vector2.ZERO,2,"end")
	if st.balance_sim!=null:
		var b=st.balance_sim
		match st.id:
			"log":
				# v6: Log Balance guidance is a single left/right signal. Only the roll
				# (screen X) correction drives the arrow so it always answers "which
				# way do I tilt now?" — never a depth/fore-aft arrow.
				var control_x:float=-b.player.x*1.4-b.player_vel.x*0.5-b.log_omega*0.29
				if absf(control_x)>0.12:return steer("log_center","丸太の中央へ","Return to log centre",Vector2(control_x,0.0),1 if b.danger>0.68 else 0)
				return cue("log_hold","丸太の中央でバランス","Balance in the centre")
			"glass":
				if b.spill>0.12 or b.danger>0.74:return cue("glass_spill","水が揺れています","Water is sloshing",Vector2.ZERO,1)
				if b.course_index<b.course.size():
					var o:Dictionary=b.course[b.course_index]
					var distance:=float(o.distance)-float(b.distance)
					var target:float=-2.0 if float(o.x)>=0 else 2.0
					if distance<12.0 and absf(b.player.x-float(o.x))<1.30:
						return steer("glass_avoid","障害物を回避","Avoid obstacle",Vector2(target-b.player.x-b.player_vel.x*0.28,0),1)
				if absf(b.player.x)>2.40:return steer("glass_center","道の中央へ","Move off the edge",Vector2(-b.player.x,0),1)
				return cue("glass_hold","水をこぼさず進もう","Keep the water steady")
			"pan":
				if b.airborne:
					var rel:=Vector2(b.food.x-b.pan_offset.x,b.food.z-b.pan_offset.y)
					if rel.length()>0.62:return steer("pan_track","食材の下にフライパンを","Move pan under food",rel,1,"catch")
					return cue("pan_catch","食材を受け止めよう","Catch the food",Vector2.ZERO,1,"catch")
				if not b.armed or b.cooldown>0.0:return cue("pan_reset","次の返しの準備","Prepare the next flip",Vector2.ZERO,0,"reset")
				if b.danger>0.66:
					var rel:=Vector2(b.food.x-b.pan_offset.x,b.food.z-b.pan_offset.y)
					return steer("pan_center","食材を中央へ","Centre the food",rel,1,"ready")
				return cue("pan_flip","一度傾けて食材を返す","Tilt once to flip",Vector2.UP,0,"ready")
			"tower":
				var control:Vector2=-b.tower_com*0.7-b.tower_offsets[0]*0.3-b.tower_vels[0]*0.2
				if control.length()>0.12:return steer("tower_balance","タワーの揺れを戻す","Counter the tower sway",control,1 if b.danger>0.68 else 0)
				return cue("tower_hold","タワーを支えよう","Keep the tower steady")
	if st.glide_sim!=null:
		var g=st.glide_sim
		if st.id=="surf":
			if g.x-g.wave_crest(g.s,g.elapsed)<2.0:return steer("surf_crest","波の頂上から離れて","Move away from the crest",Vector2.RIGHT,1)
			if g.x>g.course_center(g.s)+3.65:return steer("surf_edge","波の斜面へ戻る","Return to the wave face",Vector2.LEFT,1)
		else:
			if absf(g.x-g.course_center(g.s))>3.9:return steer("ski_edge","コースの中央へ","Return to the piste",Vector2(g.course_center(g.s)-g.x,0),1)
			if g.air:return cue("ski_land","着地に向けて安定","Steady for landing",Vector2.ZERO,0,"air")
		if g.course_index<g.course.size():
			var o:Dictionary=g.course[g.course_index]
			var ahead:=float(o.s)-float(g.s)
			var predicted:=float(g.x)+sin(float(g.heading))*maxf(0.0,ahead)
			if ahead<maxf(18.0,g.speed*1.4) and ahead>0 and absf(predicted-float(o.x))<float(o.radius)+1.0:
				var target:float=g.course_center(float(o.s))+(-1.8 if float(o.x)>=g.course_center(float(o.s)) else 1.8)
				return steer("glide_avoid","前の障害物を回避","Avoid obstacle ahead",Vector2(target-g.x,0),1)
		var centre:float=g.course_center(g.s+7.0)
		var correction:float=(centre-g.x)*0.42-g.heading*0.46
		if absf(correction)>0.18:return steer("glide_center","進路を整えよう","Align with the course",Vector2(correction,0))
		if g.speed> (16.5 if st.id=="surf" else 18.0):return steer("glide_brake","速度を落とそう","Ease your speed",Vector2.UP)
		if g.speed<7.0:return steer("glide_accel","少し加速しよう","Gently speed up",Vector2.DOWN)
		return cue("glide_hold","波に沿って進もう" if st.id=="surf" else "雪道を滑ろう","Carve along the wave" if st.id=="surf" else "Glide down the piste")
	if st.flight_sim!=null:
		var f=st.flight_sim
		if st.id=="bird":
			if f.altitude()<5.5:return steer("bird_climb","地面から離れて上昇","Climb away from terrain",Vector2.UP,1)
			if f.pos.y>45.0:return steer("bird_dive","飛行範囲に戻る","Descend into the canyon",Vector2.DOWN,1)
			if absf(f.pos.x-f.center(f.pos.z))>18.0:return steer("bird_edge","谷の中央へ","Return to canyon centre",Vector2(f.center(f.pos.z)-f.pos.x,0),1)
			if f.course_index<f.course.size():
				var p:Vector3=f.course[f.course_index].p
				var t:=maxf(0.0,(p.z-f.pos.z)/maxf(9.0,f.vel.z))
				var error:=Vector2((p.x-f.pos.x)*0.13-f.vel.x*0.14,(f.pos.y-p.y)*0.18+f.vel.y*0.18)
				if t<3.5 and error.length()>0.18:return steer("bird_ring","次のリングへ","Align with next ring",error)
			return cue("bird_hold","リングを目指して飛行","Fly toward the ring")
		if st.id=="space":
			if absf(f.pos.x)>18.0 or absf(f.pos.y)>13.5:
				return steer("space_edge","飛行範囲の中央へ","Return to flight sector",Vector2(-f.pos.x*0.12,f.pos.y*0.12),1)
			if f.course_index<f.course.size():
				var o:Dictionary=f.course[f.course_index]
				var p:Vector3=o.p
				var t:float=(p.z-f.pos.z)/maxf(22.0,f.vel.z)
				var predicted:=Vector2(f.pos.x,f.pos.y)+Vector2(f.vel.x,f.vel.y)*maxf(0.0,t)
				if t>0 and t<2.4 and predicted.distance_to(Vector2(p.x,p.y))<float(o.radius)+3.2:
					var away:=predicted-Vector2(p.x,p.y)
					if away.length()<0.1:away=Vector2(-1 if p.x>0 else 1,0)
					return steer("space_dodge","隕石を回避","Avoid asteroid",Vector2(away.x,-away.y),1)
			if Vector2(f.pos.x,f.pos.y).length()>5.0:return steer("space_center","宇宙の進路を整える","Re-centre your flight",Vector2(-f.pos.x*0.12,f.pos.y*0.12))
			return cue("space_hold","隕石に注意して飛行","Watch for asteroids")
		# Sky descent gates are horizontal; forward tilt increases travel, not climb.
		var target:Vector2=f.landing_target
		var height:float=0.0
		if not f.chute and f.course_index<f.course.size():
			var p:Vector3=f.course[f.course_index].p
			target=Vector2(p.x,p.z);height=p.y
		var remaining:=maxf(0.7,(float(f.pos.y)-height)/maxf(1.0,-float(f.vel.y)))
		var want_z:=clampf((target.y-f.pos.z)/remaining,1.0,13.0)
		var command:=Vector2((target.x-f.pos.x)*0.14-f.vel.x*0.15,(want_z-(5.4 if f.chute else 8.6))/(4.5 if f.chute else 5.2))
		if f.chute:return steer("sky_land","着地点に向けて調整","Steer to landing zone",command,1 if f.pos.y<70 else 0,"chute")
		if f.danger>0.70:return steer("sky_edge","降下範囲の中央へ","Return to drop zone",Vector2(-f.pos.x,0),1)
		return steer("sky_ring","次のリングへ降下","Steer through next ring",command)
	if st.maze_visual!=null:
		var p:Vector3=st.ball.position
		var v:Vector3=st.ball.linear_velocity
		var layout:Layout=st.maze_visual.layout
		var cell:=layout.cell_at(p)
		var centre:=layout.center(cell)
		var offset:=Vector2(p.x-centre.x,p.z-centre.z)
		var flat:=Vector2(v.x,v.z)
		if cell==Layout.GOAL:
			return steer("maze_goal","緑のゴールへ","Roll to green goal",-offset*0.92-flat*0.53)
		var openings:Array[Vector2]=[]
		for i in 4:
			if layout.is_open(cell,i):openings.append(Vector2(Layout.DIRS[i]))
		if openings.is_empty():return cue("maze_hold","鉄球をゆっくり運ぶ","Roll the ball gently")
		if flat.length()>0.55:
			# Warn if inertia is carrying the sphere into a CLOSED edge, not merely
			# because the sphere is moving in a safe, open corridor.
			var direction:=Vector2(signf(flat.x),0.0) if absf(flat.x)>=absf(flat.y) else Vector2(0.0,signf(flat.y))
			if direction not in openings and (offset.dot(direction)>0.14 or flat.length()>2.5):
				return steer("maze_brake","壁の前で減速","Brake before the wall",-flat,1)
			if direction in openings and openings.size()<=2 and flat.length()<3.9:
				return steer("maze_roll","通路に沿って鉄球を運ぶ","Roll along the passage",direction)
		if openings.size()==1:
			return steer("maze_roll","通路に沿って鉄球を運ぶ","Roll along the passage",openings[0])
		return cue("maze_choose","通路を選んで進もう","Choose an open passage",Vector2.ZERO,0)
	return cue("hold","ゆっくり傾けて操作","Tilt gently to control")

func update(st)->Dictionary:
	var next:=evaluate(st)
	next["level"]=urgency_level(st,next)
	var now:float=st.time+st.terminal_delay
	var changed:bool=current.is_empty() or next.key!=current.key or next.command!=current.command or next.priority!=current.priority or next.phase!=last_phase or int(next.get("level",0))!=int(current.get("level",0))
	if changed and (current.is_empty() or next.phase!=last_phase or next.priority>current.priority or int(next.get("level",0))>int(current.get("level",0)) or now-changed_at>=(0.18 if st.id=="log" else HOLD)):
		current=next
		changed_at=now
		last_phase=next.phase
	return current

static func urgency_level(st,c:Dictionary)->int:
	# Level 2 is reserved for genuinely critical situations so red stays meaningful.
	if String(c.get("phase","run"))=="end": return 0
	if int(c.get("priority",0))<=0: return 0
	if st.balance_sim!=null:
		var b=st.balance_sim
		match st.id:
			"log": return 2 if b.danger>0.86 else 1
			"glass": return 2 if (b.spill>0.35 or b.danger>0.90) else 1
			"pan":
				if b.airborne:
					var rel:=Vector2(b.food.x-b.pan_offset.x,b.food.z-b.pan_offset.y)
					return 2 if rel.length()>1.02 else 1
				return 1
			"tower": return 2 if b.danger>0.88 else 1
	if st.glide_sim!=null:
		var g=st.glide_sim
		return 2 if g.danger>0.84 else 1
	if st.flight_sim!=null:
		var f=st.flight_sim
		if st.id=="bird": return 2 if (f.altitude()<2.6 or f.danger>0.84) else 1
		if st.id=="space": return 2 if f.danger>0.84 else 1
		return 2 if (f.danger>0.84 or (f.chute and f.pos.y<26.0)) else 1
	if st.maze_visual!=null:
		var v:Vector3=st.ball.linear_velocity
		return 2 if Vector2(v.x,v.z).length()>3.3 else 1
	return 1

static func physical_command(command:Vector2,invert_x:bool,invert_y:bool)->Vector2:
	return Vector2(-command.x if invert_x else command.x,-command.y if invert_y else command.y)

static func instruction(c:Dictionary,english:bool,invert_x:bool,invert_y:bool)->String:
	# Only bundled-font glyphs are used; big arrows and "!!" graphics are drawn
	# by tilt_icon.gd / tilt_guide.gd instead of emoji text.
	var level:int=int(c.get("level",0))
	if String(c.get("phase","run"))=="end":return c.en if english else c.ja
	var command:=physical_command(c.command,invert_x,invert_y)
	var base:String = c.en if english else c.ja
	if level>=2:
		if command.x>0:return "Right!!" if english else "右！！"
		if command.x<0:return "Left!!" if english else "左！！"
		if command.y>0:return "Forward!!" if english else "前！！"
		if command.y<0:return "Back!!" if english else "手前！！"
		return "Balance!!" if english else "バランス！！"
	if level==1:
		var warn:String
		if command.x>0:warn="A little right!" if english else "もう少し右へ！"
		elif command.x<0:warn="A little left!" if english else "もう少し左へ！"
		elif command.y>0:warn="A bit forward!" if english else "ちょっと前へ！"
		elif command.y<0:warn="A bit back!" if english else "ちょっと手前へ！"
		else:warn="Careful!" if english else "気をつけて！"
		return warn+"\n"+base
	var calm:String
	if command.x>0:calm="Slowly right" if english else "ゆっくり右へ"
	elif command.x<0:calm="Slowly left" if english else "ゆっくり左へ"
	elif command.y>0:calm="Slowly forward" if english else "ゆっくり前へ"
	elif command.y<0:calm="Slowly back" if english else "ゆっくり手前へ"
	else:calm="Hold steady" if english else "このまま維持"
	return calm+"\n"+base
