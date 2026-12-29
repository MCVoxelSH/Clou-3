extends RefCounted
class_name LevelEditorBuilder


const BUILDING_SCRIPT := preload("res://assets/scripts/building.gd")
const LEVEL_EDITOR_COLLISION := preload("res://assets/scripts/level_editor/level_editor_collision.gd")
const DOOR_OUTSIDE_SCENE := "res://Clou2/Scenes/Tür_Außen.tscn"
const DOOR_INSIDE_SCENE := "res://Clou2/Scenes/Tür_Innen.tscn"
const WINDOW_SCENE := "res://Clou2/Scenes/window_standard.tscn"
const GATE_SCENE := "res://Clou2/Scenes/Tor [Groß].tscn"
const CONTAINER_SCENE := "res://assets/Scenes/Containers/container.tscn"
const ALARM_SYSTEM_SCENE := "res://assets/Scenes/Security/alarm_system.tscn"
const LOOT_SCENE := "res://assets/Scenes/Items/Loot/loot.tscn"
const SWITCH_SCENE := "res://Clou2/Scenes/SwitchRed.tscn"
const CAMERA_SCENE := "res://Clou2/Scenes/Camera.tscn"
const NOISE_DETECTOR_SCENE := "res://Clou2/Scenes/noise_detector.tscn"
const VEHICLE_SCRIPT := preload("res://assets/scripts/Interactable/Vehicle.gd")
const INTERACTABLE_SCRIPT := preload("res://assets/scripts/Interactable/interactable.gd")
const GUARD_SCENE := "res://assets/Scenes/guard.tscn"
const DEFAULT_GUARD_DATA := "res://data/characters/Wachmann_2765.tres"

const FLOOR_HEIGHT := 0.3


static func create_level(display_name: String = "New Heist") -> Node3D:
	var root := Node3D.new()
	root.name = _make_safe_node_name(display_name)
	root.scale = Vector3(10.0, 10.0, 10.0)
	root.set_script(BUILDING_SCRIPT)
	root.set("mission_display_name", display_name)
	root.set("mission_description", "")
	root.set("number_of_floors", 0)
	root.set("min_loot", 0)
	root.set("music_track", load("res://assets/Clou original files/Audio/Music/Track07.ogg"))

	var outside := Node3D.new()
	outside.name = "Outside"
	root.add_child(outside)

	var inside := Node3D.new()
	inside.name = "Inside"
	root.add_child(inside)

	_create_floor_structure(outside, 0, false)
	_create_floor_structure(inside, 0, true)
	_create_mission_markers(root)

	# Das Level wird später als Kind der vorhandenen NavigationRegion3D eingefügt.
	# Es bekommt daher bewusst keine verschachtelte NavigationRegion3D.
	root.add_to_group("level_editor_nav_source")
	return root


static func create_floor_structure(index: int, inside: bool) -> Node3D:
	var floor := Node3D.new()
	floor.name = "Floor%d" % index
	floor.position.y = float(index) * FLOOR_HEIGHT

	var geometry := Node3D.new()
	geometry.name = "Geometry"
	floor.add_child(geometry)

	var interactables := Node3D.new()
	interactables.name = "Interactables"
	floor.add_child(interactables)

	for folder_name in [
		"Doors",
		"Gates",
		"Windows",
		"Switches",
		"Cameras",
		"Alarms",
		"Containers",
		"Vehicles",
		"Props"
	]:
		var folder := Node3D.new()
		folder.name = folder_name
		interactables.add_child(folder)

	var loot := Node3D.new()
	loot.name = "Loot"
	interactables.add_child(loot)

	var actors := Node3D.new()
	actors.name = "Actors"
	floor.add_child(actors)

	var surface_size := Vector2(1.2, 1.2) if inside else Vector2(2.4, 2.4)
	_add_floor_surface(geometry, "FloorSurface", surface_size, inside)
	return floor


static func _create_floor_structure(parent: Node3D, index: int, inside: bool) -> Node3D:
	var floor := create_floor_structure(index, inside)
	parent.add_child(floor)
	return floor


