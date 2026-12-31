## Triaxis rules engine (Standard v0.1). Independent of any UI or scene tree.
##
## Usage: create, call new_game(first_deployer), then repeatedly read
## legal_actions() and call apply(action). Appointment is simultaneous and
## uses submit_appointment(player, general_id, guard_id) instead.
##
## Every action is a Dictionary with a "type" key:
##   place : {pos: Vector3i, capture: piece id or -1}
##   bid   : {amount: int}
##   pass  : {}
##   pay   : {pieces: Array[int]}
##   throne: {pos: Vector3i}
##   move  : {piece: id, to: Vector3i, capture: id or -1, encircle: id or -1, throne: bool,
##            defensive: bool}  (defensive: v3.0 defensive encirclement capture)
extends RefCounted

const Board = preload("res://rules/board.gd")
const Config = preload("res://rules/config.gd")

signal changed

enum Phase { DEPLOYMENT, APPOINTMENT, AUCTION, PAYMENT, THRONE_SELECT, COMBAT, GAME_OVER }
enum PieceType { SOLDIER, CANNON, GUARD, GENERAL }
enum Stage { NORMAL, SIEGE, SUDDEN_DEATH }
enum Result { NONE, SOVEREIGNTY, ELIMINATION, CONTAINMENT, DRAW }

const TYPE_NAMES := ["兵", "炮", "士", "將"]
const STAGE_NAMES := ["正常", "圍城", "最終"]
const RESULT_NAMES := ["", "主權勝利", "殲滅勝利", "封鎖勝利", "和局"]
const PLAYER_NAMES := ["赤方", "青方"]
const PHASE_NAMES := ["佈局", "任命", "競標", "支付棄子", "指定王座", "攻守", "結束"]

var config: Config

var phase: int = Phase.DEPLOYMENT
var current_player := 0
var deploy_first := 0

## id -> {id, owner, type, pos}
var pieces := {}
## Vector3i -> id
var occupant := {}
var _next_id := 0

var placements := [0, 0]
var _appointments: Array = [null, null]

var high_bid := 0
var high_bidder := -1
var _passes_without_bid := 0
var auction_winner := -1

var throne := Board.CENTER
var throne_set := false

var stage: int = Stage.NORMAL
var no_progress := 0
var history := {}
var endgame_triggered := false
var combat_first := -1

var winner := -1
var result: int = Result.NONE
var result_detail := ""

var event_log: Array[String] = []
## One structured row per event_log line, for exporting the game record.
## Keys: seq, move_no, phase, stage, actor, action, amount, piece, from, to,
## removed, count0, count1, text, no_progress, protected, blocking, support,
## encircle, reason, awakened, right. reason: why pieces were removed (三兵連線,
## 棄子, 吃子, 主動夾殺, 防禦夾殺). awakened: per side. right: the pending
## defensive right after this line, e.g. "赤方→士(0,0,0)", or "".
## protected / blocking / support are two-element arrays indexed by
## player (blocking[p]: p's Guard blocks the enemy's throne). encircle
## describes a soldier encirclement, such as "180°（2 兵）". Lines the engine writes by itself (phase
## changes, reveals, results) have actor -1 and action "系統".
var records: Array = []
## Combat moves played so far (both sides).
var move_no := 0
## Fields for the next _log line, set by the action being applied.
var _ctx := {}
var last_error := ""

## Legal combat actions for the player to move, after the repetition filter.
var _combat_actions: Array = []

## v3.0 §9: whether each side's General has awakened (cannon-style diagonal
## captures). Set only when that side's Guard is removed by an enemy attack.
var awakened := [false, false]

## v3.0 §8.2: the one pending defensive capture right, or {} for none.
## {owner: the side that may use it, target: piece id, pos: Vector3i, type}.
## It lasts for exactly the owner's next move.
var defense_right := {}

## When true, nothing is written to event_log (used by search copies).
var silent := false


func _init(cfg: Config = null) -> void:
	config = cfg if cfg != null else Config.new()


# --------------------------------------------------------------------------
# Setup
# --------------------------------------------------------------------------

func new_game(first_deployer: int) -> void:
	pieces.clear()
	occupant.clear()
	_next_id = 0
	placements = [0, 0]
	_appointments = [null, null]
	high_bid = 0
	high_bidder = -1
	_passes_without_bid = 0
	auction_winner = -1
	throne = Board.CENTER
	throne_set = false
	stage = Stage.NORMAL
	no_progress = 0
	history.clear()
	endgame_triggered = false
	combat_first = -1
	winner = -1
	result = Result.NONE
	result_detail = ""
	event_log.clear()
	records.clear()
	move_no = 0
	_ctx = {}
	awakened = [false, false]
	defense_right = {}
	_combat_actions = []
	deploy_first = first_deployer
	current_player = first_deployer
	phase = Phase.DEPLOYMENT
	_log("佈局開始，由%s先放置。" % PLAYER_NAMES[first_deployer])
	changed.emit()


