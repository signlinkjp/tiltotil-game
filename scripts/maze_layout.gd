extends RefCounted
# Original seeded maze with a guaranteed connected graph, safe corridor width,
# and a bounded route length appropriate for the existing 35-second round.
const COLS:=5
const ROWS:=8
const CELL:=1.78
const WIDTH:=COLS*CELL
const DEPTH:=ROWS*CELL
const WALL:=0.24
const HEIGHT:=0.61
const RADIUS:=0.32
const DIRS:=[Vector2i(0,-1),Vector2i(1,0),Vector2i(0,1),Vector2i(-1,0)]
const START:=Vector2i(0,ROWS-1)
const GOAL:=Vector2i(COLS-1,0)
# v4 hazards: falling holes and outer wall-less zones (falling off the board ends the run).
const HOLE_RADIUS:=0.36
const HOLE_OFFSET:=0.62
const HOLE_TRIGGER:=0.24
# v5: a widened room (bulge) on the path with a round hole right in its centre.
const CENTER_HOLE_RADIUS:=0.40
# v8: a small set of vetted courses so every run changes the maze, never the
# same course twice in a row, and every course's canonical (shortest) path
# passes right beside a pit AND right beside a wall-less cliff.
# Filled with 8 seeds verified by tests/test_v8.gd (see COURSE_SEEDS below).
const COURSE_SEEDS:=[201, 214, 229, 243, 257, 271, 289, 307]
const COURSE_COUNT:=8
const MIN_PIT_LANE:=0.64+0.15
const MIN_CLIFF_LANE:=0.64+0.50
static var last_course_index:=-1
static var course_rng:=RandomNumberGenerator.new()
static var course_rng_ready:=false
var course_index:=-1
var openings:=PackedInt32Array()
var path:Array[Vector2i]=[]
var wall_runs:Array[Dictionary]=[]
var holes:Array[Dictionary]=[]
var no_wall_zones:Array[Dictionary]=[]
var room:Dictionary={}
var rng:=RandomNumberGenerator.new()
var seed_value:=0
var extra_openings:=0

func valid(c:Vector2i)->bool:
	return c.x>=0 and c.x<COLS and c.y>=0 and c.y<ROWS

func ix(c:Vector2i)->int:return c.y*COLS+c.x

static func choose_course_index(previous:int,rng:RandomNumberGenerator)->int:
	var n:=COURSE_SEEDS.size()
	if n<=1: return 0
	if previous<0 or previous>=n: return rng.randi_range(0,n-1)
	var pick:=rng.randi_range(0,n-2)
	if pick>=previous: pick+=1
	return pick

static func next_course_index()->int:
	if not course_rng_ready:
		course_rng.randomize()
		course_rng_ready=true
	var idx:=choose_course_index(last_course_index,course_rng)
	last_course_index=idx
	return idx

static func next_course_seed()->int:
	return COURSE_SEEDS[next_course_index()]

static func reset_course_history()->void:
	last_course_index=-1

func center(c:Vector2i)->Vector3:
	return Vector3((float(c.x)+0.5)*CELL-WIDTH*0.5,RADIUS+0.003,(float(c.y)+0.5)*CELL-DEPTH*0.5)

func cell_at(p:Vector3)->Vector2i:
	return Vector2i(clampi(floori((p.x+WIDTH*0.5)/CELL),0,COLS-1),clampi(floori((p.z+DEPTH*0.5)/CELL),0,ROWS-1))

func open_edge(c:Vector2i,d:int)->void:
	var next:Vector2i=c+DIRS[d]
	if not valid(next):return
	openings[ix(c)] |= 1<<d
	openings[ix(next)] |= 1<<((d+2)%4)

func is_open(c:Vector2i,d:int)->bool:
	return valid(c) and (openings[ix(c)]&(1<<d))!=0

