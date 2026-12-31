## §7 Combat movement and attacks, §8 protection, §9 encirclement.
## Unless stated, the throne is the corner (1,1,1), so the centre is ordinary.
extends "res://tests/test_case.gd"

const CORNER_THRONE := Vector3i(1, 1, 1)


func test_orthogonal_moves_only() -> void:
	var g := combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, SOLDIER, v(0, 0, 0)],
		[P1, GENERAL, v(1, -1, -1)],
	], CORNER_THRONE)
	var dests := {}
	for a in basic_moves(g, v(0, 0, 0)):
		dests[a.to] = true
	eq(dests.size(), 6, "soldier in the centre reaches all 6 face centres")
	for d in dests:
		eq(Board.manhattan(d, v(0, 0, 0)), 1, "every move is one orthogonal step")
	done()


func test_cannon_captures_diagonally_only() -> void:
	var g := combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, CANNON, v(0, 0, 0)],
		[P1, GENERAL, v(-1, 1, -1)],
		[P1, SOLDIER, v(1, 0, 0)],      # orthogonal
		[P1, SOLDIER, v(1, 1, 0)],      # planar diagonal
		[P1, SOLDIER, v(1, -1, 1)],     # spatial diagonal
	], CORNER_THRONE)
	check(not can_move(g, v(0, 0, 0), v(1, 0, 0)), "no orthogonal capture")
	check(can_move(g, v(0, 0, 0), v(1, 1, 0)), "planar diagonal capture")
	check(can_move(g, v(0, 0, 0), v(1, -1, 1)), "spatial diagonal capture")
	check(not can_move(g, v(0, 0, 0), v(-1, -1, 0)), "no diagonal move to an empty node")
	check(can_move(g, v(0, 0, 0), v(0, 0, 1)), "orthogonal move to an empty node")
	play(g, v(0, 0, 0), v(1, -1, 1))
	eq(type_at(g, v(1, -1, 1)), CANNON, "cannon lands on the captured node")
	check(g.piece_at(v(0, 0, 0)).is_empty(), "origin vacated")
	done()


func test_cannot_capture_own_pieces_or_generals() -> void:
	var g := combat([
		[P0, GENERAL, v(-1, -1, 0)], [P0, SOLDIER, v(0, 0, 0)], [P0, SOLDIER, v(1, 0, 0)],
		[P0, CANNON, v(0, 1, 1)],
		[P1, GENERAL, v(-1, 0, 0)],
	], CORNER_THRONE)
	check(not can_move(g, v(0, 0, 0), v(1, 0, 0)), "no capturing own piece")
	check(not can_move(g, v(0, 0, 0), v(-1, 0, 0)), "soldier cannot take a General")
	check(not can_move(g, v(-1, -1, 0), v(-1, 0, 0)), "General cannot take a General")
	check(not can_move(g, v(0, 1, 1), v(-1, 0, 0)), "cannon cannot take a General")
	check(not can_move(g, v(0, 1, 1), CORNER_THRONE), "cannon cannot enter the throne")
	done()


func test_soldier_takes_soldiers_only() -> void:
	var g := combat([
		[P0, GENERAL, v(1, -1, -1)], [P0, SOLDIER, v(0, 0, 0)],
		[P1, GENERAL, v(-1, -1, -1)],
		[P1, SOLDIER, v(1, 0, 0)], [P1, CANNON, v(0, 1, 0)], [P1, GUARD, v(0, 0, 1)],
	], CORNER_THRONE)
	check(not g.is_protected(g.piece_at(v(0, 0, 1))), "guard is unprotected (distance 4)")
	check(can_move(g, v(0, 0, 0), v(1, 0, 0)), "soldier takes soldier")
	check(not can_move(g, v(0, 0, 0), v(0, 1, 0)), "single soldier cannot take a cannon")
	check(not can_move(g, v(0, 0, 0), v(0, 0, 1)), "single soldier cannot take a guard")
	done()


func test_protection_distance() -> void:
	for c in [[v(1, 0, 0), true], [v(1, 1, 0), true], [v(1, 1, -1), false]]:
		var g := combat([
			[P0, GENERAL, v(-1, 0, 0)], [P0, GUARD, v(0, -1, 0)], [P0, CANNON, v(-1, -1, -1)],
			[P1, GUARD, v(0, 0, 0)], [P1, GENERAL, c[0]],
		], CORNER_THRONE)
		var prot: bool = c[1]
		var label := "General at distance %d" % Board.manhattan(c[0], Board.CENTER)
		eq(g.is_protected(g.piece_at(Board.CENTER)), prot, label + ": protection")
		eq(can_move(g, v(-1, 0, 0), Board.CENTER), not prot, label + ": General attack")
		eq(can_move(g, v(0, -1, 0), Board.CENTER), not prot, label + ": Guard attack")
		eq(can_move(g, v(-1, -1, -1), Board.CENTER), not prot, label + ": cannon attack")
	done()


