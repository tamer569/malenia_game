class_name MaleniaBoss
extends CharacterBody3D

signal boss_stats_changed(hp: float, max_hp: float, phase: int, boss_name: String, stance_broken: bool)
signal phase_changed(new_phase: int)
signal boss_defeated()
signal boss_lifesteal(amount: float)

enum State {
	IDLE,
	STALK,
	DASH_THRUST,
	TRIPLE_SLASH,
	OVERHEAD_SLAM,
	KICK,
	WATERFOWL_DANCE,
	PHASE2_TRANSITION,
	SCARLET_AEONIA,
	STANCE_BROKEN,
	DEAD
}

const GRAVITY := 26.0
const PHASE1_MAX_HP := 3200.0
const PHASE2_MAX_HP := 2600.0
const MAX_POISE := 100.0

var phase: int = 1
var max_hp: float = PHASE1_MAX_HP
var hp: float = PHASE1_MAX_HP
var poise: float = MAX_POISE

var state: State = State.IDLE
var _state_timer: float = 0.0
var _stalk_timer: float = 1.6
var _stalk_strafe_dir: float = 1.0
var _waterfowl_cd: float = 10.0
var _aeonia_cd: float = 16.0
var _phase_hit_flags: Array[bool] = [false, false, false, false]
var _step_timer: float = 0.0

var player: PlayerController
var arena: ArenaBuilder
var arena_main: Node

# Визуальные узлы
var model_pivot: Node3D
var _placeholder_root: Node3D
var _placeholder_arm: Node3D
var _wings_root: Node3D
var _loaded_char: ModelLoader.LoadedCharacter = null
var _weapon_base: Marker3D
var _weapon_tip: Marker3D
var _trail: WeaponTrail
var _aeonia_flower: Node3D
var _aeonia_zone_pos: Vector3 = Vector3.ZERO
var _aeonia_zone_timer: float = 0.0
var _phase_light: OmniLight3D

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

	_build_placeholder_malenia()
	_build_phase2_wings()
	_build_aeonia_lotus()

	_trail = WeaponTrail.new()
	_trail.set_colors(Color(1.0, 0.85, 0.45), Color(0.95, 0.48, 0.16))
	add_child(_trail)

	_phase_light = OmniLight3D.new()
	_phase_light.position = Vector3(0.0, 1.8, 0.0)
	_phase_light.light_color = Color(1.0, 0.78, 0.42)
	_phase_light.light_energy = 1.4
	_phase_light.omni_range = 8.5
	add_child(_phase_light)

	reload_custom_model("")
	_emit_stats()

func reload_custom_model(override_abs_path: String = "") -> bool:
	if _loaded_char != null and is_instance_valid(_loaded_char.root):
		_loaded_char.root.queue_free()
		_loaded_char = null

	var loaded := ModelLoader.try_load_character("malenia", 2.42, override_abs_path)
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
	return "Встроенный прототип (положите malenia.glb в assets/models/)"

func apply_model_calibration() -> void:
	if _loaded_char == null or not is_instance_valid(_loaded_char.root):
		return
	_loaded_char.root.rotation_degrees.y = custom_rot_y_deg
	_loaded_char.root.scale = Vector3.ONE * custom_scale_mult
	_loaded_char.root.position.y = custom_y_offset

func start_fight(spawn_pos: Vector3) -> void:
	global_position = spawn_pos
	velocity = Vector3.ZERO
	phase = 1
	max_hp = PHASE1_MAX_HP
	hp = max_hp
	poise = MAX_POISE
	state = State.STALK
	_state_timer = 0.0
	_stalk_timer = 1.3
	_waterfowl_cd = 11.0
	_aeonia_cd = 15.0
	_aeonia_zone_timer = 0.0
	_wings_root.visible = false
	_aeonia_flower.visible = false
	_phase_light.light_color = Color(1.0, 0.78, 0.42)
	_phase_light.light_energy = 1.4
	_trail.set_colors(Color(1.0, 0.85, 0.45), Color(0.95, 0.48, 0.16))
	_trail.clear_trail()
	_emit_stats()

