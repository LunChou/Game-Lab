## Computer opponent (ai/bot.gd): legality, key tactical choices, fairness.
extends "res://tests/test_case.gd"

const Bot = preload("res://ai/bot.gd")


func _fast_config() -> Config:
	var cfg := Config.new()
	cfg.no_progress_normal = 16
	cfg.no_progress_siege = 8
	cfg.no_progress_sudden_death = 8
	return cfg


func _make_bot(level: int, seed_value: int) -> Bot:
	var b := Bot.new(level, seed_value)
	b.time_budget_ms = 40
	b.max_depth = 3
	return b


## Play one full game. bots[pl] is a Bot or null (null = uniformly random).
## Returns the finished game, or null after recording a failure.
func _play(bots: Array, seed_value: int, label: String, cfg: Config = null) -> Game:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var g := Game.new(cfg if cfg != null else _fast_config())
	g.new_game(rng.randi_range(0, 1))
	var steps := 0
	while not g.is_over() and steps < 1500:
		steps += 1
		if g.phase == Game.Phase.APPOINTMENT:
			for pl in 2:
				var gen := -1
				var guard := -1
				if bots[pl] != null:
					var choice: Dictionary = bots[pl].choose(g.clone(pl), pl)
					gen = choice.general
					guard = choice.guard
				else:
					var c := g.appointment_candidates(pl)
					var i := rng.randi_range(0, c.size() - 1)
					gen = c[i]
					guard = c[(i + 1 + rng.randi_range(0, c.size() - 2)) % c.size()]
				if not g.submit_appointment(pl, gen, guard):
					failures.append("%s: appointment rejected: %s" % [label, g.last_error])
					return null
			continue
		var pl := g.current_player
		var a: Dictionary
		if bots[pl] != null:
			a = bots[pl].choose(g.clone(pl), pl)
		else:
			var acts := g.legal_actions()
			a = acts[rng.randi_range(0, acts.size() - 1)]
			if g.phase == Game.Phase.AUCTION and rng.randf() < 0.6:
				a = {"type": "pass"}
		if not g.apply(a):
			failures.append("%s: bot action rejected in phase %d: %s" % [label, g.phase, g.last_error])
			return null
	check(g.is_over(), "%s: game finished" % label)
	return g


func test_every_level_plays_legal_full_games() -> void:
	for level in [Bot.Level.EASY, Bot.Level.NORMAL, Bot.Level.HARD]:
		for i in 3:
			var bot_side := i % 2
			var bots := [null, null]
			bots[bot_side] = _make_bot(level, 100 + i)
			var g := _play(bots, 500 + level * 10 + i, "level %d game %d" % [level, i])
			check(g != null, "level %d game %d completed" % [level, i])
	done()


func test_bot_vs_bot_games_finish() -> void:
	var g := _play([_make_bot(Bot.Level.HARD, 1), _make_bot(Bot.Level.NORMAL, 2)], 77, "hard vs normal")
	check(g != null, "hard vs normal completed")
	done()


func test_every_level_takes_a_throne_win() -> void:
	for level in [Bot.Level.EASY, Bot.Level.NORMAL, Bot.Level.HARD]:
		var g := combat([
			[P0, GENERAL, v(0, 1, 1)], [P0, SOLDIER, v(1, 0, 1)], [P0, SOLDIER, v(1, 1, 0)],
			[P0, SOLDIER, v(-1, -1, -1)],
			[P1, GENERAL, v(-1, 1, -1)], [P1, SOLDIER, v(0, -1, 0)],
		], v(1, 1, 1))
		var a: Dictionary = _make_bot(level, 3).choose(g.clone(P0), P0)
		check(a.get("throne", false), "level %d plays the winning throne move" % level)
	done()


func test_stronger_levels_stop_a_throne_threat() -> void:
	# Blue threatens to take the throne next move; capturing a supporter is the
	# only defence.
	for level in [Bot.Level.NORMAL, Bot.Level.HARD]:
		var g := combat([
			[P0, GENERAL, v(-1, -1, -1)], [P0, SOLDIER, v(1, 0, 0)], [P0, SOLDIER, v(-1, 0, -1)],
			[P1, GENERAL, v(0, 1, 1)], [P1, SOLDIER, v(1, 0, 1)], [P1, SOLDIER, v(1, 1, 0)],
			[P1, GUARD, v(-1, 1, 1)],
		], v(1, 1, 1))
		check(g.can_claim_throne(P1), "setup: blue could win next move")
		var a: Dictionary = _make_bot(level, 4).choose(g.clone(P0), P0)
		var supporters := [g.piece_at(v(1, 0, 1)).id, g.piece_at(v(1, 1, 0)).id]
		check(supporters.has(a.get("capture", -1)), "level %d captures a supporter (chose %s)" % [level, str(a)])
	done()


