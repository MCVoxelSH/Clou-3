extends Node3D

@export var related_objects = []
@export var floor = 0

func _ready() -> void:
	# Dieses Skript existiert sowohl als Autoload als auch an einzelnen
	# Etagen-Knoten. Beim Start im Planungsmenü ist noch keine Mission aktiv.
	_ensure_mission_setup()


func _ensure_mission_setup() -> bool:
	# Wichtig: floor_visibility_check steht vor Global in der Autoload-Liste.
	# Beim Start zuerst /root/Control prüfen, ohne Global schon anzusprechen.
	var mission_control := get_node_or_null("/root/Control")
	if not is_instance_valid(mission_control):
		return false

	Global.control = mission_control

	# Der Autoload wird beim Wechsel vom Menü in die Mission nicht erneut
	# mit _ready() initialisiert. Deshalb die Zielreferenz bei Bedarf hier setzen.
	if related_objects.is_empty():
		related_objects.append(Global.control.burglary_target)

	return not related_objects.is_empty()

## Casing Mode uses the existing floor cutaway without changing the burglar's
## actual current_floor. A negative index restores the full interior view.
func set_casing_floor_visibility(floor_index: int) -> void:
	if not _ensure_mission_setup():
		return

	if not is_instance_valid(Global.control.active_burglar):
		return

	var burglar = Global.control.active_burglar
	var previous_floor: int = burglar.current_floor

	# First undo the previous cutaway, then apply the newly selected floor.
	enable_floor()

	if floor_index >= 0:
		var mission_root := Global.control.get_node_or_null(related_objects[0])
		if mission_root != null:
			var floor_count_value: Variant = mission_root.get("number_of_floors")
			if floor_count_value != null:
				burglar.current_floor = clampi(floor_index, 0, int(floor_count_value))
				disable_floor(true)

	burglar.current_floor = previous_floor


func enable_floor():
	if not _ensure_mission_setup():
		return

	for i in range (Global.control.active_burglar.current_floor, Global.control.get_node(related_objects[0]).number_of_floors + 1):
		#get_node("/root/Control/"+str(Global.control.burglary_target)+"/Inside/Floor"+str(i)).cast_shadow = MeshInstance3D.SHADOW_CASTING_SETTING_ON
		for c in get_all_children(get_node("/root/Control/"+str(Global.control.burglary_target)+"/Inside/Floor"+str(i))):
			if(c.name != "Spotlight"):
				if(c.is_in_group("Interactable")):
					if(c.object_type == 4):
						continue
					elif(c.object_type == 0 || c.object_type == 1):
						Global.floor_disabled = false
						
				if(c.process_mode != ProcessMode.PROCESS_MODE_DISABLED):
					#c.set_deferred("visible", true)
					if(c is MeshInstance3D):
						c.set_layer_mask_value(1, true)
						c.set_layer_mask_value(4, true)
						
				
			if(c is CollisionObject3D):
				c.collision_layer = 1
				
		#get_node("/root/Global.control/NavigationRegion3D/"+Global.control.burglary_target.name+"/Floor"+str(i)).process_mode = Node.PROCESS_MODE_ALWAYS
		
		#for c in get_node("/root/Global.control/NavigationRegion3D/"+related_objects[0]+"/Floor").get_children():
			#c.set_deferred("disabled", false)
			#for ch in c.get_children():
				#ch.set_deferred("disabled", false)
		get_node("/root/Control/"+str(Global.control.burglary_target)+"/Inside/Floor"+str(i)).process_mode = Node.PROCESS_MODE_INHERIT
	
func disable_floor(force: bool = false):
	if not _ensure_mission_setup():
		return

	if not force and not Global.control.active_burglar.inside:
		return
	for i in range (Global.control.active_burglar.current_floor + 1, Global.control.get_node(str(related_objects[0])).number_of_floors + 1):
		#get_node("/root/Global.control/NavigationRegion3D/"+Global.control.burglary_target.name+"Inside/Floor"+str(i)).cast_shadow = MeshInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		for c in get_all_children(get_node("/root/Control/"+str(Global.control.burglary_target)+"/Inside/Floor"+str(i))):
			if(c.name != "Spotlight"):
				if(c.is_in_group("Interactable")):
					if(c.object_type == 4):
						continue					
					elif(c.object_type == 0 || c.object_type == 1):
						Global.floor_disabled = true
				#c.set_deferred("visible", false)
				if(c is MeshInstance3D):
					c.set_layer_mask_value(1, false)
					c.set_layer_mask_value(4, true)
		
			if(c is CollisionObject3D):
				c.collision_layer = 2
		
		#get_node("/root/Global.control/NavigationRegion3D/"+Global.control.burglary_target.name+"/Floor"+str(i)).process_mode = Node.PROCESS_MODE_DISABLED
		
		#for c in get_node("/root/Global.control/NavigationRegion3D/"+related_objects[0]+"/Floor").get_children():
			#for ch in c.get_children():
				#ch.set_deferred("disabled", true)
			#c.set_deferred("disabled", true)
		
		get_node("/root/Control/"+str(Global.control.burglary_target)+"/Inside/Floor"+str(i)).process_mode = Node.PROCESS_MODE_DISABLED
			
		#get_node("/root/Global.control/NavigationRegion3D/"+related_objects[0]+"/Floor").set_deferred("disabled", true)


func _on_area_3d_area_entered(area: Area3D) -> void:
	change_visibility(area.get_parent(), self,true)
	
func get_all_children(node):
	var nodes : Array = []

	for N in node.get_children():

		if N.get_child_count() > 0:

			nodes.append(N)

			nodes.append_array(get_all_children(N))

		else:

			nodes.append(N)

	return nodes

func change_visibility(node,area, set_floor:bool):
	if not _ensure_mission_setup():
		return

	if node.is_in_group("Actor"):
		if(set_floor):
			if(area):
				node.current_floor = area.floor
			else:
				node.current_floor = floor
				
		for actor in get_tree().get_nodes_in_group("Actor"):
			if(true):#actor.is_guard):
				if(actor.current_floor != Global.control.active_burglar.current_floor):
					var mesh = actor.get_child(0)
					for c in GlobalFunctions.get_all_children(mesh):
						if(c is MeshInstance3D && c.name != "Plane"):
							for i in range(c.get_surface_override_material_count()):
								var mesh_material = c.get_active_material(i).duplicate()
								c.set_surface_override_material(i, mesh_material)
								mesh_material.transparency = 1
								mesh_material.albedo_color.a = 0
				else:
					var mesh = actor.mesh_root
					for c in GlobalFunctions.get_all_children(mesh):
						#REMINDME this is questionable and might cause issues later, if any other object should be name "Plane"
						if(c is MeshInstance3D && c.name != "Plane"):
							for i in range(c.get_surface_override_material_count()):
								var mesh_material = c.get_active_material(i).duplicate()
								c.set_surface_override_material(i, mesh_material)
								mesh_material.transparency = 0
								mesh_material.albedo_color.a = 1
		if(node == Global.control.active_burglar):
			enable_floor()
			disable_floor()
			
	