## Returns only missing branches/folders. Existing nodes and their contents are untouched.
## Each entry contains the existing parent and a detached subtree to add beneath it.
static func collect_missing_structure(root: Node3D) -> Array[Dictionary]:
	var additions: Array[Dictionary] = []

	for branch_name in ["Outside", "Inside"]:
		var inside :bool= branch_name == "Inside"
		var branch := root.get_node_or_null(branch_name) as Node3D

		if branch == null:
			if root.get_node_or_null(branch_name) != null:
				push_warning("Cannot prepare mission structure: '%s' is not a Node3D." % branch_name)
				continue

			branch = Node3D.new()
			branch.name = branch_name
			branch.add_child(create_floor_structure(0, inside))
			additions.append({"parent": root, "node": branch})
			continue

		var ground_floor := branch.get_node_or_null("Floor0") as Node3D
		if ground_floor == null:
			if branch.get_node_or_null("Floor0") != null:
				push_warning("Cannot prepare mission structure: '%s/Floor0' is not a Node3D." % branch_name)
				continue

			additions.append({
				"parent": branch,
				"node": create_floor_structure(0, inside)
			})
			continue

		_collect_missing_floor_folders(ground_floor, additions)

	return additions


static func _collect_missing_floor_folders(
	floor: Node3D,
	additions: Array[Dictionary]
) -> void:
	for folder_name in ["Geometry", "Actors"]:
		var existing_folder := floor.get_node_or_null(folder_name)
		if existing_folder == null:
			var folder := Node3D.new()
			folder.name = folder_name
			additions.append({"parent": floor, "node": folder})
		elif not existing_folder is Node3D:
			push_warning("Cannot prepare '%s/%s': expected a Node3D folder." % [floor.get_path(), folder_name])

	var interactables := floor.get_node_or_null("Interactables") as Node3D
	if interactables == null:
		if floor.get_node_or_null("Interactables") != null:
			push_warning("Cannot prepare '%s': Interactables is not a Node3D." % floor.get_path())
			return

		interactables = Node3D.new()
		interactables.name = "Interactables"
		for folder_name in [
			"Doors",
			"Gates",
			"Windows",
			"Switches",
			"Cameras",
			"Alarms",
			"Containers",
			"Vehicles",
			"Props",
			"Loot"
		]:
			var folder := Node3D.new()
			folder.name = folder_name
			interactables.add_child(folder)
		additions.append({"parent": floor, "node": interactables})
		return

	for folder_name in [
		"Doors",
		"Gates",
		"Windows",
		"Switches",
		"Cameras",
		"Alarms",
		"Containers",
		"Vehicles",
		"Props",
		"Loot"
	]:
		if interactables.get_node_or_null(folder_name) == null:
			var folder := Node3D.new()
			folder.name = folder_name
			additions.append({"parent": interactables, "node": folder})


static func get_next_inside_floor_index(root: Node3D) -> int:
	var inside := root.get_node_or_null("Inside") as Node3D
	if inside == null:
		return -1

	var highest_index := -1
	for child in inside.get_children():
		if child.name.begins_with("Floor"):
			var suffix := child.name.trim_prefix("Floor")
			if suffix.is_valid_int():
				highest_index = maxi(highest_index, int(suffix))

	return highest_index + 1


static func _add_floor_surface(
	parent: Node3D,
	node_name: String,
	size: Vector2,
	inside: bool
) -> void:
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.name = node_name
	var plane := PlaneMesh.new()
	plane.size = size
	floor_mesh.mesh = plane
	floor_mesh.position.y = 0.001 if inside else 0.0

	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.32, 0.31, 0.27) if inside else Color(0.24, 0.29, 0.24)
	material.roughness = 1.0
	floor_mesh.material_override = material
	parent.add_child(floor_mesh)

	var body := StaticBody3D.new()
	body.name = "FloorCollision"
	body.collision_layer = 1
	body.collision_mask = 1
	floor_mesh.add_child(body)

	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	var shape := BoxShape3D.new()
	shape.size = Vector3(size.x, 0.012, size.y)
	collision.shape = shape
	collision.position.y = -0.006
	body.add_child(collision)