## Test / scenario helper: put pieces straight onto the board.
## spec: Array of [owner, PieceType, Vector3i].
## For COMBAT, opts may hold throne (Vector3i), to_move (int), stage (int).
## For AUCTION, opts may hold deploy_first (int).
func setup_position(target_phase: int, spec: Array, opts: Dictionary = {}) -> void:
	new_game(opts.get("deploy_first", 0))
	for s in spec:
		_add_piece(s[0], s[1], s[2])
	var full := config.placements_per_side()
	placements = opts.get("placements", [full, full]).duplicate()
	event_log.clear()
	records.clear()
	match target_phase:
		Phase.DEPLOYMENT:
			phase = Phase.DEPLOYMENT
			current_player = opts.get("to_move", deploy_first)
		Phase.APPOINTMENT:
			phase = Phase.APPOINTMENT
			current_player = -1
		Phase.AUCTION:
			phase = Phase.AUCTION
			current_player = deploy_first
		Phase.COMBAT:
			throne = opts.get("throne", Board.CENTER)
			throne_set = true
			awakened = opts.get("awakened", [false, false]).duplicate()
			_start_combat(opts.get("to_move", 0), opts.get("stage", Stage.NORMAL))
		_:
			phase = target_phase
	changed.emit()


## An independent copy of the whole game state, for look-ahead search.
## viewer >= 0 hides the other side's secret appointment, so a copy never
## carries information that player could not see. The copy is silent.
func clone(viewer: int = -1) -> RefCounted:
	var g = get_script().new(config)
	g.silent = true
	g.phase = phase
	g.current_player = current_player
	g.deploy_first = deploy_first
	for id in pieces:
		g.pieces[id] = pieces[id].duplicate()
	g.occupant = occupant.duplicate()
	g._next_id = _next_id
	g.placements = placements.duplicate()
	g._appointments = _appointments.duplicate(true)
	if viewer >= 0:
		g._appointments[1 - viewer] = null
	g.high_bid = high_bid
	g.high_bidder = high_bidder
	g._passes_without_bid = _passes_without_bid
	g.auction_winner = auction_winner
	g.throne = throne
	g.throne_set = throne_set
	g.stage = stage
	g.no_progress = no_progress
	g.history = history.duplicate()
	g.endgame_triggered = endgame_triggered
	g.combat_first = combat_first
	g.move_no = move_no
	g.awakened = awakened.duplicate()
	g.defense_right = defense_right.duplicate()
	g.winner = winner
	g.result = result
	g.result_detail = result_detail
	g._combat_actions = _combat_actions.duplicate()
	return g


## Apply an action taken unchanged from legal_actions(), skipping the
## legality lookup. For search copies only; UI and tests use apply().
func apply_trusted(a: Dictionary) -> void:
	match a.type:
		"place": _apply_place(a)
		"bid": _apply_bid(a.amount)
		"pass": _apply_pass()
		"pay": _apply_payment(a.pieces)
		"throne": _apply_throne(a.pos)
		"move": _apply_move(a)


# --------------------------------------------------------------------------
# Queries
# --------------------------------------------------------------------------

func piece_at(p: Vector3i) -> Dictionary:
	var id: int = occupant.get(p, -1)
	return pieces[id] if id != -1 else {}


func pieces_of(player: int) -> Array:
	var out: Array = []
	for id in _sorted_ids():
		if pieces[id].owner == player:
			out.append(pieces[id])
	return out


func find_piece(player: int, type: int) -> Dictionary:
	for pc in pieces_of(player):
		if pc.type == type:
			return pc
	return {}


func is_over() -> bool:
	return phase == Phase.GAME_OVER


func weight_of(type: int) -> int:
	match type:
		PieceType.SOLDIER: return config.weight_soldier
		PieceType.CANNON: return config.weight_cannon
		PieceType.GUARD: return config.weight_guard
	return -1


func protection_range() -> int:
	match stage:
		Stage.NORMAL: return config.protection_normal
		Stage.SIEGE: return config.protection_siege
	return config.protection_sudden_death


## §8: Guard is protected when its own General is within the stage's range.
## Path blocking is ignored.
func is_protected(guard: Dictionary) -> bool:
	if guard.is_empty() or guard.type != PieceType.GUARD:
		return false
	var r := protection_range()
	if r < 0:
		return false
	var gen := find_piece(guard.owner, PieceType.GENERAL)
	if gen.is_empty():
		return false
	return Board.manhattan(gen.pos, guard.pos) <= r


func throne_neighbors() -> Array[Vector3i]:
	return Board.ortho_neighbors(throne)


func support_needed() -> int:
	return throne_neighbors().size() / 2 + 1


## §10.1: player's pieces on the throne's orthogonal neighbours.
## v0.1 counts after the General steps in, so the General never counts.
## v0.2 (config.throne_support_includes_general) counts before the move,
## General included.
func throne_support(player: int) -> int:
	var support := 0
	for n in throne_neighbors():
		var pc := piece_at(n)
		if pc.is_empty() or pc.owner != player:
			continue
		if pc.type != PieceType.GENERAL or config.throne_support_includes_general:
			support += 1
	return support


## §10.1: does the enemy Guard stop `player` from taking the throne?
## v0.1: whenever it is alive. v0.2: only while it is orthogonally next to the
## throne and protected in the current stage.
func throne_blocked(player: int) -> bool:
	var guard := find_piece(1 - player, PieceType.GUARD)
	if guard.is_empty():
		return false
	if not config.guard_blocks_only_adjacent_protected:
		return true
	return Board.manhattan(guard.pos, throne) == 1 and is_protected(guard)


