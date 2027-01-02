extends Marker3D


const Line3D = preload("res://assets/scripts/line3d.gd")
const PlanStorageScript = preload("res://assets/scripts/plan_storage.gd")

##Which interaction was selected while interacting with an object (For guards "Inspect" means "is the object physically damaged?", "Look at" means "is the lock unlocked?")
@export_enum("Talk", "Interact", "Inspect", "none", "Look at", "Break") var selected_interaction

const number_of_idle_animations = 4
 
@export var idle_anim = ""
@onready var control = get_node("/root/Control")
const ANIMATIONS := {
	"move": {"start": 4, "end": 19, "loop": true, "loop_start": 4, "loop_end": 19},
	"takestart": {"start": 170, "end": 175, "loop": false},
	"takeend": {"start": 170, "end": 175, "loop": false},
	"droplootstart": {"start": 170, "end": 175, "loop": false},
	"open": {"start": 178, "end": 185, "loop": false},
	"use": {"start": 178, "end": 185, "loop": false},
	"inspect": {"start": 664, "end": 701, "loop": true, "loop_start": 664, "loop_end": 701},
	"look at": {"start": 349, "end": 408, "loop": true, "loop_start": 349, "loop_end": 408},
	"idle1": {"start": 349, "end": 408, "loop": true, "loop_start": 349, "loop_end": 408},
	"idle2": {"start": 664, "end": 701, "loop": true, "loop_start": 664, "loop_end": 701},
	"idle3": {"start": 1258, "end": 1271, "loop": true, "loop_start": 1258, "loop_end": 1271},
	"idle4": {"start": 1284, "end": 1308, "loop": true, "loop_start": 1284, "loop_end": 1308},
	"movethroughwindow": {"start": 948, "end": 974, "loop": false},
	"breakhigh": {"start": 1357, "end": 1370, "loop": true, "loop_start": 1361, "loop_end": 1368},
	"break": {"start": 1374, "end": 1383, "loop": true, "loop_start": 1374, "loop_end": 1380}
}
var move_step_sfx_threshold:= 4.0

var character_speed := 1.0
var max_capacity = 40.0
var current_carrying_weight = 0.0
@export var show_path := true
@export var is_guard = false
var filepath_addon = ""
var replay:Array = []
var parts:Array = []
var _door_crossing_replay_checks:Array = []

var previous_animation_clip := ""
var current_animation_clip := ""
var current_animation_clip_length = 0.0
var id = 0
var currentid = 0
@export var starting_floor = 0
@onready var current_floor = starting_floor
#is actor inside a building?
@export var starts_inside = false
var inside = false

##Locks, safes and alarms skills
var skills:Array[int] = [0,0,0]

@onready var _nav_agent := $NavigationAgent3D as NavigationAgent3D

var _nav_path_line : Line3D

@onready var progress_bar = $ProgressBar
@onready var text_bubble = $TextBubble
@onready var burglar_area = $Area3D

var object_that_is_being_interacted_with:Node3D = null

var finished_working := false

var is_opening := false

var is_waiting := false
var wait_from_to_ticks:Array[Array]

var is_zoomed_onto_object = false
var is_inspecting = false

@onready var ray = $Robot/RayCast3D
#var area:Node3D

var camera_position_before_zoom_onto_object:Vector3
var camera_rotation_before_zoom_onto_object:Vector3

var previous_animation_position = 0.0
var previous_animation_dir = 1.0
var previous_animation_speed = 1.0
var animation_name = ""

var is_exiting_animation_loop := false
var pending_animation_request := ""
var pending_animation_clip := ""
var pending_animation_save_direction := true
var animation_exit_direction := 0
var has_played_open_interaction_animation := false
var open_interaction_animation_direction := 0

#is there a door so the move commands should be pushed forward?
var change_ticks = false

var pickup_time = 12

var max_ticks = 0

var objects_in_sight_of_guard:Array

var unique_name = ""

#how well the guard can hear
@export var hearing = 0.0
## -1 uses CharacterData.hearing; non-negative values override it for this scene instance.
@export var hearing_override := -1.0

#positions where burglar waited
var waiting_positions = []
#ids which ticks where changed at the end of an action which have been set to a certain time point
var changed_replay_ids = []

var last_ticks = 0

var check_last_ticks = false

var last_ticks_index = -1

var text_bubble_reset_at_ticks = 0
var text_bubble_show_ticks_amount = 30

@onready var mesh_root = $Robot
var mesh_root_bone: Node3D
@export var character_model:PackedScene
## Wenn gesetzt, überschreibt die Resource die Charakterwerte dieses Knotens
@export var data: CharacterData
var anim_player:AnimationPlayer

@onready var start_pos = mesh_root.global_position

@export_flags_3d_physics var guard_sight_check_collision_mask

@onready var desired_global_position = start_pos

var idle_anim_rng = RandomNumberGenerator.new()

func _ready():
	# Nur echte Item-Nodes zählen. Die erste Version ging starr davon aus,
	# dass jedes Kind außer dem Hintergrund ein Werkzeug mit weight ist.
	var bag_camera := get_node_or_null("Bag/SubViewport/Camera")
	if bag_camera != null:
		for item in bag_camera.get_children():
			if item.is_in_group("Item"):
				var item_weight = item.get("weight")
				if item_weight != null:
					current_carrying_weight += float(item_weight)

	idle_anim_rng.randomize()

	var model: Node3D = null
	if character_model != null:
		var model_instance := character_model.instantiate()
		if model_instance == null:
			push_error("Das Charaktermodell von %s konnte nicht instanziiert werden." % name)
		elif model_instance is Node3D:
			model = model_instance
			mesh_root.add_child(model)
			model.scale = Vector3(10.0, 10.0, 10.0)
			model.global_position.y -= 0.3
			model.rotation.y = deg_to_rad(90.0)

			if model.get_child_count() > 1 and model.get_child(1) is AnimationPlayer:
				anim_player = model.get_child(1) as AnimationPlayer
			else:
				anim_player = model.find_child("AnimationPlayer", true, false) as AnimationPlayer

			if anim_player != null:
				if anim_player.has_animation("Take 001"):
					animation_name = "Take 001"
					anim_player.current_animation = animation_name
					anim_player.set_auto_capture(false)
					# Animationen werden wie bisher im Physikschritt aktualisiert.
					anim_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
					anim_player.advance(1.5)
					anim_player.pause()

			mesh_root_bone = model.find_child("joint1", true, true) as Node3D
		else:
			model_instance.free()
			push_error("Das Charaktermodell von %s hat keinen Node3D-Root." % name)

	if model != null:
		if starting_floor != get_node("/root/Control/Burglar1").starting_floor:
			for c in GlobalFunctions.get_all_children(model):
				if c is MeshInstance3D and c.name != "Plane":
					for i in range(c.get_surface_override_material_count()):
						var mesh_material = c.get_active_material(i).duplicate()
						c.set_surface_override_material(i, mesh_material)
						mesh_material.transparency = 1
						mesh_material.albedo_color.a = 0

		for c in GlobalFunctions.get_all_children(model):
			if c is MeshInstance3D:
				var count = c.get_surface_override_material_count()
				for i in range(count):
					var mesh_material = c.get_active_material(i).duplicate()
					c.set_surface_override_material(i, mesh_material)

	$TextBubble.visible = false
	if(starts_inside):
		inside = true
	#last_ticks.append(0)
	#if(is_guard):
		#area = $Area3D
	#else:
		#area = $Area3D
	character_speed /= 10.0
	_nav_path_line = Line3D.new()
	add_child(_nav_path_line)
	_nav_path_line.set_as_top_level(true)
	_nav_path_line.global_position = Vector3.ZERO
	_nav_path_line.global_rotation = Vector3.ZERO
	progress_bar.visible = false
	
	#for actor in get_tree().get_nodes_in_group("Actor"):
		#ray.add_exception(actor.area)

func _apply_data() -> void:
	unique_name = data.display_name
	character_model = data.model
	skills = data.skills.duplicate()
	character_speed = data.speed
	max_capacity = data.max_capacity
	idle_anim = data.idle_anim
	hearing = data.hearing
	if hearing_override >= 0.0:
		hearing = hearing_override