static func _create_mission_markers(root: Node3D) -> void:
	var mission_start := Node3D.new()
	mission_start.name = "MissionStart"
	root.add_child(mission_start)

	var spawns := Node3D.new()
	spawns.name = "BurglarSpawns"
	mission_start.add_child(spawns)

	for i in range(4):
		var marker := Marker3D.new()
		marker.name = "Burglar%dSpawn" % (i + 1)
		marker.position = Vector3(float(i - 1.5) * 0.12, 0.0, 0.8)
		marker.set_meta("starting_floor", 0)
		marker.set_meta("starts_inside", false)
		spawns.add_child(marker)

	var vehicle_spawn := Marker3D.new()
	vehicle_spawn.name = "GetawayVehicleSpawn"
	vehicle_spawn.position = Vector3(0.0, 0.0, 1.0)
	mission_start.add_child(vehicle_spawn)

	var mission_center := Node3D.new()
	mission_center.name = "MissionCenter"
	root.add_child(mission_center)

	var marker := Marker3D.new()
	marker.name = "Marker3D"
	mission_center.add_child(marker)


static func add_floor(root: Node3D) -> int:
	var inside := root.get_node_or_null("Inside") as Node3D
	if inside == null:
		return -1

	var highest_index := -1
	for child in inside.get_children():
		if child.name.begins_with("Floor"):
			var suffix := child.name.trim_prefix("Floor")
			if suffix.is_valid_int():
				highest_index = maxi(highest_index, int(suffix))

	var new_index := highest_index + 1
	_create_floor_structure(inside, new_index, true)
	root.set("number_of_floors", new_index)
	return new_index


static func remove_floor(root: Node3D, index: int) -> bool:
	if index <= 0:
		return false

	var inside := root.get_node_or_null("Inside") as Node3D
	if inside == null:
		return false

	var highest_index := 0
	for child in inside.get_children():
		if child.name.begins_with("Floor"):
			var suffix := child.name.trim_prefix("Floor")
			if suffix.is_valid_int():
				highest_index = maxi(highest_index, int(suffix))

	# Only the top floor can be removed; otherwise Floor indices would have gaps.
	if index != highest_index:
		return false

	var floor := inside.get_node_or_null("Floor%d" % index)
	if floor == null:
		return false

	floor.free()
	root.set("number_of_floors", index - 1)
	return true


static func get_floor(root: Node3D, inside: bool, index: int) -> Node3D:
	var branch := "Inside" if inside else "Outside"
	return root.get_node_or_null("%s/Floor%d" % [branch, index]) as Node3D


static func get_folder_for_kind(floor: Node3D, kind: String) -> Node3D:
	var interactables := floor.get_node_or_null("Interactables") as Node3D
	if interactables == null:
		return floor

	match kind:
		"floor", "wall", "geometry", "prop":
			return floor.get_node_or_null("Geometry") as Node3D
		"guard":
			return floor.get_node_or_null("Actors") as Node3D
		"loot":
			return interactables.get_node_or_null("Loot") as Node3D
		"door":
			return interactables.get_node_or_null("Doors") as Node3D
		"gate":
			return interactables.get_node_or_null("Gates") as Node3D
		"window":
			return interactables.get_node_or_null("Windows") as Node3D
		"switch":
			return interactables.get_node_or_null("Switches") as Node3D
		"camera":
			return interactables.get_node_or_null("Cameras") as Node3D
		"alarm", "alarm_system", "noise_detector":
			return interactables.get_node_or_null("Alarms") as Node3D
		"container":
			return interactables.get_node_or_null("Containers") as Node3D
		"vehicle":
			return interactables.get_node_or_null("Vehicles") as Node3D
		_:
			return interactables


