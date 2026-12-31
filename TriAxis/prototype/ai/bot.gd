## Computer opponent for Triaxis. Pure logic on top of rules/game.gd: it only
## reads public state, picks one of legal_actions(), and never looks at the
## other side's secret appointment (give it game.clone(player)).
##
##   var bot := Bot.new(Bot.Level.NORMAL)
##   var action := bot.choose(game.clone(player), player)
##   # APPOINTMENT returns {"type": "appoint", "general": id, "guard": id},
##   # to be passed to game.submit_appointment(); every other action goes to game.apply().
##
## Levels:
##   EASY   — random, but always takes a winning move and usually a capture.
##   NORMAL — scores every move one ply ahead and avoids leaving pieces en prise.
##   HARD   — alpha-beta search with iterative deepening under a time budget.
extends RefCounted

const Game = preload("res://rules/game.gd")
const Board = preload("res://rules/board.gd")

enum Level { EASY, NORMAL, HARD }
const LEVEL_NAMES := ["簡單", "普通", "困難"]

const WIN := 1000000.0
## Material by PieceType: soldier, cannon, guard, general (never removed).
const VALUE := [10.0, 18.0, 30.0, 0.0]

var level: int = Level.NORMAL
var rng := RandomNumberGenerator.new()
## HARD: thinking time per combat move, and the deepest search it may try.
var time_budget_ms := 1500
var max_depth := 8

## Statistics of the last HARD search, for tests and tuning.
var last_depth := 0
var last_nodes := 0

const QUIESCE_DEPTH := 4

var _deadline := 0
var _timed_out := false


func _init(lvl: int = Level.NORMAL, seed_value: int = -1) -> void:
	level = lvl
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()


## Decide for `me` in game state g (ideally g = game.clone(me)).
func choose(g, me: int) -> Dictionary:
	match g.phase:
		Game.Phase.APPOINTMENT:
			return _choose_appointment(g, me)
		Game.Phase.DEPLOYMENT:
			return _choose_deployment(g, me)
		Game.Phase.AUCTION:
			return _choose_auction(g, me)
		Game.Phase.PAYMENT:
			return _choose_payment(g, me)
		Game.Phase.THRONE_SELECT:
			return _choose_throne(g, me)
		Game.Phase.COMBAT:
			return _choose_combat(g, me)
	return {}


func _pick(arr: Array):
	return arr[rng.randi_range(0, arr.size() - 1)]


# --------------------------------------------------------------------------
# Deployment
# --------------------------------------------------------------------------

func _choose_deployment(g, me: int) -> Dictionary:
	var acts: Array = g.legal_actions()
	if level == Level.EASY:
		var caps := acts.filter(func(a): return a.capture != -1)
		if not caps.is_empty() and rng.randf() < 0.8:
			return _pick(caps)
		return _pick(acts)
	var best: Dictionary = acts[0]
	var best_score := -INF
	for a in acts:
		var s := _deploy_score(g, me, a) + rng.randf() * 0.6
		if s > best_score:
			best_score = s
			best = a
	return best


## Lines that can still be completed during deployment (not through the centre).
func _open_lines(p: Vector3i) -> Array:
	return Board.lines_through(p).filter(func(line): return not line.has(Board.CENTER))


## How much a player's soldier at pos contributes to lines that may still form.
func _line_potential(g, player: int, pos: Vector3i) -> float:
	var total := 0.0
	for line in _open_lines(pos):
		var own := 0
		var blocked := false
		for n in line:
			var pc: Dictionary = g.piece_at(n)
			if pc.is_empty():
				continue
			if pc.owner == player and pc.type == Game.PieceType.SOLDIER:
				own += 1
			else:
				blocked = true
		if not blocked:
			total += own * own
	return total


func _deploy_score(g, me: int, a: Dictionary) -> float:
	var p: Vector3i = a.pos
	var opp := 1 - me
	var s := 0.0
	if Board.is_corner(p):
		s -= 1.0   # corners are the throne candidates; keep options open
	if g.placements[me] < g.config.cannons_per_side:
		# The cannon: favour nodes with many neighbours (diagonal reach).
		return s + Board.ortho_neighbors(p).size() + rng.randf()
	if a.capture != -1:
		s += 25.0 + _line_potential(g, opp, g.pieces[a.capture].pos) * 2.0
	for line in _open_lines(p):
		var own := 0
		var theirs := 0
		var other := 0
		for n in line:
			if n == p:
				continue
			var pc: Dictionary = g.piece_at(n)
			if pc.is_empty():
				continue
			if pc.owner == me and pc.type == Game.PieceType.SOLDIER:
				own += 1
			elif pc.owner == opp and pc.type == Game.PieceType.SOLDIER:
				theirs += 1
			else:
				other += 1
		if theirs == 2:
			s += 14.0                  # block a line the opponent would finish here
		elif theirs == 1 and own == 0 and other == 0:
			s += 1.0
		if theirs == 0 and other == 0:
			s += [0.5, 4.0, 0.0][own]  # own == 2 is already scored as a capture
	return s