## For a General or Guard move: would the mover's Guard still be protected
## afterwards, and would it block the enemy's throne? Uses the current stage.
## Returns {protected: bool, blocking: bool}; both false without a Guard.
func link_after(action: Dictionary) -> Dictionary:
	var pc: Dictionary = pieces[action.piece]
	var from: Vector3i = pc.pos
	pc.pos = action.to
	var guard := find_piece(pc.owner, PieceType.GUARD)
	var out := {"protected": is_protected(guard), "blocking": throne_set and throne_blocked(1 - pc.owner)}
	pc.pos = from
	return out


func legal_actions() -> Array:
	match phase:
		Phase.DEPLOYMENT:
			return _deployment_actions(current_player)
		Phase.AUCTION:
			return _auction_actions(current_player)
		Phase.PAYMENT:
			return _payment_actions(current_player)
		Phase.THRONE_SELECT:
			var out: Array = []
			for c in _empty_corners():
				out.append({"type": "throne", "pos": c})
			return out
		Phase.COMBAT:
			return _combat_actions.duplicate()
	return []


## Combat actions available to a piece of the player to move.
func actions_for_piece(id: int) -> Array:
	var out: Array = []
	for a in legal_actions():
		if a.get("piece", -1) == id:
			out.append(a)
	return out


func appointment_candidates(player: int) -> Array:
	var out: Array = []
	for pc in pieces_of(player):
		if pc.type == PieceType.SOLDIER:
			out.append(pc.id)
	return out


func has_submitted_appointment(player: int) -> bool:
	return _appointments[player] != null


# --------------------------------------------------------------------------
# Applying actions
# --------------------------------------------------------------------------

func apply(action: Dictionary) -> bool:
	last_error = ""
	if phase == Phase.GAME_OVER:
		return _fail("遊戲已結束。")
	if phase == Phase.APPOINTMENT:
		return _fail("任命階段請使用 submit_appointment()。")
	var t: String = action.get("type", "")
	if phase == Phase.PAYMENT:
		if t != "pay":
			return _fail("請先完成棄子支付。")
		return _apply_payment(action.get("pieces", []))
	var match_action := _find_legal(action)
	if match_action.is_empty():
		return _fail("不合法的行動：%s" % str(action))
	match t:
		"place": _apply_place(match_action)
		"bid": _apply_bid(match_action.amount)
		"pass": _apply_pass()
		"throne": _apply_throne(match_action.pos)
		"move": _apply_move(match_action)
	changed.emit()
	return true


func submit_appointment(player: int, general_id: int, guard_id: int) -> bool:
	last_error = ""
	if phase != Phase.APPOINTMENT:
		return _fail("目前不是任命階段。")
	if _appointments[player] != null:
		return _fail("%s已完成任命，不可更改。" % PLAYER_NAMES[player])
	if general_id == guard_id:
		return _fail("將與士必須是兩顆不同的兵。")
	var cands := appointment_candidates(player)
	if not cands.has(general_id) or not cands.has(guard_id):
		return _fail("任命對象必須是己方存活的兵。")
	_appointments[player] = [general_id, guard_id]
	_set_ctx({"actor": player, "action": "任命"})
	_log("%s已秘密完成任命。" % PLAYER_NAMES[player])
	if _appointments[0] != null and _appointments[1] != null:
		for pl in 2:
			pieces[_appointments[pl][0]].type = PieceType.GENERAL
			pieces[_appointments[pl][1]].type = PieceType.GUARD
			_log("揭曉：%s 將 %s、士 %s。" % [PLAYER_NAMES[pl],
				Board.fmt(pieces[_appointments[pl][0]].pos), Board.fmt(pieces[_appointments[pl][1]].pos)])
		phase = Phase.AUCTION
		current_player = deploy_first
		_log("棄子競標開始，由%s先喊價。" % PLAYER_NAMES[deploy_first])
	changed.emit()
	return true


# --------------------------------------------------------------------------
# Phase I: Deployment (§4)
# --------------------------------------------------------------------------

func _deployment_actions(player: int) -> Array:
	var out: Array = []
	var placing_cannon: bool = placements[player] < config.cannons_per_side
	var empty_corners := _empty_corners().size()
	for p in Board.all_nodes():
		if p == Board.CENTER or occupant.has(p):
			continue
		# §4.1.5: at least two corners must stay empty, checked before placing.
		if Board.is_corner(p) and empty_corners - 1 < 2:
			continue
		var targets: Array = [] if placing_cannon else _formation_targets(player, p)
		if targets.is_empty():
			out.append({"type": "place", "pos": p, "capture": -1})
		else:
			# §4.2: capture is mandatory when a target exists.
			for tid in targets:
				out.append({"type": "place", "pos": p, "capture": tid})
	return out


