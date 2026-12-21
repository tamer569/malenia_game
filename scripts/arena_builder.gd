class_name ArenaBuilder
extends Node3D

const ARENA_RADIUS := 24.5

var water_material: ShaderMaterial
var _ripples: Array[Vector4] = []
var _ripple_idx: int = 0
var _time: float = 0.0

var petals_particles: GPUParticles3D
var rot_spores_particles: GPUParticles3D
var canopy_spot: SpotLight3D

func _ready() -> void:
	for i in range(16):
		_ripples.append(Vector4(0.0, 0.0, -100.0, 0.0))

	var stone_mat := _make_pbr_material(Color(0.24, 0.25, 0.22), 0.72, 0.05, 11, 0.035, 3.0)
	var wet_stone_mat := _make_pbr_material(Color(0.16, 0.17, 0.14), 0.28, 0.08, 22, 0.045, 2.5)
	var bark_mat := _make_pbr_material(Color(0.20, 0.16, 0.12), 0.86, 0.02, 33, 0.05, 4.2)
	var moss_mat := _make_pbr_material(Color(0.16, 0.23, 0.13), 0.90, 0.0, 44, 0.08, 3.2)

	_build_floor_and_collision(wet_stone_mat, stone_mat)
	_build_water_plane()
	_build_haligtree_roots_and_throne(bark_mat, moss_mat, stone_mat)
	_build_lilies_multimesh()
	_build_particles()

func _process(delta: float) -> void:
	_time += delta
	if water_material:
		water_material.set_shader_parameter("current_time", _time)

func add_water_ripple(world_pos: Vector3, strength: float = 1.0) -> void:
	if water_material == null:
		return
	_ripples[_ripple_idx] = Vector4(world_pos.x, world_pos.z, _time, clamp(strength, 0.1, 2.5))
	_ripple_idx = (_ripple_idx + 1) % 16
	water_material.set_shader_parameter("ripples", _ripples)

func set_phase2_visuals(blend: float) -> void:
	if water_material:
		water_material.set_shader_parameter("rot_tint", blend)
	if rot_spores_particles:
		rot_spores_particles.emitting = blend > 0.25
	if canopy_spot:
		canopy_spot.light_color = Color(1.0, 0.87, 0.65).lerp(Color(1.0, 0.36, 0.22), blend)

func _make_pbr_material(tint: Color, rough: float, metal: float, seed_val: int, freq: float, bump: float) -> StandardMaterial3D:
	var noise := FastNoiseLite.new()
	noise.seed = seed_val
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = freq
	noise.fractal_octaves = 4

	var img := noise.get_seamless_image(256, 256)
	var albedo_img := img.duplicate()
	var normal_img := img.duplicate()
	normal_img.bump_map_to_normal_map(bump)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.albedo_texture = ImageTexture.create_from_image(albedo_img)
	mat.normal_enabled = true
	mat.normal_texture = ImageTexture.create_from_image(normal_img)
	mat.normal_scale = 1.35
	mat.roughness = rough
	mat.metallic = metal
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(0.28, 0.28, 0.28)
	return mat

