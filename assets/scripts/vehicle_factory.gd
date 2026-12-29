extends RefCounted

const VehicleScript = preload("res://assets/scripts/Interactable/Vehicle.gd")


static func get_burglar_spawn_transforms(
	target: Node3D,
	mission_root: Node3D
) -> Dictionary:
	var result: Dictionary = {}
	if target == null or mission_root == null:
		return result

	var spawn_parent := target.get_node_or_null("MissionStart/BurglarSpawns") as Node3D
	if spawn_parent == null:
		push_warning("The selected mission has no MissionStart/BurglarSpawns node.")
		return result

	var first_spawn_marker := spawn_parent.get_node_or_null("Burglar1Spawn") as Node3D
	var has_custom_spawn_layout := (
		first_spawn_marker != null
		and first_spawn_marker.has_meta("starting_floor")
		and first_spawn_marker.has_meta("starts_inside")
	)
	var vehicle_spawn_marker := target.get_node_or_null("MissionStart/GetawayVehicleSpawn") as Node3D
	var vehicle_spawn_y := 0.0
	var has_vehicle_spawn_y := vehicle_spawn_marker != null
	if has_vehicle_spawn_y:
		vehicle_spawn_y = _get_transform_relative_to(
			vehicle_spawn_marker,
			mission_root
		).origin.y

	for slot in range(4):
		var spawn_marker := spawn_parent.get_node_or_null(
			"Burglar%dSpawn" % (slot + 1)
		) as Node3D
		if spawn_marker == null:
			push_warning("The selected mission is missing Burglar%dSpawn." % (slot + 1))
			continue

		var spawn_transform := _get_transform_relative_to(
			spawn_marker,
			mission_root
		).orthonormalized()

		# Original missions retain their historical shared spawn height.
		# Custom levels set marker metadata and keep each marker's own floor.
		if not has_custom_spawn_layout and has_vehicle_spawn_y:
			spawn_transform.origin.y = vehicle_spawn_y

		result[slot] = spawn_transform

	return result


static func create_for_mission(target: Node3D, data: VehicleData) -> Node3D:
	if target == null:
		push_error("Cannot create getaway vehicle: selected mission target is null.")
		return null
	if data == null:
		push_error("Cannot create getaway vehicle: selected VehicleData is null.")
		return null
	var vehicle_model := data.model
	var custom_model_value: Variant = target.get("custom_getaway_vehicle_model")
	if custom_model_value is PackedScene:
		vehicle_model = custom_model_value

	if vehicle_model == null:
		push_error("Cannot create getaway vehicle: model is missing for " + data.display_name)
		return null

	var outside := target.get_node_or_null("Outside") as Node3D
	var spawn_marker := target.get_node_or_null("MissionStart/GetawayVehicleSpawn") as Node3D
	if outside == null:
		push_error("Cannot create getaway vehicle: mission has no Outside node.")
		return null
	if spawn_marker == null:
		push_error("Cannot create getaway vehicle: MissionStart/GetawayVehicleSpawn is missing.")
		return null

	_remove_existing_vehicle(target)

	var vehicle := Node3D.new()
	vehicle.name = "GetawayVehicle"
	vehicle.set_script(VehicleScript)
	vehicle.set("object_type", 6)

	var custom_speed: Variant = target.get("custom_getaway_vehicle_speed")
	var custom_capacity: Variant = target.get("custom_getaway_vehicle_capacity")
	var vehicle_speed := data.speed
	var vehicle_capacity := data.max_capacity
	if custom_speed != null and float(custom_speed) > 0.0:
		vehicle_speed = float(custom_speed)
	if custom_capacity != null and float(custom_capacity) > 0.0:
		vehicle_capacity = float(custom_capacity)

	vehicle.set("max_capacity", vehicle_capacity)
	vehicle.set("speed", vehicle_speed)
	vehicle.set("current_load", 0.0)
	vehicle.set_meta("selected_vehicle_data_path", data.resource_path)
	vehicle.add_to_group("Interactable")
	vehicle.add_to_group("GetawayVehicle")

	var model_instance := vehicle_model.instantiate()
	if model_instance == null or not model_instance is Node3D:
		if model_instance != null:
			model_instance.free()
		vehicle.free()
		push_error("Could not instantiate vehicle model for " + data.display_name)
		return null

	var visual := model_instance as Node3D
	visual.name = "LootVisual"
	if vehicle_model == custom_model_value:
		var custom_scale_value: Variant = target.get("custom_getaway_vehicle_scale")
		if custom_scale_value != null:
			visual.scale *= maxf(float(custom_scale_value), 0.01)
	vehicle.add_child(visual)

	var bounds_result := _get_combined_bounds(vehicle)
	var vehicle_bounds: AABB
	if bool(bounds_result.get("found", false)):
		vehicle_bounds = bounds_result["bounds"]
	else:
		# Do not suppress a valid visual vehicle just because an imported model
		# does not expose a useful AABB. This fallback is only for collision and
		# ground alignment; the imported model remains untouched and visible.
		push_warning(
			"Could not measure mesh bounds for %s; using fallback vehicle bounds." % data.display_name
		)
		vehicle_bounds = AABB(
			Vector3(-0.2, -0.1, -0.4),
			Vector3(0.4, 0.2, 0.8)
		)

	var cargo := Node3D.new()
	cargo.name = "Cargo"
	cargo.position = vehicle_bounds.get_center()
	cargo.visible = false
	vehicle.add_child(cargo)

	var box := BoxShape3D.new()
	box.size = Vector3(
		maxf(vehicle_bounds.size.x, 0.1),
		maxf(vehicle_bounds.size.y, 0.1),
		maxf(vehicle_bounds.size.z, 0.1)
	)

	var area := Area3D.new()
	area.name = "Area3D"
	var area_shape := CollisionShape3D.new()
	area_shape.name = "CollisionShape3D"
	area_shape.shape = box
	area_shape.position = vehicle_bounds.get_center()
	area.add_child(area_shape)
	vehicle.add_child(area)

	var body := StaticBody3D.new()
	body.name = "StaticBody3D"
	body.input_ray_pickable = false
	var body_shape := CollisionShape3D.new()
	body_shape.name = "CollisionShape3D"
	body_shape.shape = box
	body_shape.position = vehicle_bounds.get_center()
	body.add_child(body_shape)
	vehicle.add_child(body)

	var obstacle := NavigationObstacle3D.new()
	obstacle.name = "NavigationObstacle3D"
	obstacle.position.y = vehicle_bounds.position.y - 0.05
	obstacle.height = maxf(vehicle_bounds.size.y + 0.1, 0.1)
	obstacle.vertices = PackedVector3Array([
		Vector3(vehicle_bounds.end.x, 0.0, vehicle_bounds.position.z),
		Vector3(vehicle_bounds.position.x, 0.0, vehicle_bounds.position.z),
		Vector3(vehicle_bounds.position.x, 0.0, vehicle_bounds.end.z),
		Vector3(vehicle_bounds.end.x, 0.0, vehicle_bounds.end.z)
	])
	obstacle.affect_navigation_mesh = true
	obstacle.carve_navigation_mesh = true
	obstacle.avoidance_enabled = false
	vehicle.add_child(obstacle)

	outside.add_child(vehicle)

	# The mission marker is the authoritative vehicle spawn transform. Do not
	# apply an additional automatic Y correction because the marker is placed
	# visually in the mission scene at the intended spawn position.
	vehicle.global_transform = spawn_marker.global_transform

	print(
		"Spawned getaway vehicle '%s' at %s (mission: %s)." % [
			data.display_name,
			str(vehicle.global_position),
			str(target.get_path())
		]
	)
	return vehicle