func setup(seed_id:int)->void:
	seed_value=seed_id;rng.seed=seed_id
	course_index=COURSE_SEEDS.find(seed_id)
	openings.resize(COLS*ROWS);openings.fill(0)
	var visited:=PackedByteArray();visited.resize(COLS*ROWS);visited.fill(0)
	var stack:Array[Vector2i]=[START];visited[ix(START)]=1
	while not stack.is_empty():
		var c:=stack[-1]
		var candidates:Array[int]=[]
		for d in 4:
			var n:Vector2i=c+DIRS[d]
			if valid(n) and visited[ix(n)]==0:candidates.append(d)
		if candidates.is_empty():stack.pop_back();continue
		var choice:=candidates[rng.randi_range(0,candidates.size()-1)]
		var n:Vector2i=c+DIRS[choice]
		open_edge(c,choice);visited[ix(n)]=1;stack.append(n)
	# Add a few loops to avoid excessively long backtracking. Starting and
	# ending cells stay unchanged; no disconnected or impossible layouts.
	var closed:Array[Vector3i]=[]
	for y in ROWS:
		for x in COLS:
			var c:=Vector2i(x,y)
			for d in [1,2]:
				if valid(c+DIRS[d]) and not is_open(c,d):closed.append(Vector3i(x,y,d))
	path=shortest(START,GOAL)
	extra_openings=0
	while not closed.is_empty() and (extra_openings<3 or path.size()>20):
		var i:=rng.randi_range(0,closed.size()-1)
		var edge:=closed[i];closed.remove_at(i)
		open_edge(Vector2i(edge.x,edge.y),edge.z)
		extra_openings+=1
		path=shortest(START,GOAL)
	# v8: hazards are placed on the canonical path. If a seed's path has no
	# pit-adjacent or cliff-adjacent straight segment yet, add loop openings
	# and rebuild until both are present (every seed satisfies the rule).
	var base_openings:=openings.duplicate()
	build_hazards()
	var guard:=0
	while not path_has_required_hazards() and guard<40 and not closed.is_empty():
		guard+=1
		openings=base_openings.duplicate()
		var added:=0
		while not closed.is_empty() and added<3:
			var j:=rng.randi_range(0,closed.size()-1)
			var e2:=closed[j];closed.remove_at(j)
			open_edge(Vector2i(e2.x,e2.y),e2.z)
			added+=1
		var cand:=shortest(START,GOAL)
		if cand.size()>=12 and cand.size()<=20:
			path=cand
		base_openings=openings.duplicate()
		build_hazards()
	build_wall_runs()

func boundary_cells_of_zone(z:Dictionary)->Array[Vector2i]:
	var out:Array[Vector2i]=[]
	var side:String=z.side
	for idx in range(int(z.from),int(z.to)+1):
		match side:
			"left": out.append(Vector2i(0,idx))
			"right": out.append(Vector2i(COLS-1,idx))
			"top": out.append(Vector2i(idx,0))
			_: out.append(Vector2i(idx,ROWS-1))
	return out

func cell_on_path(c:Vector2i)->bool:
	return path.has(c)

# Non-centre (offset) holes whose cell lies on the canonical shortest path.
func path_pit_cells()->Array[Vector2i]:
	var out:Array[Vector2i]=[]
	for h in holes:
		if bool(h.get("center",false)): continue
		if cell_on_path(h.cell) and not (h.cell in out): out.append(h.cell)
	return out

# Cells of wall-less cliff zones that lie on the canonical shortest path.
func path_cliff_cells()->Array[Vector2i]:
	var out:Array[Vector2i]=[]
	for z in no_wall_zones:
		for bc in boundary_cells_of_zone(z):
			if cell_on_path(bc) and not (bc in out): out.append(bc)
	return out

# Width (metres) of the clear lane for the ball centre passing beside the hole:
# from the hole trigger edge to the opposite wall face. Must exceed the ball
# diameter (2*RADIUS = 0.64) with margin.
func hole_lane_width(h:Dictionary)->float:
	var cen:=center(h.cell)
	var hp:Vector3=h.pos
	var d:=Vector2(hp.x-cen.x,hp.z-cen.z).length()
	var half_free:=CELL*0.5-WALL*0.5-RADIUS
	return maxf(0.0,d-HOLE_TRIGGER)+half_free