func test_protection_ignores_blocking_pieces() -> void:
	var g := combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, SOLDIER, v(1, 0, 0)], [P0, SOLDIER, v(0, 1, 0)],
		[P1, GUARD, v(0, 0, 0)], [P1, GENERAL, v(1, 1, 0)],
	], CORNER_THRONE)
	check(g.is_protected(g.piece_at(Board.CENTER)), "still protected with both paths blocked")
	done()


func test_encirclement_removes_protected_guard() -> void:
	var g := combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, SOLDIER, v(0, 1, 0)], [P0, SOLDIER, v(-1, 0, 1)],
		[P1, GUARD, v(0, 0, 0)], [P1, GENERAL, v(1, 0, 0)],
	], CORNER_THRONE)
	check(g.is_protected(g.piece_at(Board.CENTER)), "guard protected at distance 1")
	var opts := moves(g, v(-1, 0, 1), v(-1, 0, 0))
	eq(opts.size(), 1, "one action for that move")
	eq(opts[0].encircle, g.piece_at(Board.CENTER).id, "it encircles the guard (mandatory)")
	g.apply(opts[0])
	check(g.piece_at(Board.CENTER).is_empty(), "guard removed; node left empty")
	eq(type_at(g, v(-1, 0, 0)), SOLDIER, "moving soldier stays where it moved")
	eq(type_at(g, v(0, 1, 0)), SOLDIER, "partner soldier unchanged")
	done()


func test_encirclement_at_180_degrees_fails() -> void:
	var g := combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, SOLDIER, v(0, 1, 0)], [P0, SOLDIER, v(0, -1, 1)],
		[P1, GUARD, v(0, 0, 0)], [P1, GENERAL, v(1, 0, 0)],
	], CORNER_THRONE)
	var opts := moves(g, v(0, -1, 1), v(0, -1, 0))
	eq(opts.size(), 1, "one action")
	eq(opts[0].encircle, -1, "opposite sides are not an encirclement")
	done()


func test_encirclement_cannon_vertical_partner() -> void:
	# Partner above the cannon (z axis), mover arrives from the side (x axis).
	var g := combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, SOLDIER, v(0, 0, 1)], [P0, SOLDIER, v(1, -1, 0)],
		[P1, CANNON, v(0, 0, 0)], [P1, GENERAL, v(-1, 1, 1)],
	], CORNER_THRONE)
	var opts := moves(g, v(1, -1, 0), v(1, 0, 0))
	eq(opts.size(), 1, "one action")
	eq(opts[0].encircle, g.piece_at(Board.CENTER).id, "cannon encircled across layers")
	g.apply(opts[0])
	check(g.piece_at(Board.CENTER).is_empty(), "cannon removed")
	done()


func test_existing_encirclement_does_not_kill() -> void:
	var g := combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, SOLDIER, v(0, 1, 0)], [P0, SOLDIER, v(1, 0, 0)],
		[P0, SOLDIER, v(-1, -1, 1)],
		[P1, GUARD, v(0, 0, 0)], [P1, GENERAL, v(1, 1, 0)],
	], CORNER_THRONE)
	eq(type_at(g, Board.CENTER), GUARD, "pre-existing encirclement at combat start kills nothing")
	play(g, v(-1, -1, 1), v(-1, -1, 0))
	eq(type_at(g, Board.CENTER), GUARD, "an unrelated move does not trigger it either")
	done()


func test_multiple_encirclements_remove_one() -> void:
	var g := combat([
		[P0, GENERAL, v(-1, -1, 1)], [P0, SOLDIER, v(0, -1, -1)],
		[P0, SOLDIER, v(1, 1, -1)], [P0, SOLDIER, v(-1, 1, -1)],
		[P1, GUARD, v(1, 0, -1)], [P1, CANNON, v(-1, 0, -1)], [P1, GENERAL, v(1, -1, 1)],
	], CORNER_THRONE)
	var opts := moves(g, v(0, -1, -1), v(0, 0, -1))
	eq(opts.size(), 2, "one option per encircled target")
	play(g, v(0, -1, -1), v(0, 0, -1), v(1, 0, -1))
	check(g.piece_at(v(1, 0, -1)).is_empty(), "chosen guard removed")
	eq(type_at(g, v(-1, 0, -1)), CANNON, "the other target survives")
	done()