func test_hard_keeps_its_guard_shielded() -> void:
	# Regression: a pruned move's bound plus random noise once beat the true
	# best move, so HARD walked its General away and lost the Guard.
	var g := combat([
		[P1, GENERAL, v(1, 0, -1)], [P1, GUARD, v(1, -1, -1)],
		[P1, SOLDIER, v(-1, 1, 1)], [P1, SOLDIER, v(-1, 0, 1)],
		[P0, GENERAL, v(-1, -1, 1)], [P0, GUARD, v(-1, -1, 0)],
		[P0, SOLDIER, v(1, 1, -1)], [P0, SOLDIER, v(1, -1, 0)], [P0, SOLDIER, v(0, 1, 1)],
	], v(1, 1, 1), P1)
	var gen_id: int = g.piece_at(v(1, 0, -1)).id
	for s in 5:
		var b := _make_bot(Bot.Level.HARD, 40 + s)
		b.time_budget_ms = 2000
		b.max_depth = 2
		var a: Dictionary = b.choose(g.clone(P1), P1)
		check(a.piece != gen_id or a.to == v(1, 1, -1),
			"seed %d: the General does not step aside and expose the Guard (chose %s)" % [s, str(a)])
	done()


func test_stronger_levels_take_free_material() -> void:
	for level in [Bot.Level.NORMAL, Bot.Level.HARD]:
		var g := combat([
			[P0, GENERAL, v(-1, -1, -1)], [P0, GUARD, v(-1, -1, 0)], [P0, SOLDIER, v(0, 1, 1)],
			[P1, GENERAL, v(1, -1, 1)], [P1, GUARD, v(1, -1, 0)], [P1, SOLDIER, v(1, 1, 1)],
			[P1, SOLDIER, v(-1, 1, -1)],
		], v(1, 1, -1))
		var a: Dictionary = _make_bot(level, 5).choose(g.clone(P0), P0)
		eq(a.get("capture", -1), g.piece_at(v(1, 1, 1)).id, "level %d takes the loose soldier" % level)
	done()


func test_appointment_never_uses_the_opponents_secret() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var g := Game.new()
	g.new_game(0)
	while g.phase == Game.Phase.DEPLOYMENT:
		var acts := g.legal_actions()
		g.apply(acts[rng.randi_range(0, acts.size() - 1)])
	var before: Dictionary = _make_bot(Bot.Level.NORMAL, 6).choose(g.clone(P1), P1)
	var c := g.appointment_candidates(P0)
	check(g.submit_appointment(P0, c[0], c[1]), "red appoints first")
	var hidden = g.clone(P1)
	check(hidden._appointments[P0] == null, "a player's copy hides the other side's appointment")
	var after: Dictionary = _make_bot(Bot.Level.NORMAL, 6).choose(hidden, P1)
	eq(after, before, "blue's choice does not depend on red's secret")
	check(g.submit_appointment(P1, after.general, after.guard), "the bot's appointment is accepted")
	done()


func test_normal_beats_random() -> void:
	var wins := 0
	var games := 6
	for i in games:
		var bots := [null, null]
		var side := i % 2
		bots[side] = _make_bot(Bot.Level.NORMAL, 200 + i)
		var g := _play(bots, 900 + i, "normal vs random %d" % i)
		if g != null and g.winner == side:
			wins += 1
	print("         normal vs random: %d / %d wins" % [wins, games])
	check(wins >= games - 1, "normal wins nearly every game against random play (%d / %d)" % [wins, games])
	done()


# --------------------------------------------------------------------------
# Standard v0.2 candidate rules
# --------------------------------------------------------------------------

func test_every_level_plays_legal_v02_games() -> void:
	for level in [Bot.Level.EASY, Bot.Level.NORMAL, Bot.Level.HARD]:
		var bots := [null, null]
		bots[level % 2] = _make_bot(level, 200 + level)
		var g := _play(bots, 900 + level, "v0.2 level %d" % level, Config.preset("v0.2") as Config)
		check(g != null, "v0.2 level %d game completed" % level)
	done()


func test_every_level_takes_a_v02_throne_win() -> void:
	# The enemy Guard is gone, and the General itself counts as one of the two
	# supporters.
	for level in [Bot.Level.EASY, Bot.Level.NORMAL, Bot.Level.HARD]:
		var g := combat([
			[P0, GENERAL, v(0, 1, 1)], [P0, SOLDIER, v(1, 0, 1)], [P0, SOLDIER, v(-1, -1, -1)],
			[P1, GENERAL, v(1, 1, 0)], [P1, SOLDIER, v(-1, -1, 0)], [P1, SOLDIER, v(-1, 1, -1)],
		], v(1, 1, 1), P0, Game.Stage.NORMAL, Config.preset("v0.2") as Config)
		var a: Dictionary = _make_bot(level, 5).choose(g.clone(P0), P0)
		check(a.get("throne", false), "v0.2 level %d plays the winning throne move" % level)
	done()


