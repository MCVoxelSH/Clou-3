extends "res://assets/scripts/character.gd"

var finalize_guard_replay = false
@export var record_guard = false

@onready var bag= $Bag
@onready var sight_cone_area:Area3D = $Robot/Area3D2

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	if(data):
		_apply_data()
	
	super()
		
	for c in GlobalFunctions.get_all_children(self):
		if(c.name == "Bag2" || c.name == "Bag3"):
			c.visible = false
		elif(c.name == "Bag1" && is_guard):
			c.visible = false

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	super(delta)

func _physics_process(_delta):
	if(!get_node("/root/Control").backwards):
		for object in objects_in_sight_of_guard:
			if(object.is_in_group("Actor")):
				if(!object.is_guard):
					var space_state = get_world_3d().direct_space_state
								
					var sight_ray_start: Vector3 = $Robot/Area3D2/CollisionShape3D.global_position
					var sight_ray_end: Vector3 = object.burglar_area.global_position
					var query = PhysicsRayQueryParameters3D.create(sight_ray_start, sight_ray_end)
					query.collision_mask = guard_sight_check_collision_mask | 8
					query.collide_with_areas = true
					query.exclude = [burglar_area, sight_cone_area]
					
					var result = space_state.intersect_ray(query)#actor.ray.get_collider()
					
					if(result):
						if(control.debug_mode):
							draw_ray_to_caught_burglar(result.position)
						if(result.collider.get_parent().is_in_group("Actor")):
							if(control.debug_mode):
								_log_guard_sight_ray("physics_process", object, result, sight_ray_start, sight_ray_end)
							control.print_caught_message(object.unique_name + " caught at " + get_node("/root/Control/GUI/TimerLabel").get_time_as_string() +  " ("+str(get_node("/root/Control").ticks)+" ticks)" + " by " + unique_name)
							print("burglar position: " + str(result.collider.get_parent().global_position)+ ",id: " + str(result.collider.get_parent().id) + ", own position: " + str(global_position) + ", id: " + str(id))
							objects_in_sight_of_guard.remove_at(objects_in_sight_of_guard.find(object))
					
			if(object.is_in_group("Interactable")):
				
				var space_state = get_world_3d().direct_space_state
							
				var query = PhysicsRayQueryParameters3D.create($Robot/Area3D2/CollisionShape3D.global_position,object.global_position)
				query.collision_mask = guard_sight_check_collision_mask | 8
				query.collide_with_areas = true
				query.exclude = [burglar_area, sight_cone_area]
				
				var result = space_state.intersect_ray(query)#actor.ray.get_collider()	
				if(result):
					if(control.debug_mode):
						draw_ray_to_caught_burglar(result.position)			
					if(result.collider.get_parent().is_in_group("Interactable")):
						if(result.collider.get_parent().object_type == 0 || result.collider.get_parent().object_type == 1 || result.collider.get_parent().object_type == 3):
							if(result.collider.get_parent().anim_player.current_animation_position != 0.0  && result.collider.get_parent().was_opened_by_burglar):
								get_parent().print_caught_message("opened object was found at " +str(get_node("/root/Control").ticks) + " by " + unique_name)
								objects_in_sight_of_guard.remove_at(objects_in_sight_of_guard.find(object))
						elif(result.collider.get_parent().object_type == 11):
							control.print_caught_message("suspicious item was found at " +str(get_node("/root/Control").ticks) + " by " + unique_name)
							objects_in_sight_of_guard.remove_at(objects_in_sight_of_guard.find(object))
		
	super(_delta)	

