## §5 Appointment and §6 Sacrifice auction.
extends "res://tests/test_case.gd"


func _appointment_game() -> Game:
	var g := Game.new()
	g.setup_position(Game.Phase.APPOINTMENT, [
		[P0, CANNON, v(1, 0, -1)], [P0, SOLDIER, v(0, -1, -1)], [P0, SOLDIER, v(-1, 0, -1)], [P0, SOLDIER, v(0, 1, -1)],
		[P1, CANNON, v(-1, 0, 1)], [P1, SOLDIER, v(0, 1, 1)], [P1, SOLDIER, v(1, 0, 1)],
	])
	return g


## Both sides on edge nodes, all corners empty. Each side: G, Gd, C, S, S.
func _auction_spec() -> Array:
	return [
		[P0, GENERAL, v(0, -1, -1)], [P0, GUARD, v(-1, 0, -1)], [P0, CANNON, v(1, 0, -1)],
		[P0, SOLDIER, v(0, 1, -1)], [P0, SOLDIER, v(-1, -1, 0)],
		[P1, GENERAL, v(0, 1, 1)], [P1, GUARD, v(1, 0, 1)], [P1, CANNON, v(-1, 0, 1)],
		[P1, SOLDIER, v(0, -1, 1)], [P1, SOLDIER, v(1, 1, 0)],
	]


func _auction(spec: Array, deploy_first: int = P0) -> Game:
	var g := Game.new()
	g.setup_position(Game.Phase.AUCTION, spec, {"deploy_first": deploy_first})
	return g


func _bids(g: Game) -> Array:
	var out: Array = []
	for a in g.legal_actions():
		if a.type == "bid":
			out.append(a.amount)
	return out


func _id(g: Game, p: Vector3i) -> int:
	return g.piece_at(p).id


func test_appointment_is_secret_then_simultaneous() -> void:
	var g := _appointment_game()
	check(g.submit_appointment(P0, _id(g, v(0, -1, -1)), _id(g, v(-1, 0, -1))), "P1 appoints")
	eq(type_at(g, v(0, -1, -1)), SOLDIER, "nothing revealed after one submission")
	eq(g.phase, Game.Phase.APPOINTMENT, "still appointing")
	check(not g.submit_appointment(P0, _id(g, v(0, 1, -1)), _id(g, v(-1, 0, -1))), "cannot change a submitted choice")
	check(g.submit_appointment(P1, _id(g, v(0, 1, 1)), _id(g, v(1, 0, 1))), "P2 appoints")
	eq(type_at(g, v(0, -1, -1)), GENERAL, "P1 General revealed in place")
	eq(type_at(g, v(-1, 0, -1)), GUARD, "P1 Guard revealed in place")
	eq(type_at(g, v(0, 1, 1)), GENERAL, "P2 General revealed in place")
	eq(type_at(g, v(1, 0, 1)), GUARD, "P2 Guard revealed in place")
	eq(g.pieces.size(), 7, "piece count unchanged")
	eq(g.phase, Game.Phase.AUCTION, "auction follows")
	eq(g.current_player, g.deploy_first, "first deployer bids first")
	done()


func test_appointment_rejects_invalid_choices() -> void:
	var g := _appointment_game()
	var s := _id(g, v(0, -1, -1))
	check(not g.submit_appointment(P0, s, s), "same soldier twice")
	check(not g.submit_appointment(P0, s, _id(g, v(0, 1, 1))), "enemy soldier")
	check(not g.submit_appointment(P0, s, _id(g, v(1, 0, -1))), "cannon cannot be appointed")
	check(not g.has_submitted_appointment(P0), "nothing recorded")
	done()


func test_bid_must_exceed_and_be_exactly_payable() -> void:
	var g := _auction([
		[P0, GENERAL, v(0, -1, -1)], [P0, GUARD, v(-1, 0, -1)], [P0, CANNON, v(1, 0, -1)],
		[P1, GENERAL, v(0, 1, 1)], [P1, GUARD, v(1, 0, 1)], [P1, SOLDIER, v(0, -1, 1)],
	])
	eq(_bids(g), [2, 3, 5], "guard 3 + cannon 2 can pay exactly 2, 3 or 5")
	check(not g.apply({"type": "bid", "amount": 1}), "1 is not payable")
	check(not g.apply({"type": "bid", "amount": 4}), "4 is not payable")
	check(g.apply({"type": "bid", "amount": 3}), "3 is payable")
	eq(_bids(g), [4], "P2 (guard 3 + soldier 1) must outbid 3: only 4")
	done()


func test_pass_then_bid_then_respond() -> void:
	var g := _auction(_auction_spec())
	check(g.apply({"type": "pass"}), "P1 passes first")
	eq(g.phase, Game.Phase.AUCTION, "auction continues")
	check(g.apply({"type": "bid", "amount": 2}), "P2 bids after the pass")
	check(g.apply({"type": "bid", "amount": 5}), "P1 may still respond, jumping the price")
	check(not g.apply({"type": "bid", "amount": 5}), "equal bid refused")
	check(g.apply({"type": "pass"}), "P2 passes")
	eq(g.phase, Game.Phase.PAYMENT, "payment follows")
	eq(g.auction_winner, P0, "P1 won")
	eq(g.high_bid, 5, "at 5")
	done()


