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
							_write_opened_object_detection_telemetry(
								control,
								"area_entered",
								area.get_parent() as Node3D,
								result.collider.get_parent() as Node3D,
								result,
								area.get_parent().global_position
							)
							control.print_caught_message("opened object was found at " +str(get_node("/root/Control").ticks) + " by " + name)
						elif(result.collider.get_parent().object_type == 11):
							control.print_caught_message("suspicious item was found at " +str(get_node("/root/Control").ticks) + " by " + name)
		
func _is_replay_telemetry_active(control: Node) -> bool:
	if not Global.execute_plan or control == null:
		return false
	var enabled_value: Variant = control.get("replay_telemetry_enabled")
	return bool(enabled_value) and control.has_method("_write_replay_telemetry")


func _get_replay_telemetry_details(control: Node) -> Dictionary:
	var camera_root_forward := -global_transform.basis.z.normalized()
	# The cone's convex shape extends along its local +Z axis.
	var area_forward :Vector3 = area.global_transform.basis.z.normalized()
	var visible_object_paths: Array[String] = []
	for visible_object in objects_in_sight_of_camera:
		if is_instance_valid(visible_object):
			visible_object_paths.append(str(visible_object.get_path()))

	var details: Dictionary = {
		"moving_camera_path": str(get_path()),
		"moving_camera_position": [global_position.x, global_position.y, global_position.z],
		"moving_camera_rotation_radians": [global_rotation.x, global_rotation.y, global_rotation.z],
		"moving_camera_rotation_degrees": [
			global_rotation.x * (180.0 / PI),
			global_rotation.y * (180.0 / PI),
			global_rotation.z * (180.0 / PI)
		],
		"moving_camera_root_forward_minus_z": [
			camera_root_forward.x,
			camera_root_forward.y,
			camera_root_forward.z
		],
		"moving_camera_area_forward_plus_z": [
			area_forward.x,
			area_forward.y,
			area_forward.z
		],
		"moving_camera_area_forward_minus_z": [
			-area_forward.x,
			-area_forward.y,
			-area_forward.z
		],
		"moving_camera_area_global_rotation_radians": [
			area.global_rotation.x,
			area.global_rotation.y,
			area.global_rotation.z
		],
		"moving_camera_area_position": [
			area.global_position.x,
			area.global_position.y,
			area.global_position.z
		],
		"moving_camera_area_powered": get_power_state(),
		"moving_camera_area_process_mode": int(area.process_mode),
		"moving_camera_spotlight_visible": spotlight.visible,
		"moving_camera_base_rotation_y": base_rotation_y,
		"moving_camera_range": range,
		"moving_camera_objects_in_sight_count": visible_object_paths.size(),
		"moving_camera_objects_in_sight": visible_object_paths,
		"replay_tick_seen_by_moving_camera": int(control.get("ticks")),
		"engine_physics_frames": Engine.get_physics_frames(),
		"engine_physics_ticks_per_second": Engine.physics_ticks_per_second,
		"replay_steps_per_physics_frame": float(control.get("_replay_steps_per_physics_frame")),
		"replay_step_accumulator": float(control.get("_replay_step_accumulator")),
		"actual_timescale": float(control.get("actual_timescale"))
	}

	var panzer_door := control.get("_replay_telemetry_panzer_door") as Node3D
	if is_instance_valid(panzer_door):
		var direction_to_door: Vector3 = panzer_door.global_position - area.global_position
		details["panzer_door_position"] = [
			panzer_door.global_position.x,
			panzer_door.global_position.y,
			panzer_door.global_position.z
		]
		details["moving_camera_panzer_door_distance"] = direction_to_door.length()
		if direction_to_door.length_squared() > 0.000001:
			var normalized_direction_to_door := direction_to_door.normalized()
			var root_alignment_dot := clampf(camera_root_forward.dot(normalized_direction_to_door), -1.0, 1.0)
			var area_positive_alignment_dot := clampf(area_forward.dot(normalized_direction_to_door), -1.0, 1.0)
			var area_negative_alignment_dot := clampf((-area_forward).dot(normalized_direction_to_door), -1.0, 1.0)
			details["moving_camera_panzer_door_direction"] = [
				normalized_direction_to_door.x,
				normalized_direction_to_door.y,
				normalized_direction_to_door.z
			]
			details["moving_camera_root_panzer_door_angle_degrees"] = rad_to_deg(acos(root_alignment_dot))
			details["moving_camera_area_positive_panzer_door_angle_degrees"] = rad_to_deg(acos(area_positive_alignment_dot))
			details["moving_camera_area_negative_panzer_door_angle_degrees"] = rad_to_deg(acos(area_negative_alignment_dot))

	return details


func _write_replay_telemetry_sample(control: Node) -> void:
	if not _is_replay_telemetry_active(control):
		return
	var details := _get_replay_telemetry_details(control)
	control.call(
		"_write_replay_telemetry",
		"moving_camera_physics_step",
		null,
		self,
		details
	)


func _write_opened_object_detection_telemetry(
	control: Node,
	detection_source: String,
	tracked_object: Node3D,
	found_object: Node3D,
	ray_result: Dictionary,
	ray_target: Vector3
) -> void:
	if not _is_replay_telemetry_active(control) or not is_instance_valid(found_object):
		return

	var details := _get_replay_telemetry_details(control)
	details["detection_source"] = detection_source
	details["tracked_object_path"] = str(tracked_object.get_path()) if is_instance_valid(tracked_object) else ""
	if is_instance_valid(tracked_object):
		details["tracked_object_position"] = [
			tracked_object.global_position.x,
			tracked_object.global_position.y,
			tracked_object.global_position.z
		]
	details["ray_origin"] = [area.global_position.x, area.global_position.y, area.global_position.z]
	details["ray_target"] = [ray_target.x, ray_target.y, ray_target.z]
	var ray_hit_position: Vector3 = ray_result.get("position", Vector3.ZERO)
	details["ray_hit_position"] = [ray_hit_position.x, ray_hit_position.y, ray_hit_position.z]
	var ray_collider: Variant = ray_result.get("collider")
	if ray_collider is Node:
		details["ray_hit_collider_path"] = str(ray_collider.get_path())
		details["ray_hit_parent_path"] = str(ray_collider.get_parent().get_path()) if ray_collider.get_parent() != null else ""

	control.call(
		"_write_replay_telemetry",
		"moving_camera_opened_object_detected",
		null,
		found_object,
		details
	)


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

	_write_replay_telemetry_sample(control)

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
							control.print_caught_message(object.unique_name + " caught at " +str(control.ticks) + " by " + name)
							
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
								_write_opened_object_detection_telemetry(
									control,
									"physics_process",
									object as Node3D,
									result.collider.get_parent() as Node3D,
									result,
									object.global_position
								)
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
