class_name EldenHUD
extends CanvasLayer

signal start_fight_requested()
signal retry_requested()
signal calibration_changed(role: String, rot_y: float, scale_m: float, y_off: float)

var _hp_bar: ProgressBar
var _hp_lag: ProgressBar
var _stam_bar: ProgressBar
var _flask_lbl: Label
var _rot_box: VBoxContainer
var _rot_bar: ProgressBar

var _boss_box: VBoxContainer
var _boss_name_lbl: Label
var _boss_hp_bar: ProgressBar
var _boss_hp_lag: ProgressBar
var _boss_dmg_lbl: Label
var _stance_lbl: Label

var _lock_dot: ColorRect
var _preset_lbl: Label
var _help_panel: PanelContainer

var _banner_overlay: ColorRect
var _banner_title: Label
var _banner_sub: Label
var _banner_btn: Button

var _calib_panel: PanelContainer
var _player_status_lbl: Label
var _boss_status_lbl: Label
var _p_rot := 0.0
var _p_scale := 1.0
var _b_rot := 0.0
var _b_scale := 1.0

var _accum_dmg: float = 0.0
var _dmg_reset_timer: float = 0.0
var _boss_hp_target: float = 1.0
var _player_hp_target: float = 1.0

func _ready() -> void:
	_build_player_bars()
	_build_boss_bar()
	_build_lock_dot()
	_build_help_and_preset()
	_build_calibration_panel()
	_build_banner_overlay()

func _process(delta: float) -> void:
	if _hp_lag and _hp_bar:
		_hp_lag.value = lerpf(_hp_lag.value, _player_hp_target, 4.5 * delta)
	if _boss_hp_lag and _boss_hp_bar:
		_boss_hp_lag.value = lerpf(_boss_hp_lag.value, _boss_hp_target, 3.8 * delta)
	if _dmg_reset_timer > 0.0:
		_dmg_reset_timer -= delta
		if _dmg_reset_timer <= 0.0:
			_accum_dmg = 0.0
			_boss_dmg_lbl.text = ""

func update_player_stats(hp: float, max_hp: float, stam: float, max_stam: float, flasks: int, rot_build: float, rot_active: bool) -> void:
	_hp_bar.max_value = max_hp
	_hp_lag.max_value = max_hp
	_hp_bar.value = hp
	_player_hp_target = hp

	_stam_bar.max_value = max_stam
	_stam_bar.value = stam

	_flask_lbl.text = "ФЛЯГА БАГРОВЫХ СЛЁЗ [R]: %d" % flasks
	_rot_box.visible = rot_build > 1.0 or rot_active
	_rot_bar.value = rot_build

func update_boss_stats(hp: float, max_hp: float, phase: int, boss_name: String, stance_broken: bool) -> void:
	_boss_name_lbl.text = boss_name
	_boss_hp_bar.max_value = max_hp
	_boss_hp_lag.max_value = max_hp
	_boss_hp_bar.value = hp
	_boss_hp_target = hp
	_boss_name_lbl.modulate = Color(1.0, 0.65, 0.55) if phase == 2 else Color(0.95, 0.90, 0.78)
	_stance_lbl.visible = stance_broken

func show_hit_damage(dmg: float, is_crit: bool) -> void:
	_accum_dmg += dmg
	_dmg_reset_timer = 2.4
	_boss_dmg_lbl.text = ("КРИТ! " if is_crit else "") + str(int(_accum_dmg))

func update_lock_reticle(cam: Camera3D, locked: bool, target: Node3D) -> void:
	if not locked or target == null or not is_instance_valid(target) or cam == null:
		_lock_dot.visible = false
		return
	var world_p := target.global_position + Vector3(0.0, 1.45, 0.0)
	if cam.is_position_behind(world_p):
		_lock_dot.visible = false
		return
	_lock_dot.visible = true
	var sp := cam.unproject_position(world_p)
	_lock_dot.position = sp - _lock_dot.size * 0.5

func set_graphics_preset_label(name_str: String) -> void:
	if _preset_lbl:
		_preset_lbl.text = "[F1] Графика: %s  |  [F3] 3D-модели (.glb)  |  [H] Управление" % name_str

func update_model_statuses(player_txt: String, boss_txt: String) -> void:
	if _player_status_lbl:
		_player_status_lbl.text = "Игрок (player.glb): " + player_txt
	if _boss_status_lbl:
		_boss_status_lbl.text = "Босс (malenia.glb): " + boss_txt

