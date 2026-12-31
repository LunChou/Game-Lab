## AI-vs-AI comparison of rule sets (rulebook v0.2 §15.3, v3.0 §14).
##   godot --headless --path TriAxis/prototype --script res://tests/balance_bench.gd -- [games] [level] [groups]
## games: games per group (default 40). level: 0 Easy, 1 Normal (default), 2 Hard.
## groups: comma list from v0.1,A,B,C,D (default A,B,C,D):
##   v0.1  rulebook v0.1 baseline
##   A     v0.2 (C6)                 defensive OFF, awakening OFF
##   B     v3.0 Standard             defensive ON,  awakening OFF
##   C     v3.0 + Awakening          defensive ON,  awakening ON
##   D     awakening only            defensive OFF, awakening ON
## Seeds are fixed and sides alternate, so every group starts from the same
## seeds. Games cut off by the step cap are reported as truncated, not draws.
extends SceneTree

const Game = preload("res://rules/game.gd")
const Config = preload("res://rules/config.gd")
const Board = preload("res://rules/board.gd")
const Bot = preload("res://ai/bot.gd")

const STEP_CAP := 3000
const GUARD_REASONS := ["吃子", "主動夾殺", "防禦夾殺"]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var games := int(args[0]) if args.size() > 0 else 40
	var level := int(args[1]) if args.size() > 1 else Bot.Level.NORMAL
	var groups: PackedStringArray = (args[2] if args.size() > 2 else "A,B,C,D").split(",")
	print("Triaxis balance bench: %d games per group, both sides %s" % [games, Bot.LEVEL_NAMES[level]])
	for name in groups:
		_run(name, _config(name), games, level)
	quit(0)


func _config(name: String) -> RefCounted:
	match name:
		"v0.1": return Config.preset("v0.1")
		"A": return Config.preset("v0.2")
		"B": return Config.preset("v3.0")
		"C":
			var c = Config.preset("v3.0")
			c.sovereign_awakening = true
			return c
		"D":
			var c = Config.preset("v0.2")
			c.sovereign_awakening = true
			return c
	push_error("unknown group " + name)
	return Config.preset("v0.2")


func _run(name: String, cfg, games: int, level: int) -> void:
	var results := {}
	var moves: Array = []
	var first_mover_wins := 0
	var decided := 0
	var reached_final := 0
	var truncated := 0
	var rights_made := 0
	var rights_used := 0
	var awakenings := 0
	var awakened_captures := 0
	var lost_first := {"win": 0, "draw": 0, "loss": 0}
	var lost_first_instant := 0
	var t0 := Time.get_ticks_msec()
	for i in games:
		var g := Game.new(cfg)
		var bots := [Bot.new(level, 1000 + i * 2), Bot.new(level, 1001 + i * 2)]
		for b in bots:
			b.time_budget_ms = 300
		g.new_game(i % 2)
		var steps := 0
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
			var diag_general := false
			if a.get("type") == "move":
				var pc: Dictionary = g.pieces[a.piece]
				diag_general = pc.type == Game.PieceType.GENERAL and Board.manhattan(pc.pos, a.to) >= 2
			if not g.apply(a):
				push_error("%s game %d: illegal bot action %s" % [name, i, str(a)])
				break
			if diag_general:
				awakened_captures += 1
			if g.stage == Game.Stage.SUDDEN_DEATH:
				saw_final = true
		if not g.is_over():
			truncated += 1
			continue
		var key: String = Game.RESULT_NAMES[g.result]
		results[key] = results.get(key, 0) + 1
		moves.append(g.move_no)
		if saw_final:
			reached_final += 1
		if g.winner != -1:
			decided += 1
			if g.winner == g.combat_first:
				first_mover_wins += 1
		# Events from the game record.
		var first_loser := -1
		var lost_at := -1
		for r in g.records:
			if r.text.contains("取得防禦性夾殺權"):
				rights_made += 1
			if r.action == "防禦夾殺":
				rights_used += 1
			if r.text.contains("王者覺醒："):
				awakenings += 1
			if first_loser == -1 and r.reason in GUARD_REASONS:
				for side in 2:
					if r.removed.contains(Game.PLAYER_NAMES[side] + "士"):
						first_loser = side
						lost_at = r.seq
		if first_loser != -1:
			if g.winner == -1:
				lost_first.draw += 1
			elif g.winner == first_loser:
				lost_first.win += 1
			else:
				lost_first.loss += 1
				# Lost on the very capture (elimination), with no chance to react.
				if g.records[-1].seq <= lost_at + 1 and g.result == Game.Result.ELIMINATION:
					lost_first_instant += 1
	moves.sort()
	var n := moves.size()
	print("")
	print("== %s (%s%s) — %d finished, %d truncated, %.1f s" % [name,
		Config.VERSION_NAMES.get(cfg.version, cfg.version),
		"・王者覺醒" if cfg.sovereign_awakening else "", n, truncated, (Time.get_ticks_msec() - t0) / 1000.0])
	for k in ["主權勝利", "殲滅勝利", "封鎖勝利", "和局"]:
		print("  %s %d / %d (%d%%)" % [k, results.get(k, 0), n, roundi(100.0 * results.get(k, 0) / maxi(n, 1))])
	if n == 0:
		return
	print("  combat moves: median %d, mean %.1f, max %d" % [moves[n / 2], _mean(moves), moves[-1]])
	print("  reached Sudden Death: %d / %d" % [reached_final, n])
	print("  first mover in combat won %d of %d decided games" % [first_mover_wins, decided])
	var lf: int = lost_first.win + lost_first.draw + lost_first.loss
	print("  side that lost its Guard first to an attack: win %d / draw %d / loss %d of %d (%d lost on that very move)" % [
		lost_first.win, lost_first.draw, lost_first.loss, lf, lost_first_instant])
	print("  defensive rights created %d, used %d" % [rights_made, rights_used])
	print("  awakenings %d, awakened diagonal captures %d" % [awakenings, awakened_captures])


func _mean(a: Array) -> float:
	var s := 0.0
	for x in a:
		s += x
	return s / maxf(a.size(), 1.0)
