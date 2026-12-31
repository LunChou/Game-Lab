## Local UI: two players on one device (hot-seat) or one player against the
## computer (ai/bot.gd). All rules come from rules/game.gd; this script only
## shows state, turns clicks into engine actions and handles screen hand-off.
extends Control

const Game = preload("res://rules/game.gd")
const Board = preload("res://rules/board.gd")
const Cell = preload("res://ui/cell.gd")
const Board3D = preload("res://ui/board3d.gd")
const Bot = preload("res://ai/bot.gd")
const Palette = preload("res://ui/palette.gd")
const CsvExport = preload("res://io/csv_export.gd")
const Config = preload("res://rules/config.gd")

## Shortest time a computer move stays "thinking", so a human can follow it.
const BOT_MIN_DELAY_MS := 450

const PLAYER_NAMES := ["赤方", "青方"]
const PHASE_NAMES := ["佈局 Deployment", "任命 Appointment", "棄子競標 Auction", "支付棄子 Payment",
	"指定王座 Throne", "攻守 Combat", "遊戲結束"]

## Font sizes (logical pixels; the whole UI also scales with the window and zoom).
const FS_BASE := 20
const FS_SMALL := 17
const FS_HEAD := 23
const FS_TITLE := 30
const FS_LEGEND := 15
const FS_RESULT := 28
const FS_OVERLAY := 32

## In-game zoom range (multiplies the window's content scale).
const ZOOM_MIN := 0.6
const ZOOM_MAX := 2.0
const ZOOM_STEP := 0.1

var game := Game.new()
var started := false
var cells := {}
var use_3d := true

var selected := -1
var pending_targets := {}   # Vector3i -> action waiting for a target click
var hint := ""
var flash_pos = null          # node where a piece was just removed
var _flash_on := false
var _flash_gen := 0

## Computer opponent: bot_player is the side it plays, or -1 for hot-seat.
var bot_player := -1
var _bot: Bot
var _bot_thread: Thread
var _bot_gen := 0
var _bot_started_ms := 0
var _bot_pending := false
var _bot_failed := false
## Start-screen choices.
var _setup_vs_bot := true
var _setup_level: int = Bot.Level.NORMAL
## Rules for the next game: "v0.2" (test candidate) or "v0.1" (baseline).
var _setup_rules := "v3.0"
## v3.0 new-game option Sovereign Awakening (off by default, fixed once started).
var _setup_awakening := false
var _setup_bot_side := 1
## Nodes touched by the last action, marked so the opponent's move is easy to see.
var last_marks: Array = []

var appoint_player := -1
var appoint_general := -1
var appoint_guard := -1
var pay_selection: Array = []

var _status: RichTextLabel
var _hint_label: Label
## Result of the last CSV export, shown under the export button.
var _export_label: Label
var _controls: VBoxContainer
var _log: RichTextLabel
var _overlay: ColorRect
var _overlay_label: Label
var _overlay_button: Button
var _overlay_action: Callable
var _zoom_label: Label
var _font: Font
var _board3d
var _boards2d: Control
var _legend: Label
var _view_buttons := {}
var _bg: ColorRect
var _interface: Control
var _sidebar: PanelContainer
var _immersive_bar: HBoxContainer
var _immersive := false
var _previous_window_mode := Window.MODE_MAXIMIZED
var _last_ui_phase := -1
var _view_row: HBoxContainer
var _immersive_status: Label
## Display settings (art direction §4, §8): team mark, glyphs, contrast, motion.
var team_mark := "ring"
var show_glyphs := true
var show_coordinates := false
var reduce_motion := false


func _ready() -> void:
	_build_theme()
	_build_layout()
	game.changed.connect(_refresh)
	_refresh()


# --------------------------------------------------------------------------
# Layout
# --------------------------------------------------------------------------

func _build_theme() -> void:
	var font := SystemFont.new()
	_font = font
	font.font_names = PackedStringArray(["Microsoft JhengHei UI", "Microsoft JhengHei",
		"Noto Sans CJK TC", "PingFang TC", "Noto Sans", "sans-serif"])
	var t := Theme.new()
	t.default_font = font
	t.default_font_size = FS_BASE
	for kind in ["Button", "OptionButton"]:
		for state in ["normal", "hover", "pressed", "disabled", "focus"]:
			var fill := Color("233a35dd")
			if state == "hover":
				fill = Color("426053ee")
			elif state == "pressed":
				fill = Color("54634aee")
			elif state == "disabled":
				fill = Color("1b292980")
			var style := _jade_panel(fill)
			if state == "focus":
				style.bg_color = Color.TRANSPARENT
				style.border_color = Color("eed3a0")
			t.set_stylebox(state, kind, style)
		t.set_color("font_color", kind, Color("eee7d5"))
	t.set_stylebox("panel", "PanelContainer", _jade_panel(Color("152824e8")))
	t.set_stylebox("panel", "PopupMenu", _jade_panel(Color("152824")))
	t.set_color("font_color", "Label", Color("e5e7d8"))
	t.set_color("font_outline_color", "Label", Color("101d1b"))
	t.set_constant("outline_size", "Label", 3)
	theme = t