func _log_guard_sight_ray(source: String, target: Node3D, result: Dictionary, ray_start: Vector3, ray_end: Vector3) -> void:
	var collider := result.get("collider") as CollisionObject3D
	var collider_path := "<unknown>"
	var collider_class := "<unknown>"
	var collider_parent_path := "<none>"
	var collider_layer := 0
	var collider_mask := 0

	if collider != null:
		collider_path = str(collider.get_path())
		collider_class = collider.get_class()
		collider_layer = collider.collision_layer
		collider_mask = collider.collision_mask
		if collider.get_parent() != null:
			collider_parent_path = str(collider.get_parent().get_path())

	var hit_position: Vector3 = result.get("position", Vector3.ZERO)
	var hit_normal: Vector3 = result.get("normal", Vector3.ZERO)
	print(
		"[GUARD SIGHT RAY] source=%s guard=%s target=%s collider=%s class=%s parent=%s layer=%d mask=%d hit=%s normal=%s from=%s to=%s" % [
			source,
			str(get_path()),
			str(target.get_path()),
			collider_path,
			collider_class,
			collider_parent_path,
			collider_layer,
			collider_mask,
			str(hit_position),
			str(hit_normal),
			str(ray_start),
			str(ray_end)
		]
	)

	# Test the dedicated vision-blocker layer independently of the normal sight query.
	var vision_query := PhysicsRayQueryParameters3D.create(ray_start, ray_end, 8)
	vision_query.collide_with_areas = true
	vision_query.exclude = [burglar_area, sight_cone_area]
	var vision_hit := get_world_3d().direct_space_state.intersect_ray(vision_query)
	var vision_hit_path := "<none>"
	var vision_hit_position := Vector3.ZERO
	if not vision_hit.is_empty():
		var vision_collider := vision_hit.get("collider") as CollisionObject3D
		if vision_collider != null:
			vision_hit_path = str(vision_collider.get_path())
		vision_hit_position = vision_hit.get("position", Vector3.ZERO)

	print(
		"[GUARD VISION PROBE] guard=%s target=%s layer_mask=8 hit=%s position=%s" % [
			str(get_path()),
			str(target.get_path()),
			vision_hit_path,
			str(vision_hit_position)
		]
	)

	# Print the configured blockers so a missed ray can be distinguished from a missing/disabled shape.
	for interactable in get_tree().get_nodes_in_group("Interactable"):
		var blocker := interactable.get_node_or_null("VisionBlocker") as Area3D
		if blocker == null:
			continue

		var shape_node := blocker.get_node_or_null("CollisionShape3D") as CollisionShape3D
		var shape_description := "<missing>"
		var shape_disabled := true
		if shape_node != null:
			shape_disabled = shape_node.disabled
			if shape_node.shape is BoxShape3D:
				shape_description = str((shape_node.shape as BoxShape3D).size)
			elif shape_node.shape != null:
				shape_description = shape_node.shape.get_class()

		print(
			"[GUARD VISION BLOCKER] node=%s layer=%d monitoring=%s monitorable=%s global_transform=%s shape=%s shape_disabled=%s" % [
				str(blocker.get_path()),
				blocker.collision_layer,
				str(blocker.monitoring),
				str(blocker.monitorable),
				str(blocker.global_transform),
				shape_description,
				str(shape_disabled)
			]
		)


func _get_guard_replay_path(is_waiting_positions: bool) -> String:
	var mission_name := str(control.burglary_target_name)
	var replay_path := PlanStorageScript.get_replay_file_path(
		Global.current_plan_id,
		mission_name,
		String(filepath_addon),
		is_waiting_positions,
		true
	)
	if not FileAccess.file_exists(replay_path):
		replay_path = PlanStorageScript.get_replay_file_path(
			"",
			mission_name,
			String(filepath_addon),
			is_waiting_positions,
			true
		)
	return replay_path


