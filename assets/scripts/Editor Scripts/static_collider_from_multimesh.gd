@tool
extends EditorScript


# ============================================================
# Einstellungen
# ============================================================

# Wenn true, werden bereits vorhandene Collider mit diesem
# Namen übersprungen.
const COLLIDER_NAME := "__GeneratedCollider"


# ============================================================
# Einstieg
# ============================================================

func _run() -> void:
	generate_for_root(EditorInterface.get_edited_scene_root())


func generate_for_root(root: Node) -> Dictionary:
	print("")
	print("================================================")
	print(" Mesh Collider Generator")
	print("================================================")

	if root == null:
		printerr("Keine geöffnete Szene oder Mission gefunden.")
		return {"mesh_nodes": 0, "groups": 0, "created": 0, "skipped": 0, "empty": 0}

	if not root is Node3D:
		printerr("Der ausgewählte Missions-Root ist kein Node3D.")
		return {"mesh_nodes": 0, "groups": 0, "created": 0, "skipped": 0, "empty": 0}

	var scene_root := root as Node3D

	print("Scene Root: ", scene_root.get_path())

	# --------------------------------------------------------
	# 1. Meshes und MultiMeshes finden
	# --------------------------------------------------------

	var mesh_nodes: Array[Node3D] = []

	print("Suche MeshInstance3D und MultiMeshInstance3D ...")

	_collect_mesh_nodes(scene_root, mesh_nodes)

	print("Gefundene Mesh-Knoten: ", mesh_nodes.size())

	if mesh_nodes.is_empty():
		print("Keine MeshInstance3D oder MultiMeshInstance3D gefunden.")
		return {"mesh_nodes": 0, "groups": 0, "created": 0, "skipped": 0, "empty": 0}

	# --------------------------------------------------------
	# 2. Meshes gruppieren
	# --------------------------------------------------------

	print("")
	print("Gruppiere Objekte ...")

	var groups: Dictionary = {}

	for mesh_node in mesh_nodes:
		var key := _get_group_key(mesh_node)

		if not groups.has(key):
			groups[key] = []

		groups[key].append(mesh_node)

	print("Erkannte Objektgruppen: ", groups.size())

	# --------------------------------------------------------
	# 3. Collider erzeugen
	# --------------------------------------------------------

	var created_count := 0
	var skipped_count := 0
	var empty_count := 0
	var group_index := 0

	for key in groups:
		group_index += 1

		var group: Array = groups[key]

		print("")
		print(
			"[",
			group_index,
			"/",
			groups.size(),
			"] Erzeuge Collider: ",
			key,
			" (",
			group.size(),
			" Mesh-Knoten)"
		)

		match _create_group_collider(key, group, scene_root):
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
	print("Ohne Geometrie: ", empty_count)
	print("================================================")

	EditorInterface.mark_scene_as_unsaved()

	return {
		"mesh_nodes": mesh_nodes.size(),
		"groups": groups.size(),
		"created": created_count,
		"skipped": skipped_count,
		"empty": empty_count
	}


# ============================================================
# Alle MeshInstance3D und MultiMeshInstance3D rekursiv finden
# ============================================================

func _collect_mesh_nodes(
	node: Node,
	result: Array[Node3D]
) -> void:

	if node is MeshInstance3D or node is MultiMeshInstance3D:
		result.append(node as Node3D)

	for child in node.get_children():
		_collect_mesh_nodes(child, result)


# ============================================================
# Gruppen-ID bestimmen
# ============================================================
# Gruppen-ID bestimmen
#
# Fall A:
#
# Nachtkasten_2368_15009
# ├── pPlaneShape107
# ├── pPlaneShape108
# └── pCubeShape12
#
# -> Parent wird als Gruppe verwendet.
#
#
# Fall B:
#
# SlinkySpider_2672_polySurfaceShape56
# SlinkySpider_2672_polySurfaceShape57
#
# -> gemeinsamer Präfix "SlinkySpider_2672"
# ============================================================

func _get_group_key(
	mesh_node: Node3D
) -> String:

	var parent := mesh_node.get_parent()

	# Wenn mehrere Mesh-Knoten zum selben Objekt-Container gehören,
	# werden sie gemeinsam zu einem Collider zusammengefasst.
	if parent != null:

		var sibling_meshes := 0

		for child in parent.get_children():
			if child is MeshInstance3D or child is MultiMeshInstance3D:
				sibling_meshes += 1

		if sibling_meshes >= 2:
			return "PARENT:" + str(parent.get_path())

	# Typische Maya-Shape-Namen zu einem Objekt zusammenfassen.
	var node_name := mesh_node.name

	for shape_suffix in [
		"_polySurfaceShape",
		"_pPlaneShape",
		"_pCubeShape",
		"_pCylinderShape"
	]:
		var shape_index := node_name.find(shape_suffix)
		if shape_index >= 0:
			return "NAME:" + node_name.substr(0, shape_index)

	# Fallback: einzelner Mesh-Knoten als eigene Gruppe.
	return "NODE:" + str(mesh_node.get_path())


# ============================================================
# Collider für eine komplette Objektgruppe erstellen
# ============================================================
# Collider für eine komplette Objektgruppe erstellen
# ============================================================

