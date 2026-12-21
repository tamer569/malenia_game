class_name PlayerController
extends CharacterBody3D

signal stats_changed(hp: float, max_hp: float, stamina: float, max_stamina: float, flasks: int, rot_build: float, rot_active: bool)
signal player_died()
signal hit_landed(damage: float, is_heavy: bool, is_critical: bool)

enum State { IDLE_RUN, ROLL, ATTACK, HEAVY_ATTACK, BLOCK, HEAL, STAGGER, DEAD }

const GRAVITY := 26.0
const WALK_SPEED := 5.6
const SPRINT_SPEED := 8.6
const ROLL_SPEED := 11.2
const ROLL_DURATION := 0.56
const IFRAME_START := 0.03
const IFRAME_END := 0.36

var max_hp: float = 1200.0
var hp: float = 1200.0
var max_stamina: float = 135.0
var stamina: float = 135.0
var flasks: int = 5
var scarlet_rot: float = 0.0
var rot_afflicted: bool = false
var _rot_timer: float = 0.0

var state: State = State.IDLE_RUN
var _state_timer: float = 0.0
var _combo_step: int = 0
var _combo_reset_timer: float = 0.0
var _hit_applied_this_swing: bool = false
var _roll_dir: Vector3 = Vector3.FORWARD
var _stamina_regen_delay: float = 0.0
var _parry_window: float = 0.0
var _buffered_action: String = ""
var _buffer_timer: float = 0.0
var _step_timer: float = 0.0

var camera_rig: SoulsCamera
var boss: Node3D
var arena: ArenaBuilder
var arena_main: Node

# Визуал (встроенный рыцарь-заглушка + автозагруженная .glb модель)
var model_pivot: Node3D
var _placeholder_root: Node3D
var _placeholder_arm: Node3D
var _placeholder_cape: MeshInstance3D
var _loaded_char: ModelLoader.LoadedCharacter = null
var _weapon_base: Marker3D
var _weapon_tip: Marker3D
var _trail: WeaponTrail
var _heal_particles: GPUParticles3D

# Калибровка кастомной .glb модели (управляется через F3)
var custom_rot_y_deg: float = 0.0
var custom_scale_mult: float = 1.0
var custom_y_offset: float = 0.0

func _ready() -> void:
	model_pivot = get_node_or_null("ModelPivot")
	if model_pivot == null:
		model_pivot = Node3D.new()
		model_pivot.name = "ModelPivot"
		add_child(model_pivot)

	_build_placeholder_knight()
	_build_heal_particles()

	_trail = WeaponTrail.new()
	_trail.set_colors(Color(0.95, 0.88, 0.65), Color(0.85, 0.55, 0.20))
	add_child(_trail)

	# Автоматическая подгрузка res://assets/models/player.glb (если пользователь положил её)
	reload_custom_model("")
	_emit_stats()

func reload_custom_model(override_abs_path: String = "") -> bool:
	if _loaded_char != null and is_instance_valid(_loaded_char.root):
		_loaded_char.root.queue_free()
		_loaded_char = null

	var loaded := ModelLoader.try_load_character("player", 1.82, override_abs_path)
	if loaded != null:
		_loaded_char = loaded
		model_pivot.add_child(_loaded_char.root)
		_placeholder_root.visible = false
		apply_model_calibration()
		return true
	else:
		_placeholder_root.visible = true
		return false

func is_using_custom_model() -> bool:
	return _loaded_char != null

func get_model_status_text() -> String:
	if _loaded_char != null:
		return "GLB загружена (%s, анимаций: %d)" % [_loaded_char.source_path.get_file(), _loaded_char.available_anims.size()]
	return "Встроенный прототип (положите player.glb в assets/models/)"

func apply_model_calibration() -> void:
	if _loaded_char == null or not is_instance_valid(_loaded_char.root):
		return
	_loaded_char.root.rotation_degrees.y = custom_rot_y_deg
	_loaded_char.root.scale = Vector3.ONE * custom_scale_mult
	_loaded_char.root.position.y = custom_y_offset

func reset_player(spawn_pos: Vector3) -> void:
	global_position = spawn_pos
	velocity = Vector3.ZERO
	hp = max_hp
	stamina = max_stamina
	flasks = 5
	scarlet_rot = 0.0
	rot_afflicted = false
	_rot_timer = 0.0
	state = State.IDLE_RUN
	_state_timer = 0.0
	_combo_step = 0
	_buffered_action = ""
	_trail.clear_trail()
	_emit_stats()

