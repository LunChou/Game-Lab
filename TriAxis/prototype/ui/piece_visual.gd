## Jade / glass / aged gold, Piece Design v0.2. Presentation only.
## One shared sphere mesh; each instance owns its materials so fades stay local.
extends RefCounted

const JADE = preload("res://ui/piece_jade.gdshader")
const GLASS = preload("res://ui/piece_glass.gdshader")
## Suggested diameters × 1.2 for readability at the existing camera distance.
const RADIUS := [0.156, 0.192, 0.204, 0.252]
## Order is Soldier, Cannon, Guard, General (same public display types as board3d).
const STYLE := [
	{"core": 1.0, "shade": 1.0, "glow": 0.0, "rough": 0.30},
	{"core": 0.36, "shade": 1.0, "glow": 0.7, "rough": 0.23,
		"opacity": 0.13, "edge": 0.28, "glass_rough": 0.09,
		"rings": Vector2(0.70, -1.0), "width": 0.028},
	{"core": 0.52, "shade": 0.72, "glow": 0.0, "rough": 0.34,
		"opacity": 0.23, "edge": 0.43, "glass_rough": 0.18,
		"rings": Vector2(0.70, -1.0), "width": 0.068},
	{"core": 0.64, "shade": 0.90, "glow": 0.0, "rough": 0.28,
		"opacity": 0.18, "edge": 0.36, "glass_rough": 0.12,
		"rings": Vector2(0.60, 0.79), "width": 0.052},
]

static var _sphere: SphereMesh


static func build(parent: Node3D, type: int) -> Dictionary:
	if _sphere == null:
		_sphere = SphereMesh.new()
		_sphere.radius = 1.0
		_sphere.height = 2.0
		_sphere.radial_segments = 64
		_sphere.rings = 32
	var style: Dictionary = STYLE[type]
	var visual := {"node": Node3D.new(), "layers": [], "type": type}
	parent.add_child(visual.node)
	var core := ShaderMaterial.new()
	core.shader = JADE
	core.set_shader_parameter("jade_roughness", style.rough)
	core.set_shader_parameter("core_glow", style.glow)
	core.set_shader_parameter("shade", style.shade)
	_add(visual, core, RADIUS[type] * style.core)
	if type != 0:
		var shell := ShaderMaterial.new()
		shell.shader = GLASS
		# All cores first, then shells. Depth testing remains enabled.
		shell.render_priority = 1
		shell.set_shader_parameter("face_opacity", style.opacity)
		shell.set_shader_parameter("edge_opacity", style.edge)
		shell.set_shader_parameter("glass_roughness", style.glass_rough)
		shell.set_shader_parameter("inlay_radii", style.rings)
		shell.set_shader_parameter("inlay_width", style.width)
		_add(visual, shell, RADIUS[type])
	return visual


static func _add(visual: Dictionary, material: ShaderMaterial, radius: float) -> void:
	var mesh := MeshInstance3D.new()
	mesh.mesh = _sphere
	mesh.material_override = material
	mesh.scale = Vector3.ONE * radius
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visual.node.add_child(mesh)
	visual.layers.append({"mesh": mesh, "mat": material})


static func paint(visual: Dictionary, team: Color, gold: Color, opacity: float,
		roughness_shift: float = 0.0) -> void:
	for layer in visual.layers:
		var material: ShaderMaterial = layer.mat
		material.set_shader_parameter("team_color", team)
		material.set_shader_parameter("visibility", opacity)
		material.set_shader_parameter("roughness_shift", roughness_shift)
		if material.shader == GLASS:
			material.set_shader_parameter("gold_color", gold)