## Removable enemy soldiers when a soldier placed at p completes a line (§4.2).
## Decision C5: any enemy soldier, unless config.formation_any_target is false,
## in which case only those orthogonally adjacent to a completed line.
func _formation_targets(player: int, p: Vector3i) -> Array:
	var targets: Array = []
	if config.formation_any_target:
		if not _completes_line(player, p):
			return targets
		for pc in pieces_of(1 - player):
			if pc.type == PieceType.SOLDIER:
				targets.append(pc.id)
		targets.sort()
		return targets
	for line in Board.lines_through(p):
		var complete := true
		for n in line:
			if n == p:
				continue
			var pc := piece_at(n)
			if pc.is_empty() or pc.owner != player or pc.type != PieceType.SOLDIER:
				complete = false
				break
		if not complete:
			continue
		for n in line:
			for q in Board.ortho_neighbors(n):
				var e := piece_at(q)
				if not e.is_empty() and e.owner != player and e.type == PieceType.SOLDIER \
						and not targets.has(e.id):
					targets.append(e.id)
	targets.sort()
	return targets


## Whether a soldier of player placed at p completes an axis line of three own soldiers.
func _completes_line(player: int, p: Vector3i) -> bool:
	for line in Board.lines_through(p):
		var complete := true
		for n in line:
			if n == p:
				continue
			var pc := piece_at(n)
			if pc.is_empty() or pc.owner != player or pc.type != PieceType.SOLDIER:
				complete = false
				break
		if complete:
			return true
	return false


func _apply_place(a: Dictionary) -> void:
	var player := current_player
	var type := PieceType.CANNON if placements[player] < config.cannons_per_side else PieceType.SOLDIER
	if not silent:
		_set_ctx({"actor": player, "action": "放置", "piece": TYPE_NAMES[type], "to": Board.fmt(a.pos),
			"removed": _piece_label(a.capture) if a.capture != -1 else "",
			"reason": "三兵連線" if a.capture != -1 else ""})
	_add_piece(player, type, a.pos)
	placements[player] += 1
	var msg := "%s在 %s 放置%s。" % [PLAYER_NAMES[player], Board.fmt(a.pos), TYPE_NAMES[type]]
	if a.capture != -1:
		msg += "三兵連線攻擊，移除 %s 的敵兵。" % Board.fmt(pieces[a.capture].pos)
		_remove_piece(a.capture)
	_log(msg)
	var total := config.placements_per_side()
	if placements[0] >= total and placements[1] >= total:
		phase = Phase.APPOINTMENT
		current_player = -1
		_log("佈局結束。雙方秘密任命將與士。")
	else:
		current_player = 1 - player


# --------------------------------------------------------------------------
# Phase III: Sacrifice auction (§6)
# --------------------------------------------------------------------------

## Every total weight the player can pay exactly with non-General pieces.
func payable_amounts(player: int) -> Array:
	var sums := {0: true}
	for pc in pieces_of(player):
		if pc.type == PieceType.GENERAL:
			continue
		var w := weight_of(pc.type)
		for s in sums.keys():
			sums[s + w] = true
	var out: Array = []
	for s in sums.keys():
		if s > 0:
			out.append(s)
	out.sort()
	return out


func _auction_actions(player: int) -> Array:
	var out: Array = [{"type": "pass"}]
	for amount in payable_amounts(player):
		if amount > high_bid:
			out.append({"type": "bid", "amount": amount})
	return out


func _apply_bid(amount: int) -> void:
	high_bid = amount
	high_bidder = current_player
	_set_ctx({"actor": current_player, "action": "喊價", "amount": amount})
	_log("%s喊價 %d。" % [PLAYER_NAMES[current_player], amount])
	current_player = 1 - current_player


func _apply_pass() -> void:
	_set_ctx({"actor": current_player, "action": "Pass"})
	_log("%s Pass。" % PLAYER_NAMES[current_player])
	if high_bidder != -1:
		auction_winner = high_bidder
		phase = Phase.PAYMENT
		current_player = auction_winner
		_log("%s以 %d 得標，須棄掉權重合計恰好 %d 的棋子。" %
			[PLAYER_NAMES[auction_winner], high_bid, high_bid])
		return
	_passes_without_bid += 1
	if _passes_without_bid >= 2:
		_log("無人喊價：正中心 (0,0,0) 為王座。")
		throne = Board.CENTER
		throne_set = true
		_start_combat(1 - deploy_first)
	else:
		current_player = 1 - current_player


func is_valid_payment(ids: Array) -> bool:
	var seen := {}
	var total := 0
	for id in ids:
		if seen.has(id) or not pieces.has(id):
			return false
		seen[id] = true
		var pc: Dictionary = pieces[id]
		if pc.owner != auction_winner or pc.type == PieceType.GENERAL:
			return false
		total += weight_of(pc.type)
	return total == high_bid


func _payment_actions(player: int) -> Array:
	var cand: Array = []
	for pc in pieces_of(player):
		if pc.type != PieceType.GENERAL:
			cand.append(pc.id)
	var out: Array = []
	for mask in range(1, 1 << cand.size()):
		var ids: Array = []
		for i in cand.size():
			if mask & (1 << i):
				ids.append(cand[i])
		if is_valid_payment(ids):
			out.append({"type": "pay", "pieces": ids})
	return out