func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		velocity.x = lerpf(velocity.x, 0.0, 8.0 * delta)
		velocity.z = lerpf(velocity.z, 0.0, 8.0 * delta)
		move_and_slide()
		return

	_handle_status_effects(delta)
	_handle_input_buffering(delta)

	if _combo_reset_timer > 0.0:
		_combo_reset_timer -= delta
		if _combo_reset_timer <= 0.0:
			_combo_step = 0

	if _parry_window > 0.0:
		_parry_window -= delta

	# Восстановление выносливости
	if _stamina_regen_delay > 0.0:
		_stamina_regen_delay -= delta
	elif state == State.IDLE_RUN or state == State.BLOCK:
		var regen_rate := 16.0 if state == State.BLOCK else 42.0
		stamina = min(max_stamina, stamina + regen_rate * delta)

	match state:
		State.IDLE_RUN:
			_process_idle_run(delta)
		State.ROLL:
			_process_roll(delta)
		State.ATTACK:
			_process_attack(delta, false)
		State.HEAVY_ATTACK:
			_process_attack(delta, true)
		State.BLOCK:
			_process_block(delta)
		State.HEAL:
			_process_heal(delta)
		State.STAGGER:
			_process_stagger(delta)

	# Гравитация
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	move_and_slide()

	# Следы клинка
	if _weapon_base and _weapon_tip:
		_trail.active = (state == State.ATTACK or state == State.HEAVY_ATTACK) and _state_timer > 0.12 and _state_timer < 0.44
		_trail.record_point(_weapon_base.global_position, _weapon_tip.global_position)

	_update_placeholder_pose(delta)
	_emit_stats()

func _handle_status_effects(delta: float) -> void:
	if rot_afflicted:
		_rot_timer -= delta
		hp = max(1.0, hp - 18.0 * delta)
		scarlet_rot = clamp((_rot_timer / 12.0) * 100.0, 0.0, 100.0)
		if _rot_timer <= 0.0:
			rot_afflicted = false
			scarlet_rot = 0.0
	elif scarlet_rot > 0.0:
		scarlet_rot = max(0.0, scarlet_rot - 9.0 * delta)

func add_scarlet_rot(amount: float) -> void:
	if state == State.DEAD or rot_afflicted:
		return
	scarlet_rot = min(100.0, scarlet_rot + amount)
	if scarlet_rot >= 100.0:
		rot_afflicted = true
		_rot_timer = 12.0

func _handle_input_buffering(delta: float) -> void:
	if _buffer_timer > 0.0:
		_buffer_timer -= delta
		if _buffer_timer <= 0.0:
			_buffered_action = ""

	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return

	if Input.is_action_just_pressed("lock_on") and camera_rig:
		camera_rig.toggle_lock_on(boss)

	if Input.is_action_just_pressed("dodge"):
		_buffered_action = "roll"
		_buffer_timer = 0.28
	elif Input.is_action_just_pressed("light_attack"):
		_buffered_action = "light"
		_buffer_timer = 0.28
	elif Input.is_action_just_pressed("heavy_attack"):
		_buffered_action = "heavy"
		_buffer_timer = 0.28
	elif Input.is_action_just_pressed("heal"):
		_buffered_action = "heal"
		_buffer_timer = 0.28
	elif Input.is_action_just_pressed("parry"):
		_buffered_action = "parry"
		_buffer_timer = 0.24

func _consume_buffered_action() -> bool:
	if _buffered_action == "":
		return false
	var act := _buffered_action
	_buffered_action = ""
	_buffer_timer = 0.0

	match act:
		"roll":
			if stamina >= 18.0:
				_start_roll()
				return true
		"light":
			if stamina >= 16.0:
				_start_attack(false)
				return true
		"heavy":
			if stamina >= 30.0:
				_start_attack(true)
				return true
		"heal":
			if flasks > 0 and hp < max_hp:
				_start_heal()
				return true
		"parry":
			_start_block_parry()
			return true
	return false

