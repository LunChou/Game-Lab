## One clickable board node. Pure view: main.gd tells it what to show.
extends Control

const Board = preload("res://rules/board.gd")

signal clicked(p: Vector3i)

const PLAYER_COLORS := [Color("#c0392b"), Color("#2e6fbd")]
const GLYPHS := ["兵", "炮", "士", "將"]

## "", "select", "move", "capture", "target", "pick", "chosen"
var highlight := ""
var pos := Vector3i.ZERO
var owner_id := -1
var piece_type := -1
var is_throne := false
var is_protected := false
var forbidden_center := false


func setup(p: Vector3i) -> void:
	pos = p
	custom_minimum_size = Vector2(96, 96)
	mouse_filter = MOUSE_FILTER_STOP
	mouse_default_cursor_shape = CURSOR_POINTING_HAND


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		clicked.emit(pos)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size).grow(-3)
	var bg := Color("#2a2c34")
	if Board.is_corner(pos):
		bg = Color("#30333d")
	if pos == Board.CENTER:
		bg = Color("#3a3248")
	draw_rect(r, bg)
	var font := get_theme_default_font()

	if is_throne:
		draw_rect(r.grow(-2), Color("#d4af37"), false, 4.0)
		draw_string(font, r.position + Vector2(6, 16), "王座", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#d4af37"))
	elif forbidden_center:
		draw_string(font, r.position + Vector2(6, 16), "禁", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#77708a"))

	var hl_colors := {
		"select": Color("#f1c40f"), "move": Color("#2ecc71"), "capture": Color("#e74c3c"),
		"target": Color("#e67e22"), "pick": Color("#1abc9c"), "chosen": Color("#f1c40f"),
	}
	if hl_colors.has(highlight):
		var c: Color = hl_colors[highlight]
		draw_rect(r, Color(c, 0.18))
		draw_rect(r, c, false, 3.0)

	var center := r.get_center()
	if owner_id >= 0:
		var radius := r.size.x * 0.34
		draw_circle(center, radius, PLAYER_COLORS[owner_id])
		draw_arc(center, radius, 0, TAU, 32, Color(1, 1, 1, 0.55), 2.0)
		var glyph: String = GLYPHS[piece_type]
		var fs := 34
		var w := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, center + Vector2(-w / 2.0, fs * 0.36), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
		if is_protected:
			draw_string(font, r.position + Vector2(r.size.x - 20, 16), "保", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#9be7a0"))
	elif highlight == "move":
		draw_circle(center, 7, Color("#2ecc71"))

	draw_string(font, r.position + Vector2(4, r.size.y - 4), "%d,%d,%d" % [pos.x, pos.y, pos.z],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 1, 1, 0.35))
