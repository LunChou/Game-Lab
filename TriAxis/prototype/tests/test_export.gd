## Game record export (game.records and io/csv_export.gd).
extends "res://tests/test_case.gd"

const CsvExport = preload("res://io/csv_export.gd")


## Plays one random full game and returns it.
func _random_game(seed_value: int) -> Game:
	var cfg := Config.new()
	cfg.no_progress_normal = 16
	cfg.no_progress_siege = 8
	cfg.no_progress_sudden_death = 8
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var g := Game.new(cfg)
	g.new_game(0)
	var steps := 0
	while not g.is_over() and steps < 1500:
		steps += 1
		if g.phase == Game.Phase.APPOINTMENT:
			for pl in 2:
				var c := g.appointment_candidates(pl)
				g.submit_appointment(pl, c[0], c[1])
			continue
		var acts := g.legal_actions()
		var a: Dictionary = acts[rng.randi_range(0, acts.size() - 1)]
		if g.phase == Game.Phase.AUCTION and rng.randf() < 0.5:
			a = {"type": "pass"}
		g.apply(a)
	return g


## Splits CSV text into rows of fields (handles quoted fields).
func _parse(text: String) -> Array:
	var rows: Array = []
	var row: Array = []
	var field := ""
	var quoted := false
	var i := 0
	while i < text.length():
		var ch := text[i]
		if quoted:
			if ch == "\"":
				if i + 1 < text.length() and text[i + 1] == "\"":
					field += "\""
					i += 1
				else:
					quoted = false
			else:
				field += ch
		elif ch == "\"":
			quoted = true
		elif ch == ",":
			row.append(field)
			field = ""
		elif ch == "\n":
			row.append(field)
			rows.append(row)
			row = []
			field = ""
		elif ch != "\r":
			field += ch
		i += 1
	return rows


func test_every_log_line_has_a_record() -> void:
	for s in 5:
		var g := _random_game(100 + s)
		check(g.is_over(), "game %d finished" % s)
		eq(g.records.size(), g.event_log.size(), "game %d: one record per log line" % s)
		for i in g.records.size():
			if g.records[i].text != g.event_log[i] or g.records[i].seq != i + 1:
				failures.append("game %d: record %d does not match the log" % [s, i])
				break
	done()


func test_records_carry_action_fields() -> void:
	var g := _random_game(7)
	var last_move := 0
	var places := 0
	for r in g.records:
		match r.action:
			"放置":
				places += 1
				check(r.actor >= 0 and r.to != "" and r.piece != "", "place row has actor, piece and node")
			"移動", "進入王座":
				check(r.move_no == last_move + 1, "move numbers count up by one")
				last_move = r.move_no
				check(r.from != "" and r.to != "", "move row has from and to")
			"喊價":
				check(r.amount > 0, "bid row has the amount")
	eq(places, 2 * g.config.placements_per_side(), "every placement recorded")
	eq(last_move, g.move_no, "last move number matches the move count")
	eq(g.records[-1].action, "系統", "result line is a system row")
	done()


func test_capture_is_listed_in_removed_column() -> void:
	var g := combat([[P0, Game.PieceType.GENERAL, v(1, 1, 1)], [P0, Game.PieceType.SOLDIER, v(0, 0, 0)],
		[P1, Game.PieceType.GENERAL, v(-1, -1, -1)], [P1, Game.PieceType.SOLDIER, v(1, 0, 0)],
		[P1, Game.PieceType.SOLDIER, v(-1, 0, -1)]], v(-1, 1, 1))
	check(play(g, v(0, 0, 0), v(1, 0, 0)), "soldier captures soldier")
	var r: Dictionary = g.records[-1]
	eq(r.action, "移動", "row action")
	eq(r.removed, "青方兵(1,0,0)", "removed piece named with its side and node")
	eq(r.count1, 2, "blue count after the capture")
	done()


func test_appointment_rows_hide_the_choice() -> void:
	var g := _random_game(11)
	for r in g.records:
		if r.action == "任命":
			check(r.piece == "" and r.from == "" and r.to == "", "appointment row names no piece or node")
	done()


func test_csv_quotes_fields_and_round_trips() -> void:
	var g := _random_game(3)
	var rows := _parse(CsvExport.to_csv(g))
	eq(rows.size(), g.records.size() + 1, "header plus one row per record")
	eq(rows[0], CsvExport.HEADER, "header row")
	for i in g.records.size():
		var row: Array = rows[i + 1]
		if row.size() != CsvExport.HEADER.size():
			failures.append("row %d has %d fields" % [i + 1, row.size()])
			break
		if row[13] != g.records[i].text or row[8] != g.records[i].from or row[9] != g.records[i].to:
			failures.append("row %d does not round-trip" % [i + 1])
			return
	done()


func test_save_writes_utf8_with_bom() -> void:
	var g := _random_game(5)
	var path := "user://test_export.csv"
	eq(CsvExport.save(g, path), OK, "save succeeds")
	var bytes := FileAccess.get_file_as_bytes(path)
	check(bytes.size() > 3 and bytes[0] == 0xEF and bytes[1] == 0xBB and bytes[2] == 0xBF, "starts with a UTF-8 BOM")
	var text := FileAccess.get_file_as_string(path)
	check(text.contains("序號,攻守手數"), "Chinese header readable")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	done()