func _physics_process(_delta):
	
	if(control.ticks == text_bubble_reset_at_ticks || control.ticks == text_bubble_reset_at_ticks -text_bubble_show_ticks_amount -1):
		text_bubble.visible = false
	
	if is_instance_valid(mesh_root_bone):
		burglar_area.global_position = mesh_root_bone.global_position
	else:
		# Bei einem Modell ohne joint1 bleibt die Klickfläche am Charakterroot.
		burglar_area.global_position = mesh_root.global_position
	
	if current_animation_clip == "":
		return

	var playback_direction: int = -1 if control.backwards else 1
	if is_exiting_animation_loop and animation_exit_direction != playback_direction:
		_clear_pending_animation_transition()

	var clip: Dictionary = ANIMATIONS[current_animation_clip]
	
	var clip_end: float = float(clip.end)
	var clip_start: float = float(clip.start)
	var is_idle_animation: bool = current_animation_clip.begins_with("idle")
	
	# During normal playback, stay inside the loop section. When the requested
	# action changes, let the current animation finish at its outer clip boundary.
	if clip.loop and not is_idle_animation and not is_exiting_animation_loop:
		clip_end = float(clip.loop_end)
		clip_start = float(clip.loop_start)
	
	var animation_position_frames: float = anim_player.current_animation_position * control.FPS
	var reached_clip_boundary: bool = (
		animation_position_frames >= clip_end and not control.backwards
	) or (
		animation_position_frames <= clip_start and control.backwards
	)
	
	if reached_clip_boundary:
		if is_idle_animation:
			_play_random_idle_animation(control.backwards)
		elif clip.loop and is_exiting_animation_loop:
			var next_animation: String = pending_animation_clip
			var next_save_direction: bool = pending_animation_save_direction
			_clear_pending_animation_transition()
			if ANIMATIONS.has(next_animation):
				var next_clip: Dictionary = ANIMATIONS[next_animation]
				_start_animation_clip(next_animation, next_clip, control.backwards, next_save_direction)
			else:
				anim_player.pause()
				current_animation_clip = ""
		elif clip.loop:
			if not control.backwards:
				anim_player.seek(clip_start / control.FPS, true)
			else:
				anim_player.seek(clip_end / control.FPS, true)
		else:
			anim_player.pause()
			current_animation_clip = ""
			_clear_pending_animation_transition()
	
	if(progress_bar.visible):
		progress_bar.global_position = get_viewport().get_camera_3d().unproject_position(global_transform.origin)
	#$TextBubble/TextBubbleBackground.global_position = get_viewport().get_camera_3d().unproject_position(global_transform.origin)
		progress_bar.global_position += Vector2(-200,-125)
	#$TextBubble/TextBubbleBackground.global_position += Vector2(-125,-250)
	
	if(text_bubble.visible):
		text_bubble.global_position = get_viewport().get_camera_3d().unproject_position(global_transform.origin)
		text_bubble.global_position += Vector2(-75,-100)
	
	if _nav_agent.is_navigation_finished():
		return
	#var next_position := _nav_agent.get_next_path_position()

func _process(_delta):

	pass#global_position= lerp(global_position, desired_global_position, global_position.distance_to(desired_global_position)*60 * delta)	
	