func is_stance_broken() -> bool:
	return state == State.STANCE_BROKEN

func _physics_process(delta: float) -> void:
	if state == State.IDLE or state == State.DEAD:
		velocity.x = lerpf(velocity.x, 0.0, 6.0 * delta)
		velocity.z = lerpf(velocity.z, 0.0, 6.0 * delta)
		move_and_slide()
		return

	_waterfowl_cd = max(0.0, _waterfowl_cd - delta)
	_aeonia_cd = max(0.0, _aeonia_cd - delta)

	# Активная зона Алой Гнили после Алой Эонии
	if _aeonia_zone_timer > 0.0:
		_aeonia_zone_timer -= delta
		if _aeonia_flower.visible:
			var sc := clamp(_aeonia_zone_timer / 4.5, 0.0, 1.0)
			_aeonia_flower.scale = Vector3.ONE * (0.4 + 0.9 * sc)
		if player and is_instance_valid(player):
			if player.global_position.distance_to(_aeonia_zone_pos) < 5.6:
				player.add_scarlet_rot(24.0 * delta)
		if _aeonia_zone_timer <= 0.0:
			_aeonia_flower.visible = false

	# Восстановление стойки (poise) в покое
	if state == State.STALK:
		poise = min(MAX_POISE, poise + 4.5 * delta)

	match state:
		State.STALK:
			_process_stalk(delta)
		State.DASH_THRUST:
			_process_dash_thrust(delta)
		State.TRIPLE_SLASH:
			_process_triple_slash(delta)
		State.OVERHEAD_SLAM:
			_process_overhead_slam(delta)
		State.KICK:
			_process_kick(delta)
		State.WATERFOWL_DANCE:
			_process_waterfowl(delta)
		State.PHASE2_TRANSITION:
			_process_phase2_transition(delta)
		State.SCARLET_AEONIA:
			_process_scarlet_aeonia(delta)
		State.STANCE_BROKEN:
			_process_stance_broken(delta)

	# Гравитация (кроме воздушных фаз Waterfowl и Aeonia)
	var airborne := (state == State.WATERFOWL_DANCE and _state_timer < 1.35) or (state == State.SCARLET_AEONIA and _state_timer < 1.55) or (state == State.PHASE2_TRANSITION)
	if not airborne:
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		else:
			velocity.y = 0.0

	move_and_slide()

	if _weapon_base and _weapon_tip:
		var swinging := state in [State.DASH_THRUST, State.TRIPLE_SLASH, State.OVERHEAD_SLAM, State.WATERFOWL_DANCE]
		_trail.active = swinging
		_trail.record_point(_weapon_base.global_position, _weapon_tip.global_position)

	_update_placeholder_pose(delta)

func _process_stalk(delta: float) -> void:
	if player == null or not is_instance_valid(player) or player.state == PlayerController.State.DEAD:
		velocity = Vector3.ZERO
		return

	_face_player(9.0 * delta)
	var to_p := player.global_position - global_position
	to_p.y = 0.0
	var dist := to_p.length()
	var dir := to_p.normalized() if dist > 0.01 else Vector3.FORWARD
	var strafe := Vector3(-dir.z, 0.0, dir.x) * _stalk_strafe_dir

	var stalk_speed := 3.6 if phase == 2 else 2.4
	var desired_vel := Vector3.ZERO
	if dist > 6.5:
		desired_vel = dir * (stalk_speed * 1.35) + strafe * 1.1
	elif dist < 3.0:
		desired_vel = strafe * stalk_speed
	else:
		desired_vel = dir * (stalk_speed * 0.55) + strafe * stalk_speed

	velocity.x = lerpf(velocity.x, desired_vel.x, 7.0 * delta)
	velocity.z = lerpf(velocity.z, desired_vel.z, 7.0 * delta)

	_step_timer -= delta
	if _step_timer <= 0.0:
		_step_timer = 0.52
		AudioManager.play_sfx("step", -13.0, 0.12)
		if arena:
			arena.add_water_ripple(global_position, 0.45)

	_play_custom_anim(["stalk", "walk", "idle"], 0.2, 1.0)

	_stalk_timer -= delta
	if _stalk_timer <= 0.0:
		_choose_next_attack(dist)

