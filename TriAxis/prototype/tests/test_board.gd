## §2 board geometry.
extends "res://tests/test_case.gd"


func test_node_counts_by_type() -> void:
	var counts := {3: 0, 4: 0, 5: 0, 6: 0}
	for p in Board.all_nodes():
		counts[Board.ortho_neighbors(p).size()] += 1
	eq(Board.all_nodes().size(), 27, "27 nodes")
	eq(counts[3], 8, "8 corners with 3 neighbours")
	eq(counts[4], 12, "12 edge centres with 4 neighbours")
	eq(counts[5], 6, "6 face centres with 5 neighbours")
	eq(counts[6], 1, "1 centre with 6 neighbours")
	eq(Board.corners().size(), 8, "8 corners")
	done()


func test_lines() -> void:
	var lines := Board.all_lines()
	eq(lines.size(), 27, "27 orthogonal lines")
	var through_center := 0
	for line in lines:
		if line.has(Board.CENTER):
			through_center += 1
	eq(through_center, 3, "3 lines through the centre, leaving 24 for deployment")
	done()


func test_directions() -> void:
	eq(Board.ORTHO_DIRS.size(), 6, "6 orthogonal directions")
	var planar := 0
	var spatial := 0
	for d in Board.diagonal_dirs():
		var n := absi(d.x) + absi(d.y) + absi(d.z)
		if n == 2: planar += 1
		if n == 3: spatial += 1
	eq(planar, 12, "12 planar diagonals")
	eq(spatial, 8, "8 spatial diagonals")
	eq(Board.manhattan(v(-1, -1, -1), v(1, 1, 1)), 6, "manhattan corner to corner")
	check(not Board.in_bounds(v(2, 0, 0)), "out of bounds rejected")
	done()