func toggle_help() -> void:
	_help_panel.visible = not _help_panel.visible

func toggle_calibration() -> bool:
	_calib_panel.visible = not _calib_panel.visible
	return _calib_panel.visible

func show_title_screen() -> void:
	_boss_box.visible = false
	_banner_overlay.visible = true
	_banner_title.text = "ELDEN RING"
	_banner_title.modulate = Color(0.92, 0.78, 0.45)
	_banner_sub.text = "КОРНИ СВЯТОГО ДРЕВА — МАЛЕНИЯ, КЛИНОК МИКЕЛЛЫ
(Перетащите .glb файлы прямо в окно или положите в assets/models/)"
	_banner_btn.text = "ВОЙТИ В ТУМАН"
	_banner_btn.visible = true

func hide_banner_start_fight() -> void:
	_banner_overlay.visible = false
	_boss_box.visible = true

func show_end_banner(victory: bool) -> void:
	_banner_overlay.visible = true
	if victory:
		_banner_title.text = "ПОЛУБОГ ПОВЕРЖЕН"
		_banner_title.modulate = Color(0.96, 0.80, 0.38)
		_banner_sub.text = "«Твоя сила поистине велика... метка истинного владыки.»"
	else:
		_banner_title.text = "ВЫ ПОГИБЛИ"
		_banner_title.modulate = Color(0.78, 0.14, 0.12)
		_banner_sub.text = "«Я — Маления, Клинок Микеллы. И я не знала поражений.»"
	_banner_btn.text = "СРАЗИТЬСЯ СНОВА [Enter]"
	_banner_btn.visible = true

