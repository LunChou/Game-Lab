## Local hot-seat UI. All rules come from rules/game.gd; this script only
## shows state, turns clicks into engine actions and handles screen hand-off.
extends Control

const Game = preload("res://rules/game.gd")
const Board = preload("res://rules/board.gd")
const Cell = preload("res://ui/cell.gd")

const PLAYER_NAMES := ["紅方", "藍方"]
const PLAYER_HEX := ["#e2584a", "#5b9be6"]
const PHASE_NAMES := ["佈局 Deployment", "任命 Appointment", "棄子競標 Auction", "支付棄子 Payment",
	"指定王座 Throne", "攻守 Combat", "遊戲結束"]

var game := Game.new()
var started := false
var cells := {}

var selected := -1
var pending_targets := {}   # Vector3i -> action waiting for a target click
var hint := ""

var appoint_player := -1
var appoint_general := -1
var appoint_guard := -1
var pay_selection: Array = []

var _status: RichTextLabel
var _hint_label: Label
var _controls: VBoxContainer
var _log: RichTextLabel
var _overlay: ColorRect
var _overlay_label: Label
var _overlay_button: Button
var _overlay_action: Callable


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
	font.font_names = PackedStringArray(["Microsoft JhengHei UI", "Microsoft JhengHei",
		"Noto Sans CJK TC", "PingFang TC", "Noto Sans", "sans-serif"])
	var t := Theme.new()
	t.default_font = font
	t.default_font_size = 16
	theme = t


func _build_layout() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("#1b1c22")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	margin.add_child(row)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 12)
	row.add_child(left)

	var title := Label.new()
	title.text = "Triaxis — Standard v0.1 原型（本地雙人）"
	title.add_theme_font_size_override("font_size", 24)
	left.add_child(title)

	_status = RichTextLabel.new()
	_status.bbcode_enabled = true
	_status.fit_content = true
	_status.scroll_active = false
	left.add_child(_status)

	var boards := HBoxContainer.new()
	boards.add_theme_constant_override("separation", 22)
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
	legend.text = "將 General　士 Guard　兵 Soldier　炮 Cannon\n" + \
		"黃框＝已選取　綠＝可移動　紅＝可吃子　橘＝連線／包圍目標　青＝可點選　金框＝王座　保＝士受將保護\n" + \
		"每層以 x 為橫軸（左 -1 → 右 +1）、y 為縱軸（上 +1 → 下 -1）；同一 (x,y) 在相鄰層亦為正交相鄰。"
	legend.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	legend.add_theme_font_size_override("font_size", 13)
	left.add_child(legend)

	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(400, 0)
	right.add_theme_constant_override("separation", 10)
	row.add_child(right)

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
	_log.scroll_following = true
	right.add_child(_log)

	var restart := Button.new()
	restart.text = "重新開始"
	restart.pressed.connect(_restart)
	right.add_child(restart)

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
	_overlay_label.add_theme_font_size_override("font_size", 26)
	_overlay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_overlay_label)
	_overlay_button = Button.new()
	_overlay_button.custom_minimum_size = Vector2(260, 48)
	_overlay_button.pressed.connect(func():
		_overlay.visible = false
		_overlay_action.call())
	box.add_child(_overlay_button)


func _show_handoff(text: String, button_text: String, action: Callable) -> void:
	_overlay_label.text = text
	_overlay_button.text = button_text
	_overlay_action = action
	_overlay.visible = true


# --------------------------------------------------------------------------
# Flow
# --------------------------------------------------------------------------

func _restart() -> void:
	started = false
	_clear_selection()
	appoint_player = -1
	_overlay.visible = false
	hint = ""
	_refresh()


func _start(first: int) -> void:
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
	if not game.apply(action):
		hint = game.last_error
	else:
		hint = ""
	if game.phase == Game.Phase.APPOINTMENT and appoint_player == -1:
		_begin_appointment(game.deploy_first)
	_refresh()


func _begin_appointment(player: int) -> void:
	appoint_player = -1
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
		_begin_appointment(1 - player)
	else:
		hint = "雙方任命已同時揭曉。"
	_refresh()


func _on_cell_clicked(p: Vector3i) -> void:
	if not started or _overlay.visible:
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
		hint = "三兵連線成立：請點選一顆要移除的敵兵（橘框）。"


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
	else:
		selected = -1


# --------------------------------------------------------------------------
# Rendering
# --------------------------------------------------------------------------

func _refresh() -> void:
	_render_cells()
	_render_status()
	_render_controls()
	_hint_label.text = hint
	_log.text = "\n".join(game.event_log) if started else ""


func _render_cells() -> void:
	var hl := {}
	if started:
		match game.phase:
			Game.Phase.DEPLOYMENT:
				for a in game.legal_actions():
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
				if selected != -1 and game.pieces.has(selected):
					hl[game.pieces[selected].pos] = "select"
					for a in game.actions_for_piece(selected):
						hl[a.to] = "capture" if a.capture != -1 else "move"
						if a.encircle != -1:
							hl[game.pieces[a.encircle].pos] = "target"
		for p in pending_targets:
			hl[p] = "target"

	var show_board := started and not (_overlay.visible)
	for p in cells:
		var c = cells[p]
		var pc: Dictionary = game.piece_at(p) if show_board else {}
		c.owner_id = pc.owner if not pc.is_empty() else -1
		c.piece_type = pc.type if not pc.is_empty() else -1
		# Preview the current appointer's own tentative choice (hidden by hand-off).
		if game.phase == Game.Phase.APPOINTMENT and not pc.is_empty():
			if pc.id == appoint_general:
				c.piece_type = Game.PieceType.GENERAL
			elif pc.id == appoint_guard:
				c.piece_type = Game.PieceType.GUARD
		c.is_protected = started and game.phase == Game.Phase.COMBAT and not pc.is_empty() \
			and pc.type == Game.PieceType.GUARD and game.is_protected(pc)
		c.is_throne = started and game.throne_set and p == game.throne
		c.forbidden_center = p == Board.CENTER and not game.throne_set
		c.highlight = hl.get(p, "") if show_board else ""
		c.queue_redraw()