func _build_floor_and_collision(wet_stone: StandardMaterial3D, dry_stone: StandardMaterial3D) -> void:
	# Подводное каменное дно бассейна (на y = -0.18, чтобы рефракция воды работала реально)
	var floor_mesh := CylinderMesh.new()
	floor_mesh.top_radius = ARENA_RADIUS + 4.0
	floor_mesh.bottom_radius = ARENA_RADIUS + 5.0
	floor_mesh.height = 1.0
	floor_mesh.radial_segments = 64

	var floor_mi := MeshInstance3D.new()
	floor_mi.mesh = floor_mesh
	floor_mi.material_override = wet_stone
	floor_mi.position = Vector3(0.0, -0.68, 0.0)
	add_child(floor_mi)

	# Физический пол арены на y = 0.0 (ноги персонажей стоят ровно на поверхности воды)
	var static_body := StaticBody3D.new()
	static_body.collision_layer = 1
	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = ARENA_RADIUS + 2.0
	cyl.height = 1.0
	col.shape = cyl
	col.position = Vector3(0.0, -0.5, 0.0)
	static_body.add_child(col)

	# Невидимое круговое ограждение по периметру арены (24 сегмента)
	var segs := 24
	for i in range(segs):
		var a := (TAU / float(segs)) * float(i)
		var wall := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(7.2, 10.0, 1.4)
		wall.shape = box
		wall.position = Vector3(sin(a) * ARENA_RADIUS, 4.5, cos(a) * ARENA_RADIUS)
		wall.rotation.y = a
		static_body.add_child(wall)
	add_child(static_body)

	# Слегка выступающие каменные плиты и ступенчатый бортик по краю воды
	var rim_mesh := TorusMesh.new()
	rim_mesh.inner_radius = ARENA_RADIUS - 0.5
	rim_mesh.outer_radius = ARENA_RADIUS + 4.8
	rim_mesh.rings = 48
	rim_mesh.ring_segments = 16
	var rim := MeshInstance3D.new()
	rim.mesh = rim_mesh
	rim.material_override = dry_stone
	rim.scale = Vector3(1.0, 0.42, 1.0)
	rim.position = Vector3(0.0, 0.15, 0.0)
	add_child(rim)

	# Несколько затопленных каменных плит внутри воды для визуальной глубины
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	for i in range(28):
		var dist := rng.randf_range(3.5, ARENA_RADIUS - 3.0)
		var ang := rng.randf_range(0.0, TAU)
		var slab := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(rng.randf_range(1.4, 3.2), 0.14, rng.randf_range(1.4, 3.2))
		slab.mesh = sm
		slab.material_override = wet_stone
		slab.position = Vector3(cos(ang) * dist, -0.14, sin(ang) * dist)
		slab.rotation.y = rng.randf_range(0.0, TAU)
		add_child(slab)

func _build_water_plane() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2((ARENA_RADIUS + 3.0) * 2.0, (ARENA_RADIUS + 3.0) * 2.0)
	plane.subdivide_width = 48
	plane.subdivide_depth = 48

	water_material = ShaderMaterial.new()
	var sh = load("res://shaders/haligtree_water.gdshader")
	if sh:
		water_material.shader = sh
		water_material.set_shader_parameter("ripples", _ripples)

	var water := MeshInstance3D.new()
	water.name = "HaligtreeWater"
	water.mesh = plane
	water.material_override = water_material
	water.position = Vector3(0.0, 0.01, 0.0)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)