func _jade_panel(fill: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = Color("bca16b80")
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style


func _build_layout() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	_bg = bg
	bg.color = Palette.colors().panel_bg
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_board3d = Board3D.new()
	_board3d.font = _font
	_board3d.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_board3d.clicked.connect(_on_cell_clicked)
	add_child(_board3d)

	var margin := MarginContainer.new()
	_interface = margin
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	add_child(margin)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 24)
	margin.add_child(row)

	var left := VBoxContainer.new()
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 12)
	row.add_child(left)

	var title := Label.new()
	title.text = "T R I A X I S   ·   三軸"
	title.add_theme_font_size_override("font_size", FS_TITLE)
	left.add_child(title)

	_status = RichTextLabel.new()
	_status.bbcode_enabled = true
	_status.fit_content = true
	_status.scroll_active = false
	var status_panel := PanelContainer.new()
	status_panel.add_child(_status)
	left.add_child(status_panel)

	var view_row := HBoxContainer.new()
	_view_row = view_row
	view_row.resized.connect(func(): _position_toolbar.call_deferred())
	view_row.item_rect_changed.connect(func(): _position_toolbar.call_deferred())
	view_row.add_theme_constant_override("separation", 6)
	var view_title := _label("視圖", FS_SMALL)
	view_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	view_row.add_child(view_title)
	var view_group := ButtonGroup.new()
	for entry in [["3D 立體", true], ["2D 三平面", false]]:
		var vb := Button.new()
		vb.text = entry[0]
		vb.toggle_mode = true
		vb.button_group = view_group
		vb.button_pressed = entry[1] == use_3d
		var flag: bool = entry[1]
		vb.pressed.connect(func(): set_view_3d(flag))
		view_row.add_child(vb)
		_view_buttons[flag] = vb
	left.add_child(view_row)
	view_row.add_child(_button("棋盤全螢幕  F11", func(): _set_immersive(true)))
	var space := Control.new()
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(space)

	var boards := HBoxContainer.new()
	boards.add_theme_constant_override("separation", 22)
	_boards2d = boards
	left.add_child(boards)
	for z in [1, 0, -1]:
		var col := VBoxContainer.new()
		var lbl := Label.new()
		lbl.text = {1: "上層 z = +1", 0: "中層 z = 0", -1: "下層 z = -1"}[z]
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(lbl)
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 0)
		grid.add_theme_constant_override("v_separation", 0)
		col.add_child(grid)
		for y in [1, 0, -1]:
			for x in [-1, 0, 1]:
				var c := Cell.new()
				c.setup(Vector3i(x, y, z))
				c.clicked.connect(_on_cell_clicked)
				grid.add_child(c)
				cells[Vector3i(x, y, z)] = c
		boards.add_child(col)

	_hint_label = Label.new()
	_hint_label.add_theme_color_override("font_color", Color("#f5d76e"))
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_hint_label)

	var legend := Label.new()
	_legend = legend
	legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	legend.custom_minimum_size = Vector2(200, 0)
	legend.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	legend.add_theme_font_size_override("font_size", FS_LEGEND)
	left.add_child(legend)

	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(400, 0)
	right.add_theme_constant_override("separation", 10)
	_sidebar = PanelContainer.new()
	_sidebar.custom_minimum_size.x = 430
	row.add_child(_sidebar)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_sidebar.add_child(scroll)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(right)
	right.add_child(_label("對弈 · 操作", FS_HEAD))

	var panel := PanelContainer.new()
	right.add_child(panel)
	_controls = VBoxContainer.new()
	_controls.add_theme_constant_override("separation", 8)
	panel.add_child(_controls)

	var log_title := Label.new()
	log_title.text = "對局紀錄"
	right.add_child(log_title)
	_log = RichTextLabel.new()
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.custom_minimum_size.y = 150
	_log.scroll_following = true
	right.add_child(_log)

	right.add_child(_build_display_settings())

	var zoom_row := HBoxContainer.new()
	zoom_row.add_theme_constant_override("separation", 8)
	var zoom_title := _label("畫面縮放", FS_SMALL)
	zoom_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	zoom_title.tooltip_text = "快捷鍵：Ctrl + / Ctrl − / Ctrl 0"
	zoom_title.mouse_filter = Control.MOUSE_FILTER_PASS
	zoom_row.add_child(zoom_title)
	zoom_row.add_child(_button("A−", func(): _zoom(-ZOOM_STEP)))
	_zoom_label = _label("100%", FS_SMALL)
	_zoom_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_zoom_label.custom_minimum_size = Vector2(56, 0)
	_zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	zoom_row.add_child(_zoom_label)
	zoom_row.add_child(_button("A+", func(): _zoom(ZOOM_STEP)))
	zoom_row.add_child(_button("重設", func(): _zoom(0.0, true)))
	right.add_child(zoom_row)

	var end_row := HBoxContainer.new()
	end_row.add_theme_constant_override("separation", 8)
	var export_btn := _button("匯出 CSV", _ask_export_csv)
	export_btn.tooltip_text = "把目前為止的對局紀錄存成 CSV 檔（可用 Excel 開啟）"
	end_row.add_child(export_btn)
	var restart := Button.new()
	restart.text = "重新開始"
	restart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	restart.pressed.connect(_restart)
	end_row.add_child(restart)
	right.add_child(end_row)
	_export_label = _label("", FS_SMALL)
	_export_label.visible = false
	right.add_child(_export_label)
	_immersive_bar = HBoxContainer.new()
	_immersive_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_immersive_bar.offset_left = -350
	_immersive_bar.offset_top = 18
	_immersive_bar.offset_right = -18
	_immersive_bar.add_theme_constant_override("separation", 8)
	_immersive_bar.add_child(_button("操作選單", _toggle_immersive_menu))
	_immersive_bar.add_child(_button("退出全螢幕", func(): _set_immersive(false)))
	_immersive_bar.visible = false
	add_child(_immersive_bar)
	_immersive_status = Label.new()
	_immersive_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_immersive_status.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_immersive_status.offset_left = 24
	_immersive_status.offset_right = -24
	_immersive_status.offset_top = -90
	_immersive_status.offset_bottom = -35
	_immersive_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_immersive_status.visible = false
	add_child(_immersive_status)

	_overlay = ColorRect.new()
	_overlay.color = Color("#0d0e12")
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.visible = false
	add_child(_overlay)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	center.add_child(box)
	_overlay_label = Label.new()
	_overlay_label.add_theme_font_size_override("font_size", FS_OVERLAY)
	_overlay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_overlay_label)
	_overlay_button = Button.new()
	_overlay_button.custom_minimum_size = Vector2(320, 60)
	_overlay_button.pressed.connect(func():
		_overlay.visible = false
		_overlay_action.call())
	box.add_child(_overlay_button)
	set_view_3d(use_3d)
	_board3d.set_interface_visible(true)


## One-paragraph summary of each rules version for the start screen.
const RULES_SUMMARY := {
	"v3.0": "以 v0.2（C6）為基礎。新增防禦性夾殺：士／炮可以闖入兩顆敵兵之間，但對方緊接的下一手可選擇移動其中一兵吃掉它（可不吃，過手即失效）。",
	"v0.2": "將士相鄰（距離 1）才保護；兩兵正交夾住敵士／敵炮即可消滅（90° 或 180°）；須先除掉敵士，再由將與友軍（含將）佔王座相鄰點過半後入位；破局只有正常／最終兩階段，各 20 手。",
	"v0.1": "將士距離 ≤ 2 保護；兩兵須成 90° 包圍；奪王座時將以外的友軍佔過半；敵士存活即封鎖王座；破局為正常／圍城／最終 40／20／20 手。",
}