func test_stronger_levels_keep_a_local_throne_block() -> void:
	# With the rulebook's local-block switch on (off in every preset), Red's
	# Guard blocks Blue's throne only while it stays next to the throne and
	# protected. Moving the Guard or the General away would let Blue win.
	var cfg := Config.preset("v0.2") as Config
	cfg.guard_blocks_only_adjacent_protected = true
	for level in [Bot.Level.NORMAL, Bot.Level.HARD]:
		var g := combat([
			[P0, GUARD, v(1, 1, 0)], [P0, GENERAL, v(1, 0, 0)],
			[P0, SOLDIER, v(-1, -1, -1)], [P0, SOLDIER, v(-1, 1, -1)],
			[P1, GENERAL, v(0, 1, 1)], [P1, SOLDIER, v(-1, 0, 1)], [P1, SOLDIER, v(1, 0, 1)],
			[P1, GUARD, v(-1, -1, 1)], [P1, SOLDIER, v(0, 0, 1)],
		], v(1, 1, 1), P0, Game.Stage.NORMAL, cfg)
		check(g.throne_blocked(P1), "setup: Red's Guard blocks")
		check(g.throne_support(P1) >= g.support_needed(), "setup: Blue has the support it needs")
		for s in 3:
			var a: Dictionary = _make_bot(level, 60 + s).choose(g.clone(P0), P0)
			var c := g.clone()
			c.apply_trusted(a)
			check(not c.basic_combat_actions(P1).any(func(x): return x.throne),
				"v0.2 level %d seed %d keeps Blue off the throne (chose %s)" % [level, s, str(a)])
	done()



# --------------------------------------------------------------------------
# Standard v3.0 candidate rules
# --------------------------------------------------------------------------

func _v30(awaken: bool) -> Config:
	var c := Config.preset("v3.0") as Config
	c.sovereign_awakening = awaken
	return c


func test_every_level_plays_legal_v30_games() -> void:
	for level in [Bot.Level.EASY, Bot.Level.NORMAL, Bot.Level.HARD]:
		for awaken in [false, true]:
			var bots := [null, null]
			bots[level % 2] = _make_bot(level, 300 + level)
			var label := "v3.0 level %d awakening %s" % [level, awaken]
			var g := _play(bots, 950 + level * 2 + int(awaken), label, _v30(awaken))
			check(g != null, label + " completed")
	done()


func test_stronger_levels_use_a_defensive_capture() -> void:
	# Blue's Guard just stepped between two Red soldiers; taking it is free.
	for level in [Bot.Level.NORMAL, Bot.Level.HARD]:
		var g := combat([
			[P0, GENERAL, v(-1, -1, -1)], [P0, SOLDIER, v(-1, 0, 0)], [P0, SOLDIER, v(1, 0, 0)],
			[P0, SOLDIER, v(-1, 1, -1)],
			[P1, GENERAL, v(0, 1, 0)], [P1, GUARD, v(0, 0, 1)], [P1, CANNON, v(1, -1, 1)],
			[P1, SOLDIER, v(1, 1, -1)],
		], v(-1, -1, 1), P1, Game.Stage.NORMAL, _v30(false))
		play(g, v(0, 0, 1), v(0, 0, 0))
		var a: Dictionary = _make_bot(level, 7).choose(g.clone(P0), P0)
		check(a.get("defensive", false), "level %d takes the intruding Guard (chose %s)" % [level, str(a)])
	done()


func test_stronger_levels_use_an_awakened_capture() -> void:
	# Red's awakened General can take Blue's cannon on a space diagonal.
	for level in [Bot.Level.NORMAL, Bot.Level.HARD]:
		var g := combat([
			[P0, GENERAL, v(0, -1, 0)], [P0, SOLDIER, v(1, 1, 1)], [P0, SOLDIER, v(1, -1, 1)],
			[P1, GENERAL, v(1, 0, 0)], [P1, CANNON, v(-1, 0, -1)], [P1, GUARD, v(1, 1, -1)],
			[P1, SOLDIER, v(-1, -1, 1)],
		], v(-1, 1, 1), P0, Game.Stage.NORMAL, _v30(true))
		g.awakened = [true, false]
		g._resolve_tiebreak()
		var a: Dictionary = _make_bot(level, 8).choose(g.clone(P0), P0)
		var cannon_id: int = g.piece_at(v(-1, 0, -1)).id
		var guard_id: int = g.piece_at(v(1, 1, -1)).id
		check(a.get("capture", -1) in [cannon_id, guard_id],
			"level %d takes material with the General (chose %s)" % [level, str(a)])
	done()