static func create_placed_node(
	entry: Dictionary,
	placement_kind: String,
	inside: bool,
	position: Vector3,
	scene_owner: Node
) -> Node3D:
	var kind := placement_kind
	if kind == "auto":
		kind = String(entry.get("kind", "prop"))

	var path := String(entry.get("path", ""))
	var instance: Node3D = null

	match kind:
		"door":
			instance = _create_interactable_wrapper(DOOR_INSIDE_SCENE if inside else DOOR_OUTSIDE_SCENE, "Door")
		"gate":
			instance = _create_interactable_wrapper(GATE_SCENE, "Gate")
		"window":
			instance = _create_interactable_wrapper(WINDOW_SCENE, "Window")
		"loot":
			instance = _create_loot(path)
		"container":
			instance = _create_interactable_wrapper(CONTAINER_SCENE, "Container")
		"switch":
			instance = _create_interactable_wrapper(SWITCH_SCENE, "Switch")
		"camera":
			instance = _create_interactable_wrapper(CAMERA_SCENE, "Camera")
		"alarm", "noise_detector":
			instance = _create_interactable_wrapper(NOISE_DETECTOR_SCENE, "NoiseDetector")
		"alarm_system":
			instance = _create_interactable_wrapper(ALARM_SYSTEM_SCENE, "AlarmSystem")
		"vehicle":
			instance = _create_vehicle(path)
		"guard":
			instance = _create_guard()
		_:
			instance = _create_model_node(path)

	if instance == null:
		return null

	if kind in ["door", "gate", "window"]:
		if kind == "gate" and not path.is_empty():
			_remove_default_visual(instance, "Tor_Groß_2712")
		elif kind == "window" and not path.is_empty():
			_remove_default_visual(instance, "FensterStandard[Beleuchtet]_646")
		# Tür- und Torrahmen müssen ihre Durchgänge behalten; eine einzelne
		# Convex-Hülle würde die Öffnung für Sicht- und Navigations-Raycasts schließen.
		var collision_category := "open" if kind in ["door", "gate"] else kind
		_attach_visual_model(instance, path, scene_owner, collision_category)
		_configure_interactable(instance, kind, path)
	elif kind in ["switch", "camera", "alarm", "noise_detector", "alarm_system"]:
		if kind == "switch" and not path.is_empty():
			_replace_default_switch_visual(instance, path, scene_owner)
		elif kind == "camera" and not path.is_empty():
			_remove_default_visual(instance, "cone ohne cone_2695")
			_attach_visual_model(instance, path, scene_owner, kind)
		elif kind in ["alarm", "noise_detector"] and not path.is_empty():
			_remove_default_visual(instance, "Noise Detector")
			_attach_visual_model(instance, path, scene_owner, kind)
		elif kind == "alarm_system" and not path.is_empty():
			_remove_default_visual(instance, "Alarmanlage_169")
			_attach_visual_model(instance, path, scene_owner, kind)

		# Die Wrapper-Areas dienen der Bedienung; dieser zusätzliche Collider
		# stellt sicher, dass Wachen die sichtbaren Geräte auch per Raycast sehen.
		LEVEL_EDITOR_COLLISION.rebuild(
			instance,
			LEVEL_EDITOR_COLLISION.Mode.AUTO,
			kind,
			scene_owner
		)
	elif kind == "container":
		if not path.is_empty():
			_remove_default_visual(instance, "Safe2")
			_attach_visual_model(instance, path, scene_owner, kind)
		_configure_interactable(instance, kind, path)
		var container_visual := instance.get_node_or_null("Visual") as Node3D
		if container_visual != null:
			LEVEL_EDITOR_COLLISION.rebuild(
				container_visual,
				LEVEL_EDITOR_COLLISION.Mode.AUTO,
				kind,
				scene_owner
			)
	elif kind == "loot":
		var visual := instance.get_node_or_null("Visual") as Node3D
		if visual != null:
			LEVEL_EDITOR_COLLISION.rebuild(visual, LEVEL_EDITOR_COLLISION.Mode.AUTO, "", scene_owner)
	elif kind == "vehicle":
		var visual := instance.get_node_or_null("Visual") as Node3D
		if visual != null:
			LEVEL_EDITOR_COLLISION.rebuild(visual, LEVEL_EDITOR_COLLISION.Mode.AUTO, "", scene_owner)
	else:
		LEVEL_EDITOR_COLLISION.rebuild(
			instance,
			LEVEL_EDITOR_COLLISION.Mode.AUTO,
			String(entry.get("collision_category", "")),
			scene_owner
		)

	if not path.is_empty():
		instance.name = _make_safe_node_name(path.get_file().get_basename())

	instance.position = position
	instance.add_to_group("LevelEditorPlacedObject")
	instance.set_meta("level_editor_kind", kind)
	instance.set_meta("level_editor_asset_path", path)
	instance.set_meta("level_editor_collision_category", String(entry.get("collision_category", kind)))
	instance.set_meta("level_editor_collision_mode", LEVEL_EDITOR_COLLISION.Mode.AUTO)
	return instance


