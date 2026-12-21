extends Node3D

var world_env: WorldEnvironment
var env: Environment
var sky_mat: ProceduralSkyMaterial
var sun_light: DirectionalLight3D
var refl_probe: ReflectionProbe

var arena_builder: ArenaBuilder
var player: PlayerController
var boss: MaleniaBoss
var cam_rig: SoulsCamera
var hud: EldenHUD

var _graphics_level: int = 1 # 0 = Medium, 1 = High (SSR+SSAO+VolFog), 2 = Ultra (+SDFGI)
var _phase2_blend: float = 0.0
var _target_phase2: float = 0.0
var _fight_active: bool = false
var _hitstop_timer: float = 0.0

func _ready() -> void:
	_setup_environment_and_lighting()

	arena_builder = ArenaBuilder.new()
	add_child(arena_builder)

	var player_scene: PackedScene = load("res://scenes/player.tscn")
	player = player_scene.instantiate() as PlayerController
	add_child(player)

	var boss_scene: PackedScene = load("res://scenes/malenia.tscn")
	boss = boss_scene.instantiate() as MaleniaBoss
	add_child(boss)

	cam_rig = SoulsCamera.new()
	add_child(cam_rig)
	cam_rig.player = player

	hud = EldenHUD.new()
	add_child(hud)

	# Связываем все системы
	player.camera_rig = cam_rig
	player.boss = boss
	player.arena = arena_builder
	player.arena_main = self

	boss.player = player
	boss.arena = arena_builder
	boss.arena_main = self

	player.stats_changed.connect(hud.update_player_stats)
	player.hit_landed.connect(func(d, _h, crit): hud.show_hit_damage(d, crit))
	player.player_died.connect(_on_player_died)

	boss.boss_stats_changed.connect(hud.update_boss_stats)
	boss.phase_changed.connect(_on_phase_changed)
	boss.boss_defeated.connect(_on_boss_defeated)

	hud.start_fight_requested.connect(_start_or_restart_fight)
	hud.retry_requested.connect(_start_or_restart_fight)
	hud.calibration_changed.connect(_on_calibration_changed)

	# Поддержка Drag & Drop .glb файлов прямо в окно игры!
	get_window().files_dropped.connect(_on_files_dropped)

	_apply_graphics_preset(1)
	_refresh_model_status()

	player.reset_player(Vector3(0.0, 0.05, 13.0))
	boss.global_position = Vector3(0.0, 0.05, -10.5)
	hud.show_title_screen()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _process(delta: float) -> void:
	# Эффект hitstop (микрозамирание при тяжёлых ударах и парировании)
	if _hitstop_timer > 0.0:
		_hitstop_timer -= delta / max(Engine.time_scale, 0.01)
		if _hitstop_timer <= 0.0:
			Engine.time_scale = 1.0

	# Плавный переход атмосферы, неба, воды и света во 2-й фазе (Богиня Гнили)
	if abs(_phase2_blend - _target_phase2) > 0.001:
		_phase2_blend = lerpf(_phase2_blend, _target_phase2, 1.4 * delta)
		_apply_phase_atmosphere(_phase2_blend)

	if cam_rig and hud:
		hud.update_lock_reticle(cam_rig.get_camera(), cam_rig.is_locked_on, cam_rig.lock_target)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("cycle_graphics"):
		_apply_graphics_preset((_graphics_level + 1) % 3)
	elif event.is_action_pressed("toggle_help"):
		hud.toggle_help()
	elif event.is_action_pressed("toggle_calibration"):
		var opened := hud.toggle_calibration()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if opened else (Input.MOUSE_MODE_CAPTURED if _fight_active else Input.MOUSE_MODE_VISIBLE)
	elif event.is_action_pressed("ui_cancel"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif _fight_active:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("restart_fight") and not _fight_active:
		_start_or_restart_fight()

func trigger_hitstop(duration: float) -> void:
	Engine.time_scale = 0.08
	_hitstop_timer = duration

func _start_or_restart_fight() -> void:
	_fight_active = true
	_target_phase2 = 0.0
	_phase2_blend = 0.0
	_apply_phase_atmosphere(0.0)
	AudioManager.set_phase2_ambient(false)

	player.reset_player(Vector3(0.0, 0.05, 13.0))
	boss.start_fight(Vector3(0.0, 0.05, -10.5))
	cam_rig.is_locked_on = false
	cam_rig.lock_target = null
	hud.hide_banner_start_fight()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _on_phase_changed(new_phase: int) -> void:
	if new_phase == 2:
		_target_phase2 = 1.0

func _on_player_died() -> void:
	_fight_active = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.show_end_banner(false)

func _on_boss_defeated() -> void:
	_fight_active = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.show_end_banner(true)

func _on_calibration_changed(role: String, rot_y: float, scale_m: float, y_off: float) -> void:
	if role == "player":
		player.custom_rot_y_deg = rot_y
		player.custom_scale_mult = scale_m
		player.custom_y_offset = y_off
		player.apply_model_calibration()
	elif role == "malenia":
		boss.custom_rot_y_deg = rot_y
		boss.custom_scale_mult = scale_m
		boss.custom_y_offset = y_off
		boss.apply_model_calibration()

func _on_files_dropped(files: PackedStringArray) -> void:
	for f in files:
		var lower := f.to_lower()
		if lower.ends_with(".glb") or lower.ends_with(".gltf"):
			if lower.contains("malenia") or lower.contains("boss") or lower.contains("valkyrie"):
				boss.reload_custom_model(f)
			else:
				player.reload_custom_model(f)
	_refresh_model_status()

func _refresh_model_status() -> void:
	hud.update_model_statuses(player.get_model_status_text(), boss.get_model_status_text())

func _setup_environment_and_lighting() -> void:
	world_env = WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_SKY

	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.14, 0.13, 0.11)
	sky_mat.sky_horizon_color = Color(0.46, 0.39, 0.27)
	sky_mat.ground_bottom_color = Color(0.06, 0.05, 0.04)
	sky_mat.ground_horizon_color = Color(0.28, 0.24, 0.18)
	sky_mat.sun_angle_max = 18.0

	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.72
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.tonemap_white = 6.0

	# Отражения на воде (SSR), мягкие контактные тени (SSAO/SSIL), Glow и Объёмный туман
	env.ssr_enabled = true
	env.ssr_max_steps = 64
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.25

	env.ssao_enabled = true
	env.ssao_radius = 1.25
	env.ssao_intensity = 1.75

	env.ssil_enabled = true
	env.ssil_intensity = 0.75

	env.glow_enabled = true
	env.glow_intensity = 0.62
	env.glow_strength = 0.85
	env.glow_bloom = 0.22
	env.glow_hdr_threshold = 1.12
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT

	env.fog_enabled = true
	env.fog_light_color = Color(0.48, 0.41, 0.29)
	env.fog_density = 0.009
	env.fog_sky_affect = 0.35

	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.017
	env.volumetric_fog_albedo = Color(0.86, 0.78, 0.62)
	env.volumetric_fog_emission = Color(0.18, 0.14, 0.08)
	env.volumetric_fog_emission_energy = 0.32
	env.volumetric_fog_anisotropy = 0.65
	env.volumetric_fog_length = 72.0

	world_env.environment = env
	add_child(world_env)

	# Солнце Корней Святого Древа с 4K мягкими тенями
	sun_light = DirectionalLight3D.new()
	sun_light.rotation_degrees = Vector3(-42.0, 28.0, 0.0)
	sun_light.light_color = Color(1.0, 0.86, 0.64)
	sun_light.light_energy = 2.45
	sun_light.light_volumetric_fog_energy = 2.6
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun_light.directional_shadow_max_distance = 85.0
	sun_light.shadow_bias = 0.03
	sun_light.shadow_normal_bias = 1.5
	sun_light.shadow_blur = 1.25
	add_child(sun_light)

	# ReflectionProbe для реалистичного отражения корней и неба на воде под любым углом
	refl_probe = ReflectionProbe.new()
	refl_probe.position = Vector3(0.0, 6.0, 0.0)
	refl_probe.size = Vector3(64.0, 24.0, 64.0)
	refl_probe.box_projection = true
	refl_probe.intensity = 1.0
	refl_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	add_child(refl_probe)