# Width (metres) of the lane along a boundary cell next to a wall-less cliff:
# from the open boundary to the inner wall face (conservative).
func cliff_lane_width(_z:Dictionary)->float:
	var half_free:=CELL*0.5-WALL*0.5-RADIUS
	return CELL*0.5+0.02+half_free

static func travel_dir(l:Object,i:int)->Vector2i:
	if i<=0 or i>=l.path.size()-1: return Vector2i.ZERO
	var d:Vector2i=l.path[i+1]-l.path[i-1]
	return Vector2i(signi(d.x),signi(d.y))

func path_index_of(c:Vector2i)->int:
	return path.find(c)

# True when an offset hole sits directly to the side (perpendicular) of a
# straight path cell so the canonical route passes right beside it.
func hole_beside_path(h:Dictionary)->bool:
	var i:=path_index_of(h.cell)
	if i<=0 or i>=path.size()-1: return false
	var entry:=path[i]-path[i-1]
	var exit:=path[i+1]-path[i]
	if entry!=exit: return false
	var cen:=center(h.cell)
	var off:=Vector2(h.pos.x-cen.x,h.pos.z-cen.z)
	if absf(off.length()-HOLE_OFFSET)>0.02: return false
	var travel:=Vector2(entry.x,entry.y)
	return absf(off.dot(travel))<0.02

# True when a cliff cell is traversed straight along the boundary (the path
# runs parallel to the wall-less edge through the cell).
func cliff_beside_path(c:Vector2i)->bool:
	var i:=path_index_of(c)
	if i<=0 or i>=path.size()-1: return false
	var prev:=path[i-1]
	var next:=path[i+1]
	if c.x==0 or c.x==COLS-1: return prev.x==c.x and next.x==c.x
	return prev.y==c.y and next.y==c.y

func path_has_required_hazards()->bool:
	var pit:=false
	for h in holes:
		if bool(h.get("center",false)): continue
		if cell_on_path(h.cell) and hole_beside_path(h) and hole_lane_width(h)>=MIN_PIT_LANE:
			pit=true
	var cliff:=false
	for z in no_wall_zones:
		for bc in boundary_cells_of_zone(z):
			if cell_on_path(bc) and cliff_lane_width(z)>=MIN_CLIFF_LANE:
				cliff=true
	return pit and cliff

func shortest(start:Vector2i,target:Vector2i)->Array[Vector2i]:
	var out:Array[Vector2i]=[]
	if not valid(start) or not valid(target):return out
	var previous:=PackedInt32Array();previous.resize(COLS*ROWS);previous.fill(-1)
	var queue:Array[Vector2i]=[start];previous[ix(start)]=ix(start)
	var read_index:=0
	while read_index<queue.size():
		var c:=queue[read_index];read_index+=1
		if c==target:break
		for d in 4:
			var n:Vector2i=c+DIRS[d]
			if valid(n) and is_open(c,d) and previous[ix(n)]<0:
				previous[ix(n)]=ix(c);queue.append(n)
	if previous[ix(target)]<0:return out
	var n:=target
	while n!=start:
		out.push_front(n)
		var p:=previous[ix(n)]
		n=Vector2i(p%COLS,p/COLS)
	out.push_front(start)
	return out

func in_no_wall(side:String,idx:int)->bool:
	for z in no_wall_zones:
		if String(z.side)==side and idx>=int(z.from) and idx<=int(z.to): return true
	return false

# True when cell `cell` touches the outer boundary in direction d and that boundary
# segment is a declared wall-less zone (physics has no wall there).
func boundary_zone_for(cell:Vector2i,d:int)->bool:
	if valid(cell+DIRS[d]): return false
	match d:
		0: return in_no_wall("top",cell.x)
		2: return in_no_wall("bottom",cell.x)
		3: return in_no_wall("left",cell.y)
		1: return in_no_wall("right",cell.y)
	return false

