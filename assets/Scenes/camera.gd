extends Node3D

const Line3D = preload("res://assets/scripts/line3d.gd")

@onready var spotlight = $Spotlight
@onready var area = $Spotlight/Area3D
var anim_player:AnimationPlayer

@export var range = 50.0

@export_enum("Door", "Window", "Switch", "Container","Loot","other", "Car", "CameraOrLaser", "Alarm") var object_type

var camera_pos_node:Node3D

var base_albedos: Array = []

var base_rotation_y:float

var objects_in_sight_of_camera:Array

var _nav_path_line : Line3D

func _is_inside_spotlight(node: Node) -> bool:
	var current: Node = node
	while current != null and current != self:
		if current.name == "Spotlight":
			return true
		current = current.get_parent()
	return false


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	
	_nav_path_line = Line3D.new()
	add_child(_nav_path_line)
	_nav_path_line.set_as_top_level(true)
	_nav_path_line.scale = Vector3.ONE
	_nav_path_line.position = Vector3.ZERO
	_nav_path_line.rotation = Vector3.ZERO
	
	camera_pos_node = $CameraPosNode
	base_rotation_y = rotation_degrees.y
	
	for c in get_children():
		if(c is AnimationPlayer):
			anim_player = c
			anim_player.current_animation = "Take 001"
			break
	
	for c in GlobalFunctions.get_all_children(self):
		if(c is MeshInstance3D and c.owner != null and not _is_inside_spotlight(c)):
			var array = []
			var count = c.get_surface_override_material_count()
			for i in range(count):
				var mesh_material = c.get_active_material(i).duplicate()
				array.append(mesh_material.albedo_color)
			base_albedos.append(array)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass


func _on_area_3d_area_entered(area: Area3D) -> void:
	
	var control = get_node("/root/Control")
	if not get_power_state():
		return
	
	if(objects_in_sight_of_camera.find(area.get_parent())== -1 && (area.get_parent().is_in_group("Interactable")|| area.get_parent().is_in_group("Actor"))): #|| body_area.get_parent().is_in_group("Actor"))):
		objects_in_sight_of_camera.append(area.get_parent())
	
	if(!control.backwards):
		if(area.get_parent().is_in_group("Actor")):
			if(!area.get_parent().is_guard):
				var space_state = get_world_3d().direct_space_state
									
				var query = PhysicsRayQueryParameters3D.create(self.area.global_position,area.global_position)
				#query.collision_mask = guard_sight_check_collision_mask
				query.collide_with_areas = true
				query.exclude = [self.area]
				
				var result = space_state.intersect_ray(query)#actor.ray.get_collider()	
				if(result):
					if(control.debug_mode):
						draw_ray_to_caught_burglar(result.position)
					if(result.collider.get_parent().is_in_group("Actor")):
						control.print_caught_message(area.get_parent().unique_name + " caught at " +str(control.ticks) + " by " + name)
		
		if(area.get_parent().is_in_group("Interactable")):
			var space_state = get_world_3d().direct_space_state
						
			var query = PhysicsRayQueryParameters3D.create(self.area.global_position,area.get_parent().global_position)
			#query.collision_mask = guard_sight_check_collision_mask
			query.collide_with_areas = true
			query.exclude = [area]

			var result = space_state.intersect_ray(query)#actor.ray.get_collider()	
			if(result):	
				if(control.debug_mode):
					draw_ray_to_caught_burglar(result.position)
				if(result.collider.get_parent().is_in_group("Interactable")):
					if(result.collider.get_parent().object_type == 0 || result.collider.get_parent().object_type == 1  || result.collider.get_parent().object_type == 3):
						if(result.collider.get_parent().anim_player.current_animation_position != 0.0 && result.collider.get_parent().was_opened_by_burglar):
							control.print_caught_message("opened object was found at " +str(get_node("/root/Control").ticks) + " by " + name)
						elif(result.collider.get_parent().object_type == 11):
							control.print_caught_message("suspicious item was found at " +str(get_node("/root/Control").ticks) + " by " + name)
		
func _on_area_3d_area_exited(area):
	#if(!get_node("/root/Control").backwards):
	var index = objects_in_sight_of_camera.find(area.get_parent())
	if(index != -1):
		objects_in_sight_of_camera.remove_at(index)

func _physics_process(delta: float) -> void:
	
	var control = get_node("/root/Control")
	
	if(anim_player):
		#anim_player.seek(float(get_node("/root/Control").ticks % int(anim_player.current_animation_length * 60)) / 60.0, true)
		rotation_degrees.y =  base_rotation_y + acos(sin(get_node("/root/Control").ticks /range))/(PI/2.0) * range
		
	if not get_power_state():
		objects_in_sight_of_camera.clear()
		return

	if(!control.backwards):
		
		for object in objects_in_sight_of_camera:
			if(object.is_in_group("Actor")):
				if(!object.is_guard):
					var space_state = get_world_3d().direct_space_state
										
					var query = PhysicsRayQueryParameters3D.create(self.area.global_position,object.global_position)
					#query.collision_mask = guard_sight_check_collision_mask
					query.collide_with_areas = true
					query.exclude = [self.area]
					
					var result = space_state.intersect_ray(query)#actor.ray.get_collider()	
					if(result):
						if(result.collider.get_parent().is_in_group("Actor")):
							control.print_caught_message(object.get_parent().unique_name + " caught at " +str(control.ticks) + " by " + name)
							
			if(object.is_in_group("Interactable")):
				
				var space_state = get_world_3d().direct_space_state
							
				var query = PhysicsRayQueryParameters3D.create(self.area.global_position,object.global_position)
				#query.collision_mask = guard_sight_check_collision_mask
				query.collide_with_areas = true
				query.exclude = [area]
				
				var result = space_state.intersect_ray(query)#actor.ray.get_collider()	
				if(result):
					if(control.debug_mode):
						draw_ray_to_caught_burglar(result.position)			
					if(result.collider.get_parent().is_in_group("Interactable")):
						if(result.collider.get_parent().object_type == 0 || result.collider.get_parent().object_type == 1 || result.collider.get_parent().object_type == 3):
							if(result.collider.get_parent().anim_player.current_animation_position != 0.0  && result.collider.get_parent().was_opened_by_burglar):
								control.print_caught_message("opened object was found at " +str(get_node("/root/Control").ticks) + " by " + name)
								objects_in_sight_of_camera.remove_at(objects_in_sight_of_camera.find(object))
						elif(result.collider.get_parent().object_type == 11):
							control.print_caught_message("suspicious item was found at " +str(get_node("/root/Control").ticks) + " by " + name)
							objects_in_sight_of_camera.remove_at(objects_in_sight_of_camera.find(object))
									
		
func get_power_state() -> bool:
	return area.process_mode != Node.PROCESS_MODE_DISABLED and spotlight.visible


func set_power_state(enabled: bool) -> void:
	if enabled:
		turn_on_power()
	else:
		turn_off_power()


func toggle_power_state() -> void:
	set_power_state(not get_power_state())


func turn_on_power() -> void:
	area.process_mode = Node.PROCESS_MODE_INHERIT
	spotlight.visible = true	
	
func turn_off_power() -> void:
	area.process_mode = Node.PROCESS_MODE_DISABLED
	objects_in_sight_of_camera.clear()
	spotlight.visible = false	
	
func draw_ray_to_caught_burglar(target: Vector3):
	var path: PackedVector3Array
	path.append(self.area.global_position)
	path.append(target)
	_nav_path_line.draw_path(path)
