## Pure geometry of the 3x3x3 Triaxis lattice (rulebook §2).
## No game state lives here; every function is static.
extends RefCounted

const CENTER := Vector3i(0, 0, 0)

const ORTHO_DIRS: Array[Vector3i] = [
	Vector3i(1, 0, 0), Vector3i(-1, 0, 0),
	Vector3i(0, 1, 0), Vector3i(0, -1, 0),
	Vector3i(0, 0, 1), Vector3i(0, 0, -1),
]


static func in_bounds(p: Vector3i) -> bool:
	return absi(p.x) <= 1 and absi(p.y) <= 1 and absi(p.z) <= 1


static func all_nodes() -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	for x in range(-1, 2):
		for y in range(-1, 2):
			for z in range(-1, 2):
				out.append(Vector3i(x, y, z))
	return out


static func corners() -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	for p in all_nodes():
		if is_corner(p):
			out.append(p)
	return out


static func is_corner(p: Vector3i) -> bool:
	return absi(p.x) == 1 and absi(p.y) == 1 and absi(p.z) == 1


static func manhattan(a: Vector3i, b: Vector3i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y) + absi(a.z - b.z)


## Number of axes on which a and b differ.
static func axes_changed(a: Vector3i, b: Vector3i) -> int:
	var n := 0
	if a.x != b.x: n += 1
	if a.y != b.y: n += 1
	if a.z != b.z: n += 1
	return n


## Axis index (0=x,1=y,2=z) of an orthogonal unit offset; -1 if not orthogonal.
static func axis_of(offset: Vector3i) -> int:
	if absi(offset.x) + absi(offset.y) + absi(offset.z) != 1:
		return -1
	if offset.x != 0: return 0
	if offset.y != 0: return 1
	return 2


static func ortho_neighbors(p: Vector3i) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	for d in ORTHO_DIRS:
		var q := p + d
		if in_bounds(q):
			out.append(q)
	return out


## Planar (12) and spatial (8) diagonal unit offsets: the cannon's capture directions.
static func diagonal_dirs() -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	for x in range(-1, 2):
		for y in range(-1, 2):
			for z in range(-1, 2):
				var d := Vector3i(x, y, z)
				if absi(x) + absi(y) + absi(z) >= 2:
					out.append(d)
	return out


## All 27 complete orthogonal three-node lines.
static func all_lines() -> Array:
	var out: Array = []
	for a in range(-1, 2):
		for b in range(-1, 2):
			out.append([Vector3i(-1, a, b), Vector3i(0, a, b), Vector3i(1, a, b)])
			out.append([Vector3i(a, -1, b), Vector3i(a, 0, b), Vector3i(a, 1, b)])
			out.append([Vector3i(a, b, -1), Vector3i(a, b, 0), Vector3i(a, b, 1)])
	return out


static func lines_through(p: Vector3i) -> Array:
	var out: Array = []
	for line in all_lines():
		if line.has(p):
			out.append(line)
	return out


static func fmt(p: Vector3i) -> String:
	return "(%d,%d,%d)" % [p.x, p.y, p.z]