const LEGEND_COMMON := "將 General　士 Guard　兵 Soldier　炮 Cannon　　赤方＝赤玉色　青方＝青玉色\n"
const LEGEND_2D := "象牙框＝已選取　藕紫框＝上一步　淺青點＝可移動／放置　琥珀紅點＝放下觸發三兵連線　琥珀紅框＝可吃子　橙框＝連線／包圍目標　青綠框＝可點選　古銅框＝王座　保＝士受將保護　覺＝將已王者覺醒\n" + \
	"每層以 x 為橫軸（左 -1 → 右 +1）、y 為縱軸（上 +1 → 下 -1）；同一 (x,y) 在相鄰層亦為正交相鄰。"
const LEGEND_3D := "玉石・玻璃・古金：兵＝實心玉石、無金邊　炮＝小亮核心、細金邊　士＝深玉核心、厚單金邊　將＝最大、雙金邊\n" + \
	"光暈：象牙＝已選取　藕紫＝上一步　淺青點＝可移動／放置　琥珀紅點＝放下觸發三兵連線　琥珀紅＝可吃子　橙＝連線／包圍目標　青綠＝可點選　古銅雙環＝王座　玉綠光環＝士受將保護　覺＝將已王者覺醒\n" + \
	"左鍵點選、拖曳旋轉（可從下方仰視）、滾輪縮放；「等角」固定視角；「層距」拉開三層；「顯示 上/中/下」只操作單一層；擋住目標的棋子會自動變淡。"


func set_view_3d(on: bool) -> void:
	if not on and _immersive:
		_set_immersive(false)
	use_3d = on
	_board3d.visible = on
	_boards2d.visible = not on
	_legend.text = LEGEND_COMMON + (LEGEND_3D if on else LEGEND_2D)
	if _view_buttons.has(on):
		_view_buttons[on].set_pressed_no_signal(true)


func _build_display_settings() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 8)
	var t := _label("陣營辨識", FS_SMALL)
	t.autowrap_mode = TextServer.AUTOWRAP_OFF
	t.tooltip_text = "除了顏色之外，再用形態區分兩方（色覺友善）"
	t.mouse_filter = Control.MOUSE_FILTER_PASS
	row1.add_child(t)
	var mark := OptionButton.new()
	var modes := [["ring", "輪廓環：赤實線／青虛線"], ["brightness", "亮度：赤暗霧面／青亮光面"], ["none", "僅顏色"]]
	for i in modes.size():
		mark.add_item(modes[i][1], i)
		if modes[i][0] == team_mark:
			mark.select(i)
	mark.item_selected.connect(func(i):
		team_mark = modes[i][0]
		_apply_display())
	mark.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mark.fit_to_longest_item = false
	mark.clip_text = true
	mark.custom_minimum_size = Vector2(120, 0)
	mark.add_theme_font_size_override("font_size", FS_SMALL)
	row1.add_child(mark)
	box.add_child(row1)
	var row2 := HFlowContainer.new()
	row2.add_theme_constant_override("h_separation", 6)
	for entry in [["棋子文字", "show_glyphs"], ["座標標示", "show_coordinates"], ["高對比配色", "high_contrast"], ["減少動態", "reduce_motion"]]:
		var cb := CheckBox.new()
		cb.text = entry[0]
		cb.add_theme_font_size_override("font_size", FS_SMALL)
		var key: String = entry[1]
		cb.button_pressed = Palette.high_contrast if key == "high_contrast" else get(key)
		cb.toggled.connect(func(on):
			if key == "high_contrast":
				Palette.high_contrast = on
			else:
				set(key, on)
			_apply_display())
		row2.add_child(cb)
	box.add_child(row2)
	return box


func _apply_display() -> void:
	_bg.color = Palette.colors().panel_bg
	_board3d.team_mark = team_mark
	_board3d.show_glyphs = show_glyphs
	_board3d.show_coordinates = show_coordinates
	_board3d.reduce_motion = reduce_motion
	_board3d.apply_settings()
	_refresh()


func _zoom(delta: float, reset := false) -> void:
	var w := get_window()
	var f := 1.0 if reset else clampf(snappedf(w.content_scale_factor + delta, 0.01), ZOOM_MIN, ZOOM_MAX)
	w.content_scale_factor = f
	_zoom_label.text = "%d%%" % roundi(f * 100)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F11:
			_set_immersive(not _immersive)
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ESCAPE and _immersive:
			_set_immersive(false)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and event.ctrl_pressed:
		match event.keycode:
			KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
				_zoom(ZOOM_STEP)
			KEY_MINUS, KEY_KP_SUBTRACT:
				_zoom(-ZOOM_STEP)
			KEY_0, KEY_KP_0:
				_zoom(0.0, true)


func _set_immersive(enabled: bool) -> void:
	if enabled == _immersive:
		return
	_immersive = enabled
	if enabled:
		_previous_window_mode = get_window().mode
		get_window().mode = Window.MODE_FULLSCREEN
		set_view_3d(true)
	else:
		get_window().mode = _previous_window_mode
	_interface.visible = not enabled
	_interface.offset_top = 60 if enabled else 0
	_immersive_bar.visible = enabled
	_immersive_status.visible = enabled
	_board3d.set_interface_visible(not enabled)
	if enabled and (not started or game.phase in [Game.Phase.APPOINTMENT, Game.Phase.AUCTION, Game.Phase.PAYMENT, Game.Phase.GAME_OVER]):
		_interface.show()
		_board3d.set_interface_visible(true)
	_immersive_status.visible = enabled and not _interface.visible
	_position_toolbar.call_deferred()


func _toggle_immersive_menu() -> void:
	_interface.visible = not _interface.visible
	_board3d.set_interface_visible(_interface.visible)
	_immersive_status.visible = not _interface.visible
	_position_toolbar.call_deferred()


func _position_toolbar() -> void:
	if is_instance_valid(_view_row) and _interface.visible:
		_board3d.get_node("ViewToolbar").position = _view_row.global_position + Vector2(0, _view_row.size.y + 12)


func _show_handoff(text: String, button_text: String, action: Callable) -> void:
	_overlay_label.text = text
	_overlay_button.text = button_text
	_overlay_action = action
	_overlay.visible = true


# --------------------------------------------------------------------------
# Flow
# --------------------------------------------------------------------------