func _apply_payment(ids: Array) -> bool:
	if not is_valid_payment(ids):
		return _fail("棄子必須是己方非將棋子，權重合計恰好為 %d。" % high_bid)
	var names: Array = []
	_set_ctx({"actor": auction_winner, "action": "棄子", "amount": high_bid,
		"removed": "、".join(ids.map(func(id): return _piece_label(id))), "reason": "棄子"})
	for id in ids:
		names.append("%s%s" % [TYPE_NAMES[pieces[id].type], Board.fmt(pieces[id].pos)])
		_remove_piece(id)
	_log("%s棄子：%s。" % [PLAYER_NAMES[auction_winner], "、".join(names)])
	# §6.2 / §10.2: paying down to a lone General loses immediately.
	if _only_general_left(auction_winner):
		_end(1 - auction_winner, Result.ELIMINATION, "得標者支付後只剩將。")
	else:
		phase = Phase.THRONE_SELECT
		current_player = auction_winner
		_log("由%s從空置角點指定王座。" % PLAYER_NAMES[auction_winner])
	changed.emit()
	return true


func _apply_throne(p: Vector3i) -> void:
	throne = p
	throne_set = true
	_set_ctx({"actor": current_player, "action": "指定王座", "to": Board.fmt(p)})
	_log("王座設於 %s。" % Board.fmt(p))
	_start_combat(1 - auction_winner)


# --------------------------------------------------------------------------
# Phase IV: Combat (§7–§11)
# --------------------------------------------------------------------------

func _start_combat(first: int, start_stage: int = Stage.NORMAL) -> void:
	phase = Phase.COMBAT
	stage = start_stage
	no_progress = 0
	history.clear()
	endgame_triggered = false
	combat_first = first
	current_player = first
	_log("攻守階段開始，由%s先行動。" % PLAYER_NAMES[first])
	_begin_turn()


## Every basic legal action (repetition ignored) for a player. Used for
## containment (§10.3).
func basic_combat_actions(player: int) -> Array:
	var out: Array = []
	for pc in pieces_of(player):
		for d in Board.ORTHO_DIRS:
			var q: Vector3i = pc.pos + d
			if not Board.in_bounds(q):
				continue
			if q == throne:
				# §7.1: only a General, and only as the winning move.
				if pc.type == PieceType.GENERAL and can_claim_throne(player):
					out.append(_move_action(pc.id, q, -1, -1, true))
				continue
			var tgt := piece_at(q)
			if tgt.is_empty():
				if (pc.type == PieceType.GUARD or pc.type == PieceType.CANNON) \
						and _entry_forbidden(player, q):
					continue
				if pc.type == PieceType.SOLDIER:
					var targets := encirclement_targets(player, pc.id, q)
					if targets.is_empty():
						out.append(_move_action(pc.id, q, -1, -1, false))
					else:
						for tid in targets:
							out.append(_move_action(pc.id, q, -1, tid, false))
				else:
					out.append(_move_action(pc.id, q, -1, -1, false))
			elif tgt.owner != player and _can_ortho_capture(pc, tgt):
				if pc.type == PieceType.GUARD and _entry_forbidden(player, q):
					continue
				out.append(_move_action(pc.id, q, tgt.id, -1, false))
			elif tgt.owner != player and pc.type == PieceType.SOLDIER and _defense_target(player, tgt):
				# v3.0 §8.2 B: step onto the intruder's node and capture it.
				out.append(_move_action(pc.id, q, tgt.id, -1, false, true))
		var diagonal: bool = pc.type == PieceType.CANNON \
			or (pc.type == PieceType.GENERAL and awakened[player])
		if diagonal:
			# Cannons, and Awakened Generals (v3.0 §9.3): diagonal captures only,
			# never a diagonal step to an empty node or into the throne.
			for d in Board.diagonal_dirs():
				var q: Vector3i = pc.pos + d
				if not Board.in_bounds(q) or q == throne:
					continue
				var tgt := piece_at(q)
				if tgt.is_empty() or tgt.owner == player or not _cannon_can_capture(tgt):
					continue
				if pc.type == PieceType.CANNON and _entry_forbidden(player, q):
					continue
				out.append(_move_action(pc.id, q, tgt.id, -1, false))
	return out


## §10.1: the General stands next to the (empty) throne, the enemy Guard does
## not block it, and the player holds a strict majority of the throne's
## orthogonal neighbours (see throne_support for how v0.1 and v0.2 count).
func can_claim_throne(player: int) -> bool:
	if throne_blocked(player):
		return false
	var gen := find_piece(player, PieceType.GENERAL)
	if gen.is_empty() or Board.manhattan(gen.pos, throne) != 1:
		return false
	return throne_support(player) >= support_needed()


## §9.1: enemy Guards/Cannons that a soldier moving to empty node q would
## encircle together with another friendly soldier: at 90 degrees in v0.1,
## at any angle (90° or 180°) with config.encircle_any_angle (v0.2).
func encirclement_targets(player: int, mover_id: int, q: Vector3i) -> Array:
	var out: Array = []
	for t in Board.ortho_neighbors(q):
		var target := piece_at(t)
		if target.is_empty() or target.owner == player:
			continue
		if target.type != PieceType.GUARD and target.type != PieceType.CANNON:
			continue
		var mover_axis := Board.axis_of(q - t)
		for b in Board.ortho_neighbors(t):
			if b == q:
				continue
			var partner := piece_at(b)
			if partner.is_empty() or partner.id == mover_id or partner.owner != player \
					or partner.type != PieceType.SOLDIER:
				continue
			if config.encircle_any_angle or Board.axis_of(b - t) != mover_axis:
				out.append(target.id)
				break
	return out