func _choose_next_attack(dist: float) -> void:
	_phase_hit_flags = [false, false, false, false]
	_state_timer = 0.0
	_stalk_strafe_dir = -_stalk_strafe_dir

	# 1. Алая Эония (во 2-й фазе по откату)
	if phase == 2 and _aeonia_cd <= 0.0 and randf() < 0.48:
		state = State.SCARLET_AEONIA
		_aeonia_cd = 18.0
		AudioManager.play_sfx("waterfowl", -4.0, 0.05)
		_play_custom_anim(["aeonia", "jump", "heavy"], 0.12, 1.0)
		return

	# 2. Танец Водоплавающей Птицы (ниже 75% HP в 1-й фазе или всегда во 2-й)
	if (hp < max_hp * 0.78 or phase == 2) and _waterfowl_cd <= 0.0 and randf() < 0.42:
		state = State.WATERFOWL_DANCE
		_waterfowl_cd = 15.0 if phase == 1 else 12.5
		AudioManager.play_sfx("waterfowl", -3.0, 0.04)
		_play_custom_anim(["waterfowl", "spin", "combo", "attack"], 0.1, 1.25)
		return

	# 3. Пинок, если игрок слишком близко
	if dist < 2.6 and randf() < 0.35:
		state = State.KICK
		_play_custom_anim(["kick", "attack"], 0.08, 1.15)
		return

	# 4. Выпад-рывок со средней/дальней дистанции
	if dist > 6.0 or randf() < 0.34:
		state = State.DASH_THRUST
		AudioManager.play_sfx("swing", -5.0, 0.06)
		_play_custom_anim(["thrust", "dash", "heavy", "attack"], 0.08, 1.15)
		return

	# 5. Серия из 3-4 ударов или удар сверху
	if randf() < 0.62:
		state = State.TRIPLE_SLASH
		_play_custom_anim(["combo", "slash", "attack1"], 0.08, 1.15)
	else:
		state = State.OVERHEAD_SLAM
		_play_custom_anim(["overhead", "slam", "heavy"], 0.08, 1.05)

func _process_dash_thrust(delta: float) -> void:
	_state_timer += delta
	if _state_timer < 0.48:
		_face_player(12.0 * delta)
		velocity.x = lerpf(velocity.x, 0.0, 8.0 * delta)
		velocity.z = lerpf(velocity.z, 0.0, 8.0 * delta)
	elif _state_timer < 0.82:
		var fwd := _forward_vec()
		velocity.x = fwd.x * 20.5
		velocity.z = fwd.z * 20.5
		if arena and int(_state_timer * 20) % 2 == 0:
			arena.add_water_ripple(global_position, 0.9)
		if not _phase_hit_flags[0] and _state_timer > 0.56:
			_try_hit_player(265.0 if phase == 1 else 310.0, 4.1, true, 0, 22.0 if phase == 2 else 0.0)
	else:
		velocity.x = lerpf(velocity.x, 0.0, 9.0 * delta)
		velocity.z = lerpf(velocity.z, 0.0, 9.0 * delta)

	if _state_timer >= 1.32:
		_return_to_stalk()

