extends Node3D

@export var is_breakable := false

@export_enum("Lock", "Safe", "Alarm", "none") var lock_type
@export_enum("Door", "Window", "Switch", "Container","Loot","other", "Car", "Camera", "Alarm", "Noise Detector", "Item", "Dropped Item") var object_type
@export_enum("Wood", "Metal", "Glass") var object_material


var ANIMATIONS :Dictionary

@export var damage := 0

#I object was damaged by a damaging tool
var damaged := false

var anim_player:AnimationPlayer
var current_time_in_anim := 0.0
var current_animation_clip := ""
var current_animation_clip_length := 0.0

var door_closed_at_ticks = []

var append := false

var close_door := false

var index := -1

var previous_animation_position := 0.0
var previous_animation_dir := 1
var animation_name := ""

# Some original Clou! 2 models contain separate forward-only OPENING/CLOSING clips.
var uses_original_wld_animation_ranges := false
var _wld_door_is_open := false
var _wld_clip_is_closing := false
var _wld_open_animation_name := ""
var _wld_close_animation_name := ""

@export var related_objects: Array[Node3D] = []
var related_objects_string_array = []

var is_being_hovered_over
var was_being_hovered_over := false
var previous_index = 0

var was_opened_by_burglar := false

var previous_animation_speed := 1.0

var opening_time := 0.0

var camera_pos_node:Node3D

#calculates the rest time at the end of the animation that is usually smaller than the normal animation "step size"
var animation_rest_time := 0.0

var base_albedos = []

var is_ground_floor_window = false

@export var animation_end := 0

@export var interaction_point: Vector3

var floor = 0

@onready var control = get_node("/root/Control")

var area:Node3D
# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	if Engine.is_editor_hint():
		return
	
	setup()
	
func setup() -> void:
	
	if(object_type == 1):
		var space_state = get_world_3d().direct_space_state
		var query = PhysicsRayQueryParameters3D.create($OutsideCheck.global_position, $OutsideCheck.global_position + (Vector3.DOWN *2.0))
		var result = space_state.intersect_ray(query)
		if(result):
			is_ground_floor_window = true

	match object_type:
		1: animation_end = 8
		2: animation_end = 8
		
	ANIMATIONS = {
	"open": {"start": 0, "end": animation_end, "loop": false},
	"use": {"start": 0, "end": animation_end, "loop": false}
	}
	
	for c in get_all_children(self):
		if(c is MeshInstance3D):
			var array = []
			var count = c.get_surface_override_material_count()
			for i in range(count):
				var mesh_material = c.get_active_material(i).duplicate()
				array.append(mesh_material.albedo_color)
			base_albedos.append(array)

	
	if(get_node_or_null("CameraPosNode")):
		camera_pos_node = $CameraPosNode
	
	#if(related_objects):
		#for path in related_objects:
			#related_objects_string_array.append(get_node(path).get_path())
		
	for c in get_all_children(self):
		if(!area):
			if(c is Area3D or c is StaticBody3D):
				if("object_type" in c.get_parent()):
					if(c.get_parent().object_type != 4):
						area = c
						if(!area.mouse_entered.is_connected(_on_area_3d_mouse_entered)):
							area.mouse_entered.connect(_on_area_3d_mouse_entered)
							area.mouse_exited.connect(_on_area_3d_mouse_exited)
	
		if(object_type != 4 && object_type != 5  && object_type != 6 && object_type != 8 && object_type != 9 && object_type != 10):
			if (c is AnimationPlayer):
				anim_player = c
				
			if(anim_player):	
				anim_player.set_auto_capture(false)
				#REMINDER update animation only in physics step 
				anim_player.callback_mode_process = 2
				#anim_player.callback_mode_method = 1
				
				var anim_list = anim_player.get_animation_list()
			
				if anim_list.size() > 0:
					anim_player.current_animation = anim_list[0]
					animation_name = anim_player.current_animation

				for animation_id in anim_list:
					var animation_name_parts := String(animation_id).split("/")
					var short_animation_name := String(animation_name_parts[animation_name_parts.size() - 1])
					if short_animation_name == "OPENING":
						_wld_open_animation_name = animation_id
					elif short_animation_name == "CLOSING":
						_wld_close_animation_name = animation_id

				current_animation_clip = "open"
				uses_original_wld_animation_ranges = (
					_wld_open_animation_name != ""
					and _wld_close_animation_name != ""
				)

				if uses_original_wld_animation_ranges:
					# The WLD defines two forward-only time ranges. Closing is not
					# the reverse of the complete exported GLB animation.
					animation_name = _wld_open_animation_name
					current_animation_clip_length = anim_player.get_animation(_wld_open_animation_name).length
					opening_time = ceil(current_animation_clip_length * Engine.physics_ticks_per_second)
					anim_player.play(_wld_open_animation_name)
					anim_player.seek(0.0, true)
					anim_player.pause()
					current_animation_clip = ""
					_wld_door_is_open = false
					_wld_clip_is_closing = false
					previous_animation_position = 0.0
				else:
					if current_animation_clip == "":
						return

					var clip = ANIMATIONS[current_animation_clip]
					current_animation_clip_length = clip.end / get_node("/root/Control/").FPS 
					#do I need to make this longer like before (add a factor like 1.1 to it?)
					#FIXME for less physics ticks this results in less opening_time which makes no sense, I kinda fixed this with the constant 60.0
					opening_time = ceil(current_animation_clip_length * Engine.physics_ticks_per_second)
					anim_player.pause()

					var sum = 0.0
					var delta = 0.0
					var counter = 0
					while(sum < current_animation_clip_length):
						counter += 1
						delta = current_animation_clip_length - sum
						sum = move_toward(sum, current_animation_clip_length, 1.0/60.0)
					animation_rest_time = delta

		
	