func set_target_position(target_position: Vector3, record: bool):
	
	#if(control.ticks == 0 && last_ticks.is_empty()):
		#last_ticks.append(0)
		#last_ticks_index += 1
	
	#_nav_agent.set_target_position(target_position)
	is_waiting = false
	# A new movement command cancels a door crossing that ended in failure
	# (or an opening attempt that the player chooses to interrupt). Keep the
	# burglar's current position as the new route's starting replay point and
	# discard the old path that would have continued through the closed door.
	if record and not replay.is_empty() and id >= 0 and id < replay.size():
		var current_entry: Array = replay[id]
		if current_entry.size() > 2 and current_entry[2] == "doorcheck":
			replay.resize(id + 1)
			replay[id] = [control.ticks, mesh_root.global_position, "move", true]
			object_that_is_being_interacted_with = null
	# A new recorded command replaces the pending replay wait. Close an
	# indefinite wait left by a blocked door/window before adding the new path.
	if record and not wait_from_to_ticks.is_empty():
		var last_wait_index: int = wait_from_to_ticks.size() - 1
		if (
			wait_from_to_ticks[last_wait_index].size() > 1
			and wait_from_to_ticks[last_wait_index][1] == INT32_MAX
		):
			wait_from_to_ticks[last_wait_index][1] = control.ticks
	$TextBubble.visible = false
	
	control.was_backwards = false
	control.was_forwards = false
	control.play = false
	# Get a full navigation path with the NavigationServer API.
	if true:
		var start_position = mesh_root.global_position
		var optimize := true
		var navigation_map := get_world_3d().get_navigation_map()
		var path := NavigationServer3D.map_get_path(
				navigation_map,
				start_position,
				target_position,
				optimize)

		# Keep every detected door crossing centered in the recorded route.
		_door_crossing_replay_checks.clear()
		path = _center_door_crossings(path)

		if(record):		
			
			var vec = mesh_root.global_position
			
			var ticks_plus_one = false
			var ticks_plus_one_overwrite = false
			
			if(!replay.is_empty()):
				if(replay[id][0] != -1 && replay[id][0] > control.ticks):
					replay.remove_at(id)
					ticks_plus_one_overwrite = true
					
			
			if(true):#id != replay.size() -1 && id != 0):
				
				if(!replay.is_empty() && id != replay.size() - 1):
					if(typeof(replay[id][1]) == TYPE_VECTOR3):
						replay[id][0] = control.ticks
						changed_replay_ids.append(id)
				#REMINDER I readded +1, this fixes an issue, does it cause other issues though?
				var diff:int
				#if(control.was_backwards && !(control.ticks != 0 && id != 0)):
					#diff = replay.size() - id + 1
				#else:
				if((control.ticks != 0 && id != 0) || id != replay.size() - 1):
					diff = replay.size() - id
				else:
					diff = replay.size() - id + 1
				
				var range_start = replay.size() - 1		
				#if(!wait_from_to_ticks.is_empty()):
					#range_start = id - wait_from_to_ticks[wait_from_to_ticks.size()-1][0]
				
				for i in range(range_start, replay.size() -diff,-1):
					replay.erase(replay.back())
					if(!ticks_plus_one_overwrite):
						ticks_plus_one = true
					pass
				#if(currentid == replay.size()):
					#currentid-= diff -1
				#parts.clear()
				#parts.append(control.ticks)
				#parts.append(mesh_root.global_position)
				#replay.append(parts.duplicate())
				#
				#if(id > 0):
					#id-=1
				pass
				
				if(!wait_from_to_ticks.is_empty() and wait_from_to_ticks[wait_from_to_ticks.size()-1][1] == INT32_MAX):
					for i in range(id, id -(control.ticks - wait_from_to_ticks[wait_from_to_ticks.size()-1][0]),-1):
						replay[i][1] = mesh_root.global_position
						replay[i][2] = "idle"
				
			currentid = id

		#start with ticks and increment with each position
			var ticks_at_position:int
			#if(replay.size() > 0):
				##control.ticks = replay[id-1][0]+1
				#ticks_at_position = r +1
			#else:
			if(replay.size() > 0):
				#REMINDER this is pretty hacky, I am not sure why, but in some situations I gotta add 1 to the ticks and in others not, for example when working the check for the ticks is before the ticks are added, therefore I need to make the ticks one lower, maybe I should put the ticks addition before the check
				if(replay[replay.size()-1][0] == control.ticks || ticks_plus_one): #&& control.highlighted_object == null):
					ticks_at_position = control.ticks + 1
				elif(replay[replay.size()-1][0] != -1):
					ticks_at_position = control.ticks + 1
				else:
					ticks_at_position = control.ticks + 1
			else:
				ticks_at_position = control.ticks
			#if(control.ticks != 0 && id != 0):
				#ticks_at_position += 1p
			
			
			var i = -1
			
			var space_state = get_world_3d().direct_space_state
			#I commented all of this loop out, maybe I want to reactive it later if it's actually needed or I might improve it
			for v in path:
				i+= 1
				var dir = 1
				if(i != path.size()-1):
					var current = path[i]
					var next = path[i+1]
					var query = PhysicsRayQueryParameters3D.create(current,next)
					query.collide_with_areas = true
					query.exclude = [burglar_area]
					#query.set_collide_with_bodies(false)
					
					var result = space_state.intersect_ray(query)
					
					#if(result):
						#if(result.collider.get_parent().get_parent().is_in_group("Interactable")):
							#if(result.collider.get_parent().get_parent().object_type == 0):
								#if(i == 0):
									##REMINDER this whole code might be obsolete
									#break
							#if(result.collider.get_parent().get_parent().is_breakable && result.collider.get_parent().get_parent() == control.highlighted_object):
								#
								#var distance_x = abs(path[i+1].x - path[i].x)
								#var distance_z = abs(path[i+1].z - path[i].z)
								#
								#var current_path_y =path[i].y
								#var next_path_y = path[i+1].y
								#
								#
								#if(distance_x >= distance_z):
								##if(result.collider.isdoor()):
									#
									#if(path[i+1].x >= path[i].x):
										#dir = -1
								#else:
									#if(path[i+1].z <= path[i].z):
										#dir = -1
										#
								#
								#if(result.collider.get_parent().get_parent().flip_axis):
									#dir *= -1
								#path[i] = result.collider.global_position + (result.collider.global_transform.basis.z*dir)
								#path[i+1] = result.collider.global_position + (result.collider.global_transform.basis.z*dir)
								#
								#
									#
								#path[i].y = current_path_y
								#path[i+1].y = current_path_y
								#
								#if(i+1 != path.size()-1):
									#for k in range (i+1,path.size()-1,1):
										#path.remove_at(path.size()-1)
								#
								##TODO this only works for 1 door being walked through currently, need to change to work with more doors
				##if(control.highlighted_object != null && i < path.size()-1):
					##var path_y = path[i+1].y
					##if(control.highlighted_object.flip_axis):
						##dir *= -1
					##path[i+1] = control.highlighted_object.global_position + (control.highlighted_object.global_transform.basis.z*dir)
					##path[i+1].y = path_y
			
			i = -1
			
			#FIXME this is not working correctly currently, I can comment it out to restore some stuff that worked better before
			#for v in path:
				#if(v == path[path.size()-1]):
					#
					#var vv = path[path.size()-2]
					#var previous:Vector3
					#var current:Vector3
					#
					#while (vv != v):
						#previous = vv
						#vv = vv.move_toward(v, character_speed)
						#current = vv
						#
					##path = NavigationServer3D.map_get_path(navigation_map,previous-50*(current - previous),
						##current+ 50*(current - previous),
						##optimize)	
					#
					#if(control.highlighted_object != null && v == path[path.size()-1]):
					#
						#var query = PhysicsRayQueryParameters3D.create(previous -50*(current - previous),current+ 50*(current - previous))
						#query.collide_with_areas = true
						#query.exclude = [burglar_area]
						#query.set_collide_with_bodies(false)
						#
						#var result = space_state.intersect_ray(query)
						#if(result):
							#if(result.collider.control.is_in_group("Interactable")):
								#if(result.collider.control.is_breakable):
									#
									#var distance_x = abs(current.x - previous.x)
									#var distance_z = abs(current.z - previous.z)
									#
									#var previous_path_y =previous.y
									#var current_y = current.y
									#
									#var dir = 1
									#if(distance_x >= distance_z):
									##if(result.collider.isdoor()):
										#
										#if(current.x >= previous.x):
											#dir = -1
										#current = result.collider.global_position + (result.collider.global_transform.basis.z*dir *2)
									#else:
										#if(current.z <= previous.z):
											#dir = -1
										#current = result.collider.global_position + (result.collider.global_transform.basis.z*dir *2)
											#
									#
									#previous.y = previous_path_y
									#current.y = previous_path_y
									#
									#path[path.size()-1] = current
									##vec = current
											#
			
			var comparision_position = Vector3.INF
			if(control.highlighted_object != null):
				comparision_position = control.highlighted_object.global_position
				comparision_position.y = mesh_root.global_position.y
				
			#if(!is_zoomed_onto_object):
			var depositing_item_in_car :bool = (
				control.highlighted_object != null
				and control.highlighted_object.object_type == 6
				and control.selected_tool != null
			)
			if(
				(mesh_root.global_position.distance_squared_to(comparision_position) > 2 or depositing_item_in_car)
				and !is_zoomed_onto_object
			):
			
				var first_vec = true
				for v in path:
					
					i+= 1
				
					
					var last_vec = false
					while(!last_vec):
										#TODO this only works for 1 door being walked through currently, need to change to work with more doors
										#break
							#parts.clear()
							#parts.append(ticks_at_position)
							#path[path.size()-1] = control.highlighted_object.global_position + control.highlighted_object.global_transform.basis.z*2
							#parts.append(path[path.size()-1])
							#parts.append("move")
							#replay.append(parts.duplicate())
							#ticks_at_position+= 1
							#
							#break
						
						var previous_vec :Vector3 = vec
						var is_door_path_point := _is_door_path_point(v)
						if((v-vec).length() < character_speed and !is_door_path_point):
							# Keep the existing smoothing for normal navigation points.
							if(i != path.size()-1):
								vec = vec.move_toward(path[i+1], character_speed)
							else:
								vec = v
							last_vec = true
						elif((v-vec).length() < character_speed):
							# Door entry, center and exit points must be recorded explicitly.
							vec = v
							last_vec = true
						else:
							vec = vec.move_toward(v, character_speed)
					
						parts.clear()
						if(first_vec): #|| (v == path[path.size()-1] && last_vec)):
							parts.append(ticks_at_position)
							first_vec = false
						else:	
							parts.append(-1)
							
						parts.append(vec)
						parts.append("move")
						parts.append(true)
						replay.append(parts.duplicate())
						ticks_at_position+= 1

						var door_path := _get_door_crossing_replay_path(previous_vec, vec)
						if not door_path.is_empty():
							parts.clear()
							parts.append(-1)
							parts.append(door_path)
							parts.append("doorcheck")
							parts.append(false)
							replay.append(parts.duplicate())
							ticks_at_position+= 1
						
						
				
					
					#TODO I disabled all this, maybe I want to activate it again later		
					#if(i != path.size()-1):
						#var current = path[i]
						#var next = path[i+1]
						#var query = PhysicsRayQueryParameters3D.create(current,next)
						#query.collide_with_areas = true
						#query.exclude = [burglar_area]
						#qupaery.set_collide_with_bodies(false)
						#
						#var result = space_state.intersect_ray(query)
						#if(result):
							#if(result.collider.control.is_in_group("Interactable")):
								#if(result.collider.control.is_breakable && result.collider.control.damage == object_durability):
									##if(result.collider.control.anim_player.current_animation_position != result.collider.control.current_animation_clip_length):
									##at ticks for door opening animation
									#
									#
									##for actor in get_tree().get_nodes_in_group("Actor"):
										##pass
										#
									#for actor in get_tree().get_nodes_in_group("Actor"):
										#if(actor != burglar_area):
											#pass
												#
									#for j in range(result.collider.control.opening_time):
										#parts.clear()
										#parts.append(ticks_at_position)
										#parts.append(result.collider.control.name)	
										#parts.append("open")
										#replay.append(parts.duplicate())
										#ticks_at_position+= 1
										#
								#else:
									#parts.clear()
									#parts.append(ticks_at_position)
									#parts.append(result.collider.control.name)	
									#parts.append("open")
									#replay.append(parts.duplicate())
									#ticks_at_position+= 1
									#
									#break
								#
			
	
			if(control.highlighted_object != null):
				if(selected_interaction == 1):		
					#if is car
					if(control.highlighted_object.object_type == 6):
						if control.selected_tool != null:
							# Carrying an item changes the car interaction from entering
							# the vehicle to placing that item in its cargo storage.
							var drop_position :Vector3= (
								path[path.size() - 1]
								if not path.is_empty()
								else mesh_root.global_position
							)
							for j in range(pickup_time):
								parts.clear()
								parts.append(-1)
								parts.append(drop_position)
								if j < pickup_time - 1:
									parts.append("droplootstart")
								else:
									parts.append("droplootend")
								parts.append(true)
								parts.append(control.selected_tool.replay_id)
								parts.append(str(control.highlighted_object.get_path()))
								replay.append(parts.duplicate())
								ticks_at_position += 1
						else:
							parts.clear()
							parts.append(-1)
							parts.append(control.highlighted_object.global_position)
							parts.append("moveinsidecar")
							parts.append(str(control.highlighted_object.get_path()))
							replay.append(parts.duplicate())
							ticks_at_position += 1
							
					
					#if is loot or tool
					if(control.highlighted_object.object_type == 4 || control.highlighted_object.object_type == 10 || control.highlighted_object.object_type == 11):
						for j in range(pickup_time):
							parts.clear()
							parts.append(-1)
							parts.append(control.highlighted_object.global_position)
							if(j < pickup_time -1):
								parts.append("takestart")
							else:
								parts.append("takeend")
							parts.append(true)
							parts.append(control.highlighted_object.replay_id)
							replay.append(parts.duplicate())
							ticks_at_position+= 1
							
							
					#if is door or container
					if((control.highlighted_object.object_type == 0 || control.highlighted_object.object_type == 3 ) && control.selected_tool == null):#(control.highlighted_object.object_type == 1 && inside)):
						for j in range(control.highlighted_object.opening_time+1):
							parts.clear()
							parts.append(-1)
							parts.append(str(control.highlighted_object.get_path()))	
							#FIXME there is the following issue: I set it to only do the thing for 1 tick, because otherwise it would repeat the animation when the tick speed is high (for some reason), but the issue now is that when playing in reverse the object opening does only get reversed at the starting frame, so at the beginning of the forward animation not of the backward animation
							parts.append("open")
							if(j == 0):
								parts.append("first")
							elif(j == floor(control.highlighted_object.opening_time)-1):
								parts.append("last")
							else:
								parts.append("intermediate")
							#object is not occupied?
							parts.append(true)
							replay.append(parts.duplicate())
							ticks_at_position+= 1
							
							
							
					#if is window and wants to open
					if(control.highlighted_object.object_type == 1 && selected_interaction == 1 && control.selected_tool == null):
						var pos:Vector3
						var y_pos = path[path.size()-1].y
						var start_pos:Vector3
						var end_pos:Vector3
						
						var dir:Vector3= GlobalFunctions.get_interaction_forward(control.highlighted_object)

	
						if(inside):
							dir = -dir

						start_pos = control.highlighted_object.global_position+dir
						end_pos = control.highlighted_object.global_position-dir
						#if(inside):
							#if(is_directed_towards_z):	
								#start_pos = control.highlighted_object.global_position-control.highlighted_object.global_transform.basis.x.normalized()
								#end_pos = control.highlighted_object.global_position+control.highlighted_object.global_transform.basis.x.normalized()
							#else:
								#start_pos = control.highlighted_object.global_position-control.highlighted_object.global_transform.basis.x.normalized()
								#end_pos = control.highlighted_object.global_position+control.highlighted_object.global_transform.basis.x.normalized()
						#else:
							#if(is_directed_towards_z):	
								#start_pos = control.highlighted_object.global_position+control.highlighted_object.global_transform.basis.x.normalized()
								#end_pos = control.highlighted_object.global_position-control.highlighted_object.global_transform.basis.x.normalized()
							#else:
								#start_pos = control.highlighted_object.global_position+control.highlighted_object.global_transform.basis.x.normalized()
								#end_pos = control.highlighted_object.global_position-control.highlighted_object.global_transform.basis.x.normalized()
						start_pos.y = y_pos	
						end_pos.y = y_pos
						var window_replay_start_index := replay.size()
						for t in range(0,1300,20):
							pos =_quadratic_bezier(start_pos,control.highlighted_object.global_position, end_pos,t/1300.0)
							parts.clear()
							parts.append(-1)
							parts.append(pos)
							#REMINDER the idea is to not save the window opening steps, instead let the burglar dynamicaly open window and wait if needed
							parts.append("movethroughwindow")
							parts.append(str(control.highlighted_object.get_path()))
							parts.append(true) # Window reservation / availability.
							parts.append(inside)
							parts.append(true) # This point can be rewound until a wait skips it.
							replay.append(parts.duplicate())
							ticks_at_position+= 1
							
					
					
						if control.has_method("_write_replay_telemetry"):
							control._write_replay_telemetry(
								"window_traversal_recorded",
								self,
								control.highlighted_object,
								{
									"window_sequence_start_index": window_replay_start_index,
									"window_sequence_end_index": replay.size() - 1,
									"window_sequence_point_count": replay.size() - window_replay_start_index,
									"first_position": str(replay[window_replay_start_index][1]),
									"last_position": str(replay[replay.size() - 1][1])
								}
							)

					if(control.highlighted_object.object_type == 2):
						for j in range(control.highlighted_object.opening_time+1):
							parts.clear()			
							parts.append(-1)
							parts.append(str(control.highlighted_object.get_path()))	
							parts.append("use")
							if(j == 1):
								parts.append("first")
							elif(j == control.highlighted_object.opening_time-1):
								parts.append("last")
							else:
								parts.append("intermediate")
							#object is not occupied?
							parts.append(true)
							replay.append(parts.duplicate())
							ticks_at_position+= 1
							
						
								
					elif((control.highlighted_object.object_type == 0 || control.highlighted_object.object_type == 1 || control.highlighted_object.object_type == 3 || control.highlighted_object.object_type == 8 || control.highlighted_object.object_type == 9) && !(control.highlighted_object.object_type == 1 && inside)&& control.selected_tool != null):
						#this whole thing uses floats for time and steps and could be the cause of bugs later on with float precision issues
						#TODO this also causes and issue where the following happens: while the burglar is working on the object another one gets the command to work on it, but only recieves the current damage of the object not the damage in time when he arrives at the object
						var breaking_time = calculate_breaking_time()
						if(breaking_time != 0):
							var step_size:int = floor(float(control.object_durability) / breaking_time)
							var current_progress = 	control.highlighted_object.damage
							while(current_progress < control.object_durability):			
								current_progress += step_size
								if(current_progress > control.object_durability):
									current_progress = control.object_durability
								parts.clear()
								parts.append(-1)
								parts.append(str(control.highlighted_object.get_path()))	
								parts.append("break")
								parts.append(step_size)
								#object is not occupied?
								parts.append(true)
								parts.append(control.selected_tool.replay_id)
								parts.append(false) # This break tick has not applied damage yet.
								parts.append(0) # Actual damage added by this tick, set during playback.
								replay.append(parts.duplicate())
								ticks_at_position+= 1
									
				if(selected_interaction == 2):
					if(!is_guard):
						# Every inspected interactable gets an inspect replay entry.
						# The actual information tooltip is shown by control.gd when
						# that replay entry is executed, not while the plan is created.
						if(control.highlighted_object.object_type != 11):
							for j in range(25):
								parts.clear()
								parts.append(-1)
								parts.append(str(control.highlighted_object.get_path()))
								parts.append("inspect")
								replay.append(parts.duplicate())
								ticks_at_position+= 1
					elif(control.highlighted_object.object_type == 3 || control.highlighted_object.object_type == 4):
						# Keep the existing guard inspection behavior for containers
						# and loot; guards do not receive burglar information tooltips.
						for j in range(25):
							parts.clear()
							parts.append(-1)
							parts.append(str(control.highlighted_object.get_path()))
							parts.append("inspect")
							replay.append(parts.duplicate())
							ticks_at_position+= 1
									
					
				if(selected_interaction == 4):
					for j in range(25):
						parts.clear()
						parts.append(-1)
						parts.append(str(control.highlighted_object.get_path()))	
						parts.append("look at")
						replay.append(parts.duplicate())
						ticks_at_position+= 1
							
						
					
			#for actor in get_tree().get_nodes_in_group("Actor"):
				#if(actor != burglar_area):
					#actor.add_wait_ticks(ticks_at_position)
		#id -=1
		
		if(replay[replay.size()-1][2] == "move" && control.selected_tool && !control.highlighted_object):
			var pos = replay[replay.size()-1][1]
			for i in range(pickup_time):
				parts.clear()
				parts.append(-1)
				parts.append(pos)
				if(i != pickup_time -1):
					parts.append("droplootstart")
				else:
					parts.append("droplootend")	
				parts.append(true)
				parts.append(control.selected_tool.replay_id)
				replay.append(parts.duplicate())
		
		var waiting_positions_to_delete = []
		var changed_replay_ids_to_delete = []
		
		for w in waiting_positions:
			if(w[0] >= control.ticks):
				waiting_positions_to_delete.append(w)
		
		for i in changed_replay_ids:
			if(i > id):
				changed_replay_ids_to_delete.append(i)
		
		for w in waiting_positions_to_delete:
			waiting_positions.erase(w)
			
		for i in changed_replay_ids_to_delete:
			changed_replay_ids.erase(i)

		if record:
			_remove_duplicate_adjacent_window_traversals()

		if(show_path):
			_nav_path_line.draw_path(path)