func _build_haligtree_roots_and_throne(bark: StandardMaterial3D, moss: StandardMaterial3D, stone: StandardMaterial3D) -> void:
	# Если пользователь положил кастомную 3D-арену res://assets/models/arena_override.glb — загрузим её!
	var custom_arena := ModelLoader.try_load_character("arena_override", 22.0)
	if custom_arena != null:
		add_child(custom_arena.root)
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = 1337

	# Величественные арки из корней Святого Древа по кругу арены
	for i in range(18):
		var angle := (TAU / 18.0) * float(i) + rng.randf_range(-0.08, 0.08)
		var base_r := ARENA_RADIUS + rng.randf_range(0.2, 2.5)
		var root_node := _make_curved_root(
			Vector3(sin(angle) * base_r, -0.5, cos(angle) * base_r),
			Vector3(sin(angle) * (base_r - 6.0), rng.randf_range(12.0, 19.0), cos(angle) * (base_r - 6.0)),
			Vector3(sin(angle + 0.35) * (base_r - 13.0), rng.randf_range(20.0, 27.0), cos(angle + 0.35) * (base_r - 13.0)),
			rng.randf_range(1.1, 2.1),
			0.35,
			bark
		)
		add_child(root_node)

	# Громадный полый ствол и кокон-альков Микеллы на севере арены (z = -24)
	for k in range(-3, 4):
		var a := float(k) * 0.14
		var trunk := _make_curved_root(
			Vector3(sin(a) * 8.5, -0.5, -ARENA_RADIUS + 1.0 + abs(k) * 0.7),
			Vector3(sin(a) * 5.2, 9.5, -ARENA_RADIUS - 1.2),
			Vector3(sin(a) * 2.2, 21.0, -ARENA_RADIUS + 3.5),
			2.3 - abs(k) * 0.18,
			0.9,
			bark
		)
		add_child(trunk)

	# Моховые холмы по краям, где растут бледные лилии
	for i in range(14):
		var a := (TAU / 14.0) * float(i) + 0.2
		var mound := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = rng.randf_range(2.2, 4.2)
		sp.height = rng.randf_range(1.2, 2.2)
		mound.mesh = sp
		mound.material_override = moss
		mound.position = Vector3(sin(a) * (ARENA_RADIUS - 1.2), 0.1, cos(a) * (ARENA_RADIUS - 1.2))
		add_child(mound)

	# Древние обломки колонн по периметру
	for i in range(6):
		var a := float(i) * (TAU / 6.0) + 0.55
		var pillar := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.75
		cm.bottom_radius = 0.92
		cm.height = rng.randf_range(3.5, 6.8)
		pillar.mesh = cm
		pillar.material_override = stone
		pillar.position = Vector3(sin(a) * (ARENA_RADIUS - 2.2), cm.height * 0.4, cos(a) * (ARENA_RADIUS - 2.2))
		pillar.rotation = Vector3(rng.randf_range(-0.18, 0.18), a, rng.randf_range(-0.18, 0.18))
		add_child(pillar)

	# Сноп золотого света сверху, пробивающийся сквозь свод корней (God-Ray)
	canopy_spot = SpotLight3D.new()
	canopy_spot.position = Vector3(0.0, 26.0, -5.0)
	canopy_spot.rotation_degrees = Vector3(-78.0, 0.0, 0.0)
	canopy_spot.light_color = Color(1.0, 0.87, 0.65)
	canopy_spot.light_energy = 8.0
	canopy_spot.light_volumetric_fog_energy = 4.5
	canopy_spot.spot_range = 48.0
	canopy_spot.spot_angle = 42.0
	canopy_spot.shadow_enabled = false
	add_child(canopy_spot)

func _make_curved_root(p0: Vector3, p1: Vector3, p2: Vector3, r_start: float, r_end: float, mat: Material) -> Node3D:
	var holder := Node3D.new()
	var steps := 7
	var prev := p0
	for s in range(1, steps + 1):
		var t := float(s) / float(steps)
		var omt := 1.0 - t
		var curr := omt * omt * p0 + 2.0 * omt * t * p1 + t * t * p2
		var dir := curr - prev
		var seg_len := dir.length()
		var cyl := CylinderMesh.new()
		cyl.bottom_radius = lerpf(r_start, r_end, float(s - 1) / float(steps))
		cyl.top_radius = lerpf(r_start, r_end, t)
		cyl.height = seg_len * 1.12
		cyl.radial_segments = 10

		var mi := MeshInstance3D.new()
		mi.mesh = cyl
		mi.material_override = mat
		mi.position = (prev + curr) * 0.5
		var up_axis := dir.normalized()
		if abs(up_axis.dot(Vector3.UP)) < 0.99:
			var right := up_axis.cross(Vector3.UP).normalized()
			var fwd := right.cross(up_axis).normalized()
			mi.basis = Basis(right, up_axis, fwd)
		holder.add_child(mi)
		prev = curr
	return holder