func _get_move_vector() -> Vector3:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return Vector3.ZERO
	var ix := Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
	var iz := Input.get_action_strength("move_forward") - Input.get_action_strength("move_back")
	var v := Vector2(ix, iz)
	if v.length() > 1.0:
		v = v.normalized()
	if camera_rig:
		return (camera_rig.get_flat_right() * v.x + camera_rig.get_flat_forward() * v.y)
	return Vector3(v.x, 0.0, -v.y)

func _process_idle_run(delta: float) -> void:
	if _consume_buffered_action():
		return
	if Input.is_action_pressed("parry") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_start_block_parry()
		return

	var move_dir := _get_move_vector()
	var sprinting := Input.is_action_pressed("sprint") and move_dir.length() > 0.2 and stamina > 4.0
	var speed := SPRINT_SPEED if sprinting else WALK_SPEED
	if sprinting:
		stamina = max(0.0, stamina - 19.0 * delta)
		_stamina_regen_delay = 0.45

	velocity.x = lerpf(velocity.x, move_dir.x * speed, 12.0 * delta)
	velocity.z = lerpf(velocity.z, move_dir.z * speed, 12.0 * delta)

	# Поворот персонажа (в Lock-On лицом к боссу при ходьбе, при спринте по направлению бега)
	if camera_rig and camera_rig.is_locked_on and boss != null and is_instance_valid(boss) and not sprinting:
		_face_point(boss.global_position, 14.0 * delta)
	elif move_dir.length() > 0.1:
		var target_yaw := atan2(move_dir.x, move_dir.z)
		model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, target_yaw, 13.0 * delta)

	# Звук и круги на воде при шагах
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	if horiz_speed > 1.2:
		_step_timer -= delta * (1.45 if sprinting else 1.0)
		if _step_timer <= 0.0:
			_step_timer = 0.34
			AudioManager.play_sfx("step", -11.0, 0.14)
			if arena:
				arena.add_water_ripple(global_position, 0.55 if sprinting else 0.35)
		_play_custom_anim(["run", "sprint", "walk"], 0.12, 1.25 if sprinting else 1.0)
	else:
		_play_custom_anim(["idle", "stand"], 0.18, 1.0)

func _start_roll() -> void:
	state = State.ROLL
	_state_timer = 0.0
	stamina = max(0.0, stamina - 22.0)
	_stamina_regen_delay = 0.6
	var d := _get_move_vector()
	if d.length() > 0.15:
		_roll_dir = d.normalized()
	else:
		_roll_dir = Vector3(sin(model_pivot.rotation.y), 0.0, cos(model_pivot.rotation.y)).normalized()
	model_pivot.rotation.y = atan2(_roll_dir.x, _roll_dir.z)
	AudioManager.play_sfx("roll", -6.0, 0.1)
	if arena:
		arena.add_water_ripple(global_position, 1.15)
	_play_custom_anim(["roll", "dodge", "dive"], 0.06, 1.2)

func _process_roll(delta: float) -> void:
	_state_timer += delta
	var speed_curve := sin(clamp(_state_timer / ROLL_DURATION, 0.0, 1.0) * PI)
	var spd := ROLL_SPEED * (0.35 + 0.85 * speed_curve)
	velocity.x = _roll_dir.x * spd
	velocity.z = _roll_dir.z * spd

	if _state_timer >= ROLL_DURATION * 0.78 and _buffered_action != "":
		if _consume_buffered_action():
			return
	if _state_timer >= ROLL_DURATION:
		state = State.IDLE_RUN
		if arena:
			arena.add_water_ripple(global_position, 0.75)

func _start_attack(is_heavy: bool) -> void:
	state = State.HEAVY_ATTACK if is_heavy else State.ATTACK
	_state_timer = 0.0
	_hit_applied_this_swing = false
	var cost := 34.0 if is_heavy else 18.0
	stamina = max(0.0, stamina - cost)
	_stamina_regen_delay = 0.75

	if not is_heavy:
		_combo_step = (_combo_step % 3) + 1
		_combo_reset_timer = 1.25

	if boss != null and is_instance_valid(boss):
		if (camera_rig and camera_rig.is_locked_on) or global_position.distance_to(boss.global_position) < 6.0:
			_face_point(boss.global_position, 1.0)

	AudioManager.play_sfx("swing", -5.0 if is_heavy else -7.5, 0.1)
	if is_heavy:
		_play_custom_anim(["heavy", "thrust", "slash", "attack"], 0.08, 0.95)
	else:
		var k := "attack%d" % _combo_step
		_play_custom_anim([k, "slash", "attack"], 0.07, 1.15)

