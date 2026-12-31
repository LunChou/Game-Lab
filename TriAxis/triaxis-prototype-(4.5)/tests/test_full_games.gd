## Random full games through every phase: no crashes, invariants hold, games end.
extends "res://tests/test_case.gd"


func _check_invariants(g: Game, label: String) -> void:
	var seen := {}
	for id in g.pieces:
		var pc: Dictionary = g.pieces[id]
		check(Board.in_bounds(pc.pos), label + ": piece in bounds")
		check(not seen.has(pc.pos), label + ": one piece per node")
		seen[pc.pos] = true
		check(g.occupant.get(pc.pos, -1) == id, label + ": occupancy map consistent")
	eq(g.occupant.size(), g.pieces.size(), label + ": no stale occupancy")
	if g.phase == Game.Phase.COMBAT:
		check(g.piece_at(g.throne).is_empty(), label + ": nobody sits on the throne")
		for pl in 2:
			check(not g.find_piece(pl, GENERAL).is_empty(), label + ": General never removed")


func test_random_full_games() -> void:
	var rng := RandomNumberGenerator.new()
	var cfg := Config.new()
	cfg.no_progress_normal = 12
	cfg.no_progress_siege = 6
	cfg.no_progress_sudden_death = 6
	var outcomes := {}
	for game_i in 150:
		rng.seed = 1000 + game_i
		var g := Game.new(cfg)
		g.new_game(rng.randi_range(0, 1))
		var steps := 0
		while not g.is_over() and steps < 2000:
			steps += 1
			if g.phase == Game.Phase.APPOINTMENT:
				for pl in 2:
					var c := g.appointment_candidates(pl)
					var i := rng.randi_range(0, c.size() - 1)
					var j := (i + 1 + rng.randi_range(0, c.size() - 2)) % c.size()
					check(g.submit_appointment(pl, c[i], c[j]), "game %d: appointment accepted" % game_i)
				continue
			var acts := g.legal_actions()
			if acts.is_empty():
				failures.append("game %d: no actions in phase %d while not over" % [game_i, g.phase])
				break
			# Bid rarely so both throne types appear.
			var a: Dictionary = acts[rng.randi_range(0, acts.size() - 1)]
			if g.phase == Game.Phase.AUCTION and rng.randf() < 0.6:
				a = {"type": "pass"}
			if not g.apply(a):
				failures.append("game %d: legal action rejected: %s" % [game_i, g.last_error])
				break
			_check_invariants(g, "game %d" % game_i)
		check(g.is_over(), "game %d finished (steps %d)" % [game_i, steps])
		outcomes[g.result] = outcomes.get(g.result, 0) + 1
	check(outcomes.size() >= 2, "more than one kind of result occurs: %s" % str(outcomes))
	done()