## True when soldiers of `by_player` encircle node q: on at least two axes in
## v0.1, or any two of them orthogonally next to q in v0.2.
func _is_encircled_node(by_player: int, q: Vector3i) -> bool:
	var axes := {}
	var count := 0
	for n in Board.ortho_neighbors(q):
		var pc := piece_at(n)
		if not pc.is_empty() and pc.owner == by_player and pc.type == PieceType.SOLDIER:
			axes[Board.axis_of(n - q)] = true
			count += 1
	return count >= 2 if config.encircle_any_angle else axes.size() >= 2


## §7.2 attack matrix, orthogonal single attacks.
func _can_ortho_capture(attacker: Dictionary, target: Dictionary) -> bool:
	if target.type == PieceType.GENERAL:
		return false
	match attacker.type:
		PieceType.GENERAL, PieceType.GUARD:
			if target.type == PieceType.GUARD:
				return not is_protected(target)
			return true
		PieceType.SOLDIER:
			return target.type == PieceType.SOLDIER
	return false  # Cannons never capture orthogonally.


func _cannon_can_capture(target: Dictionary) -> bool:
	if target.type == PieceType.GENERAL:
		return false
	if target.type == PieceType.GUARD:
		return not is_protected(target)
	return true


func _move_action(id: int, to: Vector3i, capture: int, encircle: int, to_throne: bool,
		defensive := false) -> Dictionary:
	return {"type": "move", "piece": id, "to": to, "capture": capture,
		"encircle": encircle, "throne": to_throne, "defensive": defensive}


## Guard/Cannon may not end on a node encircled by enemy soldiers, unless
## defensive encirclement (v3.0) turns that into a risk instead of a ban.
func _entry_forbidden(player: int, q: Vector3i) -> bool:
	return not config.defensive_encirclement and _is_encircled_node(1 - player, q)


## v3.0 §8.2 B: is target the intruder that `player` may capture right now?
## The right must belong to player and still match the target, and at least
## two of player's soldiers must still stand next to it.
func _defense_target(player: int, target: Dictionary) -> bool:
	if defense_right.is_empty() or defense_right.owner != player:
		return false
	if target.id != defense_right.target or target.pos != defense_right.pos:
		return false
	return _is_encircled_node(player, target.pos)


## v3.0 §8.2 A: would a Guard/Cannon of `player` landing on q hand the enemy a
## defensive capture right? Uses the board before the move; the captured piece
## (if any) stands on q itself, so it is never one of the neighbours.
func intrusion_risk(player: int, piece_type: int, q: Vector3i) -> bool:
	if not config.defensive_encirclement:
		return false
	if piece_type != PieceType.GUARD and piece_type != PieceType.CANNON:
		return false
	return _is_encircled_node(1 - player, q)


func _apply_move(a: Dictionary) -> void:
	var player := current_player
	var pc: Dictionary = pieces[a.piece]
	var from: Vector3i = pc.pos
	var defensive: bool = a.get("defensive", false)
	move_no += 1
	# §11.4 step 2: whatever happens, the old right is used up by this move.
	var old_right := defense_right
	defense_right = {}
	# Removed enemy Guard (for Sovereign Awakening, v3.0 §9.2).
	var guard_lost := false
	for id in [a.capture, a.encircle]:
		if id != -1 and pieces[id].type == PieceType.GUARD:
			guard_lost = true
	if not silent:
		var gone: Array = []
		var reason := ""
		if a.capture != -1:
			gone.append(_piece_label(a.capture))
			reason = "防禦夾殺" if defensive else "吃子"
		if a.encircle != -1:
			gone.append(_piece_label(a.encircle))
			reason = "主動夾殺"
		var act := "移動"
		if a.throne:
			act = "進入王座"
		elif defensive:
			act = "防禦夾殺"
		_set_ctx({"actor": player, "action": act, "move_no": move_no,
			"piece": TYPE_NAMES[pc.type], "from": Board.fmt(from), "to": Board.fmt(a.to),
			"removed": "、".join(gone), "reason": reason})
	var msg := "%s：%s %s → %s" % [PLAYER_NAMES[player], TYPE_NAMES[pc.type], Board.fmt(from), Board.fmt(a.to)]
	var removed := false
	if a.capture != -1:
		var victim: Dictionary = pieces[a.capture]
		if defensive:
			msg += "，防禦夾殺%s%s" % [PLAYER_NAMES[victim.owner], TYPE_NAMES[victim.type]]
		else:
			msg += "，吃%s" % TYPE_NAMES[victim.type]
		_remove_piece(a.capture)
		removed = true
	occupant.erase(from)
	pc.pos = a.to
	occupant[a.to] = pc.id
	if a.encircle != -1:
		var t: Dictionary = pieces[a.encircle]
		if not silent and not _ctx.is_empty():
			_ctx["encircle"] = _encircle_label(player, t.pos)
		msg += "，包圍消滅 %s 的%s" % [Board.fmt(t.pos), TYPE_NAMES[t.type]]
		_remove_piece(a.encircle)
		removed = true
	no_progress = 0 if removed else no_progress + 1
	_log(msg + "。")
	if not old_right.is_empty() and old_right.owner == player and not defensive:
		_log("%s未行使防禦夾殺權，權利失效。" % PLAYER_NAMES[player])
	# §11.4 step 3: wins first.
	if a.throne:
		_end(player, Result.SOVEREIGNTY, "%s的將進入王座。" % PLAYER_NAMES[player])
		return
	if _only_general_left(1 - player):
		_end(player, Result.ELIMINATION, "%s只剩將。" % PLAYER_NAMES[1 - player])
		return
	# §11.4 step 4: awakening, then a new defensive right for a fresh intrusion.
	if guard_lost and config.sovereign_awakening and not awakened[1 - player]:
		awakened[1 - player] = true
		_log("%s將王者覺醒：可對角一格吃子。" % PLAYER_NAMES[1 - player])
	if intrusion_risk(player, pc.type, a.to) and _is_encircled_node(1 - player, a.to):
		defense_right = {"owner": 1 - player, "target": pc.id, "pos": a.to, "type": pc.type}
		_log("%s%s闖入包圍，%s本手取得防禦性夾殺權。" % [PLAYER_NAMES[player], TYPE_NAMES[pc.type],
			PLAYER_NAMES[1 - player]])
	current_player = 1 - player
	_begin_turn()