## Blink the node where a piece was just removed, so a capture is never missed.
func _start_flash(p: Vector3i) -> void:
	_flash_gen += 1
	var gen := _flash_gen
	flash_pos = p
	for i in 8:
		if gen != _flash_gen or not is_inside_tree():
			return
		_flash_on = reduce_motion or i % 2 == 0
		_refresh()
		await get_tree().create_timer(0.28).timeout
	if gen == _flash_gen:
		flash_pos = null
		_flash_on = false
		_refresh()


func _restart() -> void:
	_bot_gen += 1   # a move still being computed is discarded
	last_marks.clear()
	_export_label.visible = false
	_flash_gen += 1
	flash_pos = null
	started = false
	_clear_selection()
	appoint_player = -1
	_overlay.visible = false
	hint = ""
	_refresh()


func _start(first: int) -> void:
	_bot_gen += 1
	_bot_failed = false
	last_marks.clear()
	bot_player = _setup_bot_side if _setup_vs_bot else -1
	if bot_player != -1:
		_bot = Bot.new(_setup_level)
	# Rules are fixed for the whole game; they change only when a new game starts.
	var cfg = Config.preset(_setup_rules)
	cfg.sovereign_awakening = _setup_awakening and _setup_rules == "v3.0"
	game.config = cfg
	game.new_game(first)
	started = true
	_clear_selection()
	hint = ""
	_refresh()


func _clear_selection() -> void:
	selected = -1
	pending_targets.clear()
	pay_selection.clear()
	appoint_general = -1
	appoint_guard = -1


func _apply(action: Dictionary) -> void:
	_clear_selection()
	var removed_id := -1
	if action.get("type") == "place":
		removed_id = action.get("capture", -1)
	elif action.get("type") == "move":
		removed_id = action.get("capture", -1) if action.get("capture", -1) != -1 else action.get("encircle", -1)
	var removed_pos = game.pieces[removed_id].pos if game.pieces.has(removed_id) else null
	var removed_info: Array = [game.pieces[removed_id].owner, game.pieces[removed_id].type] \
		if game.pieces.has(removed_id) else []
	var mover := game.current_player
	var marks := _marks_for(action)
	if not game.apply(action):
		hint = game.last_error
	else:
		hint = ""
		last_marks = marks
		if removed_pos != null:
			if action.type == "place":
				hint = "三兵連線！已移除 %s 的敵兵。" % Board.fmt(removed_pos)
			_start_flash(removed_pos)
			_board3d.play_removal(removed_pos, removed_info[0], removed_info[1])
			_board3d.play_beams(_effect_lines(action, mover, removed_pos))
	if game.phase == Game.Phase.APPOINTMENT and appoint_player == -1:
		_begin_appointment(game.deploy_first)
	_refresh()


## Lines to light up after a removal: the completed three-soldier line(s), or
## the two orthogonal arms of an encirclement (§5).
func _effect_lines(action: Dictionary, mover: int, removed_pos: Vector3i) -> Array:
	var pairs: Array = []
	var own_soldier := func(q: Vector3i) -> bool:
		var pc: Dictionary = game.piece_at(q)
		return not pc.is_empty() and pc.owner == mover and pc.type == Game.PieceType.SOLDIER
	if action.type == "place":
		for line in Board.lines_through(action.pos):
			if line.all(own_soldier):
				var ends: Array = [line[0], line[0]]
				for a in line:
					for b in line:
						if Board.manhattan(a, b) > Board.manhattan(ends[0], ends[1]):
							ends = [a, b]
				pairs.append(ends)
	elif action.type == "move" and action.get("encircle", -1) != -1:
		for q in Board.ortho_neighbors(removed_pos):
			if own_soldier.call(q):
				pairs.append([q, removed_pos])
	return pairs


## Nodes to mark as "last move" for an action about to be applied.
func _marks_for(action: Dictionary) -> Array:
	match action.get("type", ""):
		"place", "throne":
			return [action.pos]
		"move":
			if game.pieces.has(action.piece):
				return [game.pieces[action.piece].pos, action.to]
	return []


func _begin_appointment(player: int) -> void:
	appoint_player = -1
	if bot_player != -1:
		# Against the computer there is nobody to hide from: the human appoints
		# straight away, and the bot never sees the choice (it gets game.clone(bot)).
		if not game.has_submitted_appointment(1 - bot_player):
			appoint_player = 1 - bot_player
		return
	_show_handoff("%s：請秘密任命將與士\n（%s請迴避畫面）" % [PLAYER_NAMES[player], PLAYER_NAMES[1 - player]],
		"%s已就位" % PLAYER_NAMES[player], func():
			appoint_player = player
			_refresh())


func _confirm_appointment() -> void:
	var player := appoint_player
	if not game.submit_appointment(player, appoint_general, appoint_guard):
		hint = game.last_error
		_refresh()
		return
	_clear_selection()
	appoint_player = -1
	if game.phase == Game.Phase.APPOINTMENT:
		if bot_player == -1:
			_begin_appointment(1 - player)
	else:
		hint = "雙方任命已同時揭曉。"
	_refresh()


# --------------------------------------------------------------------------
# Computer opponent
# --------------------------------------------------------------------------

func is_bot_turn() -> bool:
	if not started or bot_player == -1 or game.is_over() or _bot_failed:
		return false
	if game.phase == Game.Phase.APPOINTMENT:
		return not game.has_submitted_appointment(bot_player)
	return game.current_player == bot_player


func _maybe_start_bot() -> void:
	if is_bot_turn() and _bot_thread == null and not _bot_pending and not _overlay.visible:
		_bot_pending = true
		_start_bot.call_deferred()


func _start_bot() -> void:
	_bot_pending = false
	if not is_bot_turn() or _bot_thread != null:
		return
	# The bot works on its own copy, without the human's secret appointment.
	var snapshot = game.clone(bot_player)
	var gen := _bot_gen
	_bot_started_ms = Time.get_ticks_msec()
	_bot_thread = Thread.new()
	_bot_thread.start(_bot_think.bind(_bot, snapshot, bot_player, gen))


## Runs on the worker thread: touches only the snapshot and the bot.
func _bot_think(bot: Bot, snapshot, player: int, gen: int) -> Array:
	return [gen, bot.choose(snapshot, player)]