func _process_triple_slash(delta: float) -> void:
	_state_timer += delta
	var hit_times := [0.42, 0.84, 1.28, 1.85]
	var fwd := _forward_vec()

	for i in range(4):
		var ht: float = hit_times[i]
		if _state_timer >= ht - 0.14 and _state_timer <= ht + 0.08:
			_face_player(10.0 * delta)
			velocity.x = fwd.x * (9.5 if i == 3 else 7.5)
			velocity.z = fwd.z * (9.5 if i == 3 else 7.5)
			if not _phase_hit_flags[i] and _state_timer >= ht:
				AudioManager.play_sfx("swing", -5.5, 0.12)
				if arena:
					arena.add_water_ripple(global_position, 0.85)
				_try_hit_player(195.0 if i < 3 else 270.0, 3.85, true, i, 14.0 if phase == 2 else 0.0)
				if state == State.STANCE_BROKEN:
					return
			break
		else:
			velocity.x = lerpf(velocity.x, 0.0, 6.0 * delta)
			velocity.z = lerpf(velocity.z, 0.0, 6.0 * delta)

	if _state_timer >= 2.35:
		_return_to_stalk()

func _process_overhead_slam(delta: float) -> void:
	_state_timer += delta
	if _state_timer < 0.62:
		_face_player(10.0 * delta)
		var fwd := _forward_vec()
		velocity.x = fwd.x * 5.2
		velocity.z = fwd.z * 5.2
	elif _state_timer < 0.92:
		velocity.x = lerpf(velocity.x, 0.0, 12.0 * delta)
		velocity.z = lerpf(velocity.z, 0.0, 12.0 * delta)
		if not _phase_hit_flags[0] and _state_timer >= 0.74:
			AudioManager.play_sfx("swing", -3.5, 0.06)
			if arena:
				arena.add_water_ripple(global_position + _forward_vec() * 2.0, 1.8)
			_try_hit_player(315.0, 4.3, true, 0, 35.0 if phase == 2 else 0.0)
			if state == State.STANCE_BROKEN:
				return
	else:
		velocity.x = lerpf(velocity.x, 0.0, 8.0 * delta)
		velocity.z = lerpf(velocity.z, 0.0, 8.0 * delta)

	if _state_timer >= 1.55:
		_return_to_stalk()

func _process_kick(delta: float) -> void:
	_state_timer += delta
	_face_player(12.0 * delta)
	var fwd := _forward_vec()
	if _state_timer > 0.25 and _state_timer < 0.50:
		velocity.x = fwd.x * 8.5
		velocity.z = fwd.z * 8.5
		if not _phase_hit_flags[0] and _state_timer >= 0.35:
			_try_hit_player(155.0, 2.9, false, 0, 0.0)
	else:
		velocity.x = lerpf(velocity.x, 0.0, 10.0 * delta)
		velocity.z = lerpf(velocity.z, 0.0, 10.0 * delta)

	if _state_timer >= 0.95:
		_return_to_stalk()