func _process_attack(delta: float, is_heavy: bool) -> void:
	_state_timer += delta
	var duration := 0.84 if is_heavy else 0.56
	var hit_start := 0.28 if is_heavy else 0.16
	var hit_end := 0.48 if is_heavy else 0.34

	# Шаг вперёд во время замаха
	var fwd := Vector3(sin(model_pivot.rotation.y), 0.0, cos(model_pivot.rotation.y))
	if _state_timer < hit_start:
		velocity.x = fwd.x * (5.8 if is_heavy else 4.2)
		velocity.z = fwd.z * (5.8 if is_heavy else 4.2)
	else:
		velocity.x = lerpf(velocity.x, 0.0, 11.0 * delta)
		velocity.z = lerpf(velocity.z, 0.0, 11.0 * delta)

	# Проверка попадания по Малении
	if not _hit_applied_this_swing and _state_timer >= hit_start and _state_timer <= hit_end:
		if boss != null and is_instance_valid(boss) and boss.has_method("receive_player_hit"):
			var dist := global_position.distance_to(boss.global_position)
			var to_boss := (boss.global_position - global_position).normalized()
			var facing := fwd.dot(Vector3(to_boss.x, 0.0, to_boss.z).normalized())
			var reach := 3.85 if is_heavy else 3.25
			if dist <= reach and facing > 0.15:
				_hit_applied_this_swing = true
				var is_riposte: bool = boss.has_method("is_stance_broken") and boss.is_stance_broken() and dist <= 3.1
				var dmg := 440.0 if is_riposte else (245.0 if is_heavy else (130.0 + _combo_step * 18.0))
				var poise := 0.0 if is_riposte else (34.0 if is_heavy else 13.0)
				boss.receive_player_hit(dmg, poise, is_riposte)
				hit_landed.emit(dmg, is_heavy, is_riposte)
				if camera_rig:
					camera_rig.add_shake(0.28 if is_riposte else (0.14 if is_heavy else 0.07))
				if arena_main and arena_main.has_method("trigger_hitstop"):
					arena_main.trigger_hitstop(0.085 if is_riposte else (0.045 if is_heavy else 0.025))
				if arena:
					arena.add_water_ripple(boss.global_position, 1.1 if is_heavy else 0.7)

	if _state_timer >= duration * 0.78 and _buffered_action != "":
		if _consume_buffered_action():
			return
	if _state_timer >= duration:
		state = State.IDLE_RUN

func _start_block_parry() -> void:
	state = State.BLOCK
	_state_timer = 0.0
	_parry_window = 0.24
	_play_custom_anim(["block", "parry", "guard"], 0.08, 1.0)

func _process_block(delta: float) -> void:
	_state_timer += delta
	var move_dir := _get_move_vector()
	velocity.x = lerpf(velocity.x, move_dir.x * 2.5, 10.0 * delta)
	velocity.z = lerpf(velocity.z, move_dir.z * 2.5, 10.0 * delta)
	if boss != null and is_instance_valid(boss):
		_face_point(boss.global_position, 14.0 * delta)
	if not Input.is_action_pressed("parry"):
		state = State.IDLE_RUN

func _start_heal() -> void:
	state = State.HEAL
	_state_timer = 0.0
	flasks -= 1
	AudioManager.play_sfx("flask", -4.0, 0.05)
	if _heal_particles:
		_heal_particles.restart()
		_heal_particles.emitting = true
	_play_custom_anim(["heal", "drink", "idle"], 0.1, 1.0)

func _process_heal(delta: float) -> void:
	_state_timer += delta
	velocity.x = lerpf(velocity.x, 0.0, 8.0 * delta)
	velocity.z = lerpf(velocity.z, 0.0, 8.0 * delta)
	if _state_timer >= 0.35 and _state_timer - delta < 0.35:
		hp = min(max_hp, hp + max_hp * 0.58)
	if _state_timer >= 0.85:
		state = State.IDLE_RUN

func _process_stagger(delta: float) -> void:
	_state_timer += delta
	velocity.x = lerpf(velocity.x, 0.0, 8.0 * delta)
	velocity.z = lerpf(velocity.z, 0.0, 8.0 * delta)
	if _state_timer >= 0.42:
		state = State.IDLE_RUN