func _center_door_crossings(
	path: PackedVector3Array,
	ignored_door: Node3D = null
) -> PackedVector3Array:
	if path.size() < 2:
		return path

	var centered_path := PackedVector3Array()
	centered_path.append(path[0])
	var navigation_map := get_world_3d().get_navigation_map()
	var space_state := get_world_3d().direct_space_state

	for segment_index in range(path.size() - 1):
		var segment_end: Vector3 = path[segment_index + 1]
		var cursor: Vector3 = path[segment_index]
		var excluded_rids: Array[RID] = []

		# Other burglars and the door we just exited must not hide another door.
		for actor in get_tree().get_nodes_in_group("Actor"):
			var actor_area := actor.get("burglar_area") as CollisionObject3D
			if actor_area != null:
				excluded_rids.append(actor_area.get_rid())
		if is_instance_valid(ignored_door):
			_exclude_collision_children(ignored_door, excluded_rids)

		# A single straight navigation segment can pass through more than one door.
		for crossing_attempt in range(8):
			var remaining := segment_end - cursor
			if remaining.length_squared() < 0.0001:
				break

			var crossing_hit: Dictionary = _find_door_hit_on_segment(
				cursor,
				segment_end,
				excluded_rids,
				space_state,
				ignored_door
			)
			if crossing_hit.is_empty():
				break

			var door := crossing_hit["door"] as Node3D
			if door == null:
				break

			var hit_fraction: float = float(crossing_hit["fraction"])

			# Exclude every collider belonging to this door for the rest of this segment.
			_exclude_collision_children(door, excluded_rids)

			var interaction_point: Vector3 = door.get("interaction_point")
			var door_forward := door.global_transform.basis * interaction_point
			door_forward.y = 0.0
			if door_forward.length_squared() < 0.0001:
				door_forward = door.global_transform.basis.z
				door_forward.y = 0.0
			if door_forward.length_squared() < 0.0001:
				cursor = cursor.move_toward(segment_end, hit_fraction * remaining.length() + 0.05)
				continue

			var door_normal := door_forward.normalized()
			var start_side := (cursor - door.global_position).dot(door_normal)
			var end_side := (segment_end - door.global_position).dot(door_normal)

			# Only center routes that actually cross the door plane.
			if start_side * end_side >= 0.0:
				cursor = cursor.move_toward(segment_end, hit_fraction * remaining.length() + 0.05)
				continue

			var denominator := remaining.dot(door_normal)
			if absf(denominator) < 0.0001:
				cursor = cursor.move_toward(segment_end, hit_fraction * remaining.length() + 0.05)
				continue

			var crossing_fraction := clampf(
				(door.global_position - cursor).dot(door_normal) / denominator,
				0.0,
				1.0
			)
			var crossing_center := door.global_position
			crossing_center.y = lerpf(cursor.y, segment_end.y, crossing_fraction)

			# Use the horizontal interaction-point direction as the exact offset.
			var interaction_offset: Vector3 = door.global_transform.basis * interaction_point
			interaction_offset.y = 0.0
			if interaction_offset.length_squared() < 0.0001:
				interaction_offset = door.global_transform.basis.z
				interaction_offset.y = 0.0
			if interaction_offset.length_squared() < 0.0001:
				cursor = cursor.move_toward(segment_end, hit_fraction * remaining.length() + 0.05)
				continue
			interaction_offset = interaction_offset.normalized()

			# Remove the last two ordinary navigation points before approaching
			# the door. They can otherwise make the burglar walk away and turn
			# back toward the entry point. Keep previous door-crossing points.
			var removed_navigation_points: int = 0
			while centered_path.size() > 1 and removed_navigation_points < 2:
				var previous_point: Vector3 = centered_path[centered_path.size() - 1]
				if _is_door_path_point(previous_point):
					break
				centered_path.remove_at(centered_path.size() - 1)
				removed_navigation_points += 1

			var entry_position: Vector3
			var exit_position: Vector3
			if start_side >= 0.0:
				entry_position = crossing_center + interaction_offset
				exit_position = crossing_center - interaction_offset
			else:
				entry_position = crossing_center - interaction_offset
				exit_position = crossing_center + interaction_offset

			if centered_path[centered_path.size() - 1].distance_squared_to(entry_position) > 0.0001:
				centered_path.append(entry_position)
			if centered_path[centered_path.size() - 1].distance_squared_to(crossing_center) > 0.0001:
				centered_path.append(crossing_center)
			if centered_path[centered_path.size() - 1].distance_squared_to(exit_position) > 0.0001:
				centered_path.append(exit_position)

			_door_crossing_replay_checks.append({
				"entry_position": entry_position,
				"crossing_center": crossing_center,
				"exit_position": exit_position,
				"door_path": str(door.get_path()),
				"used": false
			})

			# Rebuild the remaining route from beyond the exit point.
			# The old navigation route may bend back toward the door.
			var exit_direction := (exit_position - crossing_center).normalized()
			var new_start := exit_position + exit_direction * 0.05
			var destination: Vector3 = path[path.size() - 1]
			var remaining_path: PackedVector3Array = NavigationServer3D.map_get_path(
				navigation_map,
				new_start,
				destination,
				true
			)

			if not remaining_path.is_empty():
				var rebuilt_path := _center_door_crossings(remaining_path, door)
				for point_index in range(1, rebuilt_path.size()):
					var rebuilt_point: Vector3 = rebuilt_path[point_index]
					if centered_path[centered_path.size() - 1].distance_squared_to(rebuilt_point) > 0.0001:
						centered_path.append(rebuilt_point)
				if rebuilt_path.size() == 1:
					var only_point: Vector3 = rebuilt_path[0]
					if centered_path[centered_path.size() - 1].distance_squared_to(only_point) > 0.0001:
						centered_path.append(only_point)
				return centered_path

			# If navigation cannot produce a new route, keep the known valid remainder.
			cursor = cursor.move_toward(segment_end, hit_fraction * remaining.length() + 0.05)

		if centered_path[centered_path.size() - 1].distance_squared_to(segment_end) > 0.0001:
			centered_path.append(segment_end)

	return centered_path


