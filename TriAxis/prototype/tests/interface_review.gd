extends SceneTree

var ui
var failures := 0
var output := "res://../visual-review/interface-v1"

func _initialize() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1600, 960)
	ui = load("res://ui/main.tscn").instantiate()
	root.add_child(ui)
	_run.call_deferred()

func frames() -> void:
	for i in 8:
		await process_frame

func check(ok: bool, label: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", label])
	if not ok:
		failures += 1

func shot(filename: String) -> void:
	await frames()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output.path_join(filename + ".png"))

func _run() -> void:
	await shot("menu")
	ui._setup_vs_bot = false
	ui._start(0)
	await shot("normal")
	var state: String = str(ui.game.pieces)
	var yaw: float = ui._board3d._yaw
	var previous_mode: int = root.mode
	ui._set_immersive(true)
	await shot("fullscreen")
	check(root.mode == Window.MODE_FULLSCREEN and not ui._interface.visible, "Fullscreen hides interface")
	check(ui._immersive_bar.visible, "Exit and menu remain accessible")
	ui._toggle_immersive_menu()
	await shot("fullscreen-menu")
	check(ui._interface.visible, "Menu can be reopened")
	ui._show_handoff("隱私遮罩驗證", "繼續", func(): pass)
	check(ui._overlay.visible and ui._overlay.get_index() > ui._immersive_bar.get_index(), "Private handoff covers fullscreen controls")
	var key := InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.pressed = true
	ui._unhandled_input(key)
	await frames()
	check(root.mode == previous_mode and ui._interface.visible, "Escape restores original window mode")
	check(str(ui.game.pieces) == state and ui._board3d._yaw == yaw, "Game and orbit survive toggling")
	check(ui._overlay.visible, "Escape does not dismiss private handoff")
	ui._overlay.hide()
	ui.set_view_3d(false)
	await shot("2d")
	check(ui._boards2d.visible and not ui._board3d.visible, "2D remains available")
	print("Interface review failures: %d" % failures)
	quit(failures)