func _process_waterfowl(delta: float) -> void:
	# Легендарный Танец Водоплавающей Птицы:
	# 0.0 - 1.30s: Взлёт и зависание в воздухе (телеграф)
	# 1.30 - 2.00s: Шквал 1 (рывок + серия ударов)
	# 2.15 - 2.75s: Шквал 2
	# 2.95 - 3.65s: Шквал 3 (пролёт через игрока + финальный взрыв)
	_state_timer += delta
	_face_player(12.0 * delta)

	if _state_timer < 1.30:
		var target_y := 4.4
		global_position.y = lerpf(global_position.y, target_y, 6.0 * delta)
		velocity = Vector3.ZERO
	elif _state_timer < 2.00:
		global_position.y = lerpf(global_position.y, 0.2, 14.0 * delta)
		var fwd := _forward_vec()
		velocity.x = fwd.x * 16.5
		velocity.z = fwd.z * 16.5
		if arena:
			arena.add_water_ripple(global_position, 1.3)
		if not _phase_hit_flags[0] and _state_timer > 1.52:
			AudioManager.play_sfx("swing", -3.0, 0.14)
			_try_hit_player(220.0, 4.4, false, 0, 18.0 if phase == 2 else 0.0)
	elif _state_timer < 2.18:
		velocity.x = lerpf(velocity.x, 0.0, 10.0 * delta)
		velocity.z = lerpf(velocity.z, 0.0, 10.0 * delta)
	elif _state_timer < 2.78:
		var fwd := _forward_vec()
		velocity.x = fwd.x * 17.5
		velocity.z = fwd.z * 17.5
		if not _phase_hit_flags[1] and _state_timer > 2.38:
			AudioManager.play_sfx("swing", -3.0, 0.14)
			if arena:
				arena.add_water_ripple(global_position, 1.3)
			_try_hit_player(220.0, 4.3, false, 1, 18.0 if phase == 2 else 0.0)
	elif _state_timer < 2.98:
		velocity.x = lerpf(velocity.x, 0.0, 10.0 * delta)
		velocity.z = lerpf(velocity.z, 0.0, 10.0 * delta)
	elif _state_timer < 3.65:
		var fwd := _forward_vec()
		velocity.x = fwd.x * 19.0
		velocity.z = fwd.z * 19.0
		if not _phase_hit_flags[2] and _state_timer > 3.22:
			AudioManager.play_sfx("waterfowl", -4.0, 0.08)
			if arena:
				arena.add_water_ripple(global_position, 2.0)
			_try_hit_player(265.0, 4.9, false, 2, 24.0 if phase == 2 else 0.0)
	else:
		velocity.x = lerpf(velocity.x, 0.0, 8.0 * delta)
		velocity.z = lerpf(velocity.z, 0.0, 8.0 * delta)

	if _state_timer >= 4.25:
		_return_to_stalk()

func _process_phase2_transition(delta: float) -> void:
	_state_timer += delta
	velocity = Vector3.ZERO
	_face_player(6.0 * delta)
	global_position.y = lerpf(global_position.y, 3.8, 3.0 * delta)

	if _state_timer >= 1.6 and not _wings_root.visible:
		_wings_root.visible = true
		_phase_light.light_color = Color(1.0, 0.25, 0.12)
		_phase_light.light_energy = 3.6
		_trail.set_colors(Color(1.0, 0.35, 0.18), Color(0.75, 0.05, 0.08))
		phase_changed.emit(2)
		AudioManager.set_phase2_ambient(true)

	if _state_timer >= 2.2:
		# Сразу после пробуждения Богини Гнили она обрушивает Алую Эонию!
		state = State.SCARLET_AEONIA
		_state_timer = 0.65
		_phase_hit_flags = [false, false, false, false]
		AudioManager.play_sfx("waterfowl", -3.0, 0.04)

func _process_scarlet_aeonia(delta: float) -> void:
	_state_timer += delta
	if _state_timer < 1.55:
		_face_player(10.0 * delta)
		global_position.y = lerpf(global_position.y, 6.2, 4.5 * delta)
		velocity = Vector3.ZERO
	elif _state_timer < 1.95:
		# Стремительное пике в точку игрока
		if player and is_instance_valid(player):
			var target := player.global_position
			var dir := (target - global_position)
			velocity = dir.normalized() * 24.0
		if global_position.y <= 0.35 or _state_timer >= 1.88:
			global_position.y = 0.0
			velocity = Vector3.ZERO
			if not _phase_hit_flags[0]:
				_phase_hit_flags[0] = true
				_trigger_aeonia_bloom()
	else:
		velocity = Vector3.ZERO

	if _state_timer >= 3.2:
		_return_to_stalk()

func _trigger_aeonia_bloom() -> void:
	AudioManager.play_sfx("aeonia", -1.0, 0.03)
	_aeonia_zone_pos = global_position
	_aeonia_zone_timer = 6.0
	_aeonia_flower.global_position = Vector3(global_position.x, 0.05, global_position.z)
	_aeonia_flower.scale = Vector3.ONE * 1.25
	_aeonia_flower.visible = true

	if arena:
		arena.add_water_ripple(global_position, 2.5)
	if player and is_instance_valid(player):
		if player.camera_rig:
			player.camera_rig.add_shake(0.45)
		if player.global_position.distance_to(global_position) < 6.2:
			player.receive_boss_attack(390.0, global_position, false, 65.0)