# --------------------------------------------------------------------------
# Appointment (secret, simultaneous)
# --------------------------------------------------------------------------

func _choose_appointment(g, me: int) -> Dictionary:
	var cands: Array = g.appointment_candidates(me)
	if level == Level.EASY:
		var i := rng.randi_range(0, cands.size() - 1)
		var j := (i + 1 + rng.randi_range(0, cands.size() - 2)) % cands.size()
		return {"type": "appoint", "general": cands[i], "guard": cands[j]}
	var best := {}
	var best_score := -INF
	for gid in cands:
		for sid in cands:
			if gid == sid:
				continue
			var gp: Vector3i = g.pieces[gid].pos
			var sp: Vector3i = g.pieces[sid].pos
			var d := Board.manhattan(gp, sp)
			var s := 0.0
			s += Board.ortho_neighbors(gp).size() * 1.5   # a mobile General
			var r: int = g.config.protection_normal   # protected from the start of combat
			s += 8.0 if d <= r else (3.0 if d <= r + 1 else 0.0)
			s -= _enemy_soldier_axes(g, me, sp) * 4.0     # a Guard that is easy to encircle
			s += rng.randf() * 0.5
			if s > best_score:
				best_score = s
				best = {"type": "appoint", "general": gid, "guard": sid}
	return best


## Number of distinct axes on which enemy soldiers stand next to pos.
## How close enemy soldiers are to encircling pos: the number of axes they
## hold next to it (v0.1, 90° only), or the number of them next to it when
## any angle counts (v0.2). Two or more means encircled.
func _enemy_soldier_axes(g, me: int, pos: Vector3i) -> int:
	var axes := {}
	var count := 0
	for n in Board.ortho_neighbors(pos):
		var pc: Dictionary = g.piece_at(n)
		if not pc.is_empty() and pc.owner != me and pc.type == Game.PieceType.SOLDIER:
			axes[Board.axis_of(n - pos)] = true
			count += 1
	return count if g.config.encircle_any_angle else axes.size()


# --------------------------------------------------------------------------
# Auction, payment, throne
# --------------------------------------------------------------------------

func _choose_auction(g, me: int) -> Dictionary:
	var bids: Array = g.legal_actions().filter(func(a): return a.type == "bid")
	if bids.is_empty():
		return {"type": "pass"}
	if level == Level.EASY:
		if rng.randf() < 0.6:
			return {"type": "pass"}
		return bids[0] if bids.size() == 1 or rng.randf() < 0.7 else bids[1]
	var spare_soldiers := 0
	for pc in g.pieces_of(me):
		if pc.type == Game.PieceType.SOLDIER:
			spare_soldiers += 1
	var budget := 1 if spare_soldiers >= 3 else 0
	if level == Level.HARD and _material(g, me) >= 10.0 and spare_soldiers >= 4:
		budget = 2
	var cheapest: Dictionary = bids[0]
	if cheapest.amount <= budget:
		return cheapest
	return {"type": "pass"}


func _choose_payment(g, me: int) -> Dictionary:
	var acts: Array = g.legal_actions()
	if level == Level.EASY:
		return _pick(acts)
	var gen: Dictionary = g.find_piece(me, Game.PieceType.GENERAL)
	var best: Dictionary = acts[0]
	var best_cost := INF
	for a in acts:
		var cost := 0.0
		for id in a.pieces:
			var pc: Dictionary = g.pieces[id]
			match pc.type:
				Game.PieceType.GUARD:
					cost += 200.0   # losing the Guard opens our throne to the enemy
				Game.PieceType.CANNON:
					cost += 18.0
				_:
					# Keep soldiers that stand close to the General.
					cost += 10.0 + maxf(0.0, 4.0 - Board.manhattan(pc.pos, gen.pos)) * 0.5
		cost += rng.randf() * 0.1
		if cost < best_cost:
			best_cost = cost
			best = a
	return best


