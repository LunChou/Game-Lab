## UI smoke test (needs a window, not --headless):
##   godot --path TriAxis/prototype --script res://tests/ui_smoke.gd -- <out_dir>
## Drives the real UI through every phase with simulated clicks and saves screenshots.
extends SceneTree

const Game = preload("res://rules/game.gd")

var ui
var out_dir := "user://"
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	ui = load("res://ui/main.tscn").instantiate()
	root.add_child(ui)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await _frames(3)
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join(name + ".png"))
	print("saved ", name)


func _run() -> void:
	rng.seed = 7
	await _frames(2)
	await _shot("0_start")
	ui._start(0)
	var g = ui.game
	var guard := 0
	while g.phase == Game.Phase.DEPLOYMENT and guard < 100:
		guard += 1
		var acts: Array = g.legal_actions()
		var a: Dictionary = acts[rng.randi_range(0, acts.size() - 1)]
		ui._on_cell_clicked(a.pos)
		if not ui.pending_targets.is_empty():
			ui._on_cell_clicked(ui.pending_targets.keys()[0])
		if g.placements[0] == 5 and g.placements[1] == 4:
			await _shot("1_deployment")
	print("after deployment phase=", g.phase, " overlay=", ui._overlay.visible)
	await _shot("2_handoff")
	for k in 2:
		ui._overlay_button.pressed.emit()
		var pl: int = ui.appoint_player
		var c: Array = g.appointment_candidates(pl)
		ui._on_cell_clicked(g.pieces[c[0]].pos)
		ui._on_cell_clicked(g.pieces[c[1]].pos)
		if k == 0:
			await _shot("3_appointing")
		ui._confirm_appointment()
	print("after appointment phase=", g.phase)
	ui._apply({"type": "bid", "amount": 1})
	await _shot("4_auction")
	ui._apply({"type": "pass"})
	var winner: int = g.auction_winner
	for pc in g.pieces_of(winner):
		if pc.type == Game.PieceType.SOLDIER:
			ui._on_cell_clicked(pc.pos)
			break
	await _shot("5_payment")
	ui._apply({"type": "pay", "pieces": ui.pay_selection.duplicate()})
	var corner: Vector3i = g.legal_actions()[0].pos
	ui._on_cell_clicked(corner)
	print("combat phase=", g.phase, " throne=", g.throne)
	var moves := 0
	while not g.is_over() and moves < 400:
		moves += 1
		var acts: Array = g.legal_actions()
		var a: Dictionary = acts[rng.randi_range(0, acts.size() - 1)]
		ui._on_cell_clicked(g.pieces[a.piece].pos)
		if moves == 6:
			await _shot("6_combat_selected")
		ui._on_cell_clicked(a.to)
		if not ui.pending_targets.is_empty():
			ui._on_cell_clicked(g.pieces[a.encircle].pos)
	print("game over=", g.is_over(), " result=", g.result, " moves=", moves)
	await _shot("7_end")
	quit(0 if g.is_over() else 1)
