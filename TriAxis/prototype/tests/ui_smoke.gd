## UI smoke test (needs a window, not --headless):
##   godot --path TriAxis/prototype --script res://tests/ui_smoke.gd -- <out_dir>
## Drives the real UI through every phase with simulated clicks and saves screenshots.
extends SceneTree

const Game = preload("res://rules/game.gd")
const Config = preload("res://rules/config.gd")
const Palette = preload("res://ui/palette.gd")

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


## Real mouse click at a point in the root viewport's canvas coordinates.
func _click_at(p: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = pressed
		e.position = p
		e.global_position = p
		root.push_input(e, true)
		await process_frame


func _click_node_3d(pos: Vector3i) -> void:
	var b3 = ui._board3d
	var local: Vector2 = b3.node_local_point(pos)
	await _click_at(b3.get_global_transform_with_canvas() * local)


func _run() -> void:
	rng.seed = 7
	await _frames(2)
	await _shot("0_start")
	ui._setup_vs_bot = false   # the first part drives both sides (hot-seat)
	ui._start(0)
	var g = ui.game
	await _frames(2)
	# Real clicks through the 3D view: every node must be pickable when its layer is focused.
	var picked := 0
	for layer in [1, 0, -1]:
		ui._board3d.set_focus_layer(layer)
		await _frames(1)
		for p in ui._board3d._nodes:
			if p.z == layer and ui._board3d.pick(ui._board3d.node_local_point(p)) == p:
				picked += 1
	ui._board3d.set_focus_layer(null)
	print("3d pick (focused layers) ", picked, "/27")
	var first: Dictionary = g.legal_actions()[0]
	await _click_node_3d(first.pos)
	print("3d real click placed: ", g.placements, " at ", first.pos)
	if g.placements[0] != 1:
		push_error("3D click did not place a piece")
		quit(1)
		return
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
			var b3 = ui._board3d
			b3.set_view(30, -42)            # from below: the floating board has no base
			await _shot("6b_from_below")
			b3.iso_view()
			ui.team_mark = "brightness"
			ui._apply_display()
			await _shot("6c_iso_brightness")
			Palette.high_contrast = true
			ui.team_mark = "ring"
			ui._apply_display()
			await _shot("6d_high_contrast")
			Palette.high_contrast = false
			ui._apply_display()
			b3.reset_view()
		ui._on_cell_clicked(a.to)
		if not ui.pending_targets.is_empty():
			ui._on_cell_clicked(g.pieces[a.encircle].pos)
	print("game over=", g.is_over(), " result=", g.result, " moves=", moves)
	await _shot("7_end")
	var game_finished: bool = g.is_over()
	ui._board3d.explode = 2.4
	ui._board3d._layout_nodes()
	ui._board3d._update_camera()
	ui._board3d.set_focus_layer(0)
	await _shot("8_end_focus_middle")
	ui.set_view_3d(false)
	await _shot("9_end_2d")

	# Formation attack is marked before placing and flagged after capturing.
	ui._restart()
	ui.started = true
	g.setup_position(Game.Phase.DEPLOYMENT, [
		[0, Game.PieceType.CANNON, Vector3i(1, 1, 1)],
		[0, Game.PieceType.SOLDIER, Vector3i(-1, -1, -1)], [0, Game.PieceType.SOLDIER, Vector3i(-1, 0, -1)],
		[1, Game.PieceType.CANNON, Vector3i(1, -1, 1)],
		[1, Game.PieceType.SOLDIER, Vector3i(0, 0, -1)], [1, Game.PieceType.SOLDIER, Vector3i(1, 0, 0)],
	], {"to_move": 0, "placements": [3, 3]})
	ui.set_view_3d(true)
	ui._board3d.explode = 1.4
	ui._board3d._layout_nodes()
	ui._board3d._update_camera()
	ui._board3d.set_focus_layer(null)
	ui._refresh()
	var spot := Vector3i(-1, 1, -1)
	var marked: String = ui.cells[spot].highlight
	print("formation marker at ", spot, ": ", marked)
	await _shot("10_formation_marked")
	ui._board3d.set_focus_layer(-1)
	await _frames(1)
	await _click_node_3d(spot)
	var target_count: int = ui.pending_targets.size()
	print("formation targets offered: ", target_count, "  hint=", ui.hint)
	# Any enemy soldier may be chosen (decision C5); pick the one in this layer.
	await _click_node_3d(Vector3i(0, 0, -1))
	ui._board3d.set_focus_layer(null)
	print("after click: hint=", ui.hint, " flash=", ui.flash_pos, " enemy gone=", g.piece_at(Vector3i(0, 0, -1)).is_empty())
	ui._flash_gen += 1   # freeze the blink so the screenshots are deterministic
	ui._flash_on = true
	ui._refresh()
	await _shot("11_formation_flash_3d")
	ui.set_view_3d(false)
	ui._refresh()
	await _shot("12_formation_flash_2d")
	var formation_ok: bool = target_count == 2 and marked == "formation" and ui.hint.begins_with("三兵連線") \
		and g.piece_at(Vector3i(0, 0, -1)).is_empty()

	# Throne hint (v0.2 rules, which the last game used): the General alone next
	# to a corner throne counts 1 of the 2 supporters it needs.
	ui._restart()
	ui.started = true
	ui.set_view_3d(true)
	print("rules for throne checks: ", g.config.version)
	g.setup_position(Game.Phase.COMBAT, [
		[0, Game.PieceType.GENERAL, Vector3i(0, 1, 1)], [0, Game.PieceType.SOLDIER, Vector3i(0, 0, 1)],
		[0, Game.PieceType.SOLDIER, Vector3i(-1, -1, -1)],
		[1, Game.PieceType.GENERAL, Vector3i(-1, -1, 0)], [1, Game.PieceType.SOLDIER, Vector3i(-1, 0, -1)],
	], {"to_move": 0, "throne": Vector3i(1, 1, 1)})
	ui._refresh()
	ui._on_cell_clicked(Vector3i(0, 1, 1))
	var throne_hint: String = ui.hint
	print("throne hint (1/2): ", throne_hint)
	await _shot("13_throne_hint")
	# Bring the second supporter: now the throne is claimable.
	g.setup_position(Game.Phase.COMBAT, [
		[0, Game.PieceType.GENERAL, Vector3i(0, 1, 1)], [0, Game.PieceType.SOLDIER, Vector3i(1, 0, 1)],
		[0, Game.PieceType.SOLDIER, Vector3i(-1, -1, -1)],
		[1, Game.PieceType.GENERAL, Vector3i(-1, -1, 0)], [1, Game.PieceType.SOLDIER, Vector3i(-1, 0, -1)],
	], {"to_move": 0, "throne": Vector3i(1, 1, 1)})
	ui._clear_selection()
	ui._on_cell_clicked(Vector3i(0, 1, 1))
	var claim_hint: String = ui.hint
	print("throne hint (2/2): ", claim_hint)
	await _shot("14_throne_claimable")
	# A living Blue Guard blocks Red (v0.2 keeps "the Guard must fall first").
	g.setup_position(Game.Phase.COMBAT, [
		[0, Game.PieceType.GENERAL, Vector3i(0, 1, 1)], [0, Game.PieceType.SOLDIER, Vector3i(1, 0, 1)],
		[0, Game.PieceType.SOLDIER, Vector3i(-1, -1, -1)],
		[1, Game.PieceType.GUARD, Vector3i(1, 1, 0)], [1, Game.PieceType.GENERAL, Vector3i(1, 0, 0)],
		[1, Game.PieceType.SOLDIER, Vector3i(-1, 0, -1)],
	], {"to_move": 0, "throne": Vector3i(1, 1, 1)})
	ui._clear_selection()
	ui._on_cell_clicked(Vector3i(0, 1, 1))
	var block_hint: String = ui.hint
	print("throne hint (blocked): ", block_hint)
	await _shot("14b_throne_blocked")
	ui._clear_selection()
	ui._on_cell_clicked(Vector3i(0, 1, 1))
	var ok: bool = throne_hint.contains("1 / 2") and claim_hint.begins_with("可奪王座") and formation_ok \
		and block_hint.contains("敵方士仍在場")
	if not ok:
		push_error("formation or throne hint check failed")
		quit(1)
		return

	# v3.0 defensive encirclement through clicks: Blue's Guard steps between
	# two Red soldiers, then Red clicks a soldier and the Guard.
	ui._clear_selection()
	g.config = Config.preset("v3.0")
	g.config.sovereign_awakening = true
	g.setup_position(Game.Phase.COMBAT, [
		[0, Game.PieceType.GENERAL, Vector3i(-1, -1, -1)], [0, Game.PieceType.SOLDIER, Vector3i(-1, 0, 0)],
		[0, Game.PieceType.SOLDIER, Vector3i(1, 0, 0)], [0, Game.PieceType.SOLDIER, Vector3i(-1, 1, -1)],
		[1, Game.PieceType.GENERAL, Vector3i(0, 1, 0)], [1, Game.PieceType.GUARD, Vector3i(0, 0, 1)],
		[1, Game.PieceType.CANNON, Vector3i(1, -1, 1)], [1, Game.PieceType.SOLDIER, Vector3i(1, 1, -1)],
	], {"to_move": 1, "throne": Vector3i(-1, -1, 1)})
	ui._on_cell_clicked(Vector3i(0, 0, 1))
	var risk_hint: String = ui.hint
	print("intrusion hint: ", risk_hint)
	ui._on_cell_clicked(Vector3i(0, 0, 0))
	ui._refresh()
	var marked_target: String = ui.cells[Vector3i(0, 0, 0)].highlight
	var marked_pick: String = ui.cells[Vector3i(1, 0, 0)].highlight
	print("defensive right: ", g.defense_right, " target=", marked_target, " soldier=", marked_pick)
	await _shot("14c_defensive_right")
	ui._on_cell_clicked(Vector3i(1, 0, 0))
	ui._on_cell_clicked(Vector3i(0, 0, 0))
	ui._refresh()
	var guard_gone: bool = g.find_piece(1, Game.PieceType.GUARD).is_empty()
	var blue_awake: bool = g.awakened[1]
	print("after defensive capture: guard gone=", guard_gone, " blue awakened=", blue_awake)
	await _shot("14d_awakened")
	var v3_ok: bool = risk_hint.contains("闖入風險") and marked_target == "target" and marked_pick == "pick" \
		and guard_gone and blue_awake and ui.cells[Vector3i(0, 1, 0)].is_awakened
	if not v3_ok:
		push_error("v3.0 defensive encirclement / awakening UI check failed")
		quit(1)
		return

	# A whole game against the computer (NORMAL) through the real UI and its
	# worker thread; the human side plays random legal actions.
	ui._restart()
	ui._setup_vs_bot = true
	ui._setup_level = 1
	ui._setup_bot_side = 1
	ui._setup_rules = "v3.0"
	ui._setup_awakening = true
	ui.set_view_3d(true)
	ui._board3d.set_focus_layer(null)
	await _shot("15_vs_bot_setup")
	ui._start(0)
	var human := 0
	var loops := 0
	var shot_taken := false
	var t0 := Time.get_ticks_msec()
	while not g.is_over() and loops < 20000 and not ui._bot_failed:
		loops += 1
		if g.phase == Game.Phase.APPOINTMENT:
			if ui.appoint_player == human:
				var c: Array = g.appointment_candidates(human)
				ui._on_cell_clicked(g.pieces[c[0]].pos)
				ui._on_cell_clicked(g.pieces[c[1]].pos)
				ui._confirm_appointment()
			await _frames(1)
			continue
		if ui.is_bot_turn():
			await _frames(1)
			continue
		if g.phase == Game.Phase.COMBAT and not shot_taken and ui.last_marks.size() == 2:
			shot_taken = true
			await _shot("16_vs_bot_after_bot_move")
		var acts: Array = g.legal_actions()
		var a: Dictionary = acts[rng.randi_range(0, acts.size() - 1)]
		if g.phase == Game.Phase.AUCTION:
			a = {"type": "pass"}
		ui._apply(a)
		await _frames(1)
	print("vs bot: over=", g.is_over(), " winner=", g.winner, " result=", Game.RESULT_NAMES[g.result],
		" bot_failed=", ui._bot_failed, " seconds=", (Time.get_ticks_msec() - t0) / 1000)
	await _shot("17_vs_bot_end")
	if not g.is_over() or ui._bot_failed:
		push_error("game against the computer did not finish cleanly")
		quit(1)
		return
	# Export the record through the UI, as the "匯出 CSV" button does after the dialog.
	var csv_path := ProjectSettings.globalize_path(out_dir).path_join("18_record.csv")
	var exported: bool = ui.export_csv_to(csv_path)
	var csv_lines := FileAccess.get_file_as_string(csv_path).strip_edges().split("\n").size()
	print("csv export: ok=", exported, " lines=", csv_lines, " records=", g.records.size(), " status=", ui._export_label.text)
	await _shot("18_after_export")
	if not exported or csv_lines != g.records.size() + 1:
		push_error("CSV export through the UI failed")
		quit(1)
		return
	quit(0 if game_finished else 1)
