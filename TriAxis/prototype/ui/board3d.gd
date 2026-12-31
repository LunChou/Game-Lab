## 3D view of the 3×3×3 lattice. Pure view, like cell.gd: main.gd hands it a
## display state per node and listens for clicked(pos). Visual language follows
## Triaxis_Art_Direction_and_Visual_Design_v0.1: a floating brass lattice with
## no base, omnidirectional spherical pieces, and a continuous panoramic valley.
##
## Controls: left click = pick a node; left/right drag = orbit; wheel = zoom.
## Game axes map to world space as x → X, z (layer) → Y (up), y → -Z (away).
extends Control

const Board = preload("res://rules/board.gd")
const Palette = preload("res://ui/palette.gd")
const SKY_SHADER = preload("res://ui/valley_sky.gdshader")
const VALLEY_PANORAMA = preload("res://assets/environment/sovereign_valley_v2.png")
const PieceVisual = preload("res://ui/piece_visual.gd")

signal clicked(p: Vector3i)

const GLYPHS := ["兵", "炮", "士", "將"]
const SOLDIER := 0
const CANNON := 1
const GUARD := 2
const GENERAL := 3
## Outer radius of each piece type; sizes alone already tell the roles apart.
const RADIUS = PieceVisual.RADIUS
const LAYER_NAMES := {1: "上層 z=+1", 0: "中層 z=0", -1: "下層 z=-1"}

const SPACING := 1.0
const PICK_RADIUS := 0.34
const DRAG_THRESHOLD := 6.0
const DEFAULT_YAW := deg_to_rad(30.0)
const DEFAULT_PITCH := deg_to_rad(26.0)
const ISO_YAW := deg_to_rad(45.0)
const ISO_PITCH := deg_to_rad(35.264)
const DEFAULT_DIST := 6.2
const PITCH_LIMIT := deg_to_rad(80.0)

var font: Font

## Layer spread: 1.0 = a true cube; larger pulls the layers apart vertically.
var explode := 1.4
## null = all layers; otherwise only that layer is solid and clickable.
var focus_layer = null

## Display settings (set by main.gd, then call apply_settings()).
## team_mark: "ring" (赤 solid outline, 青 dashed), "brightness" (赤 matte dark,
## 青 glossy light) or "none" (colour only).
var team_mark := "ring"
var show_glyphs := true
var show_coordinates := false
var reduce_motion := false

var _vp: SubViewport
var _tex: TextureRect
var _cam: Camera3D
var _env: Environment
var _sky_mat: ShaderMaterial
var _world: Node3D
var _edges: Array = []          # [MeshInstance3D, Vector3i a, Vector3i b]
var _edge_mat: StandardMaterial3D
var _edge_dim_mat: StandardMaterial3D
var _hover_halo: MeshInstance3D
var _throne: Node3D
var _throne_spin: Node3D
var _layer_labels := {}
var _nodes := {}          # Vector3i -> Dictionary of scene parts
var _state := {}          # last state passed to show_state()
var _prev_types := {}     # Vector3i -> [owner, type] shown last time
var _occluders := {}      # Vector3i -> true while faded for visibility
var _ring_tex := {}       # "solid" / "dashed" / "glow" -> Texture2D

var _yaw := DEFAULT_YAW
var _pitch := DEFAULT_PITCH
var _dist := DEFAULT_DIST
var _press_pos := Vector2.ZERO
var _left_down := false
var _dragging := false
var _hovered = null
var _time := 0.0

var _coord_label: Label
var _focus_buttons := {}
var _spread_slider: HSlider
var _interface_visible := false


func _ready() -> void:
	clip_contents = true
	mouse_filter = MOUSE_FILTER_STOP
	_ring_tex = {"solid": _make_ring_texture(false), "dashed": _make_ring_texture(true),
		"glow": _make_glow_texture()}
	_build_viewport()
	_build_world()
	_build_toolbar()
	resized.connect(_sync_viewport_size)
	_sync_viewport_size()
	_update_camera()
	_layout_nodes()
	apply_settings()