func _pname(p: int) -> String:
	return "[color=%s]%s[/color]" % [PLAYER_HEX[p], PLAYER_NAMES[p]]


func _render_status() -> void:
	if not started:
		_status.text = "選擇佈局先手後開始對局。"
		return
	var lines: Array = []
	var line := "[b]%s[/b]" % PHASE_NAMES[game.phase]
	if game.current_player >= 0:
		line += "　輪到 " + _pname(game.current_player)
	lines.append(line)
	var counts := "棋子數　%s %d　%s %d" % [_pname(0), game.pieces_of(0).size(), _pname(1), game.pieces_of(1).size()]
	lines.append(counts)
	if game.phase == Game.Phase.COMBAT:
		var limit: int = game._no_progress_limit()
		lines.append("王座 %s（需 %d 支援）　破局階段：%s　保護距離：%s　無進展 %d / %d　本局面出現 %d 次" % [
			Board.fmt(game.throne), game.support_needed(), Game.STAGE_NAMES[game.stage],
			"解除" if game.protection_range() < 0 else "≤ %d" % game.protection_range(),
			game.no_progress, limit, game.repetition_count()])
		var gate: Array = []
		for pl in 2:
			gate.append("%s%s" % [_pname(pl), "可奪王座" if game.find_piece(1 - pl, Game.PieceType.GUARD).is_empty() else "受敵士封鎖"])
		lines.append("　".join(gate))
	_status.text = "\n".join(lines)


func _label(text: String, font_size := 16) -> Label:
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
		_controls.add_child(_label("佈局先手（猜拳後選擇，或交由系統隨機）", 18))
		_controls.add_child(_button("紅方先佈局", func(): _start(0)))
		_controls.add_child(_button("藍方先佈局", func(): _start(1)))
		_controls.add_child(_button("系統隨機", func(): _start(randi() % 2)))
		return
	match game.phase:
		Game.Phase.DEPLOYMENT:
			var n: int = game.placements[game.current_player] + 1
			var kind := "炮" if n <= game.config.cannons_per_side else "兵"
			_controls.add_child(_label("%s 放置第 %d / %d 顆（%s）" % [PLAYER_NAMES[game.current_player], n,
				game.config.placements_per_side(), kind], 18))
			_controls.add_child(_label("點選綠色節點放置。新放的兵與兩顆己兵沿同一軸連成一線時，必須移除一顆相鄰敵兵。", 14))
		Game.Phase.APPOINTMENT:
			if appoint_player == -1:
				_controls.add_child(_label("等待換手…", 18))
			else:
				_controls.add_child(_label("%s 秘密任命" % PLAYER_NAMES[appoint_player], 18))
				_controls.add_child(_label("先點選要任命為「將」的兵，再點選要任命為「士」的兵。再點一次可取消。", 14))
				_controls.add_child(_button("確認任命", _confirm_appointment,
					appoint_general == -1 or appoint_guard == -1))
		Game.Phase.AUCTION:
			var hb: String = "尚無出價" if game.high_bidder == -1 else "%d（%s）" % [game.high_bid, PLAYER_NAMES[game.high_bidder]]
			_controls.add_child(_label("%s 喊價　目前最高：%s" % [PLAYER_NAMES[game.current_player], hb], 18))
			_controls.add_child(_label("權重：士 %d、炮 %d、兵 %d；將不可棄。喊價須能以己方棋子精確支付。得標者棄子並指定角點王座，對手取得攻守先手；雙方都 Pass 則中央為王座。" % [
				game.config.weight_guard, game.config.weight_cannon, game.config.weight_soldier], 14))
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
			_controls.add_child(_label("%s 支付棄子" % PLAYER_NAMES[game.auction_winner], 18))
			_controls.add_child(_label("點選要犧牲的己方棋子。已選權重 %d / 需要 %d" % [total, game.high_bid], 14))
			_controls.add_child(_button("確認棄子", func(): _apply({"type": "pay", "pieces": pay_selection.duplicate()}),
				total != game.high_bid))
		Game.Phase.THRONE_SELECT:
			_controls.add_child(_label("%s 指定王座" % PLAYER_NAMES[game.current_player], 18))
			_controls.add_child(_label("點選一個空置角點（青框）作為本局王座。", 14))
		Game.Phase.COMBAT:
			_controls.add_child(_label("%s 行動" % PLAYER_NAMES[game.current_player], 18))
			_controls.add_child(_label("點選己方棋子，再點選目的地。兵移至空點形成 90° 包圍時會自動消滅敵士／敵炮。", 14))
			if selected != -1:
				_controls.add_child(_button("取消選取", func():
					_clear_selection()
					_refresh()))
		Game.Phase.GAME_OVER:
			var text := "和局" if game.winner == -1 else "%s 獲勝：%s" % [PLAYER_NAMES[game.winner], Game.RESULT_NAMES[game.result]]
			_controls.add_child(_label(text, 22))
			_controls.add_child(_label(game.result_detail, 14))
			_controls.add_child(_button("再玩一局", _restart))