static func _create_model_node(path: String) -> Node3D:
	if path.is_empty():
		return null

	var packed := load(path) as PackedScene
	if packed == null:
		push_warning("Level Editor could not load model scene: " + path)
		return null

	var instance := packed.instantiate() as Node3D
	if instance == null:
		packed = null
		return null
	return instance


static func _create_interactable_wrapper(scene_path: String, fallback_name: String) -> Node3D:
	var packed := load(scene_path) as PackedScene
	if packed == null:
		push_warning("Could not load interactable wrapper: " + scene_path)
		return null

	var instance := packed.instantiate() as Node3D
	if instance == null:
		return null

	if instance.name.is_empty():
		instance.name = fallback_name
	if not instance.is_in_group("Interactable"):
		instance.add_to_group("Interactable")
	return instance


static func _create_loot(model_path: String) -> Node3D:
	var packed := load(LOOT_SCENE) as PackedScene
	if packed == null:
		return null

	var loot := packed.instantiate() as Node3D
	if loot == null:
		return null

	loot.name = "Loot"
	loot.set("object_type", 4)
	loot.set("lock_type", 3)
	loot.set("generate_colliders", false)
	loot.add_to_group("Interactable")

	if not model_path.is_empty():
		var model := _create_model_node(model_path)
		if model != null:
			model.name = "Visual"
			loot.add_child(model)
			loot.set("unique_name", model_path.get_file().get_basename())

	return loot


static func setup_loot_after_placement(loot: Node3D, scene_owner: Node) -> void:
	var visual := loot.get_node_or_null("Visual") as Node3D
	if visual == null:
		return

	var visual_to_loot := loot.global_transform.affine_inverse() * visual.global_transform
	var local_bounds := visual_to_loot * _get_visual_bounds(visual)
	if local_bounds.size == Vector3.ZERO:
		return

	var area := Area3D.new()
	area.name = "Area3D"
	area.collision_layer = 1
	area.collision_mask = 1

	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	var shape := BoxShape3D.new()
	shape.size = Vector3(
		maxf(local_bounds.size.x, 0.01),
		maxf(local_bounds.size.y, 0.01),
		maxf(local_bounds.size.z, 0.01)
	)
	collision.shape = shape
	collision.position = local_bounds.get_center()
	area.add_child(collision)
	loot.add_child(area)

	var mouse_entered := Callable(loot, "_on_area_3d_mouse_entered")
	var mouse_exited := Callable(loot, "_on_area_3d_mouse_exited")
	if not area.mouse_entered.is_connected(mouse_entered):
		area.mouse_entered.connect(mouse_entered)
	if not area.mouse_exited.is_connected(mouse_exited):
		area.mouse_exited.connect(mouse_exited)

	loot.set("area", area)
	_assign_owner_recursive(area, scene_owner)