func _process(_dt: float) -> void:
	if _bot_thread == null or _bot_thread.is_alive():
		return
	if Time.get_ticks_msec() - _bot_started_ms < BOT_MIN_DELAY_MS:
		return
	var out: Array = _bot_thread.wait_to_finish()
	_bot_thread = null
	if out[0] != _bot_gen:
		_refresh()   # stale result from a game that was restarted
		return
	_bot_apply(out[1])


func _bot_apply(action: Dictionary) -> void:
	if action.get("type", "") == "appoint":
		if not game.submit_appointment(bot_player, action.general, action.guard):
			_bot_error()
			return
		if game.phase != Game.Phase.APPOINTMENT:
			hint = "雙方任命已同時揭曉。"
		_refresh()
		return
	_apply(action)
	if game.last_error != "":
		_bot_error()


func _bot_error() -> void:
	_bot_failed = true
	hint = "電腦選了不合法的行動（%s），已停止電腦。請回報這個問題。" % game.last_error
	_refresh()


## Opens a save dialog for the game record as CSV.
func _ask_export_csv() -> void:
	if not started or game.records.is_empty():
		_show_export_result("還沒有任何紀錄可以匯出。", false)
		return
	var dlg := FileDialog.new()
	dlg.title = "匯出對局紀錄"
	dlg.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	dlg.access = FileDialog.ACCESS_FILESYSTEM
	dlg.filters = PackedStringArray(["*.csv ; CSV 檔"])
	dlg.use_native_dialog = true
	var docs := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if docs != "":
		dlg.current_dir = docs
	dlg.current_file = CsvExport.default_file_name()
	dlg.file_selected.connect(func(path: String):
		export_csv_to(path)
		dlg.queue_free())
	dlg.canceled.connect(dlg.queue_free)
	add_child(dlg)
	dlg.popup_centered_ratio(0.6)


## Writes the game record to path and reports the result in the hint line.
func export_csv_to(path: String) -> bool:
	if not path.to_lower().ends_with(".csv"):
		path += ".csv"
	var setup := "雙人對戰"
	if bot_player != -1:
		setup = "對電腦・%s・電腦執%s" % [Bot.LEVEL_NAMES[_bot.level], PLAYER_NAMES[bot_player]]
	var err := CsvExport.save(game, path, setup)
	if err == OK:
		_show_export_result("已匯出 %d 筆紀錄：%s" % [game.records.size(), path], true)
	else:
		_show_export_result("匯出失敗（%s）：%s" % [error_string(err), path], false)
	return err == OK


func _show_export_result(text: String, ok: bool) -> void:
	_export_label.text = text
	_export_label.add_theme_color_override("font_color",
		Palette.colors().move if ok else Palette.colors().danger)
	_export_label.visible = true


func _exit_tree() -> void:
	if _bot_thread != null:
		_bot_thread.wait_to_finish()


func _on_cell_clicked(p: Vector3i) -> void:
	if not started or _overlay.visible:
		return
	if game.phase != Game.Phase.APPOINTMENT and is_bot_turn():
		return
	hint = ""
	if pending_targets.has(p):
		_apply(pending_targets[p])
		return
	pending_targets.clear()
	match game.phase:
		Game.Phase.DEPLOYMENT:
			_click_deploy(p)
		Game.Phase.APPOINTMENT:
			_click_appoint(p)
		Game.Phase.PAYMENT:
			_click_pay(p)
		Game.Phase.THRONE_SELECT:
			_apply({"type": "throne", "pos": p})
			return
		Game.Phase.COMBAT:
			_click_combat(p)
	_refresh()


func _click_deploy(p: Vector3i) -> void:
	var acts := game.legal_actions().filter(func(a): return a.pos == p)
	if acts.is_empty():
		hint = "這個節點不能放置（已佔據、正中心，或需保留兩個空角點）。"
	elif acts.size() == 1:
		_apply(acts[0])
	else:
		for a in acts:
			pending_targets[game.pieces[a.capture].pos] = a
		hint = "三兵連線成立：請點選任一顆要移除的敵兵（橘色標示）。點其他空位可改放別處。"


func _click_appoint(p: Vector3i) -> void:
	if appoint_player == -1:
		return
	var pc := game.piece_at(p)
	if pc.is_empty() or pc.owner != appoint_player or pc.type != Game.PieceType.SOLDIER:
		hint = "請點選己方的兵。"
		return
	if pc.id == appoint_general:
		appoint_general = -1
	elif pc.id == appoint_guard:
		appoint_guard = -1
	elif appoint_general == -1:
		appoint_general = pc.id
	else:
		appoint_guard = pc.id


func _click_pay(p: Vector3i) -> void:
	var pc := game.piece_at(p)
	if pc.is_empty() or pc.owner != game.auction_winner or pc.type == Game.PieceType.GENERAL:
		hint = "請點選己方的非將棋子作為棄子。"
		return
	if pay_selection.has(pc.id):
		pay_selection.erase(pc.id)
	else:
		pay_selection.append(pc.id)


func _click_combat(p: Vector3i) -> void:
	var pc := game.piece_at(p)
	if selected != -1:
		var acts := game.actions_for_piece(selected).filter(func(a): return a.to == p)
		if acts.size() == 1:
			_apply(acts[0])
			return
		if acts.size() > 1:
			for a in acts:
				pending_targets[game.pieces[a.encircle].pos] = a
			hint = "此步同時形成多組包圍：請點選要消滅的目標（橘框）。"
			return
	if not pc.is_empty() and pc.owner == game.current_player:
		selected = pc.id
		if game.actions_for_piece(pc.id).is_empty():
			hint = "這顆棋子目前沒有可選的合法行動。"
		if pc.type == Game.PieceType.GENERAL:
			var th := _throne_hint(pc)
			hint = th if hint == "" else hint + "\n" + th
		if pc.type == Game.PieceType.GUARD or pc.type == Game.PieceType.CANNON:
			var risky: Array = []
			for a in game.actions_for_piece(pc.id):
				if game.intrusion_risk(pc.owner, pc.type, a.to) and not risky.has(Board.fmt(a.to)):
					risky.append(Board.fmt(a.to))
			if not risky.is_empty():
				var rh := "闖入風險：走到 %s 會落在兩顆敵兵之間，對方下一手可防禦夾殺。" % "、".join(risky)
				hint = rh if hint == "" else hint + "\n" + rh
		if pc.type == Game.PieceType.GENERAL or pc.type == Game.PieceType.GUARD:
			var lh := _link_hint(pc)
			if lh != "":
				hint = lh if hint == "" else hint + "\n" + lh
	else:
		selected = -1