# Возвращает: "EVADED" (перекат), "PARRIED" (парирование), "BLOCKED", "HIT"
func receive_boss_attack(damage: float, attacker_pos: Vector3, can_parry: bool = true, rot_buildup: float = 0.0) -> String:
	if state == State.DEAD:
		return "EVADED"

	# Проверка i-frames переката
	if state == State.ROLL and _state_timer >= IFRAME_START and _state_timer <= IFRAME_END:
		return "EVADED"

	# Проверка идеального парирования
	if state == State.BLOCK and can_parry and _parry_window > 0.0:
		AudioManager.play_sfx("parry", -1.5, 0.04)
		if camera_rig:
			camera_rig.add_shake(0.24)
		if arena_main and arena_main.has_method("trigger_hitstop"):
			arena_main.trigger_hitstop(0.09)
		stamina = min(max_stamina, stamina + 20.0)
		return "PARRIED"

	# Обычный блок
	if state == State.BLOCK and stamina >= 15.0:
		stamina = max(0.0, stamina - 26.0)
		_stamina_regen_delay = 0.85
		hp = max(0.0, hp - damage * 0.28)
		if rot_buildup > 0.0:
			add_scarlet_rot(rot_buildup * 0.5)
		AudioManager.play_sfx("block", -3.0, 0.08)
		if camera_rig:
			camera_rig.add_shake(0.11)
		if hp <= 0.0:
			_die()
		return "BLOCKED"

	# Прямое попадание
	hp = max(0.0, hp - damage)
	if rot_buildup > 0.0:
		add_scarlet_rot(rot_buildup)
	AudioManager.play_sfx("hit", -2.5, 0.09)
	if camera_rig:
		camera_rig.add_shake(0.22)
	var kb := (global_position - attacker_pos)
	kb.y = 0.0
	if kb.length() > 0.01:
		velocity = kb.normalized() * 6.5
	if hp <= 0.0:
		_die()
	else:
		state = State.STAGGER
		_state_timer = 0.0
		_play_custom_anim(["hit", "impact", "stagger"], 0.05, 1.0)
	return "HIT"

func _die() -> void:
	state = State.DEAD
	_play_custom_anim(["death", "die"], 0.1, 1.0)
	player_died.emit()

func _face_point(pos: Vector3, weight: float) -> void:
	var d := pos - global_position
	d.y = 0.0
	if d.length() > 0.05:
		model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, atan2(d.x, d.z), clamp(weight, 0.0, 1.0))

func _play_custom_anim(keywords: Array[String], blend: float, speed: float) -> void:
	if _loaded_char != null:
		ModelLoader.play_matching_animation(_loaded_char.anim_player, keywords, blend, speed)

func _emit_stats() -> void:
	stats_changed.emit(hp, max_hp, stamina, max_stamina, flasks, scarlet_rot, rot_afflicted)

# ----- Стильный встроенный рыцарь-заглушка (скрывается автоматически при добавлении player.glb) -----
func _build_placeholder_knight() -> void:
	_placeholder_root = Node3D.new()
	_placeholder_root.name = "PlaceholderKnight"
	model_pivot.add_child(_placeholder_root)

	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.24, 0.25, 0.27)
	steel.metallic = 0.85
	steel.roughness = 0.32

	var dark_cloth := StandardMaterial3D.new()
	dark_cloth.albedo_color = Color(0.11, 0.09, 0.12)
	dark_cloth.roughness = 0.92
	dark_cloth.cull_mode = BaseMaterial3D.CULL_DISABLED

	var blade_mat := StandardMaterial3D.new()
	blade_mat.albedo_color = Color(0.76, 0.78, 0.82)
	blade_mat.metallic = 0.96
	blade_mat.roughness = 0.18

	# Торс
	var torso := MeshInstance3D.new()
	var tm := CapsuleMesh.new()
	tm.radius = 0.28
	tm.height = 1.05
	torso.mesh = tm
	torso.material_override = steel
	torso.position = Vector3(0.0, 0.98, 0.0)
	_placeholder_root.add_child(torso)

	# Шлем
	var helm := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.20
	hm.height = 0.44
	helm.mesh = hm
	helm.material_override = steel
	helm.position = Vector3(0.0, 1.66, 0.0)
	_placeholder_root.add_child(helm)

	# Плащ
	_placeholder_cape = MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(0.58, 1.18, 0.05)
	_placeholder_cape.mesh = cm
	_placeholder_cape.material_override = dark_cloth
	_placeholder_cape.position = Vector3(0.0, 0.92, -0.28)
	_placeholder_cape.rotation_degrees.x = 12.0
	_placeholder_root.add_child(_placeholder_cape)

	# Рука с двуручным мечом
	_placeholder_arm = Node3D.new()
	_placeholder_arm.position = Vector3(0.32, 1.28, 0.1)
	_placeholder_root.add_child(_placeholder_arm)

	var sword := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.07, 1.55, 0.025)
	sword.mesh = bm
	sword.material_override = blade_mat
	sword.position = Vector3(0.0, 0.62, 0.42)
	sword.rotation_degrees = Vector3(48.0, 0.0, 0.0)
	_placeholder_arm.add_child(sword)

	_weapon_base = Marker3D.new()
	_weapon_base.position = Vector3(0.0, 0.05, 0.15)
	_placeholder_arm.add_child(_weapon_base)

	_weapon_tip = Marker3D.new()
	_weapon_tip.position = Vector3(0.0, 1.18, 0.95)
	_placeholder_arm.add_child(_weapon_tip)

