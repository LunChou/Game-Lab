## Real Compatibility-renderer review. Uses the production piece builder and
## existing board lights/camera; the display-only fixture never changes rules.
## godot --path TriAxis/prototype --script res://tests/visual_review.gd -- <out_dir>
extends SceneTree

const BoardView = preload("res://ui/board3d.gd")
const PieceVisual = preload("res://ui/piece_visual.gd")
const Palette = preload("res://ui/palette.gd")
var board
var out_dir := "user://visual-review"
var heading: Label
var subtitle: Label
var content: HBoxContainer
var reference: VBoxContainer
var gallery: Node3D
var examples: Array = []
var failures := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1600, 1000)
	var background := ColorRect.new()
	background.color = Color("#172120")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(background)
	var layout := VBoxContainer.new()
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout.offset_left = 24
	layout.offset_right = -24
	layout.offset_top = 20
	layout.offset_bottom = -20
	layout.add_theme_constant_override("separation", 12)
	root.add_child(layout)
	heading = Label.new()
	heading.add_theme_font_size_override("font_size", 30)
	layout.add_child(heading)
	subtitle = Label.new()
	subtitle.add_theme_font_size_override("font_size", 17)
	layout.add_child(subtitle)
	content = HBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 20)
	layout.add_child(content)
	board = BoardView.new()
	board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(board)
	board.show_glyphs = false
	board.team_mark = "none"
	board.reduce_motion = true
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _frames(count := 5) -> void:
	for i in count:
		await process_frame


func _shot(name: String) -> void:
	await _frames()
	await RenderingServer.frame_post_draw
	var result := root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	_check(result == OK, "Could not save " + name)
	print("saved ", name)


func _run() -> void:
	await _frames()
	board.apply_settings()
	var state := {}
	var positions := [Vector3i(-1,-1,1), Vector3i(1,-1,1), Vector3i(-1,1,0), Vector3i(1,1,0),
		Vector3i(-1,-1,0), Vector3i(1,-1,0), Vector3i(-1,1,-1), Vector3i(1,1,-1)]
	var roles := [3, 2, 1, 0]
	for i in 8:
		state[positions[i]] = {"owner": i / 4, "type": roles[i % 4]}
	board.show_state(state)
	board.set_explode(1.0)
	_check(board._nodes.size() == 27, "Board must retain 27 nodes")
	for layer in [1, 0, -1]:
		board.set_focus_layer(layer)
		await _frames()
		for p in board._nodes:
			_check(board._nodes[p].root.position.is_equal_approx(board.world_pos(p)), "Node moved")
			if p.z == layer:
				_check(board.pick(board.node_local_point(p)) == p, "Cannot pick " + str(p))
	board.set_focus_layer(null)
	# Fading must affect jade, glass AND gold, and restore each instance independently.
	board.set_focus_layer(-1)
	var faded: Dictionary = board._nodes[positions[0]].types[3]
	for layer in faded.layers:
		_check(is_equal_approx(layer.mat.get_shader_parameter("visibility"), 0.12), "Layer fade missing")
	board.set_focus_layer(null)
	for layer in faded.layers:
		_check(is_equal_approx(layer.mat.get_shader_parameter("visibility"), 1.0), "Fade did not restore")
	heading.text = "TRIAXIS / Jade · Glass · Aged Gold"
	subtitle.text = "Production board • eight display fixtures • labels off • original lighting and background"
	for view in [["01_isometric", 45, 35.264], ["02_side", 90, 8],
		["03_above", 30, 72], ["04_below", 30, -55]]:
		board.set_view(view[1], view[2])
		await _shot(view[0])
	board.iso_view()
	board.set_explode(2.2)
	board.set_focus_layer(0)
	await _shot("05_layer_focus")
	board.set_focus_layer(null)
	board.set_explode(1.0)
	state[positions[1]]["protected"] = true
	state[positions[0]]["highlight"] = "select"
	board.team_mark = "ring"
	board.show_state(state)
	await _shot("06_state_marks")
	board.show_state({})
	# A separate eight-piece study in the SAME world, without gameplay geometry.
	for child in board._world.get_children():
		if child is GeometryInstance3D or child is Node3D and not child is Camera3D and not child is Light3D:
			child.hide()
	# Restore the original backdrop, which is the first child in the production world.
	board._world.get_child(0).show()
	for child in board.get_children():
		if child is Control and child != board._tex:
			child.hide()
	board._cam.position = Vector3(0, 0, 5.8)
	board._cam.look_at(Vector3.ZERO)
	gallery = Node3D.new()
	board._world.add_child(gallery)
	for owner in 2:
		for column in 4:
			var visual := PieceVisual.build(gallery, roles[column])
			visual.node.position = Vector3((column - 1.5) * 0.90, 0.62 - owner * 1.24, 0)
			visual.node.scale = Vector3.ONE * 1.5
			examples.append(visual)
	_paint_gallery()
	# Independent materials, shared immutable geometry.
	_check(examples[0].layers[0].mat != examples[4].layers[0].mat, "Materials shared across sides")
	_check(examples[0].layers[0].mesh.mesh == examples[4].layers[0].mesh.mesh, "Geometry not shared")
	heading.text = "PIECE STUDY / General · Guard · Cannon · Soldier"
	subtitle.text = "Top: red jade / Bottom: teal jade • double gold / thick gold / fine gold / solid jade • no bloom"
	await _shot("07_eight_roles")
	Palette.high_contrast = true
	_paint_gallery()
	await _shot("08_high_contrast")
	Palette.high_contrast = false
	_paint_gallery()
	var gray := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = "shader_type canvas_item; void fragment(){vec4 c=texture(TEXTURE,UV);float g=dot(c.rgb,vec3(0.2126,0.7152,0.0722));COLOR=vec4(vec3(g),c.a);}"
	gray.shader = shader
	board._tex.material = gray
	await _shot("09_grayscale")
	board._tex.material = null
	# Reference is the user's PNG, loaded directly with no image processing.
	reference = VBoxContainer.new()
	reference.custom_minimum_size.x = 570
	content.add_child(reference)
	var caption := Label.new()
	caption.text = "USER REFERENCE / material direction"
	reference.add_child(caption)
	var photo := TextureRect.new()
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	photo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var path := ProjectSettings.globalize_path("res://../ChatGPT Image Dec 24, 2026, 03_57_36 PM.png")
	var img := Image.load_from_file(path)
	_check(img != null, "Reference PNG missing")
	if img != null:
		photo.texture = ImageTexture.create_from_image(img)
	reference.add_child(photo)
	board._cam.position.z = 6.0
	subtitle.text = "Left: live 3D production materials / Right: supplied concept • original scene lighting retained"
	await _shot("10_reference_comparison")
	print("Visual review: ", failures, " failures")
	quit(1 if failures else 0)


func _paint_gallery() -> void:
	var pal := Palette.colors()
	for i in examples.size():
		PieceVisual.paint(examples[i], pal.team[i / 4], pal.brass, 1.0)