func _choose_throne(g, me: int) -> Dictionary:
	var acts: Array = g.legal_actions()
	if level == Level.EASY:
		return _pick(acts)
	var my_gen: Dictionary = g.find_piece(me, Game.PieceType.GENERAL)
	var their_gen: Dictionary = g.find_piece(1 - me, Game.PieceType.GENERAL)
	var best: Dictionary = acts[0]
	var best_score := -INF
	for a in acts:
		var s := 0.0
		for n in Board.ortho_neighbors(a.pos):
			var pc: Dictionary = g.piece_at(n)
			if not pc.is_empty():
				s += 4.0 if pc.owner == me else -4.0
		s -= 2.0 * Board.manhattan(my_gen.pos, a.pos)
		s += 2.0 * Board.manhattan(their_gen.pos, a.pos)
		s += rng.randf() * 0.5
		if s > best_score:
			best_score = s
			best = a
	return best


# --------------------------------------------------------------------------
# Combat
# --------------------------------------------------------------------------

func _choose_combat(g, me: int) -> Dictionary:
	var acts: Array = g.legal_actions()
	for a in acts:
		if a.throne:
			return a   # every level takes an immediate sovereignty win
	match level:
		Level.EASY:
			var caps := acts.filter(func(a): return a.capture != -1 or a.encircle != -1)
			if not caps.is_empty() and rng.randf() < 0.8:
				return _pick(caps)
			return _pick(acts)
		Level.NORMAL:
			return _choose_greedy(g, me, acts)
	return _choose_search(g, me, acts)


## NORMAL: one ply plus the opponent's best immediate gain.
func _choose_greedy(g, me: int, acts: Array) -> Dictionary:
	var best: Dictionary = acts[0]
	var best_score := -INF
	for a in acts:
		var c = g.clone()
		c.apply_trusted(a)
		var s: float
		if c.is_over():
			s = _terminal(c, me, 0)
		else:
			s = _static(c, me) - 0.9 * _best_gain(c)
		s += rng.randf() * 0.5
		if s > best_score:
			best_score = s
			best = a
	return best