# --------------------------------------------------------------------------
# Rendering
# --------------------------------------------------------------------------

func _refresh() -> void:
	if _immersive and game.phase != _last_ui_phase:
		if game.phase in [Game.Phase.APPOINTMENT, Game.Phase.AUCTION, Game.Phase.PAYMENT, Game.Phase.GAME_OVER]:
			_interface.show()
			_board3d.set_interface_visible(true)
	_last_ui_phase = game.phase
	_immersive_status.visible = _immersive and not _interface.visible
	_position_toolbar.call_deferred()
	_render_cells()
	_render_status()
	_render_controls()
	_hint_label.text = hint
	_immersive_status.text = (PHASE_NAMES[game.phase] + "　" + (PLAYER_NAMES[game.current_player] if game.current_player >= 0 else "")) if started else "請開啟操作選單開始對局"
	if not hint.is_empty():
		_immersive_status.text += "\n" + hint
	_log.text = "\n".join(game.event_log) if started else ""
	_maybe_start_bot()


func _render_cells() -> void:
	var hl := {}
	if started:
		match game.phase:
			Game.Phase.DEPLOYMENT:
				for a in game.legal_actions():
					if a.capture != -1:
						hl[a.pos] = "formation"
					elif not hl.has(a.pos):
						hl[a.pos] = "move"
			Game.Phase.APPOINTMENT:
				if appoint_player != -1:
					for id in game.appointment_candidates(appoint_player):
						hl[game.pieces[id].pos] = "pick"
					for id in [appoint_general, appoint_guard]:
						if id != -1:
							hl[game.pieces[id].pos] = "chosen"
			Game.Phase.PAYMENT:
				for pc in game.pieces_of(game.auction_winner):
					if pc.type != Game.PieceType.GENERAL:
						hl[pc.pos] = "capture" if pay_selection.has(pc.id) else "pick"
			Game.Phase.THRONE_SELECT:
				for a in game.legal_actions():
					hl[a.pos] = "pick"
			Game.Phase.COMBAT:
				if selected == -1 and not game.defense_right.is_empty() \
						and game.defense_right.owner == game.current_player:
					# v3.0: show the intruder and the soldiers that may take it.
					for a in game.legal_actions():
						if a.get("defensive", false):
							hl[game.pieces[a.piece].pos] = "pick"
							hl[a.to] = "target"
				if selected != -1 and game.pieces.has(selected):
					hl[game.pieces[selected].pos] = "select"
					for a in game.actions_for_piece(selected):
						hl[a.to] = "capture" if a.capture != -1 else "move"
						if a.encircle != -1:
							hl[game.pieces[a.encircle].pos] = "target"
		for p in pending_targets:
			hl[p] = "target"
		if game.phase in [Game.Phase.DEPLOYMENT, Game.Phase.COMBAT, Game.Phase.GAME_OVER]:
			for m in last_marks:
				if not hl.has(m):
					hl[m] = "last"
		if flash_pos != null and _flash_on:
			hl[flash_pos] = "flash"

	var show_board := started and not (_overlay.visible)
	var view := {}
	for p in cells:
		var pc: Dictionary = game.piece_at(p) if show_board else {}
		var s := {
			"owner": pc.owner if not pc.is_empty() else -1,
			"type": pc.type if not pc.is_empty() else -1,
			"protected": started and game.phase == Game.Phase.COMBAT and not pc.is_empty() \
				and pc.type == Game.PieceType.GUARD and game.is_protected(pc),
			# v0.2: this Guard currently stops the enemy from taking the throne.
			"blocking": started and game.phase == Game.Phase.COMBAT and not pc.is_empty() \
				and pc.type == Game.PieceType.GUARD and game.config.guard_blocks_only_adjacent_protected \
				and game.throne_blocked(1 - pc.owner),
			"awakened": started and not pc.is_empty() and pc.type == Game.PieceType.GENERAL \
				and game.awakened[pc.owner],
			"throne": started and game.throne_set and p == game.throne,
			"forbidden": p == Board.CENTER and not game.throne_set,
			"highlight": hl.get(p, "") if show_board else "",
		}
		# Preview the current appointer's own tentative choice (hidden by hand-off).
		if game.phase == Game.Phase.APPOINTMENT and not pc.is_empty():
			if pc.id == appoint_general:
				s.type = Game.PieceType.GENERAL
			elif pc.id == appoint_guard:
				s.type = Game.PieceType.GUARD
		view[p] = s
		var c = cells[p]
		c.owner_id = s.owner
		c.piece_type = s.type
		c.is_protected = s.protected
		c.is_blocking = s.blocking
		c.is_awakened = s.awakened
		c.is_throne = s.throne
		c.forbidden_center = s.forbidden
		c.highlight = s.highlight
		c.queue_redraw()
	_board3d.show_state(view)


func _pname(p: int) -> String:
	return "[color=%s]%s[/color]" % [Palette.colors().team_text[p], PLAYER_NAMES[p]]


