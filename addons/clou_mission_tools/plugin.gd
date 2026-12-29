@tool
extends EditorPlugin


const Builder := preload("res://assets/scripts/level_editor/level_editor_builder.gd")
const ColliderGenerator := preload("res://assets/scripts/Editor Scripts/static_collider_from_multimesh.gd")

var _dock: EditorDock
var _status: Label


func _enter_tree() -> void:
	_build_dock()
	add_dock(_dock)
	_dock.make_visible()


func _exit_tree() -> void:
	if is_instance_valid(_dock):
		remove_dock(_dock)
		_dock.queue_free()
		_dock = null


func _build_dock() -> void:
	_dock = EditorDock.new()
	_dock.title = "Clou! Mission Tools"
	_dock.default_slot = EditorDock.DOCK_SLOT_BOTTOM
	_dock.available_layouts = EditorDock.DOCK_LAYOUT_ALL

	var content := VBoxContainer.new()
	content.custom_minimum_size = Vector2(220.0, 0.0)
	_dock.add_child(content)

	var title := Label.new()
	title.text = "MISSION SETUP"
	title.add_theme_font_size_override("font_size", 16)
	content.add_child(title)

	var description := Label.new()
	description.text = "Tools for the currently edited mission scene."
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
	content.add_child(description)

	content.add_child(HSeparator.new())

	var prepare_button := Button.new()
	prepare_button.text = "Prepare Mission Structure"
	prepare_button.tooltip_text = "Add missing Outside/Inside branches, Floor0 and standard folders."
	prepare_button.pressed.connect(_prepare_mission_structure)
	content.add_child(prepare_button)

	var floor_button := Button.new()
	floor_button.text = "Add Inside Floor"
	floor_button.tooltip_text = "Create the next numbered floor under Inside."
	floor_button.pressed.connect(_add_inside_floor)
	content.add_child(floor_button)

	var collider_button := Button.new()
	collider_button.text = "Generate Mesh Colliders"
	collider_button.tooltip_text = "Create static colliders from MeshInstance3D and MultiMeshInstance3D nodes under the selected mission."
	collider_button.pressed.connect(_generate_multimesh_colliders)
	content.add_child(collider_button)

	content.add_child(HSeparator.new())

	_status = Label.new()
	_status.text = "Select a mission root in the Scene tree."
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(_status)


func _prepare_mission_structure() -> void:
	var mission_root := _resolve_mission_root()
	if mission_root == null:
		return

	var additions := Builder.collect_missing_structure(mission_root)
	if additions.is_empty():
		_set_status("The standard mission structure is already present.")
		return

	var undo_redo := get_undo_redo()
	undo_redo.create_action("Prepare Clou! Mission Structure")

	for addition in additions:
		var parent := addition["parent"] as Node
		var node := addition["node"] as Node
		if parent == null or node == null:
			continue
		_register_added_subtree(undo_redo, parent, node, EditorInterface.get_edited_scene_root())

	undo_redo.commit_action()
	EditorInterface.mark_scene_as_unsaved()
	_set_status("Applied %d structure additions. Save the scene to keep the changes." % additions.size())


func _add_inside_floor() -> void:
	var mission_root := _resolve_mission_root()
	if mission_root == null:
		return

	var inside := mission_root.get_node_or_null("Inside") as Node3D
	if inside == null:
		_set_status("Inside is missing. Run Prepare Mission Structure first.")
		return

	var floor_index := Builder.get_next_inside_floor_index(mission_root)
	if floor_index < 0:
		_set_status("Could not determine the next inside floor.")
		return

	var new_floor := Builder.create_floor_structure(floor_index, true)
	var undo_redo := get_undo_redo()
	undo_redo.create_action("Add Inside Floor %d" % floor_index)
	_register_added_subtree(
		undo_redo,
		inside,
		new_floor,
		EditorInterface.get_edited_scene_root()
	)

	if _has_property(mission_root, "number_of_floors"):
		var previous_floor_count := int(mission_root.get("number_of_floors"))
		undo_redo.add_do_property(mission_root, "number_of_floors", floor_index)
		undo_redo.add_undo_property(mission_root, "number_of_floors", previous_floor_count)

	undo_redo.commit_action()
	EditorInterface.mark_scene_as_unsaved()
	_set_status("Added Inside/Floor%d." % floor_index)


func _generate_multimesh_colliders() -> void:
	var mission_root := _resolve_mission_root()
	if mission_root == null:
		return

	var generator := ColliderGenerator.new()
	if generator == null or not generator.has_method("generate_for_root"):
		_set_status("Could not create the MultiMesh collider generator.")
		return

	var result: Dictionary = generator.call("generate_for_root", mission_root)
	var mesh_count := int(result.get("mesh_nodes", 0))
	var created_count := int(result.get("created", 0))
	var skipped_count := int(result.get("skipped", 0))
	var empty_count := int(result.get("empty", 0))

	if mesh_count == 0:
		_set_status("No MeshInstance3D or MultiMeshInstance3D nodes found under this mission. Check the selected mission root.")
	else:
		_set_status(
			"Found %d mesh nodes. Created %d colliders, skipped %d nodes with existing colliders, %d nodes had no suitable geometry. See Output for details."
			% [mesh_count, created_count, skipped_count, empty_count]
		)


func _register_added_subtree(
	undo_redo: EditorUndoRedoManager,
	parent: Node,
	subtree: Node,
	scene_root: Node
) -> void:
	undo_redo.add_do_reference(subtree)
	undo_redo.add_do_method(parent, "add_child", subtree)

	var pending: Array[Node] = [subtree]
	while not pending.is_empty():
		var current := pending.pop_back()
		undo_redo.add_do_method(current, "set_owner", scene_root)
		for child in current.get_children():
			pending.append(child)

	undo_redo.add_undo_method(parent, "remove_child", subtree)


func _resolve_mission_root() -> Node3D:
	var selected_nodes := EditorInterface.get_selection().get_selected_nodes()
	for selected_node in selected_nodes:
		var ancestor: Node = selected_node
		while ancestor != null:
			if ancestor is Node3D and _is_mission_root(ancestor):
				return ancestor as Node3D
			ancestor = ancestor.get_parent()

	var edited_scene := EditorInterface.get_edited_scene_root()
	if edited_scene == null:
		_set_status("Open a mission scene first.")
		return null

	if edited_scene is Node3D and not edited_scene.find_child("NavigationRegion3D", true, false):
		return edited_scene as Node3D

	var candidates: Array[Node3D] = []
	_collect_mission_roots(edited_scene, candidates)
	if candidates.size() == 1:
		return candidates[0]

	if candidates.size() > 1:
		_set_status("Several missions are in this scene. Select the mission root or one of its children.")
	else:
		_set_status("Select a mission root, or open its scene directly.")
	return null


func _collect_mission_roots(node: Node, result: Array[Node3D]) -> void:
	if node is Node3D and _is_mission_root(node):
		result.append(node as Node3D)
		return

	for child in node.get_children():
		_collect_mission_roots(child, result)


func _is_mission_root(node: Node3D) -> bool:
	return (
		node.get_node_or_null("Outside") != null
		or node.get_node_or_null("Inside") != null
		or _has_property(node, "number_of_floors")
	)


func _has_property(object: Object, property_name: String) -> bool:
	for property_info in object.get_property_list():
		if String(property_info.get("name", "")) == property_name:
			return true
	return false


func _set_status(message: String) -> void:
	if is_instance_valid(_status):
		_status.text = message