## HARD: negamax alpha-beta, iterative deepening until the time budget runs out.
func _choose_search(g, me: int, acts: Array) -> Dictionary:
	_deadline = Time.get_ticks_msec() + time_budget_ms
	_timed_out = false
	last_nodes = 0
	last_depth = 0
	# Shuffle first so equal moves vary between games; no noise is added to
	# scores, because a pruned move's score is only a bound and noise could
	# lift it above the true best.
	var shuffled := acts.duplicate()
	for i in range(shuffled.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = shuffled[i]
		shuffled[i] = shuffled[j]
		shuffled[j] = tmp
	var order := _ordered(g, shuffled)
	var best: Dictionary = order[0]
	for depth in range(1, max_depth + 1):
		var scores := {}
		var alpha := -INF
		var depth_best: Dictionary = {}
		var depth_best_score := -INF
		for i in order.size():
			var a: Dictionary = order[i]
			var c = g.clone()
			c.apply_trusted(a)
			var v := -_negamax(c, depth - 1, -INF, -alpha, 1, 1 - me)
			if _timed_out:
				break
			scores[i] = v
			if v > depth_best_score:
				depth_best_score = v
				depth_best = a
			alpha = maxf(alpha, v)
		if _timed_out:
			# A partial pass is still useful if it already found a better move
			# than the previous depth's choice, which it searched first.
			if scores.has(0):
				best = depth_best
			break
		best = depth_best
		last_depth = depth
		if depth_best_score >= WIN - 100.0:
			break   # forced win found
		# Search the best moves first next time.
		var idx := scores.keys()
		idx.sort_custom(func(x, y): return scores[x] > scores[y])
		var reordered: Array = []
		for k in idx:
			reordered.append(order[k])
		order = reordered
	return best


func _negamax(c, depth: int, alpha: float, beta: float, ply: int, player: int) -> float:
	last_nodes += 1
	if c.is_over():
		return _terminal(c, player, ply)
	if depth <= 0:
		return _quiesce(c, alpha, beta, ply, player, QUIESCE_DEPTH)
	if (last_nodes & 31) == 0 and Time.get_ticks_msec() > _deadline:
		_timed_out = true
		return 0.0
	var best := -INF
	for a in _ordered(c, c.legal_actions()):
		var n = c.clone()
		n.apply_trusted(a)
		var v := -_negamax(n, depth - 1, -beta, -alpha, ply + 1, 1 - player)
		if _timed_out:
			return 0.0
		if v > best:
			best = v
		alpha = maxf(alpha, v)
		if alpha >= beta:
			break
	return best


## Leaf search over captures and throne moves only, so a position is never
## judged in the middle of an exchange.
func _quiesce(c, alpha: float, beta: float, ply: int, player: int, qdepth: int) -> float:
	last_nodes += 1
	if c.is_over():
		return _terminal(c, player, ply)
	var stand := _static(c, player)
	if qdepth <= 0 or stand >= beta:
		return stand
	alpha = maxf(alpha, stand)
	if (last_nodes & 31) == 0 and Time.get_ticks_msec() > _deadline:
		_timed_out = true
		return 0.0
	for a in _ordered(c, c.legal_actions()):
		if not (a.throne or a.capture != -1 or a.encircle != -1):
			break   # ordered: the tactical moves come first
		var n = c.clone()
		n.apply_trusted(a)
		var v := -_quiesce(n, -beta, -alpha, ply + 1, 1 - player, qdepth - 1)
		if _timed_out:
			return 0.0
		if v >= beta:
			return v
		alpha = maxf(alpha, v)
	return alpha


## Winning moves first, then captures by victim value, then the rest.
func _ordered(c, acts: Array) -> Array:
	var keyed: Array = []
	for a in acts:
		var k := 0.0
		if a.throne:
			k = 1000.0
		else:
			if a.capture != -1:
				k += 10.0 + VALUE[c.pieces[a.capture].type]
			if a.encircle != -1:
				k += 10.0 + VALUE[c.pieces[a.encircle].type]
		keyed.append([k, a])
	keyed.sort_custom(func(x, y): return x[0] > y[0])
	return keyed.map(func(x): return x[1])


func _terminal(c, player: int, ply: int) -> float:
	if c.winner == -1:
		return 0.0
	return (WIN - ply) if c.winner == player else -(WIN - ply)


## Best thing the side to move can take right now (WIN for a throne move).
func _best_gain(c) -> float:
	var best := 0.0
	for a in c.legal_actions():
		if a.throne:
			return WIN * 0.5
		var gain := 0.0
		if a.capture != -1:
			gain += VALUE[c.pieces[a.capture].type]
		if a.encircle != -1:
			gain += VALUE[c.pieces[a.encircle].type]
		best = maxf(best, gain)
	return best


func _material(c, player: int) -> float:
	var s := 0.0
	for id in c.pieces:
		var pc: Dictionary = c.pieces[id]
		s += VALUE[pc.type] if pc.owner == player else -VALUE[pc.type]
	return s


## Position score from `player`'s point of view.
func _static(c, player: int) -> float:
	var s := _material(c, player)
	for side in [player, 1 - player]:
		var sign := 1.0 if side == player else -1.0
		var gen: Dictionary = c.find_piece(side, Game.PieceType.GENERAL)
		if gen.is_empty():
			continue
		if not c.throne_blocked(side):
			# Throne race: supporters in place and the General close by.
			var t := 15.0
			t += 6.0 * mini(c.throne_support(side), c.support_needed())
			t -= 3.0 * Board.manhattan(gen.pos, c.throne)
			if c.can_claim_throne(side):
				t += 40.0
			s += sign * t
		else:
			# Before the throne opens, edge the General towards it.
			s -= sign * 1.0 * Board.manhattan(gen.pos, c.throne)
		var guard: Dictionary = c.find_piece(side, Game.PieceType.GUARD)
		if not guard.is_empty():
			if c.is_protected(guard):
				s += sign * 3.0
			# Enemy soldiers closing in on this Guard (two axes = encircled).
			var axes := _enemy_soldier_axes(c, side, guard.pos)
			s -= sign * 5.0 * axes
			# Our soldiers near the enemy Guard prepare an encirclement.
			s += sign * 0.6 * _soldier_distance(c, 1 - side, guard.pos)
	return s


## Sum over the two closest soldiers of `player` of their distance to pos.
func _soldier_distance(c, player: int, pos: Vector3i) -> float:
	var ds: Array = []
	for id in c.pieces:
		var pc: Dictionary = c.pieces[id]
		if pc.owner == player and pc.type == Game.PieceType.SOLDIER:
			ds.append(Board.manhattan(pc.pos, pos))
	if ds.is_empty():
		return 0.0
	ds.sort()
	return float(ds[0] + (ds[1] if ds.size() > 1 else 4))