static func _get_visual_bounds(root: Node3D) -> AABB:
	var result := AABB()
	var has_bounds := false
	var stack: Array[Node] = [root]

	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D and node.mesh != null:
			var mesh_instance := node as MeshInstance3D
			var relative_transform := root.global_transform.affine_inverse() * mesh_instance.global_transform
			var mesh_bounds := relative_transform * mesh_instance.mesh.get_aabb()
			result = mesh_bounds if not has_bounds else result.merge(mesh_bounds)
			has_bounds = true

		for child in node.get_children():
			stack.append(child)

	return result if has_bounds else AABB()


static func _create_vehicle(model_path: String) -> Node3D:
	var vehicle := Node3D.new()
	vehicle.name = "Vehicle"
	vehicle.set_script(VEHICLE_SCRIPT)
	vehicle.set("object_type", 6)
	vehicle.add_to_group("Interactable")

	if not model_path.is_empty():
		var model := _create_model_node(model_path)
		if model != null:
			model.name = "Visual"
			vehicle.add_child(model)

	return vehicle


static func _create_guard() -> Node3D:
	var packed := load(GUARD_SCENE) as PackedScene
	if packed == null:
		return null

	var guard := packed.instantiate() as Node3D
	if guard == null:
		return null

	guard.name = "Guard"
	var guard_data := load(DEFAULT_GUARD_DATA) as CharacterData
	if guard_data != null:
		guard.set("data", guard_data)
	guard.set("is_guard", true)
	guard.set("hearing", 0.5)
	return guard


static func _attach_visual_model(
	root: Node3D,
	path: String,
	scene_owner: Node,
	collision_category: String
) -> void:
	if path.is_empty():
		return

	var model := _create_model_node(path)
	if model == null:
		return

	model.name = "Visual"
	root.add_child(model)
	LEVEL_EDITOR_COLLISION.rebuild(
		model,
		LEVEL_EDITOR_COLLISION.Mode.AUTO,
		collision_category,
		scene_owner
	)


static func _replace_default_switch_visual(root: Node3D, path: String, scene_owner: Node) -> void:
	_remove_default_visual(root, "Schalter_Oben_2604")
	_attach_visual_model(root, path, scene_owner, "switch")


static func _remove_default_visual(root: Node3D, node_name: String) -> void:
	var default_visual := root.get_node_or_null(node_name)
	if default_visual != null:
		default_visual.free()


static func _assign_owner_recursive(node: Node, scene_owner: Node) -> void:
	node.owner = scene_owner
	for child in node.get_children():
		_assign_owner_recursive(child, scene_owner)


static func _configure_interactable(root: Node3D, kind: String, path: String) -> void:
	if not root.is_in_group("Interactable"):
		root.add_to_group("Interactable")

	if kind == "window":
		root.set("object_type", 1)
		root.set("object_material", 2)
		root.set("lock_type", 0)
		root.set("is_breakable", true)
	elif kind in ["door", "gate"]:
		root.set("object_type", 0)
		root.set("object_material", _guess_material(path))
		root.set("lock_type", 0)
		root.set("is_breakable", true)
	elif kind == "container":
		root.set("object_type", 3)
		root.set("object_material", _guess_material(path))
		root.set("lock_type", 1 if path.to_lower().contains("safe") or path.to_lower().contains("geldschrank") or path.to_lower().contains("tresor") else 0)
		root.set("is_breakable", true)
	elif kind == "alarm_system":
		root.set("object_type", 8)
		root.set("object_material", 3)
		root.set("lock_type", 2)
		root.set("is_breakable", true)
		root.add_to_group("Alarm")
	elif kind in ["alarm", "noise_detector"]:
		root.set("object_type", 9)
		root.set("object_material", 3)
		root.set("lock_type", 2)
		root.set("is_breakable", true)


static func _guess_material(path: String) -> int:
	var lower_path := path.to_lower()
	if lower_path.contains("glas"):
		return 2
	if lower_path.contains("metall") or lower_path.contains("stahl") or lower_path.contains("eisen"):
		return 1
	return 0


static func _make_safe_node_name(value: String) -> String:
	var safe := value.strip_edges().replace(" ", "_")
	for character in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|"]:
		safe = safe.replace(character, "_")
	if safe.is_empty():
		safe = "CustomMission"
	return safe