func _find_door_hit_on_segment(
	start_position: Vector3,
	end_position: Vector3,
	excluded_rids: Array[RID],
	space_state: PhysicsDirectSpaceState3D,
	ignored_door: Node3D = null
) -> Dictionary:
	var segment := end_position - start_position
	var segment_length_squared := segment.length_squared()
	if segment_length_squared < 0.0001:
		return {}

	# Check door planes against their visual bounds first. Some original doors
	# have collision shapes that are much narrower than the visible doorway.
	var best_geometric_result: Dictionary = {}
	var best_geometric_fraction: float = 2.0
	for interactable in get_tree().get_nodes_in_group("Interactable"):
		var door := interactable as Node3D
		if door == null or door == ignored_door:
			continue

		var object_type_value: Variant = door.get("object_type")
		if object_type_value == null or int(object_type_value) != 0:
			continue

		var interaction_value: Variant = door.get("interaction_point")
		if not (interaction_value is Vector3):
			continue

		var interaction_point: Vector3 = interaction_value
		var door_normal := door.global_transform.basis * interaction_point
		door_normal.y = 0.0
		if door_normal.length_squared() < 0.0001:
			door_normal = door.global_transform.basis.z
			door_normal.y = 0.0
		if door_normal.length_squared() < 0.0001:
			continue
		door_normal = door_normal.normalized()

		var start_side := (start_position - door.global_position).dot(door_normal)
		var end_side := (end_position - door.global_position).dot(door_normal)
		if start_side * end_side >= 0.0:
			continue

		var denominator := segment.dot(door_normal)
		if absf(denominator) < 0.0001:
			continue

		var crossing_fraction := clampf(
			(door.global_position - start_position).dot(door_normal) / denominator,
			0.0,
			1.0
		)
		if crossing_fraction >= best_geometric_fraction:
			continue

		var crossing_position := start_position + segment * crossing_fraction
		var bounds_found: bool = false
		var door_bounds: AABB
		var pending_nodes: Array[Node] = [door]

		while not pending_nodes.is_empty():
			var current_node: Node = pending_nodes.pop_back()
			if current_node is MeshInstance3D:
				var mesh_instance := current_node as MeshInstance3D
				if mesh_instance.mesh != null:
					var mesh_bounds: AABB = mesh_instance.global_transform * mesh_instance.get_aabb()
					if bounds_found:
						door_bounds = door_bounds.merge(mesh_bounds)
					else:
						door_bounds = mesh_bounds
						bounds_found = true

			for child in current_node.get_children():
				pending_nodes.append(child)

		if bounds_found:
			var expanded_bounds: AABB = door_bounds.grow(0.15)
			if not expanded_bounds.has_point(crossing_position):
				continue
		else:
			var lateral_offset := crossing_position - door.global_position
			lateral_offset -= door_normal * lateral_offset.dot(door_normal)
			if lateral_offset.length() > 0.9 or absf(lateral_offset.y) > 1.5:
				continue

		best_geometric_fraction = crossing_fraction
		best_geometric_result = {
			"door": door,
			"fraction": crossing_fraction
		}

	if not best_geometric_result.is_empty():
		return best_geometric_result

	var horizontal_direction := Vector3(segment.x, 0.0, segment.z)
	var side_direction := Vector3.ZERO
	if horizontal_direction.length_squared() > 0.0001:
		horizontal_direction = horizontal_direction.normalized()
		side_direction = Vector3(-horizontal_direction.z, 0.0, horizontal_direction.x)

	# Sweep a fine ray fan across the burglar's width and height.
	# Original Clou door colliders can be unusually narrow and low.
	var lateral_offsets: Array[float] = [0.0, 0.075, -0.075, 0.15, -0.15, 0.225, -0.225]
	var height_offsets: Array[float] = [0.0, 0.025, -0.025, 0.05, -0.05, 0.1, -0.1, 0.2, 0.35]
	var best_result: Dictionary = {}
	var best_fraction: float = 2.0

	for height_offset in height_offsets:
		for lateral_offset in lateral_offsets:
			var ray_offset := side_direction * lateral_offset + Vector3.UP * height_offset
			var ray_excluded: Array[RID] = excluded_rids.duplicate()

			# Ignore unrelated layer-2 colliders instead of letting the first
			# object on the ray prevent a door behind it from being detected.
			for ignored_hit in range(16):
				var query := PhysicsRayQueryParameters3D.create(
					start_position + ray_offset,
					end_position + ray_offset
				)
				query.collide_with_areas = true
				query.collision_mask = 2
				query.hit_from_inside = true
				query.exclude = ray_excluded

				var hit: Dictionary = space_state.intersect_ray(query)
				if hit.is_empty():
					break

				var door := _find_door_from_collider(hit["collider"]) as Node3D
				if door != null:
					var centerline_hit: Vector3 = hit["position"] - ray_offset
					var hit_fraction := clampf(
						(centerline_hit - start_position).dot(segment) / segment_length_squared,
						0.0,
						1.0
					)
					if hit_fraction < best_fraction:
						best_fraction = hit_fraction
						best_result = {
							"door": door,
							"fraction": hit_fraction
						}
					break

				var collider := hit["collider"] as CollisionObject3D
				if collider == null:
					break

				var collider_rid := collider.get_rid()
				if ray_excluded.has(collider_rid):
					break
				ray_excluded.append(collider_rid)

	return best_result


