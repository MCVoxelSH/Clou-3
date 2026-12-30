@tool
extends EditorScript


const COLLIDER_NAME := "__GeneratedCollider"
const FLATNESS_RATIO := 0.02
const MIN_BOX_THICKNESS := 0.005
const MAX_CONVEX_HULLS := 16
const MAX_CONCAVITY := 0.05


func _run() -> void:
	generate_for_root(EditorInterface.get_edited_scene_root())


func generate_for_root(root: Node) -> Dictionary:
	print("")
	print("================================================")
	print(" Mesh Collider Generator")
	print("================================================")

	if root == null:
		printerr("Keine geöffnete Szene oder Mission gefunden.")
		return _empty_result()

	if not root is Node3D:
		printerr("Der ausgewählte Missions-Root ist kein Node3D.")
		return _empty_result()

	var scene_root := root as Node3D
	var removed_legacy_count := _remove_legacy_generated_colliders(scene_root)
	var mesh_nodes: Array[Node3D] = []

	_collect_mesh_nodes(scene_root, mesh_nodes)
	if removed_legacy_count > 0:
		print("Entfernte Collider aus der vorherigen Generator-Version: ", removed_legacy_count)

	print("Scene Root: ", scene_root.get_path())
	print("Gefundene Mesh-Knoten: ", mesh_nodes.size())

	if mesh_nodes.is_empty():
		print("Keine MeshInstance3D oder MultiMeshInstance3D gefunden.")
		return _empty_result()

	var created_count := 0
	var skipped_count := 0
	var empty_count := 0

	for mesh_node in mesh_nodes:
		print("")
		print("Verarbeite: ", mesh_node.get_path())

		match _create_collider_for_node(mesh_node, scene_root):
			"created":
				created_count += 1
			"skipped":
				skipped_count += 1
			_:
				empty_count += 1

	print("")
	print("================================================")
	print("FERTIG")
	print("Erstellt: ", created_count)
	print("Bereits vorhanden: ", skipped_count)
	print("Ohne geeignete Geometrie: ", empty_count)
	print("================================================")

	if created_count > 0:
		EditorInterface.mark_scene_as_unsaved()

	return {
		"mesh_nodes": mesh_nodes.size(),
		"groups": mesh_nodes.size(),
		"created": created_count,
		"skipped": skipped_count,
		"empty": empty_count
	}


func _remove_legacy_generated_colliders(scene_root: Node3D) -> int:
	var removed_count := 0

	for child in scene_root.get_children():
		if (
			child is StaticBody3D
			and String(child.name).begins_with(COLLIDER_NAME + "_")
		):
			scene_root.remove_child(child)
			child.free()
			removed_count += 1

	return removed_count


func _empty_result() -> Dictionary:
	return {
		"mesh_nodes": 0,
		"groups": 0,
		"created": 0,
		"skipped": 0,
		"empty": 0
	}


func _collect_mesh_nodes(
	node: Node,
	result: Array[Node3D]
) -> void:

	if node is MeshInstance3D or node is MultiMeshInstance3D:
		result.append(node as Node3D)

	for child in node.get_children():
		_collect_mesh_nodes(child, result)


func _create_collider_for_node(
	mesh_node: Node3D,
	scene_root: Node3D
) -> String:

	if mesh_node.get_node_or_null(COLLIDER_NAME) != null:
		print("  -> Collider existiert bereits, überspringe.")
		return "skipped"

	var mesh: Mesh = null
	var instance_count := 1

	if mesh_node is MeshInstance3D:
		mesh = (mesh_node as MeshInstance3D).mesh
	elif mesh_node is MultiMeshInstance3D:
		var multimesh := (mesh_node as MultiMeshInstance3D).multimesh
		if multimesh == null:
			return "empty"
		mesh = multimesh.mesh
		instance_count = multimesh.instance_count

	if mesh == null or instance_count == 0:
		print("  -> Kein Mesh oder keine Instanzen vorhanden.")
		return "empty"

	var mesh_aabb := mesh.get_aabb()
	if mesh_aabb.size == Vector3.ZERO:
		print("  -> Mesh hat keine gültige Bounding Box.")
		return "empty"

	var body := StaticBody3D.new()
	body.name = COLLIDER_NAME

	if _is_flat_mesh(mesh_aabb.size):
		print("  -> Flache Geometrie: verwende BoxShape3D.")
		_add_box_shapes(body, mesh_node, mesh_aabb, instance_count)
	else:
		print("  -> Volumetrische Geometrie: verwende Multiple Convex.")
		var convex_shapes := _create_multiple_convex_shapes(mesh)
		if convex_shapes.is_empty():
			body.free()
			print("  -> Convex-Zerlegung hat keine Shapes erzeugt.")
			return "empty"

		_add_convex_shapes(body, mesh_node, convex_shapes, instance_count)

	if body.get_child_count() == 0:
		body.free()
		print("  -> Keine CollisionShapes erzeugt.")
		return "empty"

	# Der Body bleibt unter dem Mesh-Knoten. Dadurch werden dessen
	# Position, Rotation und Skalierung automatisch übernommen.
	mesh_node.add_child(body)
	body.owner = scene_root

	for collision_shape in body.get_children():
		collision_shape.owner = scene_root

	print("  -> ", body.get_child_count(), " CollisionShape(s) erstellt.")
	return "created"


