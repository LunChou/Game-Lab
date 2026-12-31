## One clickable board node. Pure view: main.gd tells it what to show.
extends Control

const Board = preload("res://rules/board.gd")
const Palette = preload("res://ui/palette.gd")

signal clicked(p: Vector3i)

const GLYPHS := ["兵", "炮", "士", "將"]

## "", "select", "move", "capture", "target", "pick", "chosen", "formation", "flash", "last"
var highlight := ""
var pos := Vector3i.ZERO
var owner_id := -1
var piece_type := -1
var is_throne := false
var is_protected := false
## v0.2: the Guard here blocks the enemy's throne.
var is_blocking := false
## v3.0: the General here has awakened.
var is_awakened := false
var forbidden_center := false


func setup(p: Vector3i) -> void:
	pos = p
	custom_minimum_size = Vector2(110, 110)
	mouse_filter = MOUSE_FILTER_STOP
	mouse_default_cursor_shape = CURSOR_POINTING_HAND


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		clicked.emit(pos)


func _draw() -> void:
	var pal := Palette.colors()
	var r := Rect2(Vector2.ZERO, size).grow(-3)
	var bg: Color = pal.cell_bg
	if Board.is_corner(pos):
		bg = pal.cell_corner
	if pos == Board.CENTER:
		bg = pal.cell_center
	draw_rect(r, bg)
	var font := get_theme_default_font()

	if is_throne:
		draw_rect(r.grow(-2), pal.brass, false, 4.0)
		draw_string(font, r.position + Vector2(7, 20), "王座", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pal.brass)
	elif forbidden_center:
		draw_string(font, r.position + Vector2(7, 20), "禁", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#8E7BA8"))

	if highlight != "":
		var c := Palette.highlight(highlight)
		draw_rect(r, Color(c, 0.45 if highlight == "flash" else 0.16))
		draw_rect(r, c, false, 5.0 if highlight == "flash" else 3.0)

	var center := r.get_center()
	if owner_id >= 0:
		var radius := r.size.x * 0.34
		draw_circle(center, radius, pal.team[owner_id])
		draw_arc(center, radius, 0, TAU, 32, Color(pal.cloud, 0.55), 2.0)
		var glyph: String = GLYPHS[piece_type]
		var fs := 44
		var w := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, center + Vector2(-w / 2.0, fs * 0.36), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
		if is_protected:
			draw_string(font, r.position + Vector2(r.size.x - 22, 20), "保", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pal.protect)
		if is_awakened:
			draw_string(font, r.position + Vector2(r.size.x - 22, 20), "覺", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pal.brass)
		if is_blocking:
			draw_string(font, r.position + Vector2(r.size.x - 22, 40), "封", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pal.brass)
	elif highlight == "move":
		draw_circle(center, 10, pal.move)
	elif highlight == "formation":
		draw_circle(center, 14, pal.danger)
		draw_string(font, center + Vector2(-24, 38), "連線", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pal.danger.lightened(0.3))

	draw_string(font, r.position + Vector2(5, r.size.y - 5), "%d,%d,%d" % [pos.x, pos.y, pos.z],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.4))