func _is_door_path_point(position: Vector3) -> bool:
	for crossing in _door_crossing_replay_checks:
		if position.distance_squared_to(crossing["entry_position"]) < 0.0001:
			return true
		if position.distance_squared_to(crossing["crossing_center"]) < 0.0001:
			return true
		if position.distance_squared_to(crossing["exit_position"]) < 0.0001:
			return true

	return false


func _get_door_crossing_replay_path(_from_position: Vector3, to_position: Vector3) -> String:
	for crossing in _door_crossing_replay_checks:
		if crossing["used"]:
			continue

		var entry_position: Vector3 = crossing["entry_position"]
		if to_position.distance_squared_to(entry_position) > 0.0001:
			continue

		crossing["used"] = true
		return str(crossing["door_path"])

	return ""


func _find_door_from_collider(collider: Object):
	var current := collider as Node
	while current != null:
		if current is Node3D and current.is_in_group("Interactable"):
			var object_type: Variant = current.get("object_type")
			if object_type != null and int(object_type) == 0:
				return current as Node3D
		current = current.get_parent()
	return null


func _exclude_collision_children(root: Node, excluded_rids: Array[RID]) -> void:
	var pending: Array[Node] = [root]
	while not pending.is_empty():
		var current: Node = pending.pop_back()
		if current is CollisionObject3D:
			var collider_rid := (current as CollisionObject3D).get_rid()
			if not excluded_rids.has(collider_rid):
				excluded_rids.append(collider_rid)
		for child in current.get_children():
			pending.append(child)


static func string_to_vector3(string := "") -> Vector3:
	if string:
		var new_string: String = string
		new_string = new_string.erase(0, 1)
		new_string = new_string.erase(new_string.length() - 1, 1)
		var array: Array = new_string.split(", ")

		return Vector3(float(array[0]), float(array[1]), float (array[2]))

	return Vector3.ZERO
	
func _remove_duplicate_adjacent_window_traversals() -> void:
	var sequence_index := 0
	var removed_sequences := 0

	while sequence_index < replay.size():
		var first_entry: Array = replay[sequence_index]
		if first_entry.size() <= 5 or first_entry[2] != "movethroughwindow":
			sequence_index += 1
			continue

		var window_path := str(first_entry[3])
		var first_end_index := sequence_index
		while first_end_index + 1 < replay.size():
			var current_entry: Array = replay[first_end_index]
			if current_entry[0] != -1:
				break

			var next_entry: Array = replay[first_end_index + 1]
			if (
				next_entry.size() <= 5
				or next_entry[2] != "movethroughwindow"
				or str(next_entry[3]) != window_path
				or bool(next_entry[4]) != bool(current_entry[4])
			):
				break
			first_end_index += 1

		var first_sequence_count := first_end_index - sequence_index + 1
		var second_start_index := first_end_index + 1
		if second_start_index + first_sequence_count > replay.size():
			sequence_index = first_end_index + 1
			continue

		var second_first_entry: Array = replay[second_start_index]
		if (
			second_first_entry.size() <= 5
			or second_first_entry[2] != "movethroughwindow"
			or str(second_first_entry[3]) != window_path
		):
			sequence_index = first_end_index + 1
			continue

		var second_end_index := second_start_index
		while second_end_index + 1 < replay.size():
			var current_second_entry: Array = replay[second_end_index]
			if current_second_entry[0] != -1:
				break

			var next_second_entry: Array = replay[second_end_index + 1]
			if (
				next_second_entry.size() <= 5
				or next_second_entry[2] != "movethroughwindow"
				or str(next_second_entry[3]) != window_path
				or bool(next_second_entry[4]) != bool(current_second_entry[4])
			):
				break
			second_end_index += 1

		var second_sequence_count := second_end_index - second_start_index + 1
		if second_sequence_count != first_sequence_count:
			sequence_index = first_end_index + 1
			continue

		var sequences_match := true
		for point_index in range(first_sequence_count):
			var first_point: Array = replay[sequence_index + point_index]
			var second_point: Array = replay[second_start_index + point_index]
			if (
				first_point.size() <= 5
				or second_point.size() <= 5
				or first_point[2] != "movethroughwindow"
				or second_point[2] != "movethroughwindow"
				or str(first_point[3]) != window_path
				or str(second_point[3]) != window_path
				or not (first_point[1] is Vector3)
				or not (second_point[1] is Vector3)
				or bool(first_point[4]) != bool(second_point[4])
				or bool(first_point[5]) != bool(second_point[5])
			):
				sequences_match = false
				break

			var first_position: Vector3 = first_point[1]
			var second_position: Vector3 = second_point[1]
			if not first_position.is_equal_approx(second_position):
				sequences_match = false
				break

		if not sequences_match:
			sequence_index = first_end_index + 1
			continue

		for remove_index in range(second_end_index, second_start_index - 1, -1):
			replay.remove_at(remove_index)
		removed_sequences += 1
		print(
			"Removed duplicate adjacent window traversal for %s at replay index %d (%d points)."
			% [unique_name, second_start_index, second_sequence_count]
		)
		# Recheck at the same position in case three identical traversals
		# had been appended consecutively.

	if removed_sequences > 0:
		currentid = mini(currentid, replay.size())
		id = mini(id, maxi(replay.size() - 1, 0))