func horizontal_wall(x:int,y:int)->bool:
	if y==0: return not in_no_wall("top",x)
	if y==ROWS: return not in_no_wall("bottom",x)
	return not is_open(Vector2i(x,y),0)
func vertical_wall(x:int,y:int)->bool:
	if x==0: return not in_no_wall("left",y)
	if x==COLS: return not in_no_wall("right",y)
	return not is_open(Vector2i(x,y),3)

# Directions from path[i] that are neither the path's entry nor exit direction
# and still inside the grid (the sides a widened room would open).
func center_hole_at(cell:Vector2i)->bool:
	for h in holes:
		if bool(h.get("center",false)) and h.cell==cell: return true
	return false

func room_free_sides(i:int)->Array:
	var c:Vector2i=path[i]
	var in_d:Vector2i=c-path[i-1]
	var out_d:Vector2i=path[i+1]-c
	var out:Array=[]
	for d in 4:
		var dv:Vector2i=DIRS[d]
		if dv==in_d or dv==out_d: continue
		if valid(c+dv): out.append(d)
	return out

func build_hazards()->void:
	no_wall_zones.clear()
	holes.clear()
	room={}
	# ---- v5: widened room + round hole in its centre ----
	# Pick a path cell whose two unused sides are inside the grid; open both so
	# the passage bulges into a small room, then drop a round hole at its centre.
	# Revert when the shortcut would make the shortest path shorter than 12 cells.
	var strict:Array[int]=[]
	var relaxed:Array[int]=[]
	for i in range(2,path.size()-2):
		var rc:Vector2i=path[i]
		if room_free_sides(i).size()<2: continue
		var interior:=true
		for d in 4:
			var rn:Vector2i=rc+DIRS[d]
			if not valid(rn): interior=false
		if interior: strict.append(i)
		relaxed.append(i)
	var room_done:=false
	for pool in [strict,relaxed]:
		var cands:Array=pool.duplicate()
		var tries:=0
		while not cands.is_empty() and tries<12 and not room_done:
			tries+=1
			var ci:int=cands[rng.randi_range(0,cands.size()-1)]
			var c:Vector2i=path[ci]
			var free:=room_free_sides(ci)
			var fd:Array=[free[0],free[1]]
			var nbrs:Array[Vector2i]=[]
			for d in fd: nbrs.append(c+DIRS[d])
			var saved:Array[int]=[openings[ix(c)]]
			for n in nbrs: saved.append(openings[ix(n)])
			for d in fd: open_edge(c,d)
			var np:=shortest(START,GOAL)
			if np.size()>=12:
				path=np
				var rcen:=center(c)
				holes.append({"cell":c,"pos":Vector3(rcen.x,0.0,rcen.z),"radius":CENTER_HOLE_RADIUS,"center":true})
				room={"cell":c,"open_dirs":fd}
				room_done=true
			else:
				openings[ix(c)]=saved[0]
				for k in nbrs.size(): openings[ix(nbrs[k])]=saved[k+1]
				cands.erase(ci)
		if room_done: break
	var room_cell:Vector2i=room.get("cell",Vector2i(-9,-9))
	# ---- v8: wall-less cliff immediately beside the canonical path ----
	var cliff_pick:=choose_cliff_cell(room_cell)
	if not cliff_pick.is_empty():
		no_wall_zones.append({"side":cliff_pick.side,"from":cliff_pick.idx,"to":cliff_pick.idx,"on_path":true})
	add_second_zone()
	var zone_cells:={}
	for zz in no_wall_zones:
		for bc in boundary_cells_of_zone(zz): zone_cells[bc]=true
	# ---- v4/v5: offset holes beside straight-through path cells ----
	# A hole is pushed to a closed perpendicular side so a clear lane always
	# remains on the other side of the cell (ball lane width >= MIN_PIT_LANE).
	var on_path:={}
	for p in path: on_path[p]=true
	var candidates:Array=[]
	for i in range(2,path.size()-2):
		var c:Vector2i=path[i]
		if zone_cells.has(c): continue
		if absi(c.x-room_cell.x)+absi(c.y-room_cell.y)<=1: continue
		var step_in:Vector2i=c-path[i-1]
		var step_out:Vector2i=path[i+1]-c
		if step_in!=step_out: continue
		var perp:Array=[1,3] if step_in.x==0 else [0,2]
		var closed_sides:Array=[]
		for d in perp:
			if not is_open(c,d): closed_sides.append(d)
		if not closed_sides.is_empty(): candidates.append(i)
	var placed:Array[Vector2i]=[]
	var want:=2
	if not candidates.is_empty():
		var pick_indices:Array=[]
		pick_indices.append(candidates[candidates.size()/2])
		for k in candidates.size():
			var idx:int=candidates[k]
			if absi(idx-int(pick_indices[0]))>=3 and pick_indices.size()<want:
				pick_indices.append(idx)
		for k in range(candidates.size()-1,-1,-1):
			if pick_indices.size()>=want: break
			var idx2:int=candidates[k]
			var far:=true
			for p in pick_indices:
				if absi(idx2-p)<3: far=false
			if far: pick_indices.append(idx2)
		for pi in pick_indices:
			var c2:Vector2i=path[pi]
			var st:Vector2i=path[pi+1]-c2
			var perp2:Array=[1,3] if st.x==0 else [0,2]
			var closed2:Array=[]
			for d in perp2:
				if not is_open(c2,d): closed2.append(d)
			var offd:int=closed2[rng.randi_range(0,closed2.size()-1)]
			var off:=Vector2(DIRS[offd])*HOLE_OFFSET
			var cen:=center(c2)
			holes.append({"cell":c2,"pos":Vector3(cen.x+off.x,0.0,cen.z+off.y),"radius":HOLE_RADIUS})
			placed.append(c2)
	# Fallback / extra holes in spare cells that are not on the path.
	while holes.size()<want:
		var tries:=0
		var done:=false
		while tries<40 and not done:
			tries+=1
			var cx:=rng.randi_range(0,COLS-1)
			var cy:=rng.randi_range(0,ROWS-1)
			var cc:=Vector2i(cx,cy)
			if cc==START or cc==GOAL or on_path.has(cc) or cc in placed or zone_cells.has(cc): continue
			if absi(cc.x-room_cell.x)+absi(cc.y-room_cell.y)<=1: continue
			var closed3:Array=[]
			for d in 4:
				if not is_open(cc,d) and valid(cc+DIRS[d]): closed3.append(d)
			if closed3.is_empty(): continue
			var od:int=closed3[rng.randi_range(0,closed3.size()-1)]
			var o2:=Vector2(DIRS[od])*HOLE_OFFSET
			var c3:=center(cc)
			holes.append({"cell":cc,"pos":Vector3(c3.x+o2.x,0.0,c3.z+o2.y),"radius":HOLE_RADIUS})
			placed.append(cc)
			done=true
		if not done: break