func _is_flat_mesh(size: Vector3) -> bool:
	var largest_axis := maxf(size.x, maxf(size.y, size.z))
	if largest_axis <= 0.00001:
		return false

	var smallest_axis := minf(size.x, minf(size.y, size.z))
	return smallest_axis <= largest_axis * FLATNESS_RATIO


func _get_thinnest_axis(size: Vector3) -> int:
	if size.x <= size.y and size.x <= size.z:
		return 0
	if size.y <= size.x and size.y <= size.z:
		return 1
	return 2


func _make_box_size(size: Vector3) -> Vector3:
	var result := size
	var thin_axis := _get_thinnest_axis(size)
	var minimum_thickness := maxf(MIN_BOX_THICKNESS, maxf(size.x, maxf(size.y, size.z)) * 0.005)
	result[thin_axis] = maxf(result[thin_axis], minimum_thickness)
	return result


func _add_box_shapes(
	body: StaticBody3D,
	mesh_node: Node3D,
	mesh_aabb: AABB,
	instance_count: int
) -> void:

	var box := BoxShape3D.new()
	box.size = _make_box_size(mesh_aabb.size)

	var box_center := mesh_aabb.get_center()
	var thin_axis := _get_thinnest_axis(mesh_aabb.size)
	var added_thickness := box.size[thin_axis] - mesh_aabb.size[thin_axis]

	# Bei einer echten Plane liegt die Oberseite der Box auf der Plane.
	# Die zusätzliche Dicke geht nach unten statt die Figur anzuheben.
	if added_thickness > 0.0:
		box_center[thin_axis] -= added_thickness * 0.5

	if mesh_node is MultiMeshInstance3D:
		var multimesh := (mesh_node as MultiMeshInstance3D).multimesh
		for instance_index in range(instance_count):
			var collision := CollisionShape3D.new()
			collision.name = "CollisionShape_%d" % instance_index
			collision.shape = box
			collision.transform = (
				multimesh.get_instance_transform(instance_index)
				* Transform3D(Basis.IDENTITY, box_center)
			)
			body.add_child(collision)
	else:
		var collision := CollisionShape3D.new()
		collision.name = "CollisionShape3D"
		collision.shape = box
		collision.position = box_center
		body.add_child(collision)


func _create_multiple_convex_shapes(mesh: Mesh) -> Array[ConvexPolygonShape3D]:
	var result: Array[ConvexPolygonShape3D] = []

	# Use Godot's own mesh decomposition helper, but on a temporary
	# MeshInstance3D so we can reuse the resulting shapes for MultiMeshes.
	var temporary_mesh_instance := MeshInstance3D.new()
	temporary_mesh_instance.name = "__ConvexSource"
	temporary_mesh_instance.mesh = mesh

	var settings := MeshConvexDecompositionSettings.new()
	settings.max_convex_hulls = MAX_CONVEX_HULLS
	settings.max_concavity = MAX_CONCAVITY

	temporary_mesh_instance.create_multiple_convex_collisions(settings)

	var generated_body := temporary_mesh_instance.get_node_or_null(
		"__ConvexSource_col"
	) as StaticBody3D

	if generated_body != null:
		for child in generated_body.get_children():
			if child is CollisionShape3D:
				var collision := child as CollisionShape3D
				if collision.shape is ConvexPolygonShape3D:
					result.append(collision.shape)

	temporary_mesh_instance.free()
	return result


func _add_convex_shapes(
	body: StaticBody3D,
	mesh_node: Node3D,
	convex_shapes: Array[ConvexPolygonShape3D],
	instance_count: int
) -> void:

	if mesh_node is MultiMeshInstance3D:
		var multimesh := (mesh_node as MultiMeshInstance3D).multimesh

		for instance_index in range(instance_count):
			var instance_transform := multimesh.get_instance_transform(instance_index)

			for shape_index in range(convex_shapes.size()):
				var collision := CollisionShape3D.new()
				collision.name = "CollisionShape_%d_%d" % [instance_index, shape_index]
				collision.shape = convex_shapes[shape_index]
				collision.transform = instance_transform
				body.add_child(collision)
	else:
		for shape_index in range(convex_shapes.size()):
			var collision := CollisionShape3D.new()
			collision.name = "CollisionShape_%d" % shape_index
			collision.shape = convex_shapes[shape_index]
			body.add_child(collision)