func _render_status() -> void:
	if not started:
		_status.text = "選擇佈局先手後開始對局。"
		return
	var lines: Array = []
	var line := "[b]%s[/b]" % PHASE_NAMES[game.phase]
	if game.current_player >= 0:
		line += "　輪到 " + _pname(game.current_player)
		if game.current_player == bot_player:
			line += "（電腦）"
	if bot_player != -1:
		line += "　　[color=#9aa0aa]對電腦・%s・電腦執%s[/color]" % [Bot.LEVEL_NAMES[_bot.level], PLAYER_NAMES[bot_player]]
	if started:
		line += "　　[color=#9aa0aa]%s%s[/color]" % [Config.VERSION_NAMES.get(game.config.version, game.config.version),
			"・王者覺醒" if game.config.sovereign_awakening else ""]
	lines.append(line)
	var counts := "棋子數　%s %d　%s %d" % [_pname(0), game.pieces_of(0).size(), _pname(1), game.pieces_of(1).size()]
	lines.append(counts)
	if game.phase == Game.Phase.COMBAT:
		var limit: int = game._no_progress_limit()
		lines.append("王座 %s（需 %d 支援%s）　破局階段：%s　保護距離：%s　無進展 %d / %d　本局面出現 %d 次" % [
			Board.fmt(game.throne), game.support_needed(),
			"，含將" if game.config.throne_support_includes_general else "",
			Game.STAGE_NAMES[game.stage],
			"解除" if game.protection_range() < 0 else "≤ %d" % game.protection_range(),
			game.no_progress, limit, game.repetition_count()])
		var gate: Array = []
		for pl in 2:
			var guard_gone: bool = game.find_piece(1 - pl, Game.PieceType.GUARD).is_empty()
			var gate_text := "敵士已除" if guard_gone else "敵士未封鎖"
			if game.throne_blocked(pl):
				gate_text = "[color=#9aa0aa]受敵士封鎖[/color]"
			var sup: int = game.throne_support(pl)
			gate.append("%s：%s　王座支援 %s" % [_pname(pl), gate_text,
				("[color=#2ecc71]%d / %d[/color]" if sup >= game.support_needed() else "%d / %d") % [sup, game.support_needed()]])
		lines.append("　　".join(gate))
		var extra: Array = []
		if game.config.sovereign_awakening:
			var woke: Array = []
			for pl in 2:
				if game.awakened[pl]:
					woke.append(_pname(pl) + "將已覺醒")
			extra.append("王者覺醒 ON" + ("：" + "、".join(woke) if not woke.is_empty() else ""))
		if not game.defense_right.is_empty():
			extra.append("[color=#E76D58]防禦夾殺權：%s本手可吃 %s 的%s[/color]" % [
				_pname(game.defense_right.owner), Board.fmt(game.defense_right.pos),
				Game.TYPE_NAMES[game.defense_right.type]])
		if not extra.is_empty():
			lines.append("　　".join(extra))
	_status.text = "\n".join(lines)


## Why the selected General can or cannot take the throne right now (§10.1).
func _throne_hint(gen: Dictionary) -> String:
	var player: int = gen.owner
	var claim := game.actions_for_piece(gen.id).any(func(a): return a.get("throne", false))
	if claim:
		return "可奪王座！點選王座 %s 即可獲勝。" % Board.fmt(game.throne)
	var missing: Array = []
	if game.throne_blocked(player):
		if game.config.guard_blocks_only_adjacent_protected:
			missing.append("敵士緊鄰王座且受將保護（讓它失去保護或離開王座旁即可解除）")
		else:
			missing.append("敵方士仍在場")
	if Board.manhattan(gen.pos, game.throne) != 1:
		missing.append("將需先走到王座的正交相鄰點")
	var sup: int = game.throne_support(player)
	var need: int = game.support_needed()
	if sup < need:
		var spots: Array = []
		var with_general: bool = game.config.throne_support_includes_general
		for n in game.throne_neighbors():
			var pc: Dictionary = game.piece_at(n)
			if pc.is_empty() or pc.owner != player or (pc.type == Game.PieceType.GENERAL and not with_general):
				if n != gen.pos:
					spots.append(Board.fmt(n))
		missing.append("王座相鄰點上的己方支援 %d / %d（%s；可補位：%s）" % [sup, need,
			"將本身也算" if with_general else "將原本的位置不算", "、".join(spots)])
	if missing.is_empty():
		return "奪王座條件看似已滿足，但此步目前不合法。"
	return "奪王座尚缺：" + "；".join(missing) + "。"


## Previews how moving the selected General or Guard changes the Guard's
## protection and (v0.2) its throne block, per destination.
func _link_hint(pc: Dictionary) -> String:
	if game.find_piece(pc.owner, Game.PieceType.GUARD).is_empty() or game.protection_range() < 0:
		return ""
	var keep: Array = []
	var lose: Array = []
	var block: Array = []
	var seen := {}
	for a in game.actions_for_piece(pc.id):
		if a.throne or seen.has(a.to):
			continue
		seen[a.to] = true
		var after: Dictionary = game.link_after(a)
		(keep if after.protected else lose).append(Board.fmt(a.to))
		if after.blocking:
			block.append(Board.fmt(a.to))
	var parts: Array = []
	if not keep.is_empty():
		parts.append("士保持受保護：" + "、".join(keep))
	if not lose.is_empty():
		parts.append("士會失去保護：" + "、".join(lose))
	if game.config.guard_blocks_only_adjacent_protected:
		parts.append(("士可封鎖敵方王座：" + "、".join(block)) if not block.is_empty() else "移動後士都無法封鎖敵方王座")
	return "移動預覽　" + "；".join(parts) + "。"


func _render_start_controls() -> void:
	_controls.add_child(_label("規則版本", FS_HEAD))
	var rules := OptionButton.new()
	for v in Config.VERSIONS:
		rules.add_item(Config.VERSION_NAMES[v])
	rules.select(Config.VERSIONS.find(_setup_rules))
	rules.item_selected.connect(func(i):
		_setup_rules = Config.VERSIONS[i]
		_refresh())
	_controls.add_child(rules)
	_controls.add_child(_label(RULES_SUMMARY[_setup_rules], FS_SMALL))
	if _setup_rules == "v3.0":
		var wake := CheckBox.new()
		wake.text = "王者覺醒 / Sovereign Awakening"
		wake.button_pressed = _setup_awakening
		wake.toggled.connect(func(on): _setup_awakening = on)
		_controls.add_child(wake)
		_controls.add_child(_label("己士遭敵方攻擊移除後，己將永久取得炮的對角吃子能力；競標棄士不觸發。開局後鎖定。", FS_SMALL))
	_controls.add_child(_label("對戰模式", FS_HEAD))
	var mode := OptionButton.new()
	mode.add_item("對電腦", 1)
	mode.add_item("雙人對戰（同一台裝置輪流）", 0)
	mode.select(0 if _setup_vs_bot else 1)
	mode.item_selected.connect(func(i):
		_setup_vs_bot = mode.get_item_id(i) == 1
		_refresh())
	_controls.add_child(mode)
	if _setup_vs_bot:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.add_child(_label("難度", FS_SMALL))
		var lvl := OptionButton.new()
		for i in Bot.LEVEL_NAMES.size():
			lvl.add_item(Bot.LEVEL_NAMES[i], i)
		lvl.select(_setup_level)
		lvl.item_selected.connect(func(i): _setup_level = i)
		row.add_child(lvl)
		row.add_child(_label("　您執", FS_SMALL))
		var side := OptionButton.new()
		side.add_item("赤方", 0)
		side.add_item("青方", 1)
		side.select(1 - _setup_bot_side)
		side.item_selected.connect(func(i): _setup_bot_side = 1 - i)
		row.add_child(side)
		for ch in row.get_children():
			if ch is Label:
				ch.autowrap_mode = TextServer.AUTOWRAP_OFF
		_controls.add_child(row)
		_controls.add_child(_label("簡單：隨機下但會吃子。普通：看一步並避免送子。困難：往前多算幾步（每步約 1.5 秒）。", FS_SMALL))
	_controls.add_child(_label("佈局先手（猜拳後選擇，或交由系統隨機）", FS_HEAD))
	_controls.add_child(_button("赤方先佈局", func(): _start(0)))
	_controls.add_child(_button("青方先佈局", func(): _start(1)))
	_controls.add_child(_button("系統隨機", func(): _start(randi() % 2)))