func _create_group_collider(
	group_name: String,
	group: Array,
	scene_root: Node3D
) -> String:

	if group.is_empty():
		return "empty"

	# Der Name ist pro Gruppe eindeutig. So kann der Generator
	# beim erneuten Ausführen erkennen, welche Collider schon existieren.
	var collider_name := COLLIDER_NAME + "_" + str(hash(group_name))

	if scene_root.get_node_or_null(collider_name) != null:
		print("  -> Collider existiert bereits, überspringe.")
		return "skipped"

	# Die Geometrie wird in Koordinaten relativ zum Missions-Root
	# gesammelt. Dadurch wird dessen Scale/Transform nicht doppelt
	# auf den fertigen Collider angewendet.
	var root_inverse := scene_root.global_transform.affine_inverse()
	var concave_faces := PackedVector3Array()

	var total_mesh_parts := 0
	var total_triangles := 0

	for mesh_node in group:

		# ----------------------------------------------------
		# MultiMeshInstance3D: Mesh für jede Instanz verwenden.
		# ----------------------------------------------------

		if mesh_node is MultiMeshInstance3D:

			var multimesh_node := mesh_node as MultiMeshInstance3D
			var multimesh := multimesh_node.multimesh

			if multimesh == null or multimesh.mesh == null:
				continue

			var multimesh_triangles := _get_mesh_triangles(multimesh.mesh)
			if multimesh_triangles.is_empty():
				continue

			var node_to_root := root_inverse * multimesh_node.global_transform

			for instance_index in range(multimesh.instance_count):

				var instance_transform := multimesh.get_instance_transform(instance_index)
				var final_transform := node_to_root * instance_transform

				var multimesh_triangle_count := _append_transformed_triangles(
					multimesh_triangles,
					final_transform,
					concave_faces
				)

				if multimesh_triangle_count > 0:
					total_mesh_parts += 1
					total_triangles += multimesh_triangle_count

		# ----------------------------------------------------
		# MeshInstance3D: Das Mesh genau einmal verwenden.
		# ----------------------------------------------------

		elif mesh_node is MeshInstance3D:

			var mesh_instance := mesh_node as MeshInstance3D

			if mesh_instance.mesh == null:
				continue

			var mesh_instance_triangles := _get_mesh_triangles(mesh_instance.mesh)
			if mesh_instance_triangles.is_empty():
				continue

			var mesh_to_root := root_inverse * mesh_instance.global_transform

			var mesh_instance_triangle_count := _append_transformed_triangles(
				mesh_instance_triangles,
				mesh_to_root,
				concave_faces
			)

			if mesh_instance_triangle_count > 0:
				total_mesh_parts += 1
				total_triangles += mesh_instance_triangle_count

	# --------------------------------------------------------
	# Keine Geometrie?
	# --------------------------------------------------------

	if concave_faces.is_empty():
		print("  -> Keine Kollisionsgeometrie gefunden.")
		return "empty"

	print("  -> Mesh-Teile/Instanzen: ", total_mesh_parts)
	print("  -> Dreiecke: ", total_triangles)

	# --------------------------------------------------------
	# ConcavePolygonShape3D erstellen
	# --------------------------------------------------------

	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(concave_faces)

	# --------------------------------------------------------
	# StaticBody und CollisionShape
	# --------------------------------------------------------

	var static_body := StaticBody3D.new()
	static_body.name = collider_name

	var collision_shape := CollisionShape3D.new()
	collision_shape.name = "CollisionShape3D"
	collision_shape.shape = shape

	static_body.add_child(collision_shape)

	# Die Faces liegen in lokalen Koordinaten des Missions-Roots.
	# Daher bleibt der StaticBody selbst auf lokalem Identity-Transform.
	scene_root.add_child(static_body)

	# Owner erst setzen, nachdem der Body unter dem Scene Root hängt.
	static_body.owner = scene_root
	collision_shape.owner = scene_root

	print("  -> StaticBody erstellt: ", collider_name)
	return "created"


func _append_transformed_triangles(
	mesh_triangles: PackedVector3Array,
	transform: Transform3D,
	target: PackedVector3Array
) -> int:

	for vertex in mesh_triangles:
		target.append(transform * vertex)

	return int(mesh_triangles.size() / 3)


# ============================================================
# Dreiecke eines Meshes auslesen
# ============================================================
# Dreiecke eines Meshes auslesen
# ============================================================

func _get_mesh_triangles(
	mesh: Mesh
) -> PackedVector3Array:

	var result := PackedVector3Array()

	for surface_index in range(mesh.get_surface_count()):

		var primitive = mesh.surface_get_primitive_type(
			surface_index
		)

		# Nur Dreiecke sind für die Collision interessant.
		if primitive != Mesh.PRIMITIVE_TRIANGLES:
			continue

		var arrays := mesh.surface_get_arrays(
			surface_index
		)

		if arrays.is_empty():
			continue

		var vertices: PackedVector3Array = (
			arrays[Mesh.ARRAY_VERTEX]
		)

		var indices: PackedInt32Array = (
			arrays[Mesh.ARRAY_INDEX]
		)

		# ----------------------------------------------------
		# Indexed Mesh
		# ----------------------------------------------------

		if not indices.is_empty():

			for i in range(0, indices.size(), 3):

				if i + 2 >= indices.size():
					break

				result.append(
					vertices[indices[i]]
				)

				result.append(
					vertices[indices[i + 1]]
				)

				result.append(
					vertices[indices[i + 2]]
				)


		# ----------------------------------------------------
		# Non-indexed Mesh
		# ----------------------------------------------------

		else:

			for i in range(0, vertices.size(), 3):

				if i + 2 >= vertices.size():
					break

				result.append(vertices[i])
				result.append(vertices[i + 1])
				result.append(vertices[i + 2])


	return result
