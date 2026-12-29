extends "res://assets/scripts/character.gd"

var finalize_guard_replay = false
# Suffix used by older plan files, where guard replay IDs shared the burglar index range.
var legacy_plan_filepath_addon := ""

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
								
					var query = PhysicsRayQueryParameters3D.create($Robot/Area3D2/CollisionShape3D.global_position,object.burglar_area.global_position)
					#query.collision_mask = guard_sight_check_collision_mask
					query.collide_with_areas = true
					query.exclude = [burglar_area, sight_cone_area]
					
					var result = space_state.intersect_ray(query)#actor.ray.get_collider()
					
					if(result):
						if(control.debug_mode):
							draw_ray_to_caught_burglar(result.position)
						if(result.collider.get_parent().is_in_group("Actor")):
							control.print_caught_message(object.unique_name + " caught at " + get_node("/root/Control/GUI/TimerLabel").get_time_as_string() +  " ("+str(get_node("/root/Control").ticks)+" ticks)" + " by " + unique_name)
							print("burglar position: " + str(result.collider.get_parent().global_position)+ ",id: " + str(result.collider.get_parent().id) + ", own position: " + str(global_position) + ", id: " + str(id))
							objects_in_sight_of_guard.remove_at(objects_in_sight_of_guard.find(object))
					
			if(object.is_in_group("Interactable")):
				
				var space_state = get_world_3d().direct_space_state
							
				var query = PhysicsRayQueryParameters3D.create($Robot/Area3D2/CollisionShape3D.global_position,object.global_position)
				#query.collision_mask = guard_sight_check_collision_mask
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

func _get_guard_replay_path(is_waiting_positions: bool) -> String:
	var mission_name := str(control.burglary_target_name)
	var replay_path := PlanStorageScript.get_replay_file_path(
		Global.current_plan_id,
		mission_name,
		String(filepath_addon),
		is_waiting_positions,
		true
	)
	if not Global.current_plan_id.is_empty() and not FileAccess.file_exists(replay_path):
		if not legacy_plan_filepath_addon.is_empty():
			var legacy_plan_path := PlanStorageScript.get_replay_file_path(
				Global.current_plan_id,
				mission_name,
				legacy_plan_filepath_addon,
				is_waiting_positions,
				false
			)
			if FileAccess.file_exists(legacy_plan_path):
				return legacy_plan_path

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
							
				var query = PhysicsRayQueryParameters3D.create($Robot/Area3D2/CollisionShape3D.global_position,body_area.global_position)
				#query.collision_mask = guard_sight_check_collision_mask
				query.collide_with_areas = true
				query.exclude = [burglar_area, sight_cone_area]
				
				var result = space_state.intersect_ray(query)#actor.ray.get_collider()	
				if(result):
					if(control.debug_mode):
							draw_ray_to_caught_burglar(result.position)		
					if(result.collider.get_parent().is_in_group("Actor")):
						#get_parent().print_caught_message(body_area.get_parent().name,str(get_node("/root/Control").ticks),unique_name)
						control.print_caught_message(body_area.get_parent().unique_name + " caught at " +str(get_node("/root/Control").ticks) + " by " + unique_name)
				
		if(body_area.get_parent().is_in_group("Interactable")):
			var space_state = get_world_3d().direct_space_state
						
			var query = PhysicsRayQueryParameters3D.create($Robot/Area3D2/CollisionShape3D.global_position,body_area.get_parent().global_position)
			#query.collision_mask = guard_sight_check_collision_mask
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