static func _remove_existing_vehicle(target: Node3D) -> void:
	var existing := target.find_child("GetawayVehicle", true, false)
	if existing != null:
		existing.get_parent().remove_child(existing)
		existing.free()

	# The old test scene contained the Harbor truck even when a different
	# mission was selected. Remove that fixed instance for every selected target.
	var mission_root: Node = target
	while mission_root.get_parent() != null and mission_root.name != "Control":
		mission_root = mission_root.get_parent()
	if mission_root.name == "Control":
		var harbor_vehicle := mission_root.get_node_or_null(
			"NavigationRegion3D/Clou2CustomMission/Outside/Car Schlachters"
		)
		if harbor_vehicle != null:
			harbor_vehicle.get_parent().remove_child(harbor_vehicle)
			harbor_vehicle.free()

	var legacy_vehicle := target.get_node_or_null("Outside/Car Schlachters")
	if legacy_vehicle != null:
		legacy_vehicle.get_parent().remove_child(legacy_vehicle)
		legacy_vehicle.free()


static func _get_combined_bounds(root: Node3D) -> Dictionary:
	var combined := AABB()
	var found := false
	var pending: Array[Node] = [root]

	while not pending.is_empty():
		var current = pending.pop_back()
		if current is VisualInstance3D:
			var visual := current as VisualInstance3D
			var relative_transform := _get_transform_relative_to(visual, root)
			var transformed_bounds := relative_transform * visual.get_aabb()
			if transformed_bounds.size.length_squared() > 0.000001:
				if found:
					combined = combined.merge(transformed_bounds)
				else:
					combined = transformed_bounds
					found = true

		for child in current.get_children():
			pending.append(child)

	return {"found": found, "bounds": combined}


static func _get_transform_relative_to(node: Node3D, ancestor: Node3D) -> Transform3D:
	var result := node.transform
	var parent := node.get_parent()
	while parent != null and parent != ancestor:
		if parent is Node3D:
			result = (parent as Node3D).transform * result
		parent = parent.get_parent()
	return result