func load_replay():
	
	if(control.play || Global.load_replay ||  (is_guard)):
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
			f = FileAccess.open(
				PlanStorageScript.get_replay_file_path(
					Global.current_plan_id,
					str(control.burglary_target_name),
					String(filepath_addon),
					false,
					true
				),
				FileAccess.READ
			)
		if(f != null):
			while !f.eof_reached():
				var line = f.get_line()
				if(line == ""):
					continue
				parts.clear()
				parts = line.split(("|"))
				var temp:Array
				temp.append(int(parts[0]))
				if(parts[2] == "move" || parts[2] == "movethroughwindow" || parts[2] == "moveinsidecar" || parts[2] == "idle" || parts[2] == "droplootstart" || parts[2] == "droplootend" || parts[2] == "takestart"  || parts[2] == "takeend"):
					var vec = string_to_vector3(parts[1])
					temp.append(vec)
				else:
					temp.append(StringName(parts[1]))
				if(parts.size() == 3):
					if(parts[2] == "true"):
						temp.append(true)
					elif(parts[2] == "false"):
						temp.append(false)
					else:
						temp.append(parts[2])	
				if(parts.size() >= 4):
					temp.append(parts[2])	
					if(parts[2] == "movethroughwindow" || parts[2] == "moveinsidecar" || parts[2] == "use" ||parts[2] == "open" || parts[2] == "wait"):
						temp.append(parts[3])
					elif(parts[3] == "true"):
						temp.append(true)
					elif(parts[3] == "false"):
						temp.append(false)
					else:
						temp.append(int(parts[3]))
				if(parts[2] == "doorcheck"):
					if temp.size() < 4:
						temp.append(false)
					else:
						temp[3] = false
					# Doorcheck wait start/end ticks are runtime state. A loaded
					# replay must start a fresh attempt at its current replay time.
					if temp.size() > 4:
						temp[4] = false
					if temp.size() > 5:
						temp.resize(4)
				if(parts.size() >= 5):
					if(parts[4] == "true"):
						temp.append(true)
					elif(parts[4] == "false"):
						temp.append(false)
					else:
						temp.append(parts[4])
				if(parts.size() >= 6):
					if(parts[5] == "true"):
						temp.append(true)
					elif(parts[5] == "false"):
						temp.append(false)
					else:
						temp.append(parts[5])
				if(parts.size() >= 7):
					if(parts[6] == "true"):
						temp.append(true)
					elif(parts[6] == "false"):
						temp.append(false)
					else:
						temp.append(false)
				elif(parts[2] == "movethroughwindow"):
					# Older replay files have no traversal-history field.
					temp.append(true)
				elif(
					parts[2] == "move"
					and parts.size() >= 6
					and parts[4] == "doorcheck"
				):
					# Older door-check entries have no execution-history field.
					temp.append(true)
				elif parts[2] == "break":
					# Older break entries have no applied-damage field.
					temp.append(false)
				if parts[2] == "break":
					# The exact damage amount is calculated when this tick is played.
					temp.append(int(parts[7]) if parts.size() >= 8 else 0)
				replay.append(temp.duplicate())
			f.close()

			_remove_duplicate_adjacent_window_traversals()

		if(replay.size() > 0):		
			currentid =replay.size()
			#TODO this is not very inefficient, but also not really bad
			for i in range(replay.size()-1):
				if(replay[i][0] != -1):
					max_ticks = replay[i][0]
				else:
					max_ticks += 1
		
		last_ticks = max_ticks			
		
		# waiting_positions are generated dynamically during replay and are not part of the saved replay state.
		return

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
			g = FileAccess.open(
				PlanStorageScript.get_replay_file_path(
					Global.current_plan_id,
					str(control.burglary_target_name),
					String(filepath_addon),
					true,
					true
				),
				FileAccess.READ
			)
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
		

		

func calculate_breaking_time() -> float:
	if control.selected_tool == null or control.highlighted_object == null:
		return 0.0

	var lock_index: int = int(control.highlighted_object.lock_type)
	if lock_index == 3 or control.selected_tool.item_type != 0:
		return 0.0

	var material_index: int = int(control.highlighted_object.object_material)
	var tool_efficiencies: Array = control.selected_tool.tool_efficencies
	var material_efficiencies: Array = control.selected_tool.material_efficencies

	if (
		lock_index < 0
		or lock_index >= tool_efficiencies.size()
		or lock_index >= skills.size()
		or material_index < 0
		or material_index >= material_efficiencies.size()
	):
		return 30.0

	var tool_efficiency := float(tool_efficiencies[lock_index])
	var material_efficiency := float(material_efficiencies[material_index])
	if tool_efficiency == 0.0 or material_efficiency == 0.0:
		return 30.0

	return floor(
		float(control.object_durability)
		/ (tool_efficiency + material_efficiency + float(skills[lock_index]))
	)
			

func show_text_bubble(text:String):
	$TextBubble.size = Vector2.ZERO
	$TextBubble.text = text
	$TextBubble.visible = true
	var dir = 1 if !control.backwards else -1
	text_bubble_reset_at_ticks = control.ticks + (text_bubble_show_ticks_amount*dir)

func _quadratic_bezier(p0: Vector3, p1: Vector3, p2: Vector3, t: float):
	var q0 = p0.lerp(p1, t)
	var q1 = p1.lerp(p2, t)
	var r = q0.lerp(q1, t)
	return r

func add_wait_ticks(ticks_at_position):
	
	#REMINDER need to think this through!!!
	
	#var diff = ticks_at_position - last_ticks
	#print("diff = " +  str(diff))
	#
	#if(diff > 0):
		#
		#var final_position = start_pos
		#var i = replay.size()-1
		#
		#if(replay.size() > 0):
			#while(replay[i][2]!= "move" && i > 0):
				#i -= 1
			#
			#if(replay[i][2] == "move"):
				#final_position = replay[i][1]
		#
		#var k = 0 if replay.is_empty() else 1
		#
		#for j in range(k, diff):
			
	parts.clear()
	parts.append(ticks_at_position)
	parts.append(mesh_root.global_position)#final_position
	parts.append("wait")
	replay.append(parts.duplicate())
	


