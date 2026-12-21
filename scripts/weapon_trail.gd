class_name WeaponTrail
extends MeshInstance3D

@export var max_points: int = 16
@export var trail_color: Color = Color(1.0, 0.78, 0.35)
@export var edge_color: Color = Color(0.95, 0.25, 0.12)

var active: bool = false
var _base_points: Array[Vector3] = []
var _tip_points: Array[Vector3] = []
var _imm: ImmediateMesh
var _mat: ShaderMaterial

func _ready() -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_imm = ImmediateMesh.new()
	mesh = _imm

	_mat = ShaderMaterial.new()
	var sh = load("res://shaders/blade_trail.gdshader")
	if sh:
		_mat.shader = sh
		_mat.set_shader_parameter("trail_color", trail_color)
		_mat.set_shader_parameter("edge_color", edge_color)
		_mat.set_shader_parameter("intensity", 2.8)
	material_override = _mat

func set_colors(core: Color, edge: Color) -> void:
	trail_color = core
	edge_color = edge
	if _mat:
		_mat.set_shader_parameter("trail_color", core)
		_mat.set_shader_parameter("edge_color", edge)

func record_point(base_world: Vector3, tip_world: Vector3) -> void:
	if active:
		_base_points.push_front(base_world)
		_tip_points.push_front(tip_world)
		while _base_points.size() > max_points:
			_base_points.pop_back()
			_tip_points.pop_back()
	else:
		if _base_points.size() > 0:
			_base_points.pop_back()
			_tip_points.pop_back()
			if _base_points.size() > 0:
				_base_points.pop_back()
				_tip_points.pop_back()
	_rebuild_mesh()

func clear_trail() -> void:
	_base_points.clear()
	_tip_points.clear()
	if _imm:
		_imm.clear_surfaces()

func _rebuild_mesh() -> void:
	_imm.clear_surfaces()
	var count := _base_points.size()
	if count < 2:
		return
	_imm.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in range(count):
		var u := float(i) / float(count - 1)
		_imm.surface_set_uv(Vector2(u, 0.0))
		_imm.surface_add_vertex(_base_points[i])
		_imm.surface_set_uv(Vector2(u, 1.0))
		_imm.surface_add_vertex(_tip_points[i])
	_imm.surface_end()