func _process(_delta):
	pass
func _physics_process(delta: float) -> void:
	
	if Engine.is_editor_hint():
		return

	#REMINDER this was a quick fix, maybe I should make it more efficient, since right now it double checks this
	if anim_player:
		var animation_is_open_or_opening := anim_player.current_animation_position != 0.0
		if uses_original_wld_animation_ranges:
			animation_is_open_or_opening = (
				_wld_door_is_open
				or (current_animation_clip == "open" and not _wld_clip_is_closing)
			)
		if animation_is_open_or_opening and was_opened_by_burglar:
			if related_objects && (object_type == 0 || object_type == 1):
				if !Global.floor_disabled:
					disable_floor()
					Global.floor_disabled = true
	
	if(is_being_hovered_over):
		was_being_hovered_over = true
		control.hover_over_timer += delta
		if(control.hover_over_timer > related_objects.size()):
			control.hover_over_timer = 0.0
		var index = int(floor(control.hover_over_timer))
		
		if(previous_index != index):
			var i := 0
			for c in get_all_children(related_objects[previous_index]):
				if((c.owner != null and c.owner.name != "Spotlight") && c.name != "Spotlight"):
					if(c is MeshInstance3D):
						var count = c.get_surface_override_material_count()
						for j in range(count):
							var mesh_material = c.get_active_material(j).duplicate()
							c.set_surface_override_material(j, mesh_material)
							mesh_material.albedo_color = related_objects[index].base_albedos[i][j]
						i += 1	
		
		previous_index = index
		var i := 0
		for c in get_all_children(related_objects[index]):
			if((c.owner != null and c.owner.name != "Spotlight") && c.name != "Spotlight"):
				if(c is MeshInstance3D):
					var count = c.get_surface_override_material_count()
					for j in range(count):
						var mesh_material = c.get_active_material(j).duplicate()
						c.set_surface_override_material(j, mesh_material)
						# Helligkeit des Materials erhöhen
						var color = related_objects[index].base_albedos[i][j]
						var hsv = color
						hsv = Color.from_hsv(
							color.h,
							color.s,
							min(color.v + 0.5, 2.0),
							color.a
						)

						mesh_material.albedo_color = hsv
					i += 1
			
		control.hover_over_camera.global_transform = related_objects[index].camera_pos_node.global_transform
		get_node("/root/Control/GUI/SubViewportContainer/SubViewport/CurrentObject").size = Vector2.ZERO
		get_node("/root/Control/GUI/SubViewportContainer/SubViewport/CurrentObject").text = str(index+1) + "/" + str(related_objects.size()) 
	elif(was_being_hovered_over):
		
		for obj in related_objects:
			var i := 0	
			for c in get_all_children(obj):
				
				if((c.owner != null and c.owner.name != "Spotlight") && c.name != "Spotlight"):
					if(c is MeshInstance3D):
						var count = c.get_surface_override_material_count()
						for j in range(count):
							var mesh_material = c.get_active_material(j).duplicate()
							c.set_surface_override_material(j, mesh_material)
							mesh_material.albedo_color = obj.base_albedos[i][j]
						i += 1
		was_being_hovered_over = false
						