func save_replay():
	
	if(!Global.execute_plan && (!is_guard)):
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
		#var i = 0
		
		#var cut_off_replay_at_end = !replay.is_empty() and replay[replay.size()-1][0] != -1
		for l in replay:
			#if(i == id && cut_off_replay_at_end):
				#l[0] = control.ticks
				#for j in range(i, replay.size()):
					#replay.pop_back()
			
			if(l.size() == 8):
				var seventh_value: String = "false" if l[2] == "break" else str(l[6])
				var eighth_value: String = "0" if l[2] == "break" else str(l[7])
				f.store_line(str(l[0]) + "|" + str(l[1])+"|" + str(l[2])+"|" + str(l[3])+"|" + str(l[4]) + "|" + str(l[5]) + "|" + seventh_value + "|" + eighth_value)
			elif(l.size() == 7):
				var seventh_value: String = "false" if l[2] == "break" else str(l[6])
				f.store_line(str(l[0]) + "|" + str(l[1])+"|" + str(l[2])+"|" + str(l[3])+"|" + str(l[4]) + "|" + str(l[5]) + "|" + seventh_value)
			elif(l.size() == 6):
				f.store_line(str(l[0]) + "|" + str(l[1])+"|" + str(l[2])+"|" + str(l[3])+"|" + str(l[4]) + "|" + str(l[5]))	
			elif(l.size() == 5):
				f.store_line(str(l[0]) + "|" + str(l[1])+"|" + str(l[2])+"|" + str(l[3])+"|" + str(l[4]))
			elif(l.size() == 4):
				f.store_line(str(l[0]) + "|" + str(l[1])+"|" + str(l[2])+"|" + str(l[3]))
			elif(l.size() == 3):
				f.store_line(str(l[0]) + "|" + str(l[1])+ "|" + str(l[2]))
			else:
				f.store_line(str(l[0]) + "|" + str(l[1]))
				
			#if(i == id && cut_off_replay_at_end):
				#break
			#i+= 1
			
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
			
	#if(int(filepath_addon) == control.number_of_burglars):

func _play_random_idle_animation(backwards: bool) -> void:
	# Independent random selection: the same idle may be chosen again.
	var next_idle := "idle%d" % idle_anim_rng.randi_range(1, number_of_idle_animations)
	play_animation(next_idle, backwards, true)

	# play_animation() only seeks when the clip changes. Always reset the
	# position here as the random choice may be the same clip as before.
	var next_clip: Dictionary = ANIMATIONS[next_idle]
	var start_frame := float(next_clip.end if backwards else next_clip.start)
	anim_player.seek(start_frame / control.FPS, true)


func _clear_pending_animation_transition() -> void:
	is_exiting_animation_loop = false
	pending_animation_request = ""
	pending_animation_clip = ""
	pending_animation_save_direction = true
	animation_exit_direction = 0


func _get_remaining_replay_action_steps(action_name: String, backwards: bool) -> int:
	if replay.is_empty() or id < 0 or id >= replay.size():
		return 0

	var replay_step_direction: int = -1 if backwards else 1
	var replay_index: int = id
	var remaining_steps: int = 0

	while replay_index >= 0 and replay_index < replay.size():
		if replay[replay_index].size() < 3:
			break
		if str(replay[replay_index][2]) != action_name:
			break

		remaining_steps += 1
		replay_index += replay_step_direction

	return remaining_steps


func _prepare_animation_loop_exit(backwards: bool) -> void:
	if current_animation_clip == "" or is_exiting_animation_loop:
		return

	var clip: Dictionary = ANIMATIONS.get(current_animation_clip, {})
	if clip.is_empty() or not bool(clip.get("loop", false)):
		return
	if current_animation_clip.begins_with("idle"):
		return

	var clip_start: float = float(clip.get("start", 0.0))
	var clip_end: float = float(clip.get("end", 0.0))
	var loop_start: float = float(clip.get("loop_start", clip_start))
	var loop_end: float = float(clip.get("loop_end", clip_end))

	var exit_section_frames: float = loop_start - clip_start if backwards else clip_end - loop_end
	if exit_section_frames <= 0.0:
		return

	# "breakhigh" is selected visually, but its replay records are named "break".
	var replay_action_name: String = current_animation_clip
	if current_animation_clip == "breakhigh":
		replay_action_name = "break"

	var remaining_action_steps: int = _get_remaining_replay_action_steps(replay_action_name, backwards)
	if remaining_action_steps <= 0:
		return

	# Replay actions advance by one fixed logical tick. Animation clip frames
	# are authored at FPS, so convert the intro/outro duration into replay ticks.
	var replay_tick_duration: float = 1.0 / maxf(float(control.engine_speed), 1.0)
	var exit_section_duration: float = exit_section_frames / control.FPS
	var required_replay_steps: int = ceili(exit_section_duration / replay_tick_duration)

	if remaining_action_steps <= required_replay_steps:
		is_exiting_animation_loop = true
		animation_exit_direction = -1 if backwards else 1
		var exit_frame: float = loop_start if backwards else loop_end
		anim_player.seek(exit_frame / control.FPS, true)


func _start_animation_clip(name: String, clip: Dictionary, backwards: bool, save_anim_direction: bool) -> void:
	previous_animation_clip = current_animation_clip
	current_animation_clip = name
	current_animation_clip_length = float(clip.end) * control.FPS
	
	if not backwards:
		anim_player.play(animation_name)
		if previous_animation_clip != current_animation_clip:
			anim_player.seek(float(clip.start) / control.FPS, true)
		if save_anim_direction:
			previous_animation_dir = 1.0
	else:
		anim_player.play_backwards(animation_name)
		if previous_animation_clip != current_animation_clip:
			anim_player.seek(float(clip.end) / control.FPS, true)
		if save_anim_direction:
			previous_animation_dir = -1.0


func play_animation(name:String, backwards:bool, save_anim_direction:bool):
	var requested_animation_name: String = name
	var playback_direction: int = -1 if backwards else 1
	if is_exiting_animation_loop and animation_exit_direction != playback_direction:
		_clear_pending_animation_transition()

	# Keep the already chosen idle variation while its previous animation exits.
	if is_exiting_animation_loop and requested_animation_name == pending_animation_request:
		name = pending_animation_clip
	elif name.left(4) == "idle" and not current_animation_clip.begins_with("idle"):
		if idle_anim == "" || idle_anim == null:
			var random_number = idle_anim_rng.randi_range(1,number_of_idle_animations)
			name = "idle" + str(random_number)
		else:
			name = "idle" + idle_anim
	
	if name == "break":
		if object_that_is_being_interacted_with and object_that_is_being_interacted_with.global_position.y - global_position.y > 2.0:
			name += "high"
	
	var clip: Dictionary = ANIMATIONS.get(name, {})
	if clip.is_empty():
		if current_animation_clip == "":
			return
		name = current_animation_clip
		clip = ANIMATIONS[current_animation_clip]
	
	_prepare_animation_loop_exit(backwards)

	if name == current_animation_clip:
		if not is_exiting_animation_loop:
			_clear_pending_animation_transition()
		if not backwards:
			anim_player.play(animation_name)
			if save_anim_direction:
				previous_animation_dir = 1.0
		else:
			anim_player.play_backwards(animation_name)
			if save_anim_direction:
				previous_animation_dir = -1.0
		return
	
	# Looping clips with a separate intro or outro must reach the outer clip
	# boundary before the next requested animation can start.
	if current_animation_clip != "":
		var current_clip: Dictionary = ANIMATIONS.get(current_animation_clip, {})
		var current_clip_start: float = float(current_clip.get("start", 0.0))
		var current_clip_end: float = float(current_clip.get("end", 0.0))
		var current_loop_start: float = float(current_clip.get("loop_start", current_clip_start))
		var current_loop_end: float = float(current_clip.get("loop_end", current_clip_end))
		var has_intro_or_outro: bool = (
			bool(current_clip.get("loop", false))
			and not current_animation_clip.begins_with("idle")
			and (
				current_loop_start > current_clip_start
				or current_loop_end < current_clip_end
			)
		)
		if has_intro_or_outro and is_exiting_animation_loop:
			pending_animation_request = requested_animation_name
			pending_animation_clip = name
			pending_animation_save_direction = save_anim_direction
			# Keep the current frame and let the already scheduled outro/intro finish.
			anim_player.play(animation_name, -1.0, -1.0 if backwards else 1.0, false)
			if save_anim_direction:
				previous_animation_dir = -1.0 if backwards else 1.0
			return
	
	_clear_pending_animation_transition()
	_start_animation_clip(name, clip, backwards, save_anim_direction)