func _process_stance_broken(delta: float) -> void:
	_state_timer += delta
	velocity.x = lerpf(velocity.x, 0.0, 10.0 * delta)
	velocity.z = lerpf(velocity.z, 0.0, 10.0 * delta)
	if _state_timer >= 3.2:
		poise = MAX_POISE
		_return_to_stalk()
		_emit_stats()

func _return_to_stalk() -> void:
	state = State.STALK
	_state_timer = 0.0
	_stalk_timer = randf_range(0.75, 1.55) if phase == 2 else randf_range(1.15, 2.2)

func _try_hit_player(damage: float, reach: float, can_parry: bool, flag_idx: int, rot_build: float) -> void:
	_phase_hit_flags[flag_idx] = true
	if player == null or not is_instance_valid(player):
		return
	var dist := global_position.distance_to(player.global_position)
	if dist > reach:
		return

	var res := player.receive_boss_attack(damage, global_position, can_parry, rot_build)
	if res == "PARRIED":
		poise -= 50.0
		if poise <= 0.0:
			_enter_stance_break()
		else:
			state = State.STALK
			_stalk_timer = 0.9
	elif res == "HIT" or res == "BLOCKED":
		# Каноничный вампиризм Малении (лечится даже сквозь блок!)
		var heal_amt := max_hp * (0.045 if res == "HIT" else 0.025)
		hp = min(max_hp, hp + heal_amt)
		boss_lifesteal.emit(heal_amt)
		_emit_stats()

func receive_player_hit(damage: float, poise_damage: float, is_riposte: bool) -> void:
	if state == State.DEAD or state == State.PHASE2_TRANSITION:
		return

	hp = max(0.0, hp - damage)
	AudioManager.play_sfx("hit", -2.0, 0.08)

	if is_riposte and state == State.STANCE_BROKEN:
		poise = MAX_POISE
		_return_to_stalk()
	else:
		poise -= poise_damage
		if poise <= 0.0 and state not in [State.WATERFOWL_DANCE, State.SCARLET_AEONIA]:
			_enter_stance_break()

	if hp <= 0.0:
		if phase == 1:
			phase = 2
			max_hp = PHASE2_MAX_HP
			hp = max_hp * 0.85
			poise = MAX_POISE
			state = State.PHASE2_TRANSITION
			_state_timer = 0.0
			AudioManager.play_sfx("aeonia", -3.0, 0.04)
		else:
			state = State.DEAD
			_aeonia_flower.visible = false
			AudioManager.play_sfx("boss_death", -1.5, 0.02)
			_play_custom_anim(["death", "die"], 0.15, 1.0)
			boss_defeated.emit()

	_emit_stats()

func _enter_stance_break() -> void:
	state = State.STANCE_BROKEN
	_state_timer = 0.0
	AudioManager.play_sfx("parry", -2.0, 0.05)
	_play_custom_anim(["stagger", "kneel", "hit"], 0.08, 0.85)
	_emit_stats()

func _face_player(weight: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	var d := player.global_position - global_position
	d.y = 0.0
	if d.length() > 0.05:
		model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, atan2(d.x, d.z), clamp(weight, 0.0, 1.0))

func _forward_vec() -> Vector3:
	return Vector3(sin(model_pivot.rotation.y), 0.0, cos(model_pivot.rotation.y)).normalized()

func _play_custom_anim(keywords: Array[String], blend: float, speed: float) -> void:
	if _loaded_char != null:
		ModelLoader.play_matching_animation(_loaded_char.anim_player, keywords, blend, speed)

func _emit_stats() -> void:
	var bname := "МАЛЕНИЯ, КЛИНОК МИКЕЛЛЫ" if phase == 1 else "МАЛЕНИЯ, БОГИНЯ ГНИЛИ"
	boss_stats_changed.emit(hp, max_hp, phase, bname, state == State.STANCE_BROKEN)

