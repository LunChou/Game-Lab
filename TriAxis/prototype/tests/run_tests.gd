## Headless test runner:
##   godot --headless --path TriAxis/prototype --script res://tests/run_tests.gd
## Exits with code 0 when every test passes, 1 otherwise.
extends SceneTree

const SUITES := [
	"res://tests/test_board.gd",
	"res://tests/test_deployment.gd",
	"res://tests/test_appointment_auction.gd",
	"res://tests/test_combat.gd",
	"res://tests/test_victory.gd",
	"res://tests/test_tiebreak.gd",
	"res://tests/test_full_games.gd",
	"res://tests/test_bot.gd",
	"res://tests/test_export.gd",
	"res://tests/test_v02.gd",
	"res://tests/test_v30.gd",
]


func _initialize() -> void:
	var total := 0
	var failed := 0
	for path in SUITES:
		var script: GDScript = load(path)
		if script == null:
			print("FAIL could not load %s" % path)
			failed += 1
			continue
		var names: Array = []
		for m in script.get_script_method_list():
			if String(m.name).begins_with("test_") and not names.has(m.name):
				names.append(m.name)
		for name in names:
			total += 1
			var t = script.new()
			t.call(name)
			# A script error aborts the test before it reaches done().
			if not t.finished:
				t.failures.append("did not reach done() (script error?)")
			elif t.checks == 0:
				t.failures.append("made no checks")
			if t.failures.is_empty():
				print("  ok   %s.%s" % [path.get_file().get_basename(), name])
			else:
				failed += 1
				print("  FAIL %s.%s" % [path.get_file().get_basename(), name])
				for f in t.failures:
					print("         - " + f)
	print("\n%d tests, %d passed, %d failed" % [total, total - failed, failed])
	quit(1 if failed > 0 else 0)
