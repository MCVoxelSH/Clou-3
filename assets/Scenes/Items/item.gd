extends "res://assets/scripts/Interactable/interactable.gd"

var replay_id: String = ""

@onready var base_rotation = global_rotation
@onready var current_rotation = 0.0

@onready var original_position = global_position

var speed = 1.25
@onready var base_scale = scale

@export_enum("Tool", "Loot", "other") var item_type

var was_dropped = false

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	add_to_group("ReplayItem")
	base_albedos.clear()

	for child in get_all_children(self):
		if child is MeshInstance3D:
			var mesh_instance := child as MeshInstance3D
			var surface_colors: Array = []
			if mesh_instance.mesh != null:
				# Die Mesh-Surface-Anzahl berücksichtigt auch importierte Materialien.
				for surface_index in range(mesh_instance.mesh.get_surface_count()):
					var source_material := mesh_instance.get_active_material(surface_index)
					if source_material is BaseMaterial3D:
						var highlight_material := (source_material as BaseMaterial3D).duplicate() as BaseMaterial3D
						mesh_instance.set_surface_override_material(surface_index, highlight_material)
						surface_colors.append(highlight_material.albedo_color)
					else:
						surface_colors.append(null)
			base_albedos.append(surface_colors)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	if Engine.is_editor_hint() || (object_type != 10 && object_type != 11):
		return
	#if(get_parent().visible):
	#global_rotation = get_node("/root/Control")._camera.global_rotation
	if(visible):
		current_rotation -= delta * speed
		var control = get_node("/root/Control")
		if(control.selected_tool != self):
			# Alle Inventar-Items teilen sich denselben Rotationswinkel.
			rotation.y = control.inventory_item_rotation
		else:
			# Das ausgewählte Werkzeug behält seine bisherige Rotation im Spiel.
			global_rotation = control._camera.global_rotation
			rotate_object_local(Vector3.UP, current_rotation)


func _on_area_3d_mouse_entered() -> void:
	var control = get_node("/root/Control")
	if control.selected_tool == self:
		return

	var mesh_index := 0
	for child in get_all_children(self):
		if child is MeshInstance3D:
			var mesh_instance := child as MeshInstance3D
			if mesh_instance.mesh != null and mesh_index < base_albedos.size():
				for surface_index in range(mesh_instance.mesh.get_surface_count()):
					if surface_index >= base_albedos[mesh_index].size():
						continue
					if typeof(base_albedos[mesh_index][surface_index]) != TYPE_COLOR:
						continue
					var active_material := mesh_instance.get_active_material(surface_index)
					if active_material is BaseMaterial3D:
						var base_color: Color = base_albedos[mesh_index][surface_index]
						(active_material as BaseMaterial3D).albedo_color = Color.from_hsv(
							base_color.h,
							base_color.s,
							minf(base_color.v + 0.5, 2.0),
							base_color.a
						)
			mesh_index += 1

	control.highlighted_object = self
	scale = base_scale * 1.2


func _on_area_3d_mouse_exited() -> void:
	var control = get_node("/root/Control")
	var mesh_index := 0

	for child in get_all_children(self):
		if child is MeshInstance3D:
			var mesh_instance := child as MeshInstance3D
			if mesh_instance.mesh != null and mesh_index < base_albedos.size():
				for surface_index in range(mesh_instance.mesh.get_surface_count()):
					if surface_index >= base_albedos[mesh_index].size():
						continue
					if typeof(base_albedos[mesh_index][surface_index]) != TYPE_COLOR:
						continue
					var active_material := mesh_instance.get_active_material(surface_index)
					if active_material is BaseMaterial3D:
						(active_material as BaseMaterial3D).albedo_color = base_albedos[mesh_index][surface_index]
			mesh_index += 1

	scale = base_scale

	if get_node("/root/Control/GUI/InteractionButtons").visible:
		return

	# Ein Mouse-Exit darf keine neuere Hover-Auswahl eines anderen Objekts löschen.
	if control.highlighted_object == self and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		control.highlighted_object = null

func get_all_children(node):
	var nodes : Array = []

	for N in node.get_children():

		if N.get_child_count() > 0:

			nodes.append(N)

			nodes.append_array(get_all_children(N))

		else:

			nodes.append(N)

	return nodes	