func update_interactable(_delta):
	if uses_original_wld_animation_ranges:
		_update_original_wld_door()
		return

	var anim_position := 0.0
	if anim_player:
		anim_position = anim_player.current_animation_position

	if(anim_player):
		if anim_position != 0.0 && was_opened_by_burglar:
			if related_objects && (object_type == 0 || object_type == 1):
				if(GlobalFunctions.find_currently_enabled_floor() > control.active_burglar.current_floor):
					disable_floor()
					Global.floor_disabled = true

		if anim_position == 0.0 && previous_animation_position != 0.0:
			if !control.active_burglar.inside:
				if related_objects && (object_type == 0 || object_type == 1):
					if(GlobalFunctions.find_currently_enabled_floor() < control.active_burglar.current_floor):
						enable_floor()
						Global.floor_disabled = false
			close_door = false

		if(close_door && !control.pause):
			play_animation(animation_name, true, true)
			close_door = false

	if(anim_player && (object_type == 0 || object_type == 1) && is_breakable):
		if(is_breakable && is_equal_approx(anim_position,current_animation_clip_length) && !control.pause):
			var min_distance= INF
			for actor in get_tree().get_nodes_in_group("Actor"):
				if((actor.is_guard && !was_opened_by_burglar) || (!actor.is_guard && was_opened_by_burglar)):
					if (global_position.distance_squared_to(actor.global_position) < min_distance):
						min_distance = global_position.distance_squared_to(actor.global_position)

			if(min_distance > 10 && is_breakable && (control.burglar_moved || control.play || Global.load_replay || control.forwards|| control.active_burglar.is_opening) && !control.backwards && !control.was_backwards && !control.pause):
				close_door = true
				append = true

	if(anim_player && (object_type == 0 || object_type == 1)):
		if(previous_animation_position != 0.0 && anim_position == 0.0 && !control.pause && !control.backwards):
			append_door_opening("backwards")
			append = false

	if(anim_player && (object_type == 0 || object_type == 1)):
		if(!is_equal_approx(previous_animation_position,current_animation_clip_length) && is_equal_approx(anim_position,current_animation_clip_length) && !control.pause && !control.backwards):
			append_door_opening("forwards")

	if current_animation_clip == "":
		return

	var clip = ANIMATIONS[current_animation_clip]
	if (is_equal_approx(anim_position, current_animation_clip_length) && previous_animation_dir == 1) || (previous_animation_dir == -1 && is_equal_approx(anim_position, clip.end)):
		if clip.loop:
			if(!control.backwards):
				anim_player.seek(clip.start / control.FPS, true)
			else:
				anim_player.seek(current_animation_clip_length, true)
		else:
			anim_player.pause()
			current_animation_clip = ""

	if(anim_player && !control.pause):
		previous_animation_position = anim_position