func _label(text: String, font_size := FS_BASE) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", font_size)
	return l


func _button(text: String, cb: Callable, disabled := false) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = disabled
	b.pressed.connect(cb)
	return b


func _render_controls() -> void:
	for ch in _controls.get_children():
		ch.queue_free()
	if not started:
		_render_start_controls()
		return
	if is_bot_turn() and game.phase != Game.Phase.APPOINTMENT:
		_controls.add_child(_label("電腦（%s）思考中…" % PLAYER_NAMES[bot_player], FS_HEAD))
		_controls.add_child(_label("%s難度。請稍候，電腦走完後會以紫色標示剛才的那一步。" % Bot.LEVEL_NAMES[_bot.level], FS_SMALL))
		return
	match game.phase:
		Game.Phase.DEPLOYMENT:
			var n: int = game.placements[game.current_player] + 1
			var kind := "炮" if n <= game.config.cannons_per_side else "兵"
			_controls.add_child(_label("%s 放置第 %d / %d 顆（%s）" % [PLAYER_NAMES[game.current_player], n,
				game.config.placements_per_side(), kind], FS_HEAD))
			_controls.add_child(_label("點選綠色節點放置。紅色節點＝放下後會形成三兵連線（沿 x / y / z 軸），必須從棋盤上任選一顆敵兵移除（炮不可選）；只有一顆敵兵時自動移除。", FS_SMALL))
		Game.Phase.APPOINTMENT:
			if appoint_player == -1:
				_controls.add_child(_label("等待電腦任命…" if bot_player != -1 else "等待換手…", FS_HEAD))
			else:
				_controls.add_child(_label("%s 秘密任命" % PLAYER_NAMES[appoint_player], FS_HEAD))
				_controls.add_child(_label("先點選要任命為「將」的兵，再點選要任命為「士」的兵。再點一次可取消。", FS_SMALL))
				_controls.add_child(_button("確認任命", _confirm_appointment,
					appoint_general == -1 or appoint_guard == -1))
		Game.Phase.AUCTION:
			var hb: String = "尚無出價" if game.high_bidder == -1 else "%d（%s）" % [game.high_bid, PLAYER_NAMES[game.high_bidder]]
			_controls.add_child(_label("%s 喊價　目前最高：%s" % [PLAYER_NAMES[game.current_player], hb], FS_HEAD))
			_controls.add_child(_label("權重：士 %d、炮 %d、兵 %d；將不可棄。喊價須能以己方棋子精確支付。得標者棄子並指定角點王座，對手取得攻守先手；雙方都 Pass 則中央為王座。" % [
				game.config.weight_guard, game.config.weight_cannon, game.config.weight_soldier], FS_SMALL))
			var opt := OptionButton.new()
			for a in game.legal_actions():
				if a.type == "bid":
					opt.add_item(str(a.amount), a.amount)
			var row := HBoxContainer.new()
			row.add_child(opt)
			row.add_child(_button("喊價", func(): _apply({"type": "bid", "amount": opt.get_selected_id()}),
				opt.item_count == 0))
			row.add_child(_button("Pass", func(): _apply({"type": "pass"})))
			_controls.add_child(row)
		Game.Phase.PAYMENT:
			var total := 0
			for id in pay_selection:
				total += game.weight_of(game.pieces[id].type)
			_controls.add_child(_label("%s 支付棄子" % PLAYER_NAMES[game.auction_winner], FS_HEAD))
			_controls.add_child(_label("點選要犧牲的己方棋子。已選權重 %d / 需要 %d" % [total, game.high_bid], FS_SMALL))
			_controls.add_child(_button("確認棄子", func(): _apply({"type": "pay", "pieces": pay_selection.duplicate()}),
				total != game.high_bid))
		Game.Phase.THRONE_SELECT:
			_controls.add_child(_label("%s 指定王座" % PLAYER_NAMES[game.current_player], FS_HEAD))
			_controls.add_child(_label("點選一個空置角點（青框）作為本局王座。", FS_SMALL))
		Game.Phase.COMBAT:
			_controls.add_child(_label("%s 行動" % PLAYER_NAMES[game.current_player], FS_HEAD))
			_controls.add_child(_label("點選己方棋子，再點選目的地。兵移至空點形成%s時會自動消滅敵士／敵炮。%s" % [
				"兩兵夾殺（90° 或 180°）" if game.config.encircle_any_angle else " 90° 包圍",
				"士／炮可闖入兩敵兵之間，但對方下一手可防禦夾殺。" if game.config.defensive_encirclement else ""], FS_SMALL))
			if not game.defense_right.is_empty() and game.defense_right.owner == game.current_player:
				_controls.add_child(_label("本手可防禦夾殺 %s 的%s：點選青綠框的兵，再點橘框目標；也可以改走其他棋（權利隨即失效）。" % [
					Board.fmt(game.defense_right.pos), Game.TYPE_NAMES[game.defense_right.type]], FS_SMALL))
			if selected != -1:
				_controls.add_child(_button("取消選取", func():
					_clear_selection()
					_refresh()))
		Game.Phase.GAME_OVER:
			var text := "和局" if game.winner == -1 else "%s 獲勝：%s" % [PLAYER_NAMES[game.winner], Game.RESULT_NAMES[game.result]]
			_controls.add_child(_label(text, FS_RESULT))
			_controls.add_child(_label(game.result_detail, FS_SMALL))
			_controls.add_child(_button("匯出本局紀錄（CSV）", _ask_export_csv))
			_controls.add_child(_button("再玩一局", _restart))
