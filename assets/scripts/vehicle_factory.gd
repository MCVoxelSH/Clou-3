extends RefCounted

const VehicleScript = preload("res://assets/scripts/Interactable/Vehicle.gd")


static func get_model_bounds(data: VehicleData) -> AABB:
	if data == null or data.model == null:
		return AABB(Vector3(-0.12, -0.05, -0.22), Vector3(0.24, 0.15, 0.44))

	var model_instance := data.model.instantiate() as Node3D
	if model_instance == null:
		return AABB(Vector3(-0.12, -0.05, -0.22), Vector3(0.24, 0.15, 0.44))

	# Include the imported scene root transform exactly as create_for_mission() does.
	var bounds_root := Node3D.new()
	bounds_root.add_child(model_instance)
	var bounds_result := _get_combined_bounds(bounds_root)
	bounds_root.free()
	if bool(bounds_result.get("found", false)):
		var model_bounds: AABB = bounds_result["bounds"]
		return model_bounds

	return AABB(Vector3(-0.12, -0.05, -0.22), Vector3(0.24, 0.15, 0.44))


static func get_crew_spawn_transforms(
	target: Node3D,
	data: VehicleData,
	mission_root: Node3D
) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	if target == null or mission_root == null:
		return result

	var spawn_marker := target.get_node_or_null("MissionStart/GetawayVehicleSpawn") as Node3D
	if spawn_marker == null:
		return result

	var marker_transform := _get_transform_relative_to(spawn_marker, mission_root)
	var normalized_basis := marker_transform.basis.orthonormalized()
	var vehicle_bounds := get_model_bounds(data)

	# Place the whole crew along one side of the car. Distances are measured
	# in the vehicle's local axes, then transformed with the mission scale.
	var side_extent := maxf(absf(vehicle_bounds.position.x), absf(vehicle_bounds.end.x))
	var side_offset := side_extent + 0.08
	var longitudinal_spacing := maxf(vehicle_bounds.size.z * 0.22, 0.05)
	var longitudinal_center := vehicle_bounds.get_center().z

	for slot in range(4):
		var longitudinal_offset := (float(slot) - 1.5) * longitudinal_spacing
		var local_offset := Vector3(
			side_offset,
			0.0,
			longitudinal_center + longitudinal_offset
		)
		var spawn_position := marker_transform.origin + marker_transform.basis * local_offset
		result.append(Transform3D(normalized_basis, spawn_position))

	return result


static func create_for_mission(target: Node3D, data: VehicleData) -> Node3D:
	if target == null or data == null or data.model == null:
		return null

	var outside := target.get_node_or_null("Outside") as Node3D
	var spawn_marker := target.get_node_or_null("MissionStart/GetawayVehicleSpawn") as Node3D
	if outside == null or spawn_marker == null:
		push_warning("The selected mission is missing Outside or MissionStart/GetawayVehicleSpawn.")
		return null

	_remove_existing_vehicle(target)

	var vehicle := Node3D.new()
	vehicle.name = "GetawayVehicle"
	vehicle.set_script(VehicleScript)
	vehicle.set("object_type", 6)
	vehicle.set("max_capacity", data.max_capacity)
	vehicle.set("speed", data.speed)
	vehicle.set("current_load", 0.0)
	vehicle.set_meta("selected_vehicle_data_path", data.resource_path)
	vehicle.add_to_group("Interactable")
	vehicle.add_to_group("GetawayVehicle")

	var model_instance := data.model.instantiate()
	if model_instance == null or not model_instance is Node3D:
		if model_instance != null:
			model_instance.free()
		vehicle.free()
		push_warning("Could not instantiate vehicle model: " + data.display_name)
		return null

	var visual := model_instance as Node3D
	visual.name = "LootVisual"
	vehicle.add_child(visual)

	var bounds_result := _get_combined_bounds(vehicle)
	if not bool(bounds_result.get("found", false)):
		vehicle.free()
		push_warning("The selected vehicle has no measurable mesh bounds: " + data.display_name)
		return null

	var vehicle_bounds: AABB = bounds_result["bounds"]
	var spawn_transform := outside.global_transform.affine_inverse() * spawn_marker.global_transform
	var ground_position := _get_ground_position(outside, spawn_marker)
	vehicle.transform = spawn_transform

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
	obstacle.vertices = PackedVector3Array([
		Vector3(vehicle_bounds.end.x, 0.0, vehicle_bounds.position.z),
		Vector3(vehicle_bounds.position.x, 0.0, vehicle_bounds.position.z),
		Vector3(vehicle_bounds.position.x, 0.0, vehicle_bounds.end.z),
		Vector3(vehicle_bounds.end.x, 0.0, vehicle_bounds.end.z)
	])
	obstacle.carve_navigation_mesh = true
	vehicle.add_child(obstacle)

	outside.add_child(vehicle)

	# The mission's spawn marker can be slightly below the actual terrain.
	# Align the model's real world-space AABB bottom to the physics ground hit.
	var bounds_in_world: AABB = vehicle_bounds * vehicle.global_transform
	vehicle.global_position += Vector3.UP * (
		ground_position.y - bounds_in_world.position.y + 0.02
	)
	return vehicle


static func _get_ground_position(outside: Node3D, marker: Node3D) -> Vector3:
	var marker_position := marker.global_position
	var world := outside.get_world_3d()
	if world == null:
		return marker_position

	var query := PhysicsRayQueryParameters3D.create(
		marker_position + Vector3.UP * 100.0,
		marker_position - Vector3.UP * 100.0
	)
	query.collision_mask = 0xFFFFFFFF
	query.collide_with_bodies = true
	query.collide_with_areas = false

	var hit := world.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		push_warning("No ground surface found below the getaway-vehicle spawn marker; using its height.")
		return marker_position

	var hit_normal: Vector3 = hit.get("normal", Vector3.UP)
	if hit_normal.dot(Vector3.UP) < 0.5:
		push_warning("The getaway-vehicle spawn ray did not hit an upward-facing ground surface; using the marker height.")
		return marker_position

	var ground_position: Vector3 = hit["position"]
	return ground_position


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
		var current := pending.pop_back()
		if current is VisualInstance3D:
			var visual := current as VisualInstance3D
			var relative_transform := _get_transform_relative_to(visual, root)
			var transformed_bounds := visual.get_aabb() * relative_transform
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