func _apply_phase_atmosphere(b: float) -> void:
	sky_mat.sky_top_color = Color(0.14, 0.13, 0.11).lerp(Color(0.20, 0.05, 0.05), b)
	sky_mat.sky_horizon_color = Color(0.46, 0.39, 0.27).lerp(Color(0.62, 0.22, 0.14), b)
	sun_light.light_color = Color(1.0, 0.86, 0.64).lerp(Color(1.0, 0.44, 0.28), b)
	env.fog_light_color = Color(0.48, 0.41, 0.29).lerp(Color(0.55, 0.16, 0.12), b)
	env.volumetric_fog_albedo = Color(0.86, 0.78, 0.62).lerp(Color(0.88, 0.34, 0.24), b)
	env.volumetric_fog_emission = Color(0.18, 0.14, 0.08).lerp(Color(0.32, 0.06, 0.04), b)
	if arena_builder:
		arena_builder.set_phase2_visuals(b)

func _apply_graphics_preset(level: int) -> void:
	_graphics_level = level
	match level:
		0:
			env.ssr_enabled = false
			env.ssao_enabled = false
			env.ssil_enabled = false
			env.sdfgi_enabled = false
			env.volumetric_fog_enabled = false
			hud.set_graphics_preset_label("СРЕДНИЕ (макс. FPS)")
		1:
			env.ssr_enabled = true
			env.ssr_max_steps = 64
			env.ssao_enabled = true
			env.ssil_enabled = true
			env.sdfgi_enabled = false
			env.volumetric_fog_enabled = true
			hud.set_graphics_preset_label("ВЫСОКИЕ (SSR + SSAO + VolFog)")
		2:
			env.ssr_enabled = true
			env.ssr_max_steps = 96
			env.ssao_enabled = true
			env.ssil_enabled = true
			env.sdfgi_enabled = true
			env.sdfgi_use_occlusion = true
			env.volumetric_fog_enabled = true
			hud.set_graphics_preset_label("УЛЬТРА (SSR + SDFGI + VolFog)")