# ----- Стильный встроенный прототип Малении (скрывается автоматически при добавлении malenia.glb) -----
func _build_placeholder_malenia() -> void:
	_placeholder_root = Node3D.new()
	_placeholder_root.name = "PlaceholderMalenia"
	model_pivot.add_child(_placeholder_root)

	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.84, 0.67, 0.32)
	gold.metallic = 0.94
	gold.roughness = 0.24

	var scarlet := StandardMaterial3D.new()
	scarlet.albedo_color = Color(0.46, 0.08, 0.09)
	scarlet.roughness = 0.85
	scarlet.cull_mode = BaseMaterial3D.CULL_DISABLED

	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.85, 0.87, 0.92)
	steel.metallic = 0.98
	steel.roughness = 0.14

	# Высокий стройный силуэт Малении (2.42 м)
	var body := MeshInstance3D.new()
	var bm := CapsuleMesh.new()
	bm.radius = 0.25
	bm.height = 1.55
	body.mesh = bm
	body.material_override = scarlet
	body.position = Vector3(0.0, 1.25, 0.0)
	_placeholder_root.add_child(body)

	# Крылатый шлем Валькирии
	var helm := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.20
	hm.height = 0.45
	helm.mesh = hm
	helm.material_override = gold
	helm.position = Vector3(0.0, 2.18, 0.0)
	_placeholder_root.add_child(helm)

	for side in [-1.0, 1.0]:
		var wing := MeshInstance3D.new()
		var wm := BoxMesh.new()
		wm.size = Vector3(0.04, 0.36, 0.44)
		wing.mesh = wm
		wing.material_override = gold
		wing.position = Vector3(side * 0.24, 2.28, -0.10)
		wing.rotation_degrees = Vector3(24.0, side * -18.0, side * -22.0)
		_placeholder_root.add_child(wing)

	# Золотой протез правой руки + длинная катана «Длань Малении»
	_placeholder_arm = Node3D.new()
	_placeholder_arm.position = Vector3(0.34, 1.65, 0.08)
	_placeholder_root.add_child(_placeholder_arm)

	var arm_mesh := MeshInstance3D.new()
	var am := CylinderMesh.new()
	am.top_radius = 0.06
	am.bottom_radius = 0.05
	am.height = 0.72
	arm_mesh.mesh = am
	arm_mesh.material_override = gold
	arm_mesh.position = Vector3(0.0, -0.22, 0.18)
	arm_mesh.rotation_degrees.x = 45.0
	_placeholder_arm.add_child(arm_mesh)

	var katana := MeshInstance3D.new()
	var km := BoxMesh.new()
	km.size = Vector3(0.035, 2.45, 0.06)
	katana.mesh = km
	katana.material_override = steel
	katana.position = Vector3(0.0, 0.55, 1.15)
	katana.rotation_degrees.x = 68.0
	_placeholder_arm.add_child(katana)

	_weapon_base = Marker3D.new()
	_weapon_base.position = Vector3(0.0, -0.1, 0.35)
	_placeholder_arm.add_child(_weapon_base)

	_weapon_tip = Marker3D.new()
	_weapon_tip.position = Vector3(0.0, 1.25, 2.25)
	_placeholder_arm.add_child(_weapon_tip)

func _build_phase2_wings() -> void:
	# Светящиеся крылья из бабочек Алой Гнили (появляются и на кастомной .glb модели во 2-й фазе!)
	_wings_root = Node3D.new()
	_wings_root.position = Vector3(0.0, 1.75, -0.32)
	_wings_root.visible = false
	model_pivot.add_child(_wings_root)

	var wing_mat := StandardMaterial3D.new()
	wing_mat.albedo_color = Color(1.0, 0.38, 0.16, 0.82)
	wing_mat.emission_enabled = true
	wing_mat.emission = Color(1.0, 0.32, 0.10)
	wing_mat.emission_energy_multiplier = 3.2
	wing_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wing_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	for side in [-1.0, 1.0]:
		for feather in range(4):
			var f := MeshInstance3D.new()
			var fm := PrismMesh.new()
			fm.size = Vector3(0.55, 2.4 - feather * 0.32, 0.04)
			f.mesh = fm
			f.material_override = wing_mat
			f.position = Vector3(side * (1.05 + feather * 0.32), 0.55 - feather * 0.25, -0.25)
			f.rotation_degrees = Vector3(12.0, side * -24.0, side * (-52.0 - feather * 14.0))
			_wings_root.add_child(f)

