class_name ModelLoader
extends RefCounted

# Универсальный загрузчик высокополигональных 3D-моделей (.glb / .gltf / .fbx)
# из res://assets/models/ и анимаций Mixamo из res://assets/animations/<role>/.
# Также поддерживает загрузку произвольного .glb файла с диска (Drag & Drop в окно игры!).

class LoadedCharacter:
	var root: Node3D
	var anim_player: AnimationPlayer
	var available_anims: PackedStringArray = []
	var source_path: String = ""
	var base_scale: float = 1.0
	var base_y_offset: float = 0.0

static func try_load_character(role: String, target_height: float, override_abs_path: String = "") -> LoadedCharacter:
	var instance: Node3D = null
	var used_path := ""

	if override_abs_path != "":
		instance = _load_gltf_from_disk(override_abs_path)
		used_path = override_abs_path
	else:
		var candidates := [
			"res://assets/models/%s.glb" % role,
			"res://assets/models/%s.gltf" % role,
			"res://assets/models/%s.fbx" % role,
			"res://assets/models/%s.tscn" % role,
		]
		for path in candidates:
			if ResourceLoader.exists(path):
				var packed = load(path)
				if packed is PackedScene:
					var inst = packed.instantiate()
					if inst is Node3D:
						instance = inst
						used_path = path
						break
			elif FileAccess.file_exists(path) and (path.ends_with(".glb") or path.ends_with(".gltf")):
				var abs_p := ProjectSettings.globalize_path(path)
				instance = _load_gltf_from_disk(abs_p)
				if instance != null:
					used_path = path
					break

	if instance == null:
		return null

	var wrapper := Node3D.new()
	wrapper.name = "Loaded_%s" % role
	wrapper.add_child(instance)

	# Включаем реалистичные тени на всех мешах импортированной модели
	_enable_shadows_recursive(instance)

	# Автоматическая нормализация роста и выравнивание ступней по y = 0
	var aabb := _compute_visual_aabb(instance)
	var scale_factor := 1.0
	var y_off := 0.0
	if aabb.size.y > 0.01:
		scale_factor = target_height / aabb.size.y
		instance.scale = Vector3.ONE * scale_factor
		y_off = -aabb.position.y * scale_factor
		instance.position.y = y_off

	var anim_player := _find_animation_player(instance)
	if anim_player == null:
		anim_player = AnimationPlayer.new()
		anim_player.name = "MergedAnimationPlayer"
		instance.add_child(anim_player)

	# Загружаем внешние анимации Mixamo из assets/animations/<role>/*.glb
	_merge_external_animations(role, anim_player)

	var result := LoadedCharacter.new()
	result.root = wrapper
	result.anim_player = anim_player
	result.available_anims = anim_player.get_animation_list()
	result.source_path = used_path
	result.base_scale = scale_factor
	result.base_y_offset = y_off
	return result

static func _load_gltf_from_disk(abs_path: String) -> Node3D:
	if not FileAccess.file_exists(abs_path):
		return null
	var gltf := GLTFDocument.new()
	var state := GLTFState.new()
	var err := gltf.append_from_file(abs_path, state)
	if err != OK:
		push_warning("ModelLoader: не удалось загрузить GLB: %s (код %d)" % [abs_path, err])
		return null
	var node := gltf.generate_scene(state)
	if node is Node3D:
		return node
	return null

static func _enable_shadows_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mi.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	for c in node.get_children():
		_enable_shadows_recursive(c)

static func _compute_visual_aabb(root: Node3D) -> AABB:
	var has_aabb := false
	var total := AABB()
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var n: Node = item[0]
		var xf: Transform3D = item[1]
		if n is Node3D and n != root:
			xf = xf * (n as Node3D).transform
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				var local_aabb := mi.mesh.get_aabb()
				var world_aabb := xf * local_aabb
				if not has_aabb:
					total = world_aabb
					has_aabb = true
				else:
					total = total.merge(world_aabb)
		for child in n.get_children():
			stack.append([child, xf])
	return total

static func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for c in node.get_children():
		var found := _find_animation_player(c)
		if found != null:
			return found
	return null

static func _merge_external_animations(role: String, target_ap: AnimationPlayer) -> void:
	var dir_path := "res://assets/animations/%s" % role
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return

	var lib := AnimationLibrary.new()
	if target_ap.has_animation_library("custom"):
		lib = target_ap.get_animation_library("custom")
	else:
		target_ap.add_animation_library("custom", lib)

	var looping_names := ["idle", "run", "walk", "stalk", "block"]

	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if not dir.current_is_dir():
			var lower := file_name.to_lower()
			if lower.ends_with(".glb") or lower.ends_with(".gltf") or lower.ends_with(".fbx"):
				var anim_key := file_name.get_basename().to_lower()
				var full_res := dir_path + "/" + file_name
				var temp_inst: Node3D = null
				if ResourceLoader.exists(full_res):
					var p = load(full_res)
					if p is PackedScene:
						temp_inst = p.instantiate() as Node3D
				elif lower.ends_with(".glb") or lower.ends_with(".gltf"):
					temp_inst = _load_gltf_from_disk(ProjectSettings.globalize_path(full_res))

				if temp_inst != null:
					var src_ap := _find_animation_player(temp_inst)
					if src_ap != null:
						var list := src_ap.get_animation_list()
						if list.size() > 0:
							var anim := src_ap.get_animation(list[0]).duplicate() as Animation
							if anim != null:
								if anim_key in looping_names:
									anim.loop_mode = Animation.LOOP_LINEAR
								else:
									anim.loop_mode = Animation.LOOP_NONE
								if lib.has_animation(anim_key):
									lib.remove_animation(anim_key)
								lib.add_animation(anim_key, anim)
					temp_inst.queue_free()
		file_name = dir.get_next()
	dir.list_dir_end()

static func play_matching_animation(ap: AnimationPlayer, keywords: Array[String], blend: float = 0.14, speed: float = 1.0) -> bool:
	if ap == null:
		return false
	var anims := ap.get_animation_list()
	if anims.is_empty():
		return false

	for kw in keywords:
		var custom_name := "custom/" + kw.to_lower()
		if ap.has_animation(custom_name):
			if ap.current_animation != custom_name:
				ap.play(custom_name, blend, speed)
			else:
				ap.speed_scale = speed
			return true

	for kw in keywords:
		var kw_l := kw.to_lower()
		for a in anims:
			if a.to_lower().contains(kw_l):
				if ap.current_animation != a:
					ap.play(a, blend, speed)
				else:
					ap.speed_scale = speed
				return true
	return false