func test_double_pass_uses_centre_throne() -> void:
	var g := _auction(_auction_spec(), P1)
	g.apply({"type": "pass"})
	g.apply({"type": "pass"})
	eq(g.phase, Game.Phase.COMBAT, "combat starts")
	eq(g.throne, Board.CENTER, "centre is the throne")
	eq(g.current_player, P0, "the later deployer moves first")
	eq(g.pieces.size(), 10, "nobody sacrifices")
	done()


func test_payment_must_be_exact_and_exclude_general() -> void:
	var g := _auction(_auction_spec())
	g.apply({"type": "bid", "amount": 3})
	g.apply({"type": "pass"})
	var gen := _id(g, v(0, -1, -1))
	var cannon := _id(g, v(1, 0, -1))
	var soldier := _id(g, v(0, 1, -1))
	check(not g.apply({"type": "pay", "pieces": [gen, soldier, soldier]}), "General cannot be sacrificed")
	check(not g.apply({"type": "pay", "pieces": [soldier]}), "underpayment refused")
	check(not g.apply({"type": "pay", "pieces": [cannon, soldier, _id(g, v(-1, -1, 0))]}), "overpayment refused")
	check(not g.apply({"type": "pay", "pieces": [_id(g, v(1, 0, 1))]}), "cannot pay with enemy pieces")
	check(g.apply({"type": "pay", "pieces": [cannon, soldier]}), "cannon + soldier = 3")
	eq(g.pieces_of(P0).size(), 3, "winner lost two pieces")
	eq(g.pieces_of(P1).size(), 5, "loser pays nothing")
	eq(g.phase, Game.Phase.THRONE_SELECT, "throne selection follows")
	eq(g.current_player, P0, "the winner chooses the throne")
	done()


func test_sacrificed_guard_and_turn_order() -> void:
	var g := _auction(_auction_spec())
	g.apply({"type": "bid", "amount": 3})
	g.apply({"type": "pass"})
	check(g.apply({"type": "pay", "pieces": [_id(g, v(-1, 0, -1))]}), "pay with the guard")
	check(g.find_piece(P0, GUARD).is_empty(), "guard gone")
	eq(g.legal_actions().size(), 8, "all eight corners are empty and selectable")
	check(not g.apply({"type": "throne", "pos": v(0, 0, 0)}), "centre is not a corner")
	check(g.apply({"type": "throne", "pos": v(1, 1, 1)}), "corner throne")
	eq(g.phase, Game.Phase.COMBAT, "combat starts")
	eq(g.current_player, P1, "auction loser moves first")
	done()


func test_freed_corner_can_be_throne() -> void:
	var spec := _auction_spec()
	spec.append([P0, SOLDIER, v(-1, -1, -1)])
	var g := _auction(spec)
	g.apply({"type": "bid", "amount": 1})
	g.apply({"type": "pass"})
	var thrones_before := 7
	check(g.apply({"type": "pay", "pieces": [_id(g, v(-1, -1, -1))]}), "sacrifice the corner soldier")
	eq(g.legal_actions().size(), thrones_before + 1, "the freed corner is selectable")
	check(g.apply({"type": "throne", "pos": v(-1, -1, -1)}), "choose the freed corner")
	done()


func test_paying_down_to_general_loses() -> void:
	var g := _auction([
		[P0, GENERAL, v(0, -1, -1)], [P0, GUARD, v(-1, 0, -1)],
		[P1, GENERAL, v(0, 1, 1)], [P1, GUARD, v(1, 0, 1)], [P1, SOLDIER, v(0, -1, 1)],
	])
	g.apply({"type": "bid", "amount": 3})
	g.apply({"type": "pass"})
	g.apply({"type": "pay", "pieces": [_id(g, v(-1, 0, -1))]})
	check(g.is_over(), "game over")
	eq(g.winner, P1, "opponent wins")
	eq(g.result, Game.Result.ELIMINATION, "by elimination")
	done()


func test_auction_can_trigger_general_guard_endgame() -> void:
	var g := _auction([
		[P0, GENERAL, v(0, -1, -1)], [P0, GUARD, v(-1, 0, -1)], [P0, SOLDIER, v(1, 0, -1)],
		[P1, GENERAL, v(0, 1, 1)], [P1, GUARD, v(1, 0, 1)],
	])
	g.apply({"type": "bid", "amount": 1})
	g.apply({"type": "pass"})
	g.apply({"type": "pay", "pieces": [_id(g, v(1, 0, -1))]})
	g.apply({"type": "throne", "pos": v(1, 1, 1)})
	eq(g.phase, Game.Phase.COMBAT, "combat")
	check(g.endgame_triggered, "endgame triggered after settlement")
	eq(g.stage, Game.Stage.SUDDEN_DEATH, "straight to Sudden Death")
	check(not g.is_protected(g.find_piece(P1, GUARD)), "guard unprotected at distance 2")
	done()