func _process(dt: float) -> void:
	# The texture is drawn at screen resolution, so keep the render size in step
	# with window size, stretch and zoom.
	_sync_viewport_size()
	if reduce_motion:
		return
	_time += dt
	if _throne.visible:
		_throne_spin.rotation.y = _time * 0.6
	var pulse := 0.5 + 0.5 * sin(_time * 3.0)
	for p in _nodes:
		var parts: Dictionary = _nodes[p]
		if parts.aura.visible:
			parts.aura.modulate.a = parts.aura_alpha * (0.6 + 0.4 * pulse)
		if parts.selected:
			parts.piece.scale = Vector3.ONE * (1.0 + 0.06 * pulse)


# --------------------------------------------------------------------------
# Construction
# --------------------------------------------------------------------------

func _build_viewport() -> void:
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE
	_vp.gui_disable_input = true
	add_child(_vp)

	_tex = TextureRect.new()
	_tex.texture = _vp.get_texture()
	_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tex.stretch_mode = TextureRect.STRETCH_SCALE
	_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tex.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_tex)


func _build_world() -> void:
	_world = Node3D.new()
	_vp.add_child(_world)

	# Scenery: a large sphere coloured by view direction (see valley_sky.gdshader).
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = SKY_SHADER
	_sky_mat.set_shader_parameter("panorama", VALLEY_PANORAMA)
	_sky_mat.render_priority = -128   # opaque and first: never painted over labels or shells
	var dome := SphereMesh.new()
	dome.radius = 80.0
	dome.height = 160.0
	dome.radial_segments = 48
	dome.rings = 24
	var backdrop := MeshInstance3D.new()
	backdrop.mesh = dome
	backdrop.material_override = _sky_mat
	backdrop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(backdrop)
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color("#B7C4BF")
	# The board has its own steady light, independent of the scenery.
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_energy = 0.6
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_cam = Camera3D.new()
	_cam.environment = _env
	_cam.fov = 45.0
	_cam.far = 200.0
	_world.add_child(_cam)

	var key := DirectionalLight3D.new()
	key.rotation = Vector3(deg_to_rad(-50), deg_to_rad(35), 0)
	key.light_energy = 1.1
	key.light_color = Color("#FFF4E0")
	_world.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation = Vector3(deg_to_rad(25), deg_to_rad(-150), 0)   # from below: the underside stays readable
	fill.light_energy = 0.45
	fill.light_color = Color("#D6E6E4")
	_world.add_child(fill)

	# Lattice: thin brass rods, one per orthogonal edge. No base, no plates.
	_edge_mat = StandardMaterial3D.new()
	_edge_mat.metallic = 0.75
	_edge_mat.roughness = 0.35
	_edge_dim_mat = StandardMaterial3D.new()
	_edge_dim_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_edge_dim_mat.metallic = 0.75
	_edge_dim_mat.roughness = 0.35
	var rod := CylinderMesh.new()
	rod.top_radius = 0.013
	rod.bottom_radius = 0.013
	rod.height = 1.0
	rod.radial_segments = 8
	rod.rings = 1
	for p in Board.all_nodes():
		for d in Board.ORTHO_DIRS:
			var q: Vector3i = p + d
			if Board.in_bounds(q) and (d.x + d.y + d.z) > 0:
				var mi := MeshInstance3D.new()
				mi.mesh = rod
				mi.material_override = _edge_mat
				_world.add_child(mi)
				_edges.append([mi, p, q])

	for z in [1, 0, -1]:
		var l := _label3d(LAYER_NAMES[z], 40, Color(1, 1, 1, 0.75))
		_world.add_child(l)
		_layer_labels[z] = l

	for p in Board.all_nodes():
		_nodes[p] = _build_node(p)

	_throne = _build_throne()
	_world.add_child(_throne)

	_hover_halo = _halo(0.38, Color(1, 1, 1, 0.2))
	_hover_halo.visible = false
	_world.add_child(_hover_halo)

	for axis in ["x", "y"]:
		var a := _label3d("+" + axis, 32, Color(1, 1, 1, 0.5))
		a.name = "axis_" + axis
		_world.add_child(a)