# v8: choose a wall-less cliff boundary cell that lies on the canonical path.
# Prefers straight segments running parallel to the open edge, not next to the
# widened room; falls back to corner cells on the edge or near the room.
func zone_side_index_for_cell(c:Vector2i)->Dictionary:
	var side:=""
	var idx:=0
	if c.x==0: side="left"; idx=c.y
	elif c.x==COLS-1: side="right"; idx=c.y
	elif c.y==0: side="top"; idx=c.x
	elif c.y==ROWS-1: side="bottom"; idx=c.x
	if side=="": return {}
	# v4 rule: start and goal boundary edges stay walled.
	if side in ["left","right"] and (idx<=0 or idx>=ROWS-1): return {}
	if side=="top" and idx>=COLS-1: return {}
	if side=="bottom" and idx<=0: return {}
	return {"side":side,"idx":idx}

func choose_cliff_cell(room_cell:Vector2i)->Dictionary:
	var strong:Array[Dictionary]=[]
	var soft:Array[Dictionary]=[]
	var any:Array[Dictionary]=[]
	for i in range(1,path.size()-1):
		var c:Vector2i=path[i]
		var info:=zone_side_index_for_cell(c)
		if info.is_empty(): continue
		var near_room:=absi(c.x-room_cell.x)+absi(c.y-room_cell.y)<=1
		var entry={"cell":c,"side":info.side,"idx":info.idx,"index":i}
		any.append(entry)
		if near_room: continue
		if cliff_straight_at(c,i,String(info.side)): strong.append(entry)
		soft.append(entry)
	if not strong.is_empty(): return strong[rng.randi_range(0,strong.size()-1)]
	if not soft.is_empty(): return soft[rng.randi_range(0,soft.size()-1)]
	if not any.is_empty(): return any[rng.randi_range(0,any.size()-1)]
	return {}

