## Minimal assertion base for rule tests. Each test_* method gets a fresh instance.
extends RefCounted

const Board = preload("res://rules/board.gd")
const Game = preload("res://rules/game.gd")
const Config = preload("res://rules/config.gd")

const P0 := 0
const P1 := 1
const SOLDIER := Game.PieceType.SOLDIER
const CANNON := Game.PieceType.CANNON
const GUARD := Game.PieceType.GUARD
const GENERAL := Game.PieceType.GENERAL

var failures: Array[String] = []
var checks := 0
var finished := false


## Every test must end with done(); a script error aborts the test before it.
func done() -> void:
	finished = true


func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures.append(msg)


func eq(actual, expected, msg: String) -> void:
	checks += 1
	if typeof(actual) != typeof(expected) or actual != expected:
		failures.append("%s (expected %s, got %s)" % [msg, str(expected), str(actual)])


static func v(x: int, y: int, z: int) -> Vector3i:
	return Vector3i(x, y, z)


func combat(spec: Array, throne: Vector3i, to_move: int = P0, stage: int = Game.Stage.NORMAL,
		cfg: Config = null) -> Game:
	var g := Game.new(cfg)
	g.setup_position(Game.Phase.COMBAT, spec, {"throne": throne, "to_move": to_move, "stage": stage})
	return g


## Legal actions that move the piece standing at `from` to `to`.
func moves(g: Game, from: Vector3i, to: Vector3i) -> Array:
	var out: Array = []
	var pc := g.piece_at(from)
	if pc.is_empty():
		return out
	for a in g.legal_actions():
		if a.get("piece", -1) == pc.id and a.to == to:
			out.append(a)
	return out


## Basic (repetition-free) actions for the piece at `from`.
func basic_moves(g: Game, from: Vector3i) -> Array:
	var pc := g.piece_at(from)
	var out: Array = []
	for a in g.basic_combat_actions(pc.owner):
		if a.piece == pc.id:
			out.append(a)
	return out


func can_move(g: Game, from: Vector3i, to: Vector3i) -> bool:
	return not moves(g, from, to).is_empty()


## Apply the single legal action moving from -> to (fails the test if ambiguous).
func play(g: Game, from: Vector3i, to: Vector3i, encircle_at = null) -> bool:
	var opts := moves(g, from, to)
	if encircle_at != null:
		var tid: int = g.piece_at(encircle_at).id
		opts = opts.filter(func(a): return a.encircle == tid)
	if opts.size() != 1:
		failures.append("expected exactly one action %s->%s, found %d" % [Board.fmt(from), Board.fmt(to), opts.size()])
		return false
	return g.apply(opts[0])


func type_at(g: Game, p: Vector3i) -> int:
	var pc := g.piece_at(p)
	return -1 if pc.is_empty() else pc.type