func _update_original_wld_door() -> void:
	if anim_player == null:
		return

	var anim_position := anim_player.current_animation_position
	var clip_finished := (
		current_animation_clip == "open"
		and anim_position >= current_animation_clip_length - 0.0001
	)
	if clip_finished:
		anim_player.seek(current_animation_clip_length, true)
		anim_player.pause()
		_wld_door_is_open = not _wld_clip_is_closing
		if !control.pause && !control.backwards:
			append_door_opening("backwards" if _wld_clip_is_closing else "forwards")
		current_animation_clip = ""
		close_door = false

	var door_is_opening := current_animation_clip == "open" and not _wld_clip_is_closing
	if (_wld_door_is_open or door_is_opening) and was_opened_by_burglar:
		if related_objects && (object_type == 0 || object_type == 1):
			if GlobalFunctions.find_currently_enabled_floor() > control.active_burglar.current_floor and !Global.floor_disabled:
				disable_floor()
				Global.floor_disabled = true
	elif not _wld_door_is_open and current_animation_clip == "" and !control.active_burglar.inside:
		if related_objects && (object_type == 0 || object_type == 1):
			if GlobalFunctions.find_currently_enabled_floor() < control.active_burglar.current_floor and Global.floor_disabled:
				enable_floor()
				Global.floor_disabled = false

	if _wld_door_is_open and is_breakable and current_animation_clip == "" and !control.pause:
		var min_distance := INF
		for actor in get_tree().get_nodes_in_group("Actor"):
			if (actor.is_guard and !was_opened_by_burglar) or (!actor.is_guard and was_opened_by_burglar):
				min_distance = minf(min_distance, global_position.distance_squared_to(actor.global_position))

		if min_distance > 10 and (control.burglar_moved or control.play or Global.load_replay or control.forwards or control.active_burglar.is_opening) and !control.backwards and !control.was_backwards:
			close_door = true
			append = true

	if close_door and !control.pause:
		play_animation("open", true, true)
		close_door = false

	if !control.pause:
		previous_animation_position = anim_position


func is_fully_open() -> bool:
	if uses_original_wld_animation_ranges:
		return _wld_door_is_open and current_animation_clip == ""
	return anim_player != null and is_equal_approx(anim_player.current_animation_position, current_animation_clip_length)


func is_fully_closed() -> bool:
	if uses_original_wld_animation_ranges:
		return not _wld_door_is_open and current_animation_clip == ""
	return anim_player != null and is_zero_approx(anim_player.current_animation_position)


func _on_area_3d_mouse_entered() -> void:
	if !control.active_burglar.bag.shown:
		if self != control.selected_tool:
			var i := 0

			for c in get_all_children(self):
				if c is MeshInstance3D:
					var count = c.get_surface_override_material_count()

					for j in range(count):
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

					i += 1
						
						
			if(get_node("/root/Control/GUI/InteractionButtons").visible):
				return
						
			control.highlighted_object = self
			if(object_type == 2 || object_type == 8):
				control.subviewport_container.visible = true
				is_being_hovered_over = true
				
		#print(get_parent().name)

func _on_area_3d_mouse_exited() -> void:
	
	if(!control.active_burglar.bag.shown):
		var i = 0
		for c in get_all_children(self):
			if(c is MeshInstance3D):
				var count = c.get_surface_override_material_count()
				for j in range(count):
					var mesh_material = c.get_active_material(j).duplicate()
					c.set_surface_override_material(j, mesh_material)
					mesh_material.albedo_color = base_albedos[i][j]
				i+=1
						
		if(!Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)):
			var tooltip = get_node_or_null("/root/Control/GUI/HoverTooltip")
			if tooltip != null and (not tooltip.has_method("is_node_tooltip_pinned") or not tooltip.is_node_tooltip_pinned()):
				tooltip.hide_tooltip()

		if(get_node("/root/Control/GUI/InteractionButtons").visible):
			return
		if(!Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)):
			control.highlighted_object = null
			control.subviewport_container.visible = false
			is_being_hovered_over = false
		if(object_type == 2 || object_type == 8):
			control.subviewport_container.visible = false
			is_being_hovered_over = false
			control.hover_over_timer = 0.0
		#print(get_parent().highlighted_object)
		