func load_replay():
		
	if(get_node("/root/Control").play || Global.load_replay ||  (is_guard && !record_guard)):
		var f:FileAccess
		if(!is_guard):
			f = FileAccess.open(
				PlanStorageScript.get_replay_file_path(
					Global.current_plan_id,
					str(control.burglary_target_name),
					String(filepath_addon),
					false,
					false
				),
				FileAccess.READ
			)
		else:
			f = FileAccess.open(_get_guard_replay_path(false), FileAccess.READ)
		if(f != null):
			while !f.eof_reached():
				var line = f.get_line()
				if(line == ""):
					continue
				parts.clear()
				parts = line.split(("|"))
				var temp:Array
				temp.append(int(parts[0]))
				if(parts[2] == "move" || parts[2] == "movethroughwindow" || parts[2] == "moveinsidecar"):
					var vec = string_to_vector3(parts[1])
					temp.append(vec)
				else:
					temp.append(StringName(parts[1]))
				if(parts.size() == 3):
					temp.append(parts[2])	
				if(parts.size() >= 4):
					temp.append(parts[2])	
					if(parts[2] == "move" || parts[2] == "movethroughwindow" || parts[2] == "moveinsidecar" || parts[2] == "use" ||parts[2] == "open" || parts[2] == "wait"):
						temp.append(parts[3])
					else:
						temp.append(int(parts[3]))
				if(parts.size() == 5):
					if(parts[4] == "true"):
						temp.append(true)
					elif(parts[4] == "false"):
						temp.append(false)
					else:
						temp.append(parts[4])	
				replay.append(temp.duplicate())
			f.close()
		
		if(replay.size() > 0):		
			currentid =replay.size()
			#TODO this is not very inefficient, but also not really bad
			for i in range(replay.size()-1):
				if(replay[i][0] != -1):
					max_ticks = replay[i][0]
				else:
					max_ticks +=1
		
		last_ticks = max_ticks			
					
		var g:FileAccess
		if(!is_guard):
			g = FileAccess.open(
				PlanStorageScript.get_replay_file_path(
					Global.current_plan_id,
					str(control.burglary_target_name),
					String(filepath_addon),
					true,
					false
				),
				FileAccess.READ
			)
		else:
			g = FileAccess.open(_get_guard_replay_path(true), FileAccess.READ)
		if(g != null):
			while !g.eof_reached():
				var line = g.get_line()
				if(line == ""):
					continue
				parts.clear()
				parts = line.split(("|"))
				var temp:Array
				temp.append(int(parts[0]))
				temp.append(parts[1])
				temp.append(float(parts[2]))
				waiting_positions.append(temp.duplicate())
			g.close()
			
			#if(replay.size() > 0):
				#next_time = int(replay[current_array_position+1][0])
				#next_action =  replay[current_array_position][1]
		
func save_replay():
	
	if(!Global.execute_plan && (!is_guard || record_guard)):
		PlanStorageScript.ensure_replay_directory(Global.current_plan_id)
		var f:FileAccess
		if(!is_guard):
			f = FileAccess.open(
				PlanStorageScript.get_replay_file_path(
					Global.current_plan_id,
					str(control.burglary_target_name),
					String(filepath_addon),
					false,
					false
				),
				FileAccess.WRITE
			)
		else:
			f = FileAccess.open(
				PlanStorageScript.get_replay_file_path(
					Global.current_plan_id,
					str(control.burglary_target_name),
					String(filepath_addon),
					false,
					true
				),
				FileAccess.WRITE
			)
		
		#for e in replay:
		#	f.store_line("%d %s" % [e.tick, e.action])
		for l in replay:
			if(l.size() == 5):
				f.store_line(str(l[0]) + "|" + str(l[1])+"|" + str(l[2])+"|" + str(l[3])+"|" + str(l[4]))
			elif(l.size() == 4):
				f.store_line(str(l[0]) + "|" + str(l[1])+"|" + str(l[2])+"|" + str(l[3]))
			elif(l.size() == 3):
				f.store_line(str(l[0]) + "|" + str(l[1])+ "|" + str(l[2]))
			else:
				f.store_line(str(l[0]) + "|" + str(l[1]))
		f.close()
		var g:FileAccess
		if(!is_guard):
			g = FileAccess.open(
				PlanStorageScript.get_replay_file_path(
					Global.current_plan_id,
					str(control.burglary_target_name),
					String(filepath_addon),
					true,
					false
				),
				FileAccess.WRITE
			)
		else:
			g = FileAccess.open(
				PlanStorageScript.get_replay_file_path(
					Global.current_plan_id,
					str(control.burglary_target_name),
					String(filepath_addon),
					true,
					true
				),
				FileAccess.WRITE
			)
		for l in waiting_positions:
			g.store_line(str(l[0]) + "|" + str(l[1])+"|" + str(l[2]))
		g.close()
			
	#if(int(filepath_addon) == get_node("/root/Control").number_of_burglars):