## The throne: a brass gimbal of two rings, one level and one turning slowly,
## so it reads the same from every side and never looks like an ordinary node.
func _build_throne() -> Node3D:
	var root := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.metallic = 0.85
	mat.roughness = 0.25
	mat.emission_enabled = true
	mat.emission_energy_multiplier = 0.35
	root.set_meta("mat", mat)
	var flat := MeshInstance3D.new()
	var t1 := TorusMesh.new()
	t1.inner_radius = 0.33
	t1.outer_radius = 0.37
	t1.rings = 48
	flat.mesh = t1
	flat.material_override = mat
	root.add_child(flat)
	_throne_spin = Node3D.new()
	root.add_child(_throne_spin)
	var upright := MeshInstance3D.new()
	var t2 := TorusMesh.new()
	t2.inner_radius = 0.33
	t2.outer_radius = 0.36
	t2.rings = 48
	upright.mesh = t2
	upright.material_override = mat
	upright.rotation.x = PI / 2.0
	_throne_spin.add_child(upright)
	root.visible = false
	return root


func _build_node(p: Vector3i) -> Dictionary:
	var root := Node3D.new()
	_world.add_child(root)
	var parts := {"root": root, "selected": false, "aura_alpha": 0.0}

	# Node marker: a small brass bead.
	var dot_mat := StandardMaterial3D.new()
	dot_mat.metallic = 0.7
	dot_mat.roughness = 0.4
	var dot := _mesh(_sphere(0.055 if Board.is_corner(p) else 0.045), dot_mat)
	root.add_child(dot)
	parts.dot = dot
	parts.dot_mat = dot_mat

	var move_dot := _mesh(_sphere(0.09), _unshaded(Color.WHITE))
	root.add_child(move_dot)
	parts.move_dot = move_dot

	# The piece: every type is built once and shown as needed.
	var piece := Node3D.new()
	root.add_child(piece)
	parts.piece = piece
	parts.types = _build_piece_types(piece)

	var mark := Sprite3D.new()
	mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	mark.shaded = false
	mark.transparent = true
	mark.render_priority = 5
	piece.add_child(mark)
	parts.mark = mark

	var aura := Sprite3D.new()
	aura.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	aura.shaded = false
	aura.transparent = true
	aura.texture = _ring_tex.glow
	aura.pixel_size = (RADIUS[GUARD] * 2.0 * 1.7) / _ring_tex.glow.get_width()
	aura.render_priority = 4
	root.add_child(aura)
	parts.aura = aura

	var glyph := _label3d("", 52, Color.WHITE)
	root.add_child(glyph)
	parts.glyph = glyph

	var tag := _label3d("", 34, Color.WHITE)
	root.add_child(tag)
	parts.tag = tag

	var halo := _halo(0.36, Color.WHITE)
	root.add_child(halo)
	parts.halo = halo
	return parts


## Reusable v0.2 jade / glass / aged-gold visuals; display types only.
func _build_piece_types(parent: Node3D) -> Array:
	var types: Array = []
	for type in 4:
		types.append(PieceVisual.build(parent, type))
	return types