func _build_aeonia_lotus() -> void:
	_aeonia_flower = Node3D.new()
	_aeonia_flower.top_level = true
	_aeonia_flower.visible = false
	add_child(_aeonia_flower)

	var mat := ShaderMaterial.new()
	var sh = load("res://shaders/scarlet_aeonia.gdshader")
	if sh:
		mat.shader = sh

	# Многослойный распускающийся бутон Алой Эонии
	for ring in range(2):
		var petals := 10 if ring == 0 else 14
		var tilt := 34.0 if ring == 0 else 60.0
		var h := 4.4 if ring == 0 else 3.4
		for i in range(petals):
			var a := (TAU / float(petals)) * float(i) + ring * 0.22
			var p := MeshInstance3D.new()
			var pm := SphereMesh.new()
			pm.radius = 1.25
			pm.height = h
			p.mesh = pm
			p.material_override = mat
			p.scale = Vector3(0.75, 1.0, 0.16)
			p.position = Vector3(sin(a) * (1.2 + ring * 0.9), h * 0.35, cos(a) * (1.2 + ring * 0.9))
			p.rotation_degrees = Vector3(tilt, rad_to_deg(a), 0.0)
			_aeonia_flower.add_child(p)

	var lotus_light := OmniLight3D.new()
	lotus_light.position = Vector3(0.0, 2.2, 0.0)
	lotus_light.light_color = Color(1.0, 0.22, 0.10)
	lotus_light.light_energy = 8.0
	lotus_light.omni_range = 15.0
	_aeonia_flower.add_child(lotus_light)

func _update_placeholder_pose(delta: float) -> void:
	if _wings_root.visible:
		var flap := sin(Time.get_ticks_msec() * 0.005) * 8.0
		_wings_root.rotation_degrees.x = flap

	if _placeholder_root == null or not _placeholder_root.visible:
		return

	var target_arm := Vector3(-18.0, 0.0, 0.0)
	var target_y := 0.0

	match state:
		State.DASH_THRUST:
			target_arm = Vector3(68.0, 0.0, 0.0) if _state_timer > 0.45 else Vector3(-65.0, 25.0, 0.0)
		State.TRIPLE_SLASH:
			target_arm = Vector3(sin(_state_timer * 14.0) * 85.0, cos(_state_timer * 12.0) * 75.0, 25.0)
		State.OVERHEAD_SLAM:
			target_arm = Vector3(-125.0 if _state_timer < 0.62 else 95.0, 0.0, 0.0)
		State.WATERFOWL_DANCE:
			if _state_timer < 1.30:
				target_arm = Vector3(-90.0, 35.0, -35.0)
			else:
				_placeholder_root.rotation_degrees.y += 920.0 * delta
				target_arm = Vector3(30.0, 0.0, 75.0)
		State.STANCE_BROKEN:
			target_y = -0.65
			target_arm = Vector3(50.0, 0.0, 0.0)
		State.DEAD:
			target_y = -0.85

	if state != State.WATERFOWL_DANCE or _state_timer < 1.30:
		_placeholder_root.rotation_degrees.y = lerpf(_placeholder_root.rotation_degrees.y, 0.0, 10.0 * delta)
	_placeholder_root.position.y = lerpf(_placeholder_root.position.y, target_y, 8.0 * delta)
	_placeholder_arm.rotation_degrees = _placeholder_arm.rotation_degrees.lerp(target_arm, 14.0 * delta)