func _make_bar_style(fill_col: Color, border_col: Color = Color(0.75, 0.64, 0.42, 0.55)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill_col
	sb.border_color = border_col
	sb.set_border_width_all(1)
	sb.corner_radius_top_left = 1
	sb.corner_radius_top_right = 1
	sb.corner_radius_bottom_left = 1
	sb.corner_radius_bottom_right = 1
	return sb

func _build_player_bars() -> void:
	var box := VBoxContainer.new()
	box.position = Vector2(32, 28)
	box.custom_minimum_size = Vector2(360, 0)
	box.add_theme_constant_override("separation", 6)
	add_child(box)

	# HP с отложенным золотым индикатором урона
	var hp_holder := Control.new()
	hp_holder.custom_minimum_size = Vector2(360, 16)
	box.add_child(hp_holder)

	_hp_lag = ProgressBar.new()
	_hp_lag.show_percentage = false
	_hp_lag.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hp_lag.add_theme_stylebox_override("background", _make_bar_style(Color(0.08, 0.06, 0.06, 0.85)))
	_hp_lag.add_theme_stylebox_override("fill", _make_bar_style(Color(0.88, 0.72, 0.28, 0.9), Color.TRANSPARENT))
	hp_holder.add_child(_hp_lag)

	_hp_bar = ProgressBar.new()
	_hp_bar.show_percentage = false
	_hp_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hp_bar.add_theme_stylebox_override("background", _make_bar_style(Color.TRANSPARENT, Color.TRANSPARENT))
	_hp_bar.add_theme_stylebox_override("fill", _make_bar_style(Color(0.64, 0.12, 0.12, 0.96), Color.TRANSPARENT))
	hp_holder.add_child(_hp_bar)

	# Выносливость
	_stam_bar = ProgressBar.new()
	_stam_bar.show_percentage = false
	_stam_bar.custom_minimum_size = Vector2(280, 11)
	_stam_bar.add_theme_stylebox_override("background", _make_bar_style(Color(0.06, 0.08, 0.06, 0.85)))
	_stam_bar.add_theme_stylebox_override("fill", _make_bar_style(Color(0.18, 0.54, 0.25, 0.95), Color.TRANSPARENT))
	box.add_child(_stam_bar)

	_flask_lbl = Label.new()
	_flask_lbl.add_theme_font_size_override("font_size", 14)
	_flask_lbl.modulate = Color(0.95, 0.82, 0.56)
	box.add_child(_flask_lbl)

	# Шкала Алой Гнили
	_rot_box = VBoxContainer.new()
	_rot_box.visible = false
	_rot_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_rot_box.position = Vector2(-130, 120)
	_rot_box.custom_minimum_size = Vector2(260, 0)
	add_child(_rot_box)

	var rot_l := Label.new()
	rot_l.text = "АЛАЯ ГНИЛЬ"
	rot_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rot_l.modulate = Color(1.0, 0.36, 0.22)
	_rot_box.add_child(rot_l)

	_rot_bar = ProgressBar.new()
	_rot_bar.max_value = 100.0
	_rot_bar.show_percentage = false
	_rot_bar.custom_minimum_size = Vector2(260, 10)
	_rot_bar.add_theme_stylebox_override("background", _make_bar_style(Color(0.1, 0.04, 0.04, 0.85)))
	_rot_bar.add_theme_stylebox_override("fill", _make_bar_style(Color(0.88, 0.20, 0.12, 0.95), Color.TRANSPARENT))
	_rot_box.add_child(_rot_bar)

func _build_boss_bar() -> void:
	_boss_box = VBoxContainer.new()
	_boss_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_boss_box.offset_left = -420
	_boss_box.offset_right = 420
	_boss_box.offset_top = -126
	_boss_box.offset_bottom = -36
	_boss_box.add_theme_constant_override("separation", 5)
	add_child(_boss_box)

	_stance_lbl = Label.new()
	_stance_lbl.text = "✦ СТОЙКА ПРОБИТА — НАЖМИТЕ [ЛКМ] ВПЛОТНУЮ ДЛЯ КРИТИЧЕСКОГО УДАРА ✦"
	_stance_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stance_lbl.modulate = Color(1.0, 0.86, 0.42)
	_stance_lbl.visible = false
	_boss_box.add_child(_stance_lbl)

	var header := HBoxContainer.new()
	_boss_box.add_child(header)

	_boss_name_lbl = Label.new()
	_boss_name_lbl.text = "МАЛЕНИЯ, КЛИНОК МИКЕЛЛЫ"
	_boss_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_boss_name_lbl.add_theme_font_size_override("font_size", 20)
	header.add_child(_boss_name_lbl)

	_boss_dmg_lbl = Label.new()
	_boss_dmg_lbl.add_theme_font_size_override("font_size", 18)
	_boss_dmg_lbl.modulate = Color(1.0, 0.85, 0.55)
	header.add_child(_boss_dmg_lbl)

	var bh := Control.new()
	bh.custom_minimum_size = Vector2(840, 18)
	_boss_box.add_child(bh)

	_boss_hp_lag = ProgressBar.new()
	_boss_hp_lag.show_percentage = false
	_boss_hp_lag.set_anchors_preset(Control.PRESET_FULL_RECT)
	_boss_hp_lag.add_theme_stylebox_override("background", _make_bar_style(Color(0.06, 0.05, 0.05, 0.88)))
	_boss_hp_lag.add_theme_stylebox_override("fill", _make_bar_style(Color(0.92, 0.76, 0.30, 0.9), Color.TRANSPARENT))
	bh.add_child(_boss_hp_lag)

	_boss_hp_bar = ProgressBar.new()
	_boss_hp_bar.show_percentage = false
	_boss_hp_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_boss_hp_bar.add_theme_stylebox_override("background", _make_bar_style(Color.TRANSPARENT, Color.TRANSPARENT))
	_boss_hp_bar.add_theme_stylebox_override("fill", _make_bar_style(Color(0.68, 0.10, 0.10, 0.96), Color.TRANSPARENT))
	bh.add_child(_boss_hp_bar)

func _build_lock_dot() -> void:
	_lock_dot = ColorRect.new()
	_lock_dot.size = Vector2(10, 10)
	_lock_dot.color = Color(1.0, 0.95, 0.78, 0.95)
	_lock_dot.visible = false
	add_child(_lock_dot)

func _build_help_and_preset() -> void:
	_preset_lbl = Label.new()
	_preset_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_preset_lbl.offset_left = -580
	_preset_lbl.offset_right = -24
	_preset_lbl.offset_top = 20
	_preset_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_preset_lbl.add_theme_font_size_override("font_size", 13)
	_preset_lbl.modulate = Color(0.88, 0.84, 0.72, 0.88)
	add_child(_preset_lbl)

	_help_panel = PanelContainer.new()
	_help_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_help_panel.offset_left = -360
	_help_panel.offset_right = -24
	_help_panel.offset_top = 52
	_help_panel.add_theme_stylebox_override("panel", _make_bar_style(Color(0.06, 0.05, 0.05, 0.78)))
	add_child(_help_panel)

	var l := Label.new()
	l.add_theme_font_size_override("font_size", 13)
	l.modulate = Color(0.92, 0.88, 0.78)
	l.text = (
		"WASD — движение | Shift — спринт
"
		+ "Space — перекат (i-frames)
"
		+ "ЛКМ — серия 3 ударов / Рипост
"
		+ "ПКМ / E — тяжёлый удар (пробой стойки)
"
		+ "F — парирование (нажать) / блок (держать)
"
		+ "Q / СКМ — захват цели (Lock-On)
"
		+ "R — Фляга | Esc — курсор"
	)
	_help_panel.add_child(l)

func _build_calibration_panel() -> void:
	_calib_panel = PanelContainer.new()
	_calib_panel.visible = false
	_calib_panel.set_anchors_preset(Control.PRESET_CENTER)
	_calib_panel.offset_left = -290
	_calib_panel.offset_right = 290
	_calib_panel.offset_top = -180
	_calib_panel.offset_bottom = 180
	_calib_panel.add_theme_stylebox_override("panel", _make_bar_style(Color(0.07, 0.06, 0.06, 0.94)))
	add_child(_calib_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	_calib_panel.add_child(vb)

	var title := Label.new()
	title.text = "КАЛИБРОВКА И СТАТУС 3D-МОДЕЛЕЙ (.GLB)  [F3 — закрыть]"
	title.modulate = Color(0.95, 0.80, 0.45)
	vb.add_child(title)

	_player_status_lbl = Label.new()
	_player_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	vb.add_child(_player_status_lbl)

	var p_row := HBoxContainer.new()
	vb.add_child(p_row)
	_add_btn(p_row, "Игрок: Повернуть +90°", func():
		_p_rot = fmod(_p_rot + 90.0, 360.0)
		calibration_changed.emit("player", _p_rot, _p_scale, 0.0)
	)
	_add_btn(p_row, "Масштаб -10%", func():
		_p_scale = max(0.3, _p_scale - 0.1)
		calibration_changed.emit("player", _p_rot, _p_scale, 0.0)
	)
	_add_btn(p_row, "Масштаб +10%", func():
		_p_scale = min(3.0, _p_scale + 0.1)
		calibration_changed.emit("player", _p_rot, _p_scale, 0.0)
	)

	_boss_status_lbl = Label.new()
	_boss_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	vb.add_child(_boss_status_lbl)

	var b_row := HBoxContainer.new()
	vb.add_child(b_row)
	_add_btn(b_row, "Маления: Повернуть +90°", func():
		_b_rot = fmod(_b_rot + 90.0, 360.0)
		calibration_changed.emit("malenia", _b_rot, _b_scale, 0.0)
	)
	_add_btn(b_row, "Масштаб -10%", func():
		_b_scale = max(0.3, _b_scale - 0.1)
		calibration_changed.emit("malenia", _b_rot, _b_scale, 0.0)
	)
	_add_btn(b_row, "Масштаб +10%", func():
		_b_scale = min(3.0, _b_scale + 0.1)
		calibration_changed.emit("malenia", _b_rot, _b_scale, 0.0)
	)

	var tip := Label.new()
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD
	tip.modulate = Color(0.8, 0.78, 0.72)
	tip.text = "Совет: вы можете перетащить .glb файл прямо из проводника в окно игры!
Если в имени файла есть 'malenia' или 'boss' — он заменит Малению, иначе — Погасшего Рыцаря."
	vb.add_child(tip)

func _add_btn(parent: Node, label_text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = label_text
	b.pressed.connect(cb)
	parent.add_child(b)

func _build_banner_overlay() -> void:
	_banner_overlay = ColorRect.new()
	_banner_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_banner_overlay.color = Color(0.03, 0.025, 0.02, 0.72)
	add_child(_banner_overlay)

	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_banner_overlay.add_child(cc)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 18)
	cc.add_child(vb)

	_banner_title = Label.new()
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_title.add_theme_font_size_override("font_size", 58)
	vb.add_child(_banner_title)

	_banner_sub = Label.new()
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_sub.add_theme_font_size_override("font_size", 18)
	_banner_sub.modulate = Color(0.90, 0.86, 0.76)
	vb.add_child(_banner_sub)

	_banner_btn = Button.new()
	_banner_btn.custom_minimum_size = Vector2(280, 48)
	_banner_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_banner_btn.pressed.connect(func():
		if _banner_title.text == "ELDEN RING":
			start_fight_requested.emit()
		else:
			retry_requested.emit()
	)
	vb.add_child(_banner_btn)