func _build_toolbar() -> void:
	var bar := HBoxContainer.new()
	bar.name = "ViewToolbar"
	bar.position = Vector2(10, 8)
	bar.add_theme_constant_override("separation", 6)
	add_child(bar)
	var reset := Button.new()
	reset.text = "重設視角"
	reset.pressed.connect(reset_view)
	bar.add_child(reset)
	var iso := Button.new()
	iso.text = "等角"
	iso.tooltip_text = "固定等角視圖：三層同時可見"
	iso.pressed.connect(iso_view)
	bar.add_child(iso)

	bar.add_child(_small_label("　層距"))
	_spread_slider = HSlider.new()
	_spread_slider.min_value = 1.0
	_spread_slider.max_value = 2.6
	_spread_slider.step = 0.05
	_spread_slider.value = explode
	_spread_slider.custom_minimum_size = Vector2(120, 0)
	_spread_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_spread_slider.value_changed.connect(func(v):
		explode = v
		_layout_nodes()
		_update_camera())
	bar.add_child(_spread_slider)

	bar.add_child(_small_label("　顯示"))
	var group := ButtonGroup.new()
	for entry in [["全部", null], ["上", 1], ["中", 0], ["下", -1]]:
		var b := Button.new()
		b.text = entry[0]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = entry[1] == null
		var layer = entry[1]
		b.pressed.connect(func(): set_focus_layer(layer))
		bar.add_child(b)
		_focus_buttons[entry[1]] = b

	_coord_label = Label.new()
	_coord_label.add_theme_font_size_override("font_size", 16)
	_coord_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	_coord_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_coord_label.add_theme_constant_override("outline_size", 6)
	_coord_label.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_coord_label)
	_coord_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 10)
	var help := Label.new()
	help.text = "左鍵點選　拖曳旋轉（可從下方仰視）　滾輪縮放"
	help.add_theme_font_size_override("font_size", 15)
	help.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	help.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	help.add_theme_constant_override("outline_size", 6)
	help.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(help)
	help.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 10)


## Reserve visual room for the floating interface without changing orbit state.
func set_interface_visible(shown: bool) -> void:
	_interface_visible = shown
	_cam.h_offset = 1.15 if shown else 0.0
	_cam.v_offset = 0.55 if shown else 0.0
	get_node("ViewToolbar").position = Vector2(18, 210) if shown else Vector2(18, 18)
	_update_camera()


# --------------------------------------------------------------------------
# Helpers for meshes, materials and textures
# --------------------------------------------------------------------------