func test_capture_does_not_chain_into_encirclement() -> void:
	var g := combat([
		[P0, GENERAL, v(-1, -1, 1)], [P0, SOLDIER, v(0, -1, -1)], [P0, SOLDIER, v(1, 1, -1)],
		[P1, SOLDIER, v(0, 0, -1)], [P1, GUARD, v(1, 0, -1)], [P1, GENERAL, v(-1, 1, 1)],
	], CORNER_THRONE)
	var opts := moves(g, v(0, -1, -1), v(0, 0, -1))
	eq(opts.size(), 1, "one capture action")
	eq(opts[0].encircle, -1, "no extra removal after a normal capture")
	g.apply(opts[0])
	eq(type_at(g, v(1, 0, -1)), GUARD, "guard survives")
	play(g, v(-1, 1, 1), v(-1, 1, 0))
	eq(type_at(g, v(1, 0, -1)), GUARD, "and is not removed on a later turn")
	done()


func test_guard_and_cannon_cannot_enter_encircled_node() -> void:
	var g := combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, SOLDIER, v(1, 0, 0)], [P0, SOLDIER, v(0, 1, 0)],
		[P1, GUARD, v(0, 0, 1)], [P1, CANNON, v(-1, 0, 0)], [P1, GENERAL, v(0, -1, 0)],
		[P1, SOLDIER, v(0, 0, -1)],
	], CORNER_THRONE, P1)
	check(not can_move(g, v(0, 0, 1), Board.CENTER), "guard may not step into an encircled node")
	check(not can_move(g, v(-1, 0, 0), Board.CENTER), "cannon may not step into an encircled node")
	check(can_move(g, v(0, -1, 0), Board.CENTER), "the General may")
	check(can_move(g, v(0, 0, -1), Board.CENTER), "a soldier may")
	done()


func test_capture_landing_inside_encirclement_forbidden() -> void:
	var spec := [
		[P0, GENERAL, v(-1, -1, -1)], [P0, SOLDIER, v(0, 1, 0)],
		[P0, SOLDIER, v(1, 1, 0)], [P0, SOLDIER, v(0, 1, 1)],
		[P1, GUARD, v(-1, 1, 0)], [P1, CANNON, v(-1, 1, 1)], [P1, GENERAL, v(1, -1, 1)],
	]
	var g := combat(spec, v(1, -1, -1), P1)
	check(not can_move(g, v(-1, 1, 0), v(0, 1, 0)), "guard capture would land encircled")
	check(not can_move(g, v(-1, 1, 1), v(0, 1, 0)), "cannon capture would land encircled")
	spec.remove_at(3)  # drop the z-axis encircler
	g = combat(spec, v(1, -1, -1), P1)
	check(can_move(g, v(-1, 1, 0), v(0, 1, 0)), "guard capture fine without the encirclement")
	check(can_move(g, v(-1, 1, 1), v(0, 1, 0)), "cannon capture fine without the encirclement")
	done()


func test_throne_entry() -> void:
	var g := combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, SOLDIER, v(0, 1, 1)], [P0, SOLDIER, v(0, 0, 1)],
		[P1, GENERAL, v(1, -1, -1)], [P1, SOLDIER, v(1, -1, 1)],
	], CORNER_THRONE)
	check(not can_move(g, v(0, 1, 1), CORNER_THRONE), "soldier cannot enter the corner throne")
	check(can_move(g, v(0, 0, 1), Board.CENTER), "centre is ordinary with a corner throne")
	g = combat([
		[P0, GENERAL, v(1, 0, 0)], [P0, SOLDIER, v(0, 0, 1)],
		[P1, GENERAL, v(1, -1, -1)], [P1, SOLDIER, v(1, -1, 1)],
	], Board.CENTER)
	check(not can_move(g, v(0, 0, 1), Board.CENTER), "soldier cannot enter the centre throne")
	check(not can_move(g, v(1, 0, 0), Board.CENTER), "General cannot enter without a win")
	done()


func test_protection_decays_by_stage() -> void:
	var spec := [
		[P0, GENERAL, v(-1, 0, 0)], [P0, SOLDIER, v(-1, -1, -1)],
		[P1, GUARD, v(0, 0, 0)], [P1, GENERAL, v(1, 1, 0)], [P1, SOLDIER, v(1, 1, -1)],
	]
	var g := combat(spec, CORNER_THRONE, P0, Game.Stage.SIEGE)
	check(not g.is_protected(g.piece_at(Board.CENTER)), "Siege: distance 2 unprotected")
	check(can_move(g, v(-1, 0, 0), Board.CENTER), "Siege: General may take it")
	spec[3] = [P1, GENERAL, v(1, 0, 0)]
	g = combat(spec, CORNER_THRONE, P0, Game.Stage.SIEGE)
	check(g.is_protected(g.piece_at(Board.CENTER)), "Siege: distance 1 protected")
	g = combat(spec, CORNER_THRONE, P0, Game.Stage.SUDDEN_DEATH)
	check(not g.is_protected(g.piece_at(Board.CENTER)), "Sudden Death: no protection")
	done()