func append_door_opening(direction:String):
		var array = []
		#if(!door_closed_at_ticks.is_empty()):
			#if(door_closed_at_ticks[index][0]== get_node("/root/Control").ticks):
				#return
		array.append(control.ticks)
		#if(get_node("/root/Control").backwards):
			#array.append(direction)
		#else:
		array.append(direction)
		door_closed_at_ticks.append(array)
		index +=1	


func _on_inside_check_area_entered(area: Area3D) -> void:
	if(area.get_parent().is_in_group("Actor")):
		if(object_type != 1 || is_ground_floor_window):
			area.get_parent().inside = true
			if(area.owner == control.active_burglar):
				control.disable_spring_arm()
			if(area.get_parent() == control.active_burglar):
				if(GlobalFunctions.find_currently_enabled_floor() > control.active_burglar.current_floor):
					disable_floor()
					Global.floor_disabled = true
	
func _on_outside_check_area_entered(area: Area3D) -> void:
	if(object_type != 1 || is_ground_floor_window):
		if(area.get_parent().is_in_group("Actor")):
			area.get_parent().inside = false
			if(area.owner == control.active_burglar):
				control.enable_spring_arm()
			if(area.get_parent() == control.active_burglar):
				if(GlobalFunctions.find_currently_enabled_floor() > control.active_burglar.current_floor):
					disable_floor()
					Global.floor_disabled = true
			
func replay_door_animation():	
	#TODO this whole thing doesnt work yet	
	if(control.backwards): 
		if(door_closed_at_ticks.size() > 0 && (object_type == 0 ||  object_type == 1)):	
			#if(get_node("/root/Control").ticks == door_closed_at_ticks[door_closed_at_ticks.size()-1][0]):
				#print("backwards? " + str(owner.backwards))	
			if(control.ticks == door_closed_at_ticks[door_closed_at_ticks.size()-1][0] && door_closed_at_ticks[door_closed_at_ticks.size()-1][1] == "backwards"):
				play_animation(animation_name, false, true)
				door_closed_at_ticks.erase(door_closed_at_ticks.back())
				index -=1
			elif(control.ticks < door_closed_at_ticks[door_closed_at_ticks.size()-1][0] && door_closed_at_ticks[door_closed_at_ticks.size()-1][1] == "backwards"):
				play_animation(animation_name, false, true)
				anim_player.advance(1.0/control.FPS)
				door_closed_at_ticks.erase(door_closed_at_ticks.back())
				index -=1
			elif(control.ticks == door_closed_at_ticks[door_closed_at_ticks.size()-1][0] && door_closed_at_ticks[door_closed_at_ticks.size()-1][1] == "forwards"): #+opening_time
				play_animation(animation_name, true, true)
				door_closed_at_ticks.erase(door_closed_at_ticks.back())
				index -=1
			elif(control.ticks < door_closed_at_ticks[door_closed_at_ticks.size()-1][0] && door_closed_at_ticks[door_closed_at_ticks.size()-1][1] == "forwards"):
				play_animation(animation_name, true, true)
				anim_player.advance(1.0/control.FPS)
				door_closed_at_ticks.erase(door_closed_at_ticks.back())
				index -=1		
				
				
	