func _sphere(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 32
	m.rings = 16
	return m


func _mesh(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	return mi


func _unshaded(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	if c.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


## A see-through shell drawn from the inside only, so it glows behind a piece
## instead of covering it.
func _halo(r: float, c: Color) -> MeshInstance3D:
	var m := _unshaded(Color(c, 0.4) if c.a >= 1.0 else c)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_FRONT
	return _mesh(_sphere(r), m)


func _label3d(text: String, size: int, c: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	if font:
		l.font = font
	l.font_size = size
	l.pixel_size = 0.004
	l.modulate = c
	l.outline_size = 12
	l.outline_modulate = Color(0.08, 0.1, 0.1, 0.9)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	return l


func _small_label(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 16)
	l.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 6)
	return l


## White outline ring for the team mark; dashed for 青方, solid for 赤方.
## Billboarded, so it looks the same from every angle.
func _make_ring_texture(dashed: bool) -> Texture2D:
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := Vector2(n, n) / 2.0
	for y in n:
		for x in n:
			var v := Vector2(x + 0.5, y + 0.5) - c
			var r := v.length() / (n / 2.0)
			var a := clampf(1.0 - absf(r - 0.9) / 0.06, 0.0, 1.0)
			if dashed:
				var ang := fposmod(atan2(v.y, v.x), TAU / 10.0) / (TAU / 10.0)
				if ang > 0.55:
					a = 0.0
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


## Soft glowing ring for the Guard's protection aura.
func _make_glow_texture() -> Texture2D:
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := Vector2(n, n) / 2.0
	for y in n:
		for x in n:
			var r := (Vector2(x + 0.5, y + 0.5) - c).length() / (n / 2.0)
			var a := exp(-pow((r - 0.8) / 0.12, 2.0))
			img.set_pixel(x, y, Color(1, 1, 1, clampf(a, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


# --------------------------------------------------------------------------
# Layout, camera and viewport sizing
# --------------------------------------------------------------------------

func world_pos(p: Vector3i) -> Vector3:
	return Vector3(p.x, p.z * explode, -p.y) * SPACING


func _layout_nodes() -> void:
	for p in _nodes:
		_nodes[p].root.position = world_pos(p)
	for e in _edges:
		var a := world_pos(e[1])
		var b := world_pos(e[2])
		var mi: MeshInstance3D = e[0]
		var dir := b - a
		var up := dir.normalized()
		var side := Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
		var x := side.cross(up).normalized()
		var z := x.cross(up).normalized()
		mi.transform = Transform3D(Basis(x, up * dir.length(), z), (a + b) / 2.0)
	for z in _layer_labels:
		_layer_labels[z].position = world_pos(Vector3i(-1, -1, z)) + Vector3(-0.95, 0, 0.6)
	var ax = _world.get_node_or_null("axis_x")
	if ax:
		ax.position = world_pos(Vector3i(1, -1, -1)) + Vector3(0.6, -0.25, 0.35)
	var ay = _world.get_node_or_null("axis_y")
	if ay:
		ay.position = world_pos(Vector3i(1, 1, -1)) + Vector3(0.35, -0.25, -0.5)
	if _throne.visible:
		_throne.position = world_pos(_throne.get_meta("pos"))
	if _hovered != null:
		_hover_halo.position = world_pos(_hovered)


func _update_camera() -> void:
	var dir := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch))
	# Back the camera off as the layers spread so the whole lattice stays in view.
	_cam.position = dir * _dist * (1.0 + (explode - 1.0) * 0.55) * (1.32 if _interface_visible else 1.0)
	# World up stays fixed (§2.2): no accidental roll, even when looking up from below.
	_cam.look_at(Vector3.ZERO, Vector3.UP)
	if not _state.is_empty():
		_update_occlusion()


func reset_view() -> void:
	_yaw = DEFAULT_YAW
	_pitch = DEFAULT_PITCH
	_dist = DEFAULT_DIST
	_update_camera()


func iso_view() -> void:
	_yaw = ISO_YAW
	_pitch = ISO_PITCH
	_update_camera()


## Orbit to a given angle (degrees); negative pitch looks up from below.
func set_view(yaw_deg: float, pitch_deg: float) -> void:
	_yaw = deg_to_rad(yaw_deg)
	_pitch = clampf(deg_to_rad(pitch_deg), -PITCH_LIMIT, PITCH_LIMIT)
	_update_camera()


func set_explode(v: float) -> void:
	_spread_slider.value = v   # updates layout and camera through the signal


func set_focus_layer(layer) -> void:
	focus_layer = layer
	if _focus_buttons.has(layer):
		_focus_buttons[layer].set_pressed_no_signal(true)
	_repaint()


func _render_scale() -> float:
	var s := get_global_transform_with_canvas().get_scale() * get_viewport().get_final_transform().get_scale()
	return maxf(s.x, 0.01)


func _sync_viewport_size() -> void:
	var want := Vector2i((size * _render_scale()).round())
	want = want.clamp(Vector2i.ONE, Vector2i(8192, 8192))
	if _vp.size != want:
		_vp.size = want


# --------------------------------------------------------------------------
# Settings and state display
# --------------------------------------------------------------------------

## Re-read palette and display settings.
func apply_settings() -> void:
	for label in _layer_labels.values():
		label.visible = show_coordinates
	for axis in ["x", "y"]:
		_world.get_node("axis_" + axis).visible = show_coordinates
	_coord_label.visible = show_coordinates
	var pal := Palette.colors()
	_sky_mat.set_shader_parameter("anim_speed", 0.0 if reduce_motion else 1.0)
	_sky_mat.set_shader_parameter("accessibility_contrast", 1.0 if Palette.high_contrast else 0.0)
	_sky_mat.set_shader_parameter("ink", pal.ink)
	_sky_mat.set_shader_parameter("mist", pal.mist)
	_sky_mat.set_shader_parameter("cloud", pal.cloud)
	_env.ambient_light_color = pal.cloud
	_edge_mat.albedo_color = pal.brass
	_edge_dim_mat.albedo_color = Color(pal.brass, 0.15)
	var tm: StandardMaterial3D = _throne.get_meta("mat")
	tm.albedo_color = pal.brass
	tm.emission = pal.brass
	if reduce_motion:
		_throne_spin.rotation.y = 0.6
	_repaint()


func _repaint() -> void:
	show_state(_state)


## state: Vector3i -> {owner, type, highlight, throne, protected, blocking, forbidden}
func show_state(state: Dictionary) -> void:
	_state = state
	var pal := Palette.colors()
	_throne.visible = false
	_update_occlusion(false)
	for p in _nodes:
		var parts: Dictionary = _nodes[p]
		var s: Dictionary = state.get(p, {})
		var owner_id: int = s.get("owner", -1)
		var type: int = s.get("type", -1)
		var hl: String = s.get("highlight", "")
		var dim: bool = focus_layer != null and p.z != focus_layer
		var alpha := 0.12 if dim else (0.28 if _occluders.has(p) else 1.0)

		# Appointment reveal (§3.3): a soldier turning into a General or Guard.
		var prev: Array = _prev_types.get(p, [-1, -1])
		if owner_id >= 0 and prev[0] == owner_id and prev[1] == SOLDIER and type in [GENERAL, GUARD]:
			_play_transform(parts)
		_prev_types[p] = [owner_id, type]

		parts.piece.visible = owner_id >= 0
		if owner_id >= 0:
			_paint_piece(parts, owner_id, type, alpha, pal)

		parts.dot.visible = owner_id < 0
		var dot_c: Color = pal.brass.darkened(0.25)
		if s.get("forbidden", false):
			dot_c = Color("#8E7BA8")
		parts.dot_mat.albedo_color = Color(dot_c, alpha)
		parts.dot_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if alpha < 1.0 \
			else BaseMaterial3D.TRANSPARENCY_DISABLED

		var r: float = RADIUS[type] if owner_id >= 0 else 0.1
		parts.glyph.text = GLYPHS[type] if owner_id >= 0 and show_glyphs else ""
		parts.glyph.position.y = r + 0.16
		parts.glyph.modulate = Color(1, 1, 1, minf(alpha, 1.0) if alpha < 1.0 else 0.95)
		parts.glyph.outline_modulate = Color(0.08, 0.1, 0.1, 0.9 * alpha)

		# Guard protection (§3.3): an aura around the Guard, no linking path.
		var prot: bool = s.get("protected", false)
		parts.aura.visible = prot and not dim
		parts.aura_alpha = 0.95
		parts.aura.modulate = Color(pal.protect, parts.aura_alpha)

		var tag := ""
		var tag_color: Color = pal.protect
		if prot:
			tag = "保"
		if s.get("blocking", false):
			tag = "保封"
			tag_color = pal.brass
		if s.get("awakened", false):
			tag = "覺"
			tag_color = pal.brass
		if s.get("forbidden", false):
			tag = "禁"
			tag_color = Color("#B9A8D3")
		parts.tag.text = tag
		parts.tag.modulate = Color(tag_color, 0.15 if dim else 1.0)
		parts.tag.position.y = -(r + 0.13)

		if s.get("throne", false):
			_throne.visible = true
			_throne.set_meta("pos", p)
			_throne.position = world_pos(p)

		var dot_kind := hl in ["move", "formation"] and owner_id < 0
		parts.move_dot.visible = dot_kind and not dim
		if dot_kind:
			parts.move_dot.material_override.albedo_color = Palette.highlight(hl)
			parts.move_dot.scale = Vector3.ONE * (1.45 if hl == "formation" else 1.0)
		# "flash" marks a just-captured spot and stays visible even in a dimmed layer.
		var show_halo := hl != "" and hl != "move" and (not dim or hl == "flash")
		parts.halo.visible = show_halo
		if show_halo:
			var hr := maxf(0.36, r + 0.1)
			parts.halo.material_override.albedo_color = Color(Palette.highlight(hl), 0.38 if hl in ["last", "pick"] else 0.48)
			parts.halo.scale = Vector3.ONE * (hr / 0.36) * (1.15 if hl == "flash" else 1.0)
		parts.selected = hl == "select" and owner_id >= 0
		if not parts.selected:
			parts.piece.scale = Vector3.ONE


func _paint_piece(parts: Dictionary, owner_id: int, type: int, alpha: float, pal: Dictionary) -> void:
	var team: Color = pal.team[owner_id]
	var roughness_shift := 0.0
	if team_mark == "brightness":
		# 赤方 darker and matte, 青方 lighter and glossy: readable without colour.
		if owner_id == 0:
			team = team.darkened(0.3)
			roughness_shift = 0.35
		else:
			team = team.lightened(0.25)
			roughness_shift = -0.3
	for i in parts.types.size():
		var t: Dictionary = parts.types[i]
		t.node.visible = i == type
		if i != type:
			continue
		PieceVisual.paint(t, team, pal.brass, alpha, roughness_shift)
	var mark: Sprite3D = parts.mark
	mark.visible = team_mark == "ring"
	if mark.visible:
		mark.texture = _ring_tex.solid if owner_id == 0 else _ring_tex.dashed
		mark.pixel_size = (RADIUS[type] * 2.0 * 1.32) / mark.texture.get_width()
		mark.modulate = Color(pal.cloud, 0.9 * alpha)


# --------------------------------------------------------------------------
# Occlusion: fade pieces that hide the node under the cursor or the selection
# --------------------------------------------------------------------------

func _update_occlusion(repaint := true) -> void:
	var target = _hovered
	if target == null:
		for p in _state:
			if _state[p].get("highlight", "") == "select":
				target = p
	var fresh := {}
	if target != null:
		var o := _cam.global_position
		var tp := world_pos(target)
		var dir := (tp - o).normalized()
		var t_target := (tp - o).length()
		for p in _nodes:
			if p == target or _state.get(p, {}).get("owner", -1) < 0:
				continue
			var c := world_pos(p)
			var t := (c - o).dot(dir)
			if t > 0.0 and t < t_target - 0.25 and (o + dir * t).distance_to(c) < 0.36:
				fresh[p] = true
	if fresh != _occluders:
		_occluders = fresh
		if repaint:
			_repaint()


# --------------------------------------------------------------------------
# Short effects (§5). Each one follows an engine result; none predicts one.
# --------------------------------------------------------------------------

func _play_transform(parts: Dictionary) -> void:
	if reduce_motion:
		return
	var piece: Node3D = parts.piece
	piece.scale = Vector3.ONE * 0.55
	var tw := create_tween()
	tw.tween_property(piece, "scale", Vector3.ONE, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## A removed piece dissolves outwards; a cannon target also gets a core flash.
func play_removal(p: Vector3i, owner_id: int, type: int) -> void:
	if reduce_motion or type < 0:
		return
	var pal := Palette.colors()
	var ghost := _mesh(_sphere(RADIUS[type]), _unshaded(Color(pal.team[owner_id], 0.75)))
	ghost.position = world_pos(p)
	_world.add_child(ghost)
	var core := _mesh(_sphere(RADIUS[type] * 0.5), _unshaded(Color(pal.cloud, 0.95)))
	core.position = ghost.position
	_world.add_child(core)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(ghost, "scale", Vector3.ONE * 1.9, 0.5).set_ease(Tween.EASE_OUT)
	tw.tween_property(ghost.material_override, "albedo_color:a", 0.0, 0.5)
	tw.tween_property(core, "scale", Vector3.ONE * 0.1, 0.3)
	tw.tween_property(core.material_override, "albedo_color:a", 0.0, 0.3)
	tw.chain().tween_callback(func():
		ghost.queue_free()
		core.queue_free())


## Brief beams along node pairs, e.g. the two orthogonal lines of an
## encirclement or a completed three-soldier line.
func play_beams(pairs: Array, kind := "danger") -> void:
	if reduce_motion:
		return
	var col: Color = Palette.colors()[kind]
	for pr in pairs:
		var a := world_pos(pr[0])
		var b := world_pos(pr[1])
		var rod := CylinderMesh.new()
		rod.top_radius = 0.03
		rod.bottom_radius = 0.03
		rod.height = 1.0
		var mi := _mesh(rod, _unshaded(Color(col, 0.9)))
		var dir := b - a
		var up := dir.normalized()
		var side := Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
		var x := side.cross(up).normalized()
		var z := x.cross(up).normalized()
		mi.transform = Transform3D(Basis(x, up * dir.length(), z), (a + b) / 2.0)
		_world.add_child(mi)
		var tw := create_tween()
		tw.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.8).set_delay(0.25)
		tw.tween_callback(mi.queue_free)


# --------------------------------------------------------------------------
# Input: picking and orbiting
# --------------------------------------------------------------------------

func _to_viewport(local: Vector2) -> Vector2:
	return local * Vector2(_vp.size) / size


## Nearest node under the given local point, or null. The hit area is larger
## than the drawn piece, as §2.2 asks.
func pick(local: Vector2):
	var vp_pt := _to_viewport(local)
	var origin := _cam.project_ray_origin(vp_pt)
	var dir := _cam.project_ray_normal(vp_pt)
	var best = null
	var best_t := INF
	for p in _nodes:
		if focus_layer != null and p.z != focus_layer:
			continue
		var c := world_pos(p)
		var t := (c - origin).dot(dir)
		if t <= 0.0:
			continue
		var closest := origin + dir * t
		if closest.distance_to(c) <= PICK_RADIUS and t < best_t:
			best_t = t
			best = p
	return best


## Where a node appears, in this control's local coordinates.
func node_local_point(p: Vector3i) -> Vector2:
	return _cam.unproject_position(world_pos(p)) * size / Vector2(_vp.size)


func _set_hover(p) -> void:
	if p == _hovered:
		return
	_hovered = p
	_hover_halo.visible = p != null
	if p != null:
		_hover_halo.position = world_pos(p)
		_coord_label.text = "節點 (%d, %d, %d)" % [p.x, p.y, p.z]
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
	else:
		_coord_label.text = ""
		mouse_default_cursor_shape = CURSOR_ARROW
	_update_occlusion()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if event.pressed:
					_left_down = true
					_dragging = false
					_press_pos = event.position
				else:
					if _left_down and not _dragging:
						var p = pick(event.position)
						if p != null:
							clicked.emit(p)
					_left_down = false
					_dragging = false
					mouse_default_cursor_shape = CURSOR_POINTING_HAND if _hovered != null else CURSOR_ARROW
				accept_event()
			MOUSE_BUTTON_WHEEL_UP:
				if event.pressed:
					_dist = clampf(_dist * 0.9, 3.0, 14.0)
					_update_camera()
				accept_event()
			MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					_dist = clampf(_dist / 0.9, 3.0, 14.0)
					_update_camera()
				accept_event()
	elif event is InputEventMouseMotion:
		var orbit := false
		if event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
			orbit = true
		elif _left_down and (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			# A drag past the threshold rotates and never places a piece.
			if not _dragging and event.position.distance_to(_press_pos) > DRAG_THRESHOLD:
				_dragging = true
			orbit = _dragging
		if orbit:
			mouse_default_cursor_shape = CURSOR_DRAG
			_yaw -= event.relative.x * 0.008
			_pitch = clampf(_pitch + event.relative.y * 0.008, -PITCH_LIMIT, PITCH_LIMIT)
			_set_hover(null)
			_update_camera()
		else:
			_set_hover(pick(event.position))
		accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_set_hover(null)