## §11.4 steps 3–6 for the player now to move.
func _begin_turn() -> void:
	_check_endgame()
	if basic_combat_actions(current_player).is_empty():
		_end(1 - current_player, Result.CONTAINMENT,
			"%s沒有任何合法行動。" % PLAYER_NAMES[current_player])
		return
	_record_state()
	_resolve_tiebreak()


## §11.1–11.2: apply no-progress limits and the repetition ban, advancing the
## stage (or drawing) when needed, then cache the selectable actions.
func _resolve_tiebreak() -> void:
	while true:
		if no_progress >= _no_progress_limit():
			if stage == Stage.SUDDEN_DEATH:
				_end(-1, Result.DRAW, "最終階段無進展達門檻。")
				return
			_advance_stage("無進展達門檻")
			continue
		var basic := basic_combat_actions(current_player)
		if basic.is_empty():
			_end(1 - current_player, Result.CONTAINMENT,
				"%s沒有任何合法行動。" % PLAYER_NAMES[current_player])
			return
		var allowed := _filter_repetition(basic)
		if allowed.is_empty():
			if stage == Stage.SUDDEN_DEATH:
				_end(-1, Result.DRAW, "最終階段所有行動皆會造成第三次重複。")
				return
			_advance_stage("所有行動皆會造成第三次重複")
			continue
		_combat_actions = allowed
		return


## §11.3: both sides down to exactly a General and a Guard.
func _check_endgame() -> void:
	if endgame_triggered:
		return
	for pl in 2:
		var mine := pieces_of(pl)
		if mine.size() != 2:
			return
		if find_piece(pl, PieceType.GENERAL).is_empty() or find_piece(pl, PieceType.GUARD).is_empty():
			return
	endgame_triggered = true
	_log("將士終局：雙方保護永久解除。")
	if stage != Stage.SUDDEN_DEATH:
		stage = Stage.SUDDEN_DEATH
		no_progress = 0
		history.clear()
		_log("進入最終階段。")


func _advance_stage(reason: String) -> void:
	stage += 1
	if stage == Stage.SIEGE and not config.use_siege_stage:
		stage = Stage.SUDDEN_DEATH
	no_progress = 0
	history.clear()
	_log("破局：進入%s階段（%s）。" % [STAGE_NAMES[stage], reason])
	_record_state()


func _no_progress_limit() -> int:
	match stage:
		Stage.NORMAL: return config.no_progress_normal
		Stage.SIEGE: return config.no_progress_siege
	return config.no_progress_sudden_death


func _filter_repetition(actions: Array) -> Array:
	var out: Array = []
	for a in actions:
		if a.throne or history.get(_key_after(a), 0) < config.forbidden_repetition - 1:
			out.append(a)
	return out


func _record_state() -> void:
	var key := _state_key(_entries(), current_player, awakened, defense_right)
	history[key] = history.get(key, 0) + 1


## How often the current position has occurred in the current stage.
func repetition_count() -> int:
	return history.get(_state_key(_entries(), current_player, awakened, defense_right), 0)


func _entries() -> Dictionary:
	var e := {}
	for id in pieces:
		var pc: Dictionary = pieces[id]
		e[id] = [pc.owner, pc.type, pc.pos]
	return e


func _key_after(a: Dictionary) -> String:
	var e := _entries()
	var player := current_player
	var woke := awakened.duplicate()
	for id in [a.capture, a.encircle]:
		if id != -1 and pieces[id].type == PieceType.GUARD and config.sovereign_awakening:
			woke[1 - player] = true
	var right := {}
	var mover_type: int = pieces[a.piece].type
	if intrusion_risk(player, mover_type, a.to):
		right = {"owner": 1 - player, "pos": a.to, "type": mover_type}
	if a.capture != -1:
		e.erase(a.capture)
	if a.encircle != -1:
		e.erase(a.encircle)
	e[a.piece][2] = a.to
	return _state_key(e, 1 - player, woke, right)


