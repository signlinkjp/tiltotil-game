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
	build_hazards()
	build_wall_runs()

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
	# Two outer wall-less zones: one on a side edge (rows 2..5, never the
	# start/goal rows) and one on the top or bottom edge away from start/goal.
	var side_name:="right" if rng.randi_range(0,1)==0 else "left"
	var row:=rng.randi_range(2,ROWS-3)
	var span:=1 if rng.randf_range(0.0,1.0)<0.45 else 0
	no_wall_zones.append({"side":side_name,"from":row,"to":row+span})
	if rng.randi_range(0,1)==0:
		var bx:=rng.randi_range(1,COLS-1)
		no_wall_zones.append({"side":"bottom","from":bx,"to":bx})
	else:
		var tx:=rng.randi_range(0,COLS-2)
		no_wall_zones.append({"side":"top","from":tx,"to":tx})
	# Holes: placed in straight-through path cells, pushed to a closed side so a
	# clear lane always remains; fallback fills spare cells off the main path.
	# Cells touching a wall-less zone are skipped so the two hazards stay readable.
	var zone_cells:={}
	for zz in no_wall_zones:
		var zside:String=zz.side
		for zi in range(int(zz.from),int(zz.to)+1):
			match zside:
				"left": zone_cells[Vector2i(0,zi)]=true
				"right": zone_cells[Vector2i(COLS-1,zi)]=true
				"top": zone_cells[Vector2i(zi,0)]=true
				"bottom": zone_cells[Vector2i(zi,ROWS-1)]=true
	# ---- v5: widened room + round hole in its centre ----
	# Pick a path cell whose two unused sides are inside the grid; open both so
	# the passage bulges into a small room, then drop a round hole at its centre.
	# Revert when the shortcut would make the shortest path shorter than 12 cells.
	room={}
	var strict:Array[int]=[]
	var relaxed:Array[int]=[]
	for i in range(2,path.size()-2):
		var rc:Vector2i=path[i]
		if zone_cells.has(rc): continue
		if room_free_sides(i).size()<2: continue
		var interior:=true
		var near_zone:=false
		for d in 4:
			var rn:Vector2i=rc+DIRS[d]
			if not valid(rn): interior=false
			if zone_cells.has(rn): near_zone=true
		if interior and not near_zone: strict.append(i)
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
	var candidates:Array=[]
	var on_path:={}
	for i in path.size():
		on_path[path[i]]=true
	for i in range(2,path.size()-2):
		var c:Vector2i=path[i]
		if zone_cells.has(c): continue
		if absi(c.x-room_cell.x)+absi(c.y-room_cell.y)<=1: continue
		var step_in:Vector2i=c-path[i-1]
		var step_out:Vector2i=path[i+1]-c
		if step_in!=step_out: continue
		var perp:Array=[1,3] if step_in.x==0 else [0,2]
		var closed:Array=[]
		for d in perp:
			if not is_open(c,d): closed.append(d)
		if not closed.is_empty(): candidates.append(i)
	var placed:Array[Vector2i]=[]
	var want:=2
	if not candidates.is_empty():
		var pick_indices:Array=[]
		pick_indices.append(candidates[candidates.size()/2])
		for k in candidates.size():
			var idx:int=candidates[k]
			if absi(idx-int(pick_indices[0]))>=3 and pick_indices.size()<want:
				pick_indices.append(idx)
		# second preferred slot: end of candidate list near the goal half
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
