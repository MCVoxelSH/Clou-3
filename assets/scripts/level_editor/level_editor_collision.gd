extends RefCounted
class_name LevelEditorCollision


enum Mode {
	AUTO,
	BOUNDING_BOX,
	CONVEX,
	MULTI_CONVEX,
	TRIMESH,
	NONE
}


static func rebuild(
	root: Node3D,
	mode: int,
	category: String,
	scene_owner: Node
) -> void:
	if not is_instance_valid(root):
		return

	_remove_generated_colliders(root)

	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(root, meshes)

	for mesh_instance in meshes:
		if mesh_instance.mesh == null:
			continue

		var resolved_mode := _resolve_mode(mesh_instance, mode, category)
		match resolved_mode:
			Mode.BOUNDING_BOX:
				_add_bounding_box(mesh_instance, scene_owner)
			Mode.CONVEX:
				var convex_child_count := mesh_instance.get_child_count()
				mesh_instance.create_convex_collision()
				_mark_generated_bodies(mesh_instance, convex_child_count, scene_owner)
			Mode.MULTI_CONVEX:
				var multi_convex_child_count := mesh_instance.get_child_count()
				mesh_instance.create_multiple_convex_collisions()
				if mesh_instance.get_child_count() == multi_convex_child_count:
					mesh_instance.create_trimesh_collision()
				_mark_generated_bodies(mesh_instance, multi_convex_child_count, scene_owner)
			Mode.TRIMESH:
				var trimesh_child_count := mesh_instance.get_child_count()
				mesh_instance.create_trimesh_collision()
				_mark_generated_bodies(mesh_instance, trimesh_child_count, scene_owner)
			Mode.NONE:
				continue


static func _resolve_mode(
	mesh_instance: MeshInstance3D,
	requested_mode: int,
	category: String
) -> int:
	if requested_mode != Mode.AUTO:
		return requested_mode

	var mesh_aabb := mesh_instance.mesh.get_aabb()
	var size := mesh_aabb.size
	var smallest_axis := minf(size.x, minf(size.y, size.z))

	# Plane meshes and paper-thin surfaces need thickness so a ray can hit them reliably.
	if mesh_instance.mesh is PlaneMesh or smallest_axis <= 0.01:
		return Mode.BOUNDING_BOX

	var lower_name := mesh_instance.name.to_lower()
	var lower_category := category.to_lower()
	var is_open_structure := (
		lower_category in ["open", "open structure", "frame", "fence", "stair"]
		or lower_name.contains("rahmen")
		or lower_name.contains("zaun")
		or lower_name.contains("geländer")
		or lower_name.contains("treppe")
		or lower_name.contains("bogen")
		or lower_name.contains("frame")
		or lower_name.contains("arch")
		or lower_name.contains("fence")
		or lower_name.contains("stair")
		or lower_name.contains("durchgang")
	)

	if is_open_structure:
		# Convex decomposition creates several hulls instead of filling the opening with one hull.
		return Mode.MULTI_CONVEX

	return Mode.CONVEX


static func _collect_meshes(node: Node, result: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D and node.mesh != null:
		result.append(node as MeshInstance3D)

	for child in node.get_children():
		if child is StaticBody3D and child.has_meta("level_editor_generated_collider"):
			continue
		if child.name == "Spotlight":
			continue
		_collect_meshes(child, result)


static func _remove_generated_colliders(root: Node) -> void:
	for child in root.get_children():
		if child is StaticBody3D and child.has_meta("level_editor_generated_collider"):
			child.free()
			continue
		_remove_generated_colliders(child)


static func _add_bounding_box(
	mesh_instance: MeshInstance3D,
	scene_owner: Node
) -> void:
	var local_aabb := mesh_instance.mesh.get_aabb()
	var body := StaticBody3D.new()
	body.name = "LevelEditorCollision"
	body.collision_layer = 1
	body.collision_mask = 1
	body.set_meta("level_editor_generated_collider", true)

	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"

	var shape := BoxShape3D.new()
	shape.size = Vector3(
		maxf(local_aabb.size.x, 0.01),
		maxf(local_aabb.size.y, 0.01),
		maxf(local_aabb.size.z, 0.01)
	)
	collision.shape = shape
	collision.position = local_aabb.position + local_aabb.size * 0.5

	mesh_instance.add_child(body)
	body.add_child(collision)
	_set_owner_if_in_scene(body, scene_owner)


static func _mark_generated_bodies(
	mesh_instance: MeshInstance3D,
	first_new_child_index: int,
	scene_owner: Node
) -> void:
	for i in range(first_new_child_index, mesh_instance.get_child_count()):
		var child := mesh_instance.get_child(i)
		if child is StaticBody3D:
			child.name = "LevelEditorCollision"
			child.collision_layer = 1
			child.collision_mask = 1
			child.set_meta("level_editor_generated_collider", true)
			_set_owner_if_in_scene(child, scene_owner)


static func _set_owner_if_in_scene(node: Node, scene_owner: Node) -> void:
	if scene_owner == null or not scene_owner.is_ancestor_of(node):
		return

	_set_owner_recursive(node, scene_owner)


static func _set_owner_recursive(node: Node, scene_owner: Node) -> void:
	node.owner = scene_owner
	for child in node.get_children():
		_set_owner_recursive(child, scene_owner)