func _build_lilies_multimesh() -> void:
	# Бледные цветы Святого Древа по краям водоёма (MultiMeshInstance3D — 1 draw call)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var flower_mesh := PrismMesh.new()
	flower_mesh.size = Vector3(0.24, 0.28, 0.24)
	mm.mesh = flower_mesh
	mm.instance_count = 320

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.92, 0.90, 0.80)
	mat.emission_enabled = true
	mat.emission = Color(0.85, 0.78, 0.55)
	mat.emission_energy_multiplier = 0.35
	mat.roughness = 0.6

	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	for i in range(320):
		var a := rng.randf_range(0.0, TAU)
		var r := rng.randf_range(ARENA_RADIUS - 4.8, ARENA_RADIUS - 0.5)
		var pos := Vector3(sin(a) * r, rng.randf_range(0.05, 0.55), cos(a) * r)
		var b := Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(0, TAU), rng.randf_range(-0.3, 0.3)))
		b = b.scaled(Vector3.ONE * rng.randf_range(0.6, 1.35))
		mm.set_instance_transform(i, Transform3D(b, pos))

	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

func _build_particles() -> void:
	# 1. Парящие золотисто-белые лепестки Святого Древа
	petals_particles = GPUParticles3D.new()
	petals_particles.amount = 220
	petals_particles.lifetime = 9.0
	petals_particles.position = Vector3(0.0, 12.0, 0.0)
	petals_particles.visibility_aabb = AABB(Vector3(-30, -15, -30), Vector3(60, 30, 60))

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(22.0, 4.0, 22.0)
	pm.direction = Vector3(0.35, -1.0, 0.2)
	pm.spread = 32.0
	pm.initial_velocity_min = 0.4
	pm.initial_velocity_max = 1.2
	pm.gravity = Vector3(0.18, -0.45, 0.08)
	pm.angular_velocity_min = -90.0
	pm.angular_velocity_max = 90.0
	pm.scale_min = 0.06
	pm.scale_max = 0.14
	pm.color = Color(0.98, 0.90, 0.72, 0.85)
	petals_particles.process_material = pm

	var q := QuadMesh.new()
	q.size = Vector2(0.8, 1.3)
	var qm := StandardMaterial3D.new()
	qm.albedo_color = Color(1.0, 0.94, 0.78, 0.9)
	qm.emission_enabled = true
	qm.emission = Color(0.95, 0.80, 0.45)
	qm.emission_energy_multiplier = 0.65
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.cull_mode = BaseMaterial3D.CULL_DISABLED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	q.material = qm
	petals_particles.draw_pass_1 = q
	add_child(petals_particles)

	# 2. Споры и багровые бабочки Алой Гнили (включаются во 2-й фазе!)
	rot_spores_particles = GPUParticles3D.new()
	rot_spores_particles.amount = 260
	rot_spores_particles.lifetime = 6.0
	rot_spores_particles.emitting = false
	rot_spores_particles.position = Vector3(0.0, 3.0, 0.0)
	rot_spores_particles.visibility_aabb = AABB(Vector3(-30, -5, -30), Vector3(60, 25, 60))

	var rm := ParticleProcessMaterial.new()
	rm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	rm.emission_box_extents = Vector3(20.0, 2.5, 20.0)
	rm.direction = Vector3(0.0, 1.0, 0.0)
	rm.spread = 45.0
	rm.initial_velocity_min = 0.6
	rm.initial_velocity_max = 1.9
	rm.gravity = Vector3(0.0, 0.35, 0.0)
	rm.scale_min = 0.08
	rm.scale_max = 0.18
	rm.color = Color(1.0, 0.25, 0.14, 0.9)
	rot_spores_particles.process_material = rm

	var rq := QuadMesh.new()
	rq.size = Vector2(0.9, 0.9)
	var rqm := StandardMaterial3D.new()
	rqm.albedo_color = Color(1.0, 0.3, 0.15, 0.9)
	rqm.emission_enabled = true
	rqm.emission = Color(1.0, 0.22, 0.10)
	rqm.emission_energy_multiplier = 2.6
	rqm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rqm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	rq.material = rqm
	rot_spores_particles.draw_pass_1 = rq
	add_child(rot_spores_particles)
