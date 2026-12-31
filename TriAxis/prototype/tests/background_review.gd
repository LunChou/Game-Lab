## Background-only review, reusing the existing visual fixture and screenshot UI.
## godot --path TriAxis/prototype --script res://tests/background_review.gd -- <out_dir>
extends "res://tests/visual_review.gd"


func _run() -> void:
	await _frames()
	board.apply_settings()
	board.set_explode(1.0)
	var positions := [Vector3i(-1,-1,1), Vector3i(1,-1,1), Vector3i(-1,1,0), Vector3i(1,1,0),
		Vector3i(-1,-1,0), Vector3i(1,-1,0), Vector3i(-1,1,-1), Vector3i(1,1,-1)]
	var roles := [3, 2, 1, 0]
	var state := {}
	for i in 8:
		state[positions[i]] = {"owner": i / 4, "type": roles[i % 4]}
	board.show_state(state)
	heading.text = "TRIAXIS / Valley of Sovereignty"
	subtitle.text = "360-degree world-locked environment / existing board, pieces and lighting"
	for view in [["01_default", 30, 26], ["02_isometric", 45, 35.264],
		["03_east", 90, 20], ["04_south", 180, 20], ["05_west", 270, 20],
		["06_upward", 30, -55], ["07_downward", 30, 72],
		["08_texture_seam", 216, 10], ["09_zenith", 30, -80], ["10_nadir", 30, 80]]:
		board.set_view(view[1], view[2])
		await _shot(view[0])
	board.reset_view()
	Palette.high_contrast = true
	board.apply_settings()
	await _shot("11_high_contrast")
	Palette.high_contrast = false
	board.apply_settings()
	# Check only scenery pixels, excluding moving piece/UI state.
	for child in board._world.get_children():
		if child is GeometryInstance3D or child is Node3D and not child is Camera3D and not child is Light3D:
			child.hide()
	board._world.get_child(0).show()
	board.set_view(0, 20)
	await _frames()
	var first: Image = board._vp.get_texture().get_image()
	await _frames(15)
	var still: Image = board._vp.get_texture().get_image()
	_check(_sample_difference(first, still) < 0.0001, "Reduced motion did not freeze scenery")
	board.set_view(360, 20)
	await _frames()
	var full_turn: Image = board._vp.get_texture().get_image()
	var turn_error := _sample_difference(first, full_turn)
	_check(turn_error < 0.01, "Full rotation changed the environment")
	print("full-turn sampled pixel error: ", turn_error)
	for seam_yaw in [0.0, 216.0]:
		board.set_view(seam_yaw - 0.02, 0)
		await _frames()
		var left: Color = _centre_color()
		board.set_view(seam_yaw + 0.02, 0)
		await _frames()
		var right: Color = _centre_color()
		var delta := Vector3(left.r - right.r, left.g - right.g, left.b - right.b).length()
		_check(delta < 0.06, "Visible azimuth seam at " + str(seam_yaw))
		print("seam ", seam_yaw, " colour delta: ", delta)
	board.set_view(30, 35)
	board.reduce_motion = false
	board.apply_settings()
	await _shot("12_lake_motion")
	print("Background review: ", failures, " failures")
	quit(1 if failures else 0)


func _centre_color() -> Color:
	var img: Image = board._vp.get_texture().get_image()
	return img.get_pixel(img.get_width() / 2, img.get_height() / 2)


func _sample_difference(a: Image, b: Image) -> float:
	var largest := 0.0
	for y in 12:
		for x in 20:
			var px := int((x + 0.5) * a.get_width() / 20.0)
			var py := int((y + 0.5) * a.get_height() / 12.0)
			var ca := a.get_pixel(px, py)
			var cb := b.get_pixel(px, py)
			largest = maxf(largest, Vector3(ca.r - cb.r, ca.g - cb.g, ca.b - cb.b).length())
	return largest
