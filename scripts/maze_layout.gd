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
var openings:=PackedInt32Array()
var path:Array[Vector2i]=[]
var wall_runs:Array[Dictionary]=[]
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

func horizontal_wall(x:int,y:int)->bool:
	return y==0 or y==ROWS or not is_open(Vector2i(x,y),0)
func vertical_wall(x:int,y:int)->bool:
	return x==0 or x==COLS or not is_open(Vector2i(x,y),3)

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