## Equivalent-state key (§11.1). Pieces are identified by side, type and
## position only, so swapping identical soldiers is the same state. v3.0 adds
## each side's awakening and the pending defensive right (owner, node, type).
func _state_key(entries: Dictionary, to_move: int, woke: Array = [false, false],
		right: Dictionary = {}) -> String:
	var parts: Array = []
	for id in entries:
		var v: Array = entries[id]
		parts.append("%d%d%d%d%d" % [v[0], v[1], v[2].x + 1, v[2].y + 1, v[2].z + 1])
	parts.sort()
	var r := "-"
	if not right.is_empty():
		r = "%d%s%d" % [right.owner, Board.fmt(right.pos), right.type]
	return "%s|T%s|S%d|P%d|A%d%d|R%s" % [",".join(parts), Board.fmt(throne), stage, to_move,
		int(woke[0]), int(woke[1]), r]


# --------------------------------------------------------------------------
# Internals
# --------------------------------------------------------------------------

func _find_legal(action: Dictionary) -> Dictionary:
	for a in legal_actions():
		var same := true
		for k in a:
			var want = a[k]
			var got = action.get(k, -1 if k in ["capture", "encircle"] else (false if k in ["throne", "defensive"] else null))
			if typeof(got) != typeof(want) or got != want:
				same = false
				break
		if same:
			return a
	return {}


func _add_piece(owner: int, type: int, pos: Vector3i) -> int:
	var id := _next_id
	_next_id += 1
	pieces[id] = {"id": id, "owner": owner, "type": type, "pos": pos}
	occupant[pos] = id
	return id


func _remove_piece(id: int) -> void:
	occupant.erase(pieces[id].pos)
	pieces.erase(id)


func _only_general_left(player: int) -> bool:
	var mine := pieces_of(player)
	return mine.size() == 1 and mine[0].type == PieceType.GENERAL


func _empty_corners() -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	for c in Board.corners():
		if not occupant.has(c):
			out.append(c)
	return out


func _sorted_ids() -> Array:
	var ids := pieces.keys()
	ids.sort()
	return ids


func _end(win: int, why: int, detail: String) -> void:
	winner = win
	result = why
	result_detail = detail
	phase = Phase.GAME_OVER
	current_player = -1
	_combat_actions = []
	defense_right = {}
	if win == -1:
		_log("和局。" + detail)
	else:
		_log("%s獲得%s。%s" % [PLAYER_NAMES[win], RESULT_NAMES[why], detail])


func _fail(msg: String) -> bool:
	last_error = msg
	return false


func _log(msg: String) -> void:
	if silent:
		return
	event_log.append(msg)
	# The first line after an action carries that action's fields; any
	# further lines it causes (phase changes, results) are system rows.
	var c := _ctx
	_ctx = {}
	records.append({
		"seq": records.size() + 1,
		"move_no": c.get("move_no", 0),
		"phase": phase,
		"stage": stage,
		"actor": c.get("actor", -1),
		"action": c.get("action", "系統"),
		"amount": c.get("amount", -1),
		"piece": c.get("piece", ""),
		"from": c.get("from", ""),
		"to": c.get("to", ""),
		"removed": c.get("removed", ""),
		"count0": pieces_of(0).size(),
		"count1": pieces_of(1).size(),
		"text": msg,
		"no_progress": no_progress,
		"protected": [is_protected(find_piece(0, PieceType.GUARD)), is_protected(find_piece(1, PieceType.GUARD))],
		"blocking": [throne_set and throne_blocked(1), throne_set and throne_blocked(0)],
		"support": [throne_support(0), throne_support(1)] if throne_set else [-1, -1],
		"encircle": c.get("encircle", ""),
		"reason": c.get("reason", ""),
		"awakened": awakened.duplicate(),
		"right": "" if defense_right.is_empty() else "%s→%s%s" % [PLAYER_NAMES[defense_right.owner],
			TYPE_NAMES[defense_right.type], Board.fmt(defense_right.pos)],
	})


## "90°（2 兵）", "180°（2 兵）" or "90°+180°（3 兵）": how player's soldiers
## surround the node t.
func _encircle_label(player: int, t: Vector3i) -> String:
	var dirs: Array = []
	for n in Board.ortho_neighbors(t):
		var pc := piece_at(n)
		if not pc.is_empty() and pc.owner == player and pc.type == PieceType.SOLDIER:
			dirs.append(n - t)
	var has90 := false
	var has180 := false
	for i in dirs.size():
		for j in range(i + 1, dirs.size()):
			if dirs[i] == -dirs[j]:
				has180 = true
			else:
				has90 = true
	var kinds: Array = []
	if has90:
		kinds.append("90°")
	if has180:
		kinds.append("180°")
	return "%s（%d 兵）" % ["+".join(kinds), dirs.size()]


func _set_ctx(fields: Dictionary) -> void:
	if not silent:
		_ctx = fields


## "赤方兵(0,1,-1)": owner, type and position of a piece still on the board.
func _piece_label(id: int) -> String:
	var pc: Dictionary = pieces[id]
	return "%s%s%s" % [PLAYER_NAMES[pc.owner], TYPE_NAMES[pc.type], Board.fmt(pc.pos)]