func _update_placeholder_pose(delta: float) -> void:
	if _placeholder_root == null or not _placeholder_root.visible:
		return
	var target_arm_rot := Vector3(-15.0, 0.0, 0.0)
	var target_root_x := 0.0
	var target_root_y := 0.0

	match state:
		State.ROLL:
			var p := clamp(_state_timer / ROLL_DURATION, 0.0, 1.0)
			target_root_x = p * 360.0
			target_root_y = -0.35 * sin(p * PI)
		State.ATTACK:
			var p := clamp(_state_timer / 0.56, 0.0, 1.0)
			if _combo_step == 1:
				target_arm_rot = Vector3(lerpf(-65.0, 80.0, p), lerpf(-55.0, 75.0, p), -35.0)
			elif _combo_step == 2:
				target_arm_rot = Vector3(lerpf(60.0, -55.0, p), lerpf(75.0, -65.0, p), 35.0)
			else:
				target_arm_rot = Vector3(lerpf(-95.0, 95.0, p), 0.0, 0.0)
		State.HEAVY_ATTACK:
			var p := clamp(_state_timer / 0.84, 0.0, 1.0)
			target_arm_rot = Vector3(lerpf(-115.0, 105.0, p), 0.0, 0.0)
		State.BLOCK:
			target_arm_rot = Vector3(-40.0, -55.0, 55.0)
		State.DEAD:
			target_root_x = -85.0
			target_root_y = -0.5

	if state == State.ROLL:
		_placeholder_root.rotation_degrees.x = target_root_x
	else:
		_placeholder_root.rotation_degrees.x = lerpf(_placeholder_root.rotation_degrees.x, target_root_x, 12.0 * delta)
	_placeholder_root.position.y = lerpf(_placeholder_root.position.y, target_root_y, 12.0 * delta)
	_placeholder_arm.rotation_degrees = _placeholder_arm.rotation_degrees.lerp(target_arm_rot, 16.0 * delta)
	var spd := Vector2(velocity.x, velocity.z).length()
	_placeholder_cape.rotation_degrees.x = lerpf(_placeholder_cape.rotation_degrees.x, 12.0 + spd * 3.8, 8.0 * delta)

func _build_heal_particles() -> void:
	_heal_particles = GPUParticles3D.new()
	_heal_particles.one_shot = true
	_heal_particles.emitting = false
	_heal_particles.amount = 42
	_heal_particles.lifetime = 0.85
	_heal_particles.position = Vector3(0.0, 0.9, 0.0)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.55
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.initial_velocity_min = 1.6
	pm.initial_velocity_max = 3.2
	pm.gravity = Vector3(0.0, 0.4, 0.0)
	pm.color = Color(1.0, 0.72, 0.25)
	_heal_particles.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.14, 0.14)
	var qm := StandardMaterial3D.new()
	qm.albedo_color = Color(1.0, 0.78, 0.30)
	qm.emission_enabled = true
	qm.emission = Color(1.0, 0.65, 0.18)
	qm.emission_energy_multiplier = 3.2
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	q.material = qm
	_heal_particles.draw_pass_1 = q
	add_child(_heal_particles)