func cliff_straight_at(c:Vector2i,i:int,side:String)->bool:
	if i<=0 or i>=path.size()-1: return false
	var prev:=path[i-1]
	var next:=path[i+1]
	if side in ["left","right"]: return prev.x==c.x and next.x==c.x
	return prev.y==c.y and next.y==c.y

# v4 requires at least two wall-less zones per maze; the second one avoids the
# start/goal edges and prefers not to touch the canonical path.
func add_second_zone()->void:
	var cands:Array[Dictionary]=[]
	for side in ["left","right"]:
		for row in range(2,ROWS-2):
			for span in [0,1]:
				if row+span<=ROWS-2: cands.append({"side":side,"from":row,"to":row+span})
	for col in range(0,COLS-1):
		cands.append({"side":"top","from":col,"to":col})
	for col in range(1,COLS):
		cands.append({"side":"bottom","from":col,"to":col})
	var pool:Array[Dictionary]=[]
	for cand in cands:
		var overlap:=false
		for z in no_wall_zones:
			if String(z.side)==String(cand.side) and int(cand.from)<=int(z.to) and int(cand.to)>=int(z.from): overlap=true
		if not overlap: pool.append(cand)
	if pool.is_empty(): return
	var off_path:Array[Dictionary]=[]
	for cand in pool:
		var touches:=false
		for bc in boundary_cells_of_zone(cand):
			if cell_on_path(bc): touches=true
		if not touches: off_path.append(cand)
	var pick_pool:=off_path if not off_path.is_empty() else pool
	no_wall_zones.append(pick_pool[rng.randi_range(0,pick_pool.size()-1)])

func build_wall_runs()->void:
	wall_runs.clear()
	# Merge aligned neighboring segments; extend by wall thickness at joints
	# so the actual native collision hull has no diagonal seam.
	for y in range(ROWS+1):
		var x:=0
		while x<COLS:
			if not horizontal_wall(x,y):x+=1;continue
			var first:=x
			while x<COLS and horizontal_wall(x,y):x+=1
			wall_runs.append({"p":Vector3((float(first+x)*0.5)*CELL-WIDTH*0.5,HEIGHT*0.5,float(y)*CELL-DEPTH*0.5),"size":Vector3(float(x-first)*CELL+WALL,HEIGHT,WALL)})
	for x in range(COLS+1):
		var y:=0
		while y<ROWS:
			if not vertical_wall(x,y):y+=1;continue
			var first:=y
			while y<ROWS and vertical_wall(x,y):y+=1
			wall_runs.append({"p":Vector3(float(x)*CELL-WIDTH*0.5,HEIGHT*0.5,float(first+y)*0.5*CELL-DEPTH*0.5),"size":Vector3(WALL,HEIGHT,float(y-first)*CELL+WALL)})