func enable_floor():
	for i in range (control.active_burglar.current_floor, related_objects[0].number_of_floors +1):
		#get_node(str(related_objects[0])+"/Inside/Floor"+str(i)).cast_shadow = MeshInstance3D.SHADOW_CASTING_SETTING_ON
		for c in get_all_children(get_node(str(related_objects[0].get_path())+"/Inside/Floor"+str(i))):
			if(c.name != "Spotlight"):
				if(c.is_in_group("Interactable")):
					if(c.object_type == 4):
						continue
				if(c.process_mode != ProcessMode.PROCESS_MODE_DISABLED):
					#c.set_deferred("visible", true)
					if(c is MeshInstance3D):
						c.set_layer_mask_value(1, true)
						c.set_layer_mask_value(4, true)
				
				if(c is CollisionObject3D):
					c.collision_layer = 1
		
		get_node("/root/Control/"+str(get_node("/root/Control").burglary_target)+"/Inside/Floor"+str(i)).process_mode = Node.PROCESS_MODE_INHERIT

		#get_node(str(related_objects[0])+"/Floor"+str(i)).process_mode = Node.PROCESS_MODE_ALWAYS
		
			#for c in get_all_children(get_node(str(related_objects[0])+"/Floor"+str(i))):
				#if(c is MeshInstance3D):
					#c.ShadowCastingSetting = MeshInstance3D.SHADOW_CASTING_SETTING_ON
		#for c in get_node(str(related_objects[0])+"/Floor").get_children():
			#c.set_deferred("disabled", false)
			#for ch in c.get_children():
				#ch.set_deferred("disabled", false)
		#
	
func disable_floor():
	for i in range (control.active_burglar.current_floor +1, related_objects[0].number_of_floors +1):
		#get_node(str(related_objects[0])+"/Inside/Floor"+str(i)).cast_shadow = MeshInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		for c in get_all_children(get_node(str(related_objects[0].get_path())+"/Inside/Floor"+str(i))):
			if(c.name != "Spotlight"):
				if(c.is_in_group("Interactable")):
					if(c.object_type == 4):
						continue
				#c.set_deferred("visible", false)
				if(c is MeshInstance3D):
					c.set_layer_mask_value(1, false)
					c.set_layer_mask_value(4, true)
		
				if(c is CollisionObject3D):
					c.collision_layer = 2
		
		get_node("/root/Control/"+str(get_node("/root/Control").burglary_target)+"/Inside/Floor"+str(i)).process_mode = Node.PROCESS_MODE_DISABLED

					
		#get_node(str(related_objects[0])+"/Floor"+str(i)).process_mode = Node.PROCESS_MODE_DISABLED

		#for c in get_node(str(related_objects[0])+"/Floor").get_children():
			#for ch in c.get_children():
				#ch.set_deferred("disabled", true)
			#c.set_deferred("disabled", true)
		#get_node(str(related_objects[0])+"/Floor").set_deferred("disabled", true)

func get_all_children(node):
	var nodes : Array = []

	for N in node.get_children():

		if N.get_child_count() > 0:

			nodes.append(N)

			nodes.append_array(get_all_children(N))

		else:

			nodes.append(N)

	return nodes
	
func play_animation(name:String, backwards:bool, save_anim_direction:bool):
	current_animation_clip = "open"

	if uses_original_wld_animation_ranges:
		var target_animation := _wld_close_animation_name if backwards else _wld_open_animation_name
		var target_time := 0.0
		if anim_player.current_animation == target_animation and _wld_clip_is_closing == backwards:
			if anim_player.current_animation_position < anim_player.get_animation(target_animation).length - 0.0001:
				target_time = anim_player.current_animation_position

		_wld_clip_is_closing = backwards
		animation_name = _wld_open_animation_name
		current_animation_clip_length = anim_player.get_animation(target_animation).length
		anim_player.play(target_animation)
		anim_player.seek(target_time, true)
		previous_animation_position = target_time
		if save_anim_direction:
			previous_animation_dir = -1 if backwards else 1
		return

	var clip = ANIMATIONS[current_animation_clip]
	current_animation_clip_length = clip.end / control.FPS

	if(!backwards):
		anim_player.play(animation_name)
		if(save_anim_direction):
			previous_animation_dir = 1
	else:
		anim_player.play_backwards(animation_name)
		if(save_anim_direction):
			previous_animation_dir = -1


func toggle_open_state():
	if uses_original_wld_animation_ranges:
		var should_close := _wld_door_is_open or (current_animation_clip == "open" and not _wld_clip_is_closing)
		play_animation("open", should_close, true)
		return

	if(!is_equal_approx(anim_player.current_animation_position,0.0)):
		play_animation("open", true, true)
	else:
		play_animation("open", false, true)

