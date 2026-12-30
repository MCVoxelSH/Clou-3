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
	
	for c in get_all_children(self):
		if(c is Area3D):
			area = c
			
		if(c is MeshInstance3D):
			var array = []
			var count = c.get_surface_override_material_count()
			for i in range(count):
				var mesh_material = c.get_active_material(i).duplicate()
				mesh_material.disable_receive_shadows = true
				array.append(mesh_material.albedo_color)
			base_albedos.append(array)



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
	
	if(get_node("/root/Control").selected_tool != self):
		var i := 0	
		for c in get_all_children(self):
			if(c is MeshInstance3D):
				var count = c.get_surface_override_material_count()
				for j in range(count):
					if i >= base_albedos.size() or j >= base_albedos[i].size():
						continue
					var mesh_material = c.get_active_material(j).duplicate()
					
					# Originalmaterial als Grundlage behalten
					c.set_surface_override_material(j, mesh_material)

					# Helligkeit des Materials erhöhen
					var color = base_albedos[i][j]
					var hsv = color
					hsv = Color.from_hsv(
						color.h,
						color.s,
						min(color.v + 0.5, 2.0),
						color.a
					)

					mesh_material.albedo_color = hsv
				i+=1
					
		get_node("/root/Control").highlighted_object = self
		# Only actual inventory items show a hover tooltip.
		# Loot placed in the world belongs to Interactable and is inspected explicitly.
		if is_in_group("Item"):
			var tooltip = get_node_or_null("/root/Control/GUI/HoverTooltip")
			if tooltip != null:
				tooltip.show_node_tooltip(self, false)
		scale = base_scale * 1.2
				
		if(get_node("/root/Control/GUI/InteractionButtons").visible):
			return
					
		
	#print(get_parent().name)

func _on_area_3d_mouse_exited() -> void:

	var i := 0	

	for c in get_all_children(self):
		if(c is MeshInstance3D):
			var count = c.get_surface_override_material_count()
			for j in range(count):
				if i >= base_albedos.size() or j >= base_albedos[i].size():
					continue
				var mesh_material = c.get_active_material(j).duplicate()
				c.set_surface_override_material(j, mesh_material)
				mesh_material.albedo_color = base_albedos[i][j]
			i+=1

	scale = base_scale
				
	if(!Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)):
		var tooltip = get_node_or_null("/root/Control/GUI/HoverTooltip")
		if tooltip != null and (not tooltip.has_method("is_node_tooltip_pinned") or not tooltip.is_node_tooltip_pinned()):
			tooltip.hide_tooltip()

	if(get_node("/root/Control/GUI/InteractionButtons").visible):
		return
	if(!Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)):
		get_node("/root/Control").highlighted_object = null

	#print(get_parent().highlighted_object)

func get_all_children(node):
	var nodes : Array = []

	for N in node.get_children():

		if N.get_child_count() > 0:

			nodes.append(N)

			nodes.append_array(get_all_children(N))

		else:

			nodes.append(N)

	return nodes	