func _on_area_3d_area_entered(area: Area3D) -> void:
	_on_body_or_area_entered(area)
	
func _on_area_3d_area_exited(area: Area3D) -> void:
	_on_body_or_area_exited(area)


func _on_area_3d_body_entered(body: Node3D) -> void:
	_on_body_or_area_entered(body)

func _on_area_3d_body_exited(body: Node3D) -> void:
	_on_body_or_area_exited(body)

func _on_body_or_area_entered(body_area):
	#if(!get_node("/root/Control").backwards):
		
		if(objects_in_sight_of_guard.find(body_area.get_parent())== -1 && (body_area.get_parent().is_in_group("Interactable")|| body_area.get_parent().is_in_group("Actor"))): #|| body_area.get_parent().is_in_group("Actor"))):
			objects_in_sight_of_guard.append(body_area.get_parent())

		
		if(body_area.get_parent().is_in_group("Actor")):
			if(!body_area.get_parent().is_guard):
				var space_state = get_world_3d().direct_space_state
							
				var sight_ray_start: Vector3 = $Robot/Area3D2/CollisionShape3D.global_position
				var sight_ray_end: Vector3 = body_area.global_position
				var query = PhysicsRayQueryParameters3D.create(sight_ray_start, sight_ray_end)
				query.collision_mask = guard_sight_check_collision_mask | 8
				query.collide_with_areas = true
				query.exclude = [burglar_area, sight_cone_area]
				
				var result = space_state.intersect_ray(query)#actor.ray.get_collider()	
				if(result):
					if(control.debug_mode):
							draw_ray_to_caught_burglar(result.position)		
					if(result.collider.get_parent().is_in_group("Actor")):
						if(control.debug_mode):
							_log_guard_sight_ray("area_entered", body_area.get_parent(), result, sight_ray_start, sight_ray_end)
						#get_parent().print_caught_message(body_area.get_parent().name,str(get_node("/root/Control").ticks),unique_name)
						control.print_caught_message(body_area.get_parent().unique_name + " caught at " +str(get_node("/root/Control").ticks) + " by " + unique_name)
				
		if(body_area.get_parent().is_in_group("Interactable")):
			var space_state = get_world_3d().direct_space_state
						
			var query = PhysicsRayQueryParameters3D.create($Robot/Area3D2/CollisionShape3D.global_position,body_area.get_parent().global_position)
			query.collision_mask = guard_sight_check_collision_mask | 8
			query.collide_with_areas = true
			query.exclude = [burglar_area, sight_cone_area]

			var result = space_state.intersect_ray(query)#actor.ray.get_collider()	
			if(result):	
				if(control.debug_mode):
					draw_ray_to_caught_burglar(result.position)
				if(result.collider.get_parent().is_in_group("Interactable")):
					if(result.collider.get_parent().object_type == 0 || result.collider.get_parent().object_type == 1  || result.collider.get_parent().object_type == 3):
						if(result.collider.get_parent().anim_player.current_animation_position != 0.0 && result.collider.get_parent().was_opened_by_burglar):
							get_parent().print_caught_message("opened object was found at " +str(get_node("/root/Control").ticks) + " by " + unique_name)
					elif(result.collider.get_parent().object_type == 11):
							control.print_caught_message("suspicious item was found at " +str(get_node("/root/Control").ticks) + " by " + unique_name)
func _on_body_or_area_exited(body_area):
	#if(!get_node("/root/Control").backwards):
	var index = objects_in_sight_of_guard.find(body_area.get_parent())
	if(index != -1):
		objects_in_sight_of_guard.remove_at(index)

func draw_ray_to_caught_burglar(target: Vector3):
	var path: PackedVector3Array
	path.append($Robot/Area3D2/CollisionShape3D.global_position)
	path.append(target)
	_nav_path_line.draw_path(path)
