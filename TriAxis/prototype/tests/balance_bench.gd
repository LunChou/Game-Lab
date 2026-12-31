## AI-vs-AI comparison of rules presets (rulebook v0.2 §15.3).
##   godot --headless --path TriAxis/prototype --script res://tests/balance_bench.gd -- [games] [level]
## games: games per preset (default 40). level: 0 Easy, 1 Normal (default), 2 Hard.
## Seeds are fixed and sides alternate, so both presets play the same openings
## setup and the results can be repeated. Games cut off by the step cap are
## reported as truncated, never as draws.
extends SceneTree

const Game = preload("res://rules/game.gd")
const Config = preload("res://rules/config.gd")
const Bot = preload("res://ai/bot.gd")

const STEP_CAP := 3000


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var games := int(args[0]) if args.size() > 0 else 40
	var level := int(args[1]) if args.size() > 1 else Bot.Level.NORMAL
	print("Triaxis balance bench: %d games per preset, both sides %s" % [games, Bot.LEVEL_NAMES[level]])
	for version in ["v0.1", "v0.2"]:
		_run(version, games, level)
	quit(0)


func _run(version: String, games: int, level: int) -> void:
	var results := {}
	var moves: Array = []
	var longest_quiet: Array = []
	var first_mover_wins := 0
	var decided := 0
	var reached_final := 0
	var encircle_180 := 0
	var encircle_total := 0
	var centre_thrones := 0
	var truncated := 0
	var t0 := Time.get_ticks_msec()
	for i in games:
		var g := Game.new(Config.preset(version))
		var bots := [Bot.new(level, 1000 + i * 2), Bot.new(level, 1001 + i * 2)]
		for b in bots:
			b.time_budget_ms = 300
		g.new_game(i % 2)
		var steps := 0
		var quiet := 0
		var max_quiet := 0
		var saw_final := false
		while not g.is_over() and steps < STEP_CAP:
			steps += 1
			if g.phase == Game.Phase.APPOINTMENT:
				for pl in 2:
					var c: Dictionary = bots[pl].choose(g.clone(pl), pl)
					g.submit_appointment(pl, c.general, c.guard)
				continue
			var pl := g.current_player
			var a: Dictionary = bots[pl].choose(g.clone(pl), pl)
			if not g.apply(a):
				push_error("%s game %d: illegal bot action %s" % [version, i, str(a)])
				break
			if g.phase == Game.Phase.COMBAT or g.phase == Game.Phase.GAME_OVER:
				if a.get("type") == "move":
					var removed: bool = a.capture != -1 or a.encircle != -1
					quiet = 0 if removed else quiet + 1
					max_quiet = maxi(max_quiet, quiet)
				if g.stage == Game.Stage.SUDDEN_DEATH:
					saw_final = true
		if not g.is_over():
			truncated += 1
			continue
		var key: String = Game.RESULT_NAMES[g.result]
		results[key] = results.get(key, 0) + 1
		moves.append(g.move_no)
		longest_quiet.append(max_quiet)
		if saw_final:
			reached_final += 1
		if g.throne == Vector3i.ZERO:
			centre_thrones += 1
		if g.winner != -1:
			decided += 1
			if g.winner == g.combat_first:
				first_mover_wins += 1
		for r in g.records:
			if r.encircle != "":
				encircle_total += 1
				if r.encircle.contains("180"):
					encircle_180 += 1
	moves.sort()
	var n := moves.size()
	print("")
	print("== %s (%s) — %d finished, %d truncated, %.1f s" % [
		Config.VERSION_NAMES[version], version, n, truncated, (Time.get_ticks_msec() - t0) / 1000.0])
	for k in ["主權勝利", "殲滅勝利", "封鎖勝利", "和局"]:
		print("  %s %d (%d%%)" % [k, results.get(k, 0), roundi(100.0 * results.get(k, 0) / maxi(n, 1))])
	if n > 0:
		print("  combat moves: mean %.1f, median %d, max %d" % [_mean(moves), moves[n / 2], moves[-1]])
		print("  longest run without a removal: mean %.1f" % _mean(longest_quiet))
		print("  reached Sudden Death: %d (%d%%)" % [reached_final, roundi(100.0 * reached_final / n)])
		print("  centre throne games: %d" % centre_thrones)
		print("  encirclements: %d, of which with a 180° pair: %d" % [encircle_total, encircle_180])
		print("  first mover in combat won %d of %d decided games" % [first_mover_wins, decided])


func _mean(a: Array) -> float:
	var s := 0.0
	for x in a:
		s += x
	return s / maxf(a.size(), 1.0)
