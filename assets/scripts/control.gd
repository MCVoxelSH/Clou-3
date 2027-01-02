extends Node3D

#REMINDER using navigation obstacles might be another solution to fix roofs being included in the navmesh 
#REMINDER using nodepath instead of nodes might be useful for accessing nodes like interactable objects
#REMINDER add navigation obstacles for interactables
#REMINDER fix guards being able to spot you through planar colliders
const FPS:= 24.0
const WINDOW_OCCUPIED_ACTOR_MESSAGE := "Someone else is using that right now!"
const WINDOW_OCCUPIED_MESSAGE_MIN_TICKS := 50

@export var debug_mode = false
@export var replay_telemetry_enabled := false
var _replay_telemetry_file: FileAccess = null
var _replay_telemetry_path := ""
var _replay_telemetry_run_id := ""
var _replay_telemetry_panzer_door: Node3D = null
@onready var engine_speed:float = Engine.physics_ticks_per_second
@export var engine_speed_overwrite:float = 60.0

@export var play = false

@export var burglary_target:NodePath
@onready var burglary_target_name:StringName = get_node(burglary_target).name
var burglary_target_node:Node3D

@onready var min_loot = get_node(burglary_target).min_loot

#rewind and play forwards
var backwards = false
var forwards = false

var newpoint:bool
	
var ticks = 0
const Character = preload("res://assets/scripts/character.gd")
const VehicleFactory = preload("res://assets/scripts/vehicle_factory.gd")
const ToolDataScript = preload("res://assets/scripts/tool_data.gd")
const PlanStorageScript = preload("res://assets/scripts/plan_storage.gd")
const PlanLoadDialogScript = preload("res://assets/scripts/UI/plan_load_dialog.gd")

const SFX_LOOP_DIRECTORY := "res://assets/Clou original files/Audio/SFX/SFX_Loop/"
const SFX_ONESHOT_DIRECTORY := "res://assets/Clou original files/Audio/SFX/SFX_OneShot/"
const TOOL_WORK_SFX_BY_ID := {
	"Axe": "Sfx_Work_Axe",
	"Crowbar": "Sfx_Work_General",
	"Drill": "Sfx_Work_Drill",
	#"HandDrill": "Sfx_Work_Kernbohrer",
	"Lockpick": "Sfx_Work_PickLock",
	"SolderingIron": ""
}
const TOOL_WORK_SFX_VOLUME_DB := -7.0

@onready var active_burglar = $Burglar1
@onready var camera_base = $CameraBase
@onready var spring_arm = $CameraBase/SpringArm3D
@onready var spring_arm_length_before_zoom_in = spring_arm.spring_length
var zoom_in_spring_arm_length = 1.5
var _camera: Camera3D
@onready var tool_path = "/Bag/SubViewport/Camera/"

@onready var hover_over_camera = $GUI/SubViewportContainer/SubViewport/HoverOverCamera
var hover_over_timer = 0.0
@onready var subviewport_container = $GUI/SubViewportContainer

@onready var audio_player: AudioStreamPlayer = $AudioStreamPlayer

var _tool_work_sfx_players: Dictionary = {}
var _looping_sfx_stream_cache: Dictionary = {}
var _one_shot_sfx_stream_cache: Dictionary = {}
var _one_shot_sfx_players: Array[Node] = []
var _alarm_sfx_player: AudioStreamPlayer
var _plan_load_dialog

@onready var burglar_switcher = $GUI/BurglarSwitcher
#@onready var _robot := $RobotBase as Character

var active_burglar_index = 1
var number_of_burglars = 0
var number_of_guards = 0
@export var selected_car:Node3D

var guards_are_recording = false

var clicks = 0
var counter = 0
var _cam_rotation_x := 0.0
var _cam_rotation_y := 0.0

var highlighted_object:Node3D = null
var selected_tool:Node3D = null

# Gemeinsamer Rotationswinkel für alle Items im geöffneten Inventar.
var inventory_item_rotation: float = 0.0
var inventory_item_rotation_speed: float = 1.25

var burglar_moved = false

var was_backwards = false		
var was_forwards = false

var previous_slider_value = 0

var recording = false
var pause = true
var play_until_ticks = -1

var query_set_target_position = false
var closest_point_on_navmesh_for_query = Vector3.ZERO

var timescale = 1.0
var actual_timescale = 1.0

# Keep physics callbacks in lockstep with logical replay ticks through the 4x playback limit.
const MAX_REPLAY_PHYSICS_MULTIPLIER := 4.0
var _replay_steps_per_physics_frame := 1.0
var _replay_step_accumulator := 0.0

var object_parent_node:String = ""

var object_durability = 10000
var hearing_base_line  := 75000.0

var noise_threshold = 500.0
#current loudest sound made by burglar
var max_loudness = 0.0

var cash = 0

var was_caught = false
var was_success = false
var caught_message:String = ""
var previous_caught_message = ""

var debug_file = FileAccess.open("user://debug.txt", FileAccess.WRITE)

@export_flags_3d_physics var left_click_collision_layers 

var first_person_mode = false

var direction_changed = false

var skip_to_start_or_end = false
var schedule_replay_save = false
var _quit_after_replay_save := false
#var debug_file2 = FileAccess.open("user://debug2.txt", FileAccess.WRITE)

#decides wether to play idle anim or not
var play_idle_anim_rng = RandomNumberGenerator.new()

var replay_items := {}
# Active switch-use reservations, keyed by switch instance ID.
var _switch_use_reservations: Dictionary = {}
var _window_occupied_actor_message_states: Dictionary = {}

# Node groups are snapshotted once per replay tick instead of repeatedly queried
# while every actor processes the same tick.
var _replay_actor_nodes: Array = []
var _replay_interactable_nodes: Array = []
var _replay_alarm_nodes: Array = []
var _replay_animation_nodes: Array = []
var _replay_noise_listener_nodes: Array = []
var _replay_node_cache_valid := false

var _inspect_floor_window: Node3D = null
var _inspect_disabled_floor := false

# Zusatzinformationen im Burglar Switcher.
var _burglar_switcher_info_layer: CanvasLayer
var _burglar_switcher_info_panel: PanelContainer
var _burglar_switcher_info_name: Label
var _burglar_switcher_info_details: Label

# Casing Mode: pausierte Missionsansicht mit eigener Kamera und Objekt-Auswahl.
var casing_mode := false
var _casing_camera: Camera3D
var _casing_camera_target := Vector3.ZERO
var _casing_camera_distance := 35.0
var _casing_camera_yaw := 0.0
var _casing_camera_pitch := deg_to_rad(42.0)
var _casing_interactables: Array[Node3D] = []
var _casing_selected_index := -1
var _casing_floor_visibility_index := -2
var _casing_routes_visible := false
var _casing_links_visible := false
var _casing_info_layer: CanvasLayer
var _casing_info_panel: PanelContainer
var _casing_info_title: Label
var _casing_info_details: Label
var _casing_index_label: Label
var _casing_route_button: Button
var _casing_link_button: Button
var _casing_sound_button: Button
var _casing_highlight_material: StandardMaterial3D
var _casing_highlighted_meshes: Array[MeshInstance3D] = []
var _casing_previous_overlays: Dictionary = {}
var _casing_link_highlight_material: StandardMaterial3D
var _casing_link_highlighted_meshes: Array[MeshInstance3D] = []
var _casing_link_previous_overlays: Dictionary = {}
var _casing_route_nodes: Array[MeshInstance3D] = []
var _casing_route_action_markers: Array[Sprite3D] = []
var _casing_inspect_icon_texture: Texture2D
var _casing_look_at_icon_texture: Texture2D
var _casing_link_line: MeshInstance3D

func _restore_selected_vehicle_data() -> void:
	if Global.selected_vehicle_data_path.is_empty():
		if not is_instance_valid(selected_car):
			var target_without_selection := get_node_or_null(burglary_target) as Node3D
			if target_without_selection != null:
				selected_car = target_without_selection.get_node_or_null("Outside/Car Schlachters") as Node3D
		if not is_instance_valid(selected_car):
			push_error("No getaway vehicle was selected. Global.selected_vehicle_data_path is empty.")
		return

	if not ResourceLoader.exists(Global.selected_vehicle_data_path):
		push_error("Selected vehicle resource does not exist: " + Global.selected_vehicle_data_path)
		return

	var vehicle_data := load(Global.selected_vehicle_data_path) as VehicleData
	if vehicle_data == null:
		push_error("Could not load selected VehicleData: " + Global.selected_vehicle_data_path)
		return
	if vehicle_data.model == null:
		push_error("Selected VehicleData has no model: " + Global.selected_vehicle_data_path)
		return

	var target := get_node_or_null(burglary_target) as Node3D
	if target == null:
		push_error("Could not find the selected mission for the getaway vehicle: " + str(burglary_target))
		return

	selected_car = VehicleFactory.create_for_mission(target, vehicle_data)
	if not is_instance_valid(selected_car):
		push_error(
			"VehicleFactory failed to create '%s' at '%s'." % [
				vehicle_data.display_name,
				str(target.get_path())
			]
		)
	else:
		print("Selected getaway vehicle ready: " + vehicle_data.display_name)


func _initialize_selected_vehicle_load() -> void:
	if not is_instance_valid(selected_car):
		return

	var initial_load := 0.0
	var original_weights_known := true
	for actor in get_tree().get_nodes_in_group("Actor"):
		if actor.get_parent() != self or actor.is_guard:
			continue

		var character_data := actor.get("data") as CharacterData
		if character_data != null:
			if not character_data.has_original_body_weight:
				if not debug_mode:
					original_weights_known = false
					break
			else:
				initial_load += maxf(character_data.body_weight, 0.0)

		var carried_weight: Variant = actor.get("current_carrying_weight")
		if carried_weight != null:
			initial_load += maxf(float(carried_weight), 0.0)

	if not original_weights_known:
		push_error("Cannot initialize getaway vehicle load: a burglar has no original WLD body weight.")
		initial_load = INF

	selected_car.set("current_load", initial_load)
	print(
		"Initial getaway vehicle load: %.1f / %.1f kg (original crew and tool weights)."
		% [initial_load, float(selected_car.get("max_capacity"))]
	)

func register_initial_replay_items() -> void:
	replay_items.clear()

	for item in get_tree().get_nodes_in_group("ReplayItem"):
		item.replay_id = str(item.get_path())
		replay_items[item.replay_id] = item

func _enter_tree() -> void:
	# Each mission starts from the project's configured physics rate.
	# Replay speed changes are temporary and must not leak into the next scene.
	Engine.physics_ticks_per_second = int(ProjectSettings.get_setting("physics/common/physics_ticks_per_second", 60))
	Engine.max_physics_steps_per_frame = int(ProjectSettings.get_setting("physics/common/max_physics_steps_per_frame", 8))
	Engine.time_scale = 1.0

	# reload_current_scene() restores the packed scene, not the runtime NodePath
	# selected in the Pre-Heist menu. Apply it before @onready references resolve.
	if not Global.custom_mission_scene_path.is_empty():
		var navigation_parent := get_node_or_null("NavigationRegion3D") as Node3D
		if navigation_parent != null and not navigation_parent.has_node(Global.custom_mission_node_name):
			var custom_packed := load(Global.custom_mission_scene_path) as PackedScene
			if custom_packed != null:
				var custom_root := custom_packed.instantiate() as Node3D
				if custom_root != null:
					custom_root.name = Global.custom_mission_node_name
					navigation_parent.add_child(custom_root)
				else:
					push_error("Could not instantiate saved custom mission: " + Global.custom_mission_scene_path)
			else:
				push_error("Could not load saved custom mission: " + Global.custom_mission_scene_path)

	if not Global.mission_target_path.is_empty():
		burglary_target = NodePath(Global.mission_target_path)
		debug_mode = Global.debug_mode

	var selected_mission := get_node_or_null(burglary_target) as Node3D

	# Each burglar uses the matching spawn sphere from the selected mission.
	# Set transforms before Burglar._ready() so start_pos is initialized
	# at the final, mission-authored position.
	var burglar_spawn_transforms: Dictionary = VehicleFactory.get_burglar_spawn_transforms(
		selected_mission,
		self
	)

	var has_saved_crew_setup := Global.crew.size() >= 4
	var disabled_burglars := get_node_or_null("DisabledBurglars") as Node3D

	for slot in range(4):
		var burglar_name := "Burglar%d" % (slot + 1)
		var burglar := get_node_or_null(burglar_name) as Node3D
		if burglar == null and disabled_burglars != null:
			burglar = disabled_burglars.get_node_or_null(burglar_name) as Node3D
		if burglar == null:
			continue

		if has_saved_crew_setup:
			var selected_character: CharacterData = Global.crew[slot]
			if selected_character == null:
				if disabled_burglars != null and burglar.get_parent() != disabled_burglars:
					burglar.reparent(disabled_burglars)
				burglar.visible = false
				burglar.process_mode = Node.PROCESS_MODE_DISABLED
				continue

			if burglar.get_parent() != self:
				burglar.reparent(self)
			burglar.visible = true
			burglar.process_mode = Node.PROCESS_MODE_INHERIT
			burglar.set("data", selected_character)

		burglar.set("slot", slot)
		var spawn_marker := selected_mission.get_node_or_null(
			"MissionStart/BurglarSpawns/Burglar%dSpawn" % (slot + 1)
		) as Node3D
		if spawn_marker != null:
			burglar.set("starting_floor", int(spawn_marker.get_meta("starting_floor", 0)))
			burglar.set("starts_inside", bool(spawn_marker.get_meta("starts_inside", false)))

		if burglar_spawn_transforms.has(slot):
			var spawn_transform: Transform3D = burglar_spawn_transforms[slot]
			burglar.transform = spawn_transform


func _ready() -> void:
	Global.control = self
	casing_mode = Global.casing_mode

	register_initial_replay_items()

	burglary_target_node = get_node(burglary_target)
	_restore_selected_vehicle_data()
	_initialize_selected_vehicle_load()

	
	Engine.max_physics_steps_per_frame = 1000
	
	play_idle_anim_rng.randomize()
	#connect signals
	$GUI/PauseMenu/CloseMissionMenu.button_up.connect(_on_close_mission_menu_button_up)
	$GUI/PauseMenu/QuitMission.button_up.connect(_on_quit_mission_button_up)
	$GUI/PauseMenu/RestartMission.button_up.connect(_on_restart_mission_button_up)
	$GUI/PauseMenu/LoadPlan.button_up.connect(_on_load_plan_button_up)
	$GUI/PauseMenu/SavePlan.button_up.connect(_on_save_plan_button_up)
	$GUI/PauseMenu/ExecutePlan.button_up.connect(_on_execute_plan_button_up)
	$GUI/PauseMenu/QuitMission/QuitMissionConfirmationDialog.confirmed.connect(_on_quit_mission_confirmation_dialog_confirmed_button_up)
	$GUI/PauseMenu/QuitMission/QuitMissionConfirmationDialog.canceled.connect(_on_quit_mission_confirmation_dialog_canceled_button_up)
	$GUI/PauseMenu/AudioSettings/MuteSound.button_up.connect(_on_mute_sound_button_up)

	audio_player.process_mode = Node.PROCESS_MODE_ALWAYS
	_apply_music_mute_state()
	_apply_sfx_mute_state()
	_update_audio_settings_buttons()

	
	if Global.debug_mode:
		debug_mode = true
	elif not OS.has_feature("editor"):
		debug_mode = false
	Global.debug_mode = debug_mode

	_initialize_replay_telemetry()
	
	#if(debug_mode):
		#$DebugSphere.visible = true
	
	# Die Pre-Heist-Musik darf nur im Casing Mode weiterlaufen.
	# Beim eigentlichen Heist wird sie beendet, bevor der Missionssoundtrack startet.
	if not casing_mode and is_instance_valid(Global.pre_heist_music_player):
		Global.pre_heist_music_player.stop()
		Global.pre_heist_music_player.queue_free()
		Global.pre_heist_music_player = null

	if(Global.execute_plan):
		play = true
		Global.musicProgress = 0.0
		play_music("res://assets/Clou original files/Audio/Music/Track04.ogg")
	elif not casing_mode:
		play_music(str(get_node(burglary_target).music_track.resource_path))

	if Global.load_replay:
		# A saved replay is loaded into the actors, but remains paused.
		# The player can inspect, scrub or start it manually.
		play = false
		pause = true

	if(play):
		pause = false
		
		
	for actor in get_tree().get_nodes_in_group("Actor"):
		#REMINDER this needs to be changed later, as burglars will probably not be in the main scene under "Control" anymore
		if(actor.get_parent() == self || actor.is_guard):
			if(!actor.is_guard):
				number_of_burglars += 1
				actor.filepath_addon = str(number_of_burglars)
				var mesh = actor.mesh_root.duplicate()
				mesh.set_script(load("res://assets/Scenes/Items/item.gd"))
				
				var switcher_anim_player := mesh.find_child("AnimationPlayer", true, false) as AnimationPlayer
				mesh.set_meta("switcher_source_actor", actor)
				mesh.set_meta("switcher_anim_player", switcher_anim_player)
				switcher_anim_player.current_animation = "Take 001"	
				
				var area = actor.burglar_area.duplicate()
				area.input_ray_pickable = true
				area.mouse_entered.connect(mesh._on_area_3d_mouse_entered)
				area.mouse_exited.connect(mesh._on_area_3d_mouse_exited)
				area.mouse_entered.connect(_on_burglar_switcher_preview_mouse_entered.bind(actor))
				area.mouse_exited.connect(_on_burglar_switcher_preview_mouse_exited)
				mesh.add_child(area)
				mesh.add_to_group("burglar_in_burglar_switcher")
				mesh.object_type = 10
				
				for c in mesh.get_all_children(mesh):
					if(c is MeshInstance3D):
						var count = c.get_surface_override_material_count()
						for i in range(count):
							var mesh_material = c.get_active_material(i).duplicate()
							mesh_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
							c.set_surface_override_material(i, mesh_material)
							c.layers = 2
							
								
				mesh.scale *= 0.4
				mesh.visible = false
				burglar_switcher.get_child(0).get_child(0).add_child(mesh)
			else:
				if(actor.owner and actor.owner.name != burglary_target_name):
					actor.visible = false
					actor.process_mode = Node.PROCESS_MODE_DISABLED
					continue
				else:
					number_of_guards += 1
					# Guard replay files use guard-only numbering (Guard1, Guard2, ...).
					actor.filepath_addon = str(number_of_guards)
				actor.reparent(self)
				
				if(actor.record_guard):
					guards_are_recording = true
			
			if not actor.is_guard:
				actor.load_replay()

		
	# Load guards only after the complete actor setup is known.
	# Their replay suffixes use guard-only numbering (Guard1, Guard2, ...).
	for guard in get_tree().get_nodes_in_group("Actor"):
		if guard.is_guard and guard.get_parent() == self:
			guard.load_replay()

	#if(play):
		#$SliderBackground/HSlider.set_min(0.0)
	var child_node = $CameraBase
	#child_node.update_camera()
	remove_child(child_node)
	active_burglar.add_child(child_node)
	_camera = get_node(active_burglar.name+"/CameraBase/SpringArm3D/Camera3D")
	
	#since burglars are outside everytime we can call this method at the start
	enable_spring_arm()
	await get_tree().physics_frame
	_snap_selected_vehicle_to_ground()
	_snap_burglars_to_ground()

	# Bake only after the vehicle has reached its final ground position.
	# Otherwise its navigation obstacle can be baked at the spawn marker's
	# old height and leave the ground underneath the vehicle walkable.
	var should_bake_navigation_mesh := not Global.custom_mission_scene_path.is_empty()
	if not Global.selected_vehicle_data_path.is_empty() and is_instance_valid(selected_car):
		should_bake_navigation_mesh = true

	var navigation_parent := get_node_or_null("NavigationRegion3D") as NavigationRegion3D
	if navigation_parent != null and should_bake_navigation_mesh:
		navigation_parent.bake_navigation_mesh()
		await navigation_parent.bake_finished

	_create_burglar_switcher_info_ui()

	if casing_mode:
		_initialize_casing_mode()
	else:
		floor_visibility_check.change_visibility(active_burglar, null, false)


func _snap_selected_vehicle_to_ground() -> void:
	if not is_instance_valid(selected_car) or selected_car.is_queued_for_deletion():
		return

	var world := get_world_3d()
	if world == null:
		return

	var ground_collision_mask = left_click_collision_layers
	if ground_collision_mask == 0:
		ground_collision_mask = 0xFFFFFFFF

	var query_position := selected_car.global_position
	var query := PhysicsRayQueryParameters3D.create(
		query_position + Vector3.UP * 1000.0,
		query_position - Vector3.UP * 1000.0
	)
	query.collision_mask = ground_collision_mask
	query.collide_with_areas = false
	query.collide_with_bodies = true

	var excluded_rids: Array[RID] = []
	var vehicle_body := selected_car.get_node_or_null("StaticBody3D") as StaticBody3D
	if vehicle_body != null:
		excluded_rids.append(vehicle_body.get_rid())
	query.exclude = excluded_rids

	var hit := world.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		push_warning(
			"Could not find ground below the getaway vehicle; keeping its configured spawn height."
		)
		return

	var visual_bottom_y := _get_world_visual_bottom_y(selected_car)
	if is_inf(visual_bottom_y):
		push_warning(
			"Could not measure the getaway vehicle's visual bounds; keeping its configured spawn height."
		)
		return

	var grounded_position := selected_car.global_position
	grounded_position.y += float(hit["position"].y) - visual_bottom_y + 0.02
	selected_car.global_position = grounded_position

	print(
		"Grounded getaway vehicle '%s' at %s." % [
			String(selected_car.get_meta("selected_vehicle_data_path", selected_car.name)),
			str(selected_car.global_position)
		]
	)


func _get_world_visual_bottom_y(root: Node3D) -> float:
	var found_visual := false
	var lowest_y := INF
	var pending: Array[Node] = [root]

	while not pending.is_empty():
		var current = pending.pop_back()
		if current is VisualInstance3D:
			var visual := current as VisualInstance3D
			var world_bounds := visual.global_transform * visual.get_aabb()
			if world_bounds.size.length_squared() > 0.000001:
				if not found_visual or world_bounds.position.y < lowest_y:
					lowest_y = world_bounds.position.y
					found_visual = true

		for child in current.get_children():
			pending.append(child)

	return lowest_y if found_visual else INF


func _snap_burglars_to_ground() -> void:
	var world := get_world_3d()
	if world == null:
		return

	var ground_collision_mask = left_click_collision_layers
	if ground_collision_mask == 0:
		ground_collision_mask = 0xFFFFFFFF

	var excluded_rids: Array[RID] = []
	if is_instance_valid(selected_car):
		var vehicle_body := selected_car.get_node_or_null("StaticBody3D") as StaticBody3D
		if vehicle_body != null:
			excluded_rids.append(vehicle_body.get_rid())

	var space_state := world.direct_space_state
	for slot in range(4):
		var burglar := get_node_or_null("Burglar%d" % (slot + 1)) as Node3D
		if burglar == null or burglar.is_queued_for_deletion():
			continue

		var spawn_position := burglar.global_position
		var query := PhysicsRayQueryParameters3D.create(
			spawn_position + Vector3.UP * 1000.0,
			spawn_position - Vector3.UP * 1000.0
		)
		query.collision_mask = ground_collision_mask
		query.collide_with_areas = false
		query.collide_with_bodies = true
		query.exclude = excluded_rids

		var hit := space_state.intersect_ray(query)
		if hit.is_empty():
			push_warning(
				"Could not find ground below Burglar%d; keeping the configured spawn height." % (slot + 1)
			)
			continue

		var bottom_offset := _get_character_visual_bottom_offset(burglar)
		var grounded_position := spawn_position
		grounded_position.y = float(hit["position"].y) - bottom_offset + 0.02
		burglar.global_position = grounded_position

		var mesh_root := burglar.get_node_or_null("Robot") as Node3D
		if mesh_root != null:
			burglar.set("start_pos", mesh_root.global_position)
			burglar.set("desired_global_position", mesh_root.global_position)


func _get_character_visual_bottom_offset(character: Node3D) -> float:
	var robot := character.get_node_or_null("Robot") as Node3D
	if robot == null:
		return 0.0

	var found_visual := false
	var lowest_y := 0.0
	var pending: Array[Node] = [robot]
	while not pending.is_empty():
		var current = pending.pop_back()
		if current is VisualInstance3D:
			var visual := current as VisualInstance3D
			var relative_transform := character.global_transform.affine_inverse() * visual.global_transform
			var bounds := visual.get_aabb() * relative_transform
			if bounds.size.length_squared() > 0.000001:
				if not found_visual or bounds.position.y < lowest_y:
					lowest_y = bounds.position.y
					found_visual = true

		for child in current.get_children():
			pending.append(child)

	return lowest_y if found_visual else 0.0


func _process(delta: float) -> void:
	if casing_mode:
		_update_casing_camera(delta)
		return

	# Alle Inventar-Items teilen sich einen globalen Rotationswinkel.
	if active_burglar.bag.shown || burglar_switcher.shown:
		inventory_item_rotation = fposmod(
			inventory_item_rotation - delta * inventory_item_rotation_speed,
			TAU
		)

	if(selected_tool):	
		selected_tool.global_position = _camera.project_position(get_viewport().get_mouse_position(), 3.0)
	
	if(Input.is_action_just_pressed("debug_toggle")):
			#if(engine_speed != engine_speed_overwrite):
			#	engine_speed = engine_speed_overwrite 
			#else:
			#	engine_speed = 60.0
			#change_game_speed(previous_slider_value)
			debug_mode = !debug_mode
			Global.debug_mode = debug_mode
	
	if(debug_mode):
		
		if(Input.is_action_pressed("go_back_one_tick")):
			if(ticks > 0):
				_on_h_slider_value_changed(-1.0)
				play_until_ticks = ticks - 1
		if(Input.is_action_pressed("go_forward_one_tick")):
			if(ticks != active_burglar.replay.size() -1):
				_on_h_slider_value_changed(1.0)
				play_until_ticks = ticks + 1
				
	if(active_burglar.is_guard):
		if(active_burglar.record_guard || debug_mode):
			if(Input.is_action_just_released("switch_to_next_interaction")):
				active_burglar.selected_interaction += 1
		
			if(Input.is_action_just_released("switch_to_previous_interaction")):
				active_burglar.selected_interaction -= 1
			
			#CTRl+ALT
			if(Input.is_action_just_released("finalize_guard_replay")):
				active_burglar.finalize_guard_replay = true
	
	if(Input.is_action_just_pressed("play")):
		_on_play_button_button_up()
	
	if(Input.is_action_just_pressed("first_person_mode")):
		spring_arm_length_before_zoom_in = spring_arm.spring_length
		spring_arm.spring_length = 0.0
		active_burglar.mesh_root.visible = false
		first_person_mode = true
		
	if(Input.is_action_just_released("first_person_mode")):
		spring_arm.spring_length = spring_arm_length_before_zoom_in
		first_person_mode = false
		active_burglar.mesh_root.visible = true
		

	if(!burglar_switcher.shown):
		if(Input.is_action_just_released("ui_focus_next")):
			var index = active_burglar_index + 1
			if(index > number_of_burglars + number_of_guards):
				index = 1
			switch_to_actor(index)
		if(Input.is_action_just_pressed("switch_to_burglar1")):
			switch_to_actor(1)
		if(Input.is_action_just_pressed("switch_to_burglar2")):
			switch_to_actor(2)		
		if(Input.is_action_just_pressed("switch_to_burglar3")):
			switch_to_actor(3)		
		if(Input.is_action_just_pressed("switch_to_burglar4")):
			switch_to_actor(4)		
	
	if(Input.is_action_just_pressed("toggle_pause")):
		_on_pause_button_button_up()
	
	if(Input.is_action_just_pressed("fast_forward")):
		#REMINDER need to change this later, this is just a temporary solution
		#selected_tool = active_burglar.bag.get_child(0)
		pass
	
	if(Input.is_action_just_pressed("rewind")):
		#REMINDER need to change this later, this is just a temporary solution
		#selected_tool = null
		pass

func _physics_process(delta: float) -> void:
	if casing_mode:
		_stop_all_tool_work_sfx()
		return

	if(active_burglar.is_guard):
		if(active_burglar.finalize_guard_replay):
			active_burglar.set_target_position(active_burglar.start_pos,true)
			pause = false
			play = false
			active_burglar.finalize_guard_replay = false
		#if(query_set_target_position):
			#active_burglar.set_target_position(closest_point_on_navmesh_for_query,true)
			#query_set_target_position = false
	
	#TODO I disabled it because it didn't work anymore, maybe I want to reenable it later if I fix it
	if(Global.load_replay):
		#var highest_ticks = 0
		#for actor in get_tree().get_nodes_in_group("Actor"):
			#if(actor.replay.size() > 0 && !actor.is_guard):
				#if(actor.replay[actor.replay.size()-1][0] > highest_ticks && !actor.is_guard):
					#highest_ticks = actor.replay[actor.replay.size()-1][0]
				#
		#pass
		#while(ticks != highest_ticks):
			#do_replay()
		Global.load_replay = false
		
			
	#FIXME this is not currently working aswell as in line 324
	if(play_until_ticks != -1):
		if(ticks == play_until_ticks):
			play_until_ticks = -1
			_on_h_slider_value_changed(0.0)
			pause_recording()
			_stop_all_tool_work_sfx()
			RenderingServer.render_loop_enabled = true
			return
								
	
	if(!pause):
		var replay_steps_remaining := _get_replay_steps_for_physics_frame()
		var replay_tick_delta := 1.0 / maxf(engine_speed, 1.0)

		while(replay_steps_remaining > 0 && (caught_message == "" || !Global.execute_plan)):
			var was_skipping_to_target: bool = skip_to_start_or_end
			do_replay()

			if(!pause):
				update_interactables(replay_tick_delta)
				resume_animations()
				if Global.execute_plan and replay_telemetry_enabled:
					_write_panzer_replay_sample()
				if _should_trace_replay_actor(active_burglar):
					_write_replay_telemetry("replay_tick", active_burglar)
			else:
				pause_animations()

			if(skip_to_start_or_end && ticks == play_until_ticks):
				skip_to_start_or_end = false

			var replay_save_completed := false
			if(schedule_replay_save):
				var all_burglars_are_at_final_replay_position = true
				for actor in get_tree().get_nodes_in_group("Actor"):
					if(!actor.is_guard && !actor.replay.is_empty()):
						if(actor.id != actor.replay.size()-1):
							all_burglars_are_at_final_replay_position = false

				if(all_burglars_are_at_final_replay_position):
					replay_save_completed = true
					schedule_replay_save = false
					_save_replay()
					if _quit_after_replay_save:
						quit_plan()
						return
					RenderingServer.render_loop_enabled = true
					_on_h_slider_value_changed(0.0)
					_on_play_button_button_up()
					_on_pause_button_button_up()

			if(play_until_ticks != -1 && ticks == play_until_ticks):
				play_until_ticks = -1
				_on_h_slider_value_changed(0.0)
				pause_recording()
				# Fast replay can jump over the small stair trigger Area3D.
				# Determine the final floor from the geometry below the burglar first.
				_update_burglar_floors_from_positions()
				floor_visibility_check.change_visibility(active_burglar, null, false)
				RenderingServer.render_loop_enabled = true
				break

			if(replay_save_completed || pause || (caught_message != "" && Global.execute_plan)):
				break

			# Skip-to-target operations intentionally run until their target is reached.
			if(was_skipping_to_target && !skip_to_start_or_end):
				break

			if(!skip_to_start_or_end):
				replay_steps_remaining -= 1
	else:
		pause_animations()

	_update_tool_work_sfx()
	
				
	#if(!active_burglar/NavigationAgent3D.is_navigation_finished()):
		#ticks +=1
		
	
		#_robot.set_target_position(active_burglar.replay[currentid][1],false)
		

func _unhandled_input(event: InputEvent):
	if casing_mode:
		_handle_casing_input(event)
		return

	if event is InputEventMouseButton && event.button_index == MOUSE_BUTTON_WHEEL_UP && !active_burglar.is_zoomed_onto_object && !active_burglar.bag.shown && !burglar_switcher.shown:
		
		var camera_offset = 0.5
		
		if(get_node(active_burglar.name+"/CameraBase/SpringArm3D").spring_length > 3):
			get_node(active_burglar.name+"/CameraBase/SpringArm3D").spring_length -= camera_offset
		
		if(selected_tool):	
			selected_tool.global_position = get_viewport().get_camera_3d().project_position(event.global_position, 3.0)
		
	if event is InputEventMouseButton && event.button_index == MOUSE_BUTTON_WHEEL_DOWN && !active_burglar.is_zoomed_onto_object && !active_burglar.bag.shown && !burglar_switcher.shown:
		
		#var camera_offset = get_node(active_burglar.name+"/CameraBase").position - get_node(active_burglar.name+"/CameraBase/SpringArm3D/Camera3D").position
		
		var camera_offset = -0.5
		
		if(get_node(active_burglar.name+"/CameraBase/SpringArm3D").spring_length < 15):
			get_node(active_burglar.name+"/CameraBase/SpringArm3D").spring_length -= camera_offset

		if(selected_tool):	
			selected_tool.global_position = get_viewport().get_camera_3d().project_position(event.global_position, 3.0)
	
	#REMINDER this is for when selecting an option while hovering over an interactable
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.is_released():
		
		if(play_until_ticks != -1):
			return
		
		if(Global.execute_plan || !recording || active_burglar.bag.shown || burglar_switcher.shown || burglar_switcher.shown):
			return
		
		if(active_burglar.replay.size() > 0):
			if(active_burglar.replay[active_burglar.id][2] == "moveinsidecar"):
				return
		
		var closest_point_on_navmesh:Vector3
		
		if(highlighted_object != null):
			if(!highlighted_object.is_in_group("Item")):
				
				var dir:Vector3= GlobalFunctions.get_interaction_forward(highlighted_object)
				
				#var modifier = 1
				#
				if(highlighted_object.object_type == 0 || highlighted_object.object_type == 4 || highlighted_object.object_type == 6):
					if (is_equal_approx(abs(dir.x),1.0)):
						if(active_burglar.global_position.x < highlighted_object.global_position.x):
							dir *= -1
					else:
						if(active_burglar.global_position.z > highlighted_object.global_position.z):
							dir *= -1
				#
				
				elif(highlighted_object.object_type == 1):
					if(active_burglar.inside):
						dir = -dir
				#####if(closest_point_on_navmesh.z)
					#if(active_burglar.inside):
						#closest_point_on_navmesh = highlighted_object.global_position - highlighted_object.global_transform.basis.z 
					#else:
						#closest_point_on_navmesh = highlighted_object.global_position + highlighted_object.global_transform.basis.z
				#else:#if(highlighted_object.object_type != 0 && highlighted_object.object_type != 1):
				
				 
				if(highlighted_object.object_type != 6):
					closest_point_on_navmesh = highlighted_object.global_position + dir
				else:
					closest_point_on_navmesh = highlighted_object.global_position + dir

				var depositing_selected_item_in_car:bool = (
					selected_tool != null
					and highlighted_object.object_type == 6
				)
				active_burglar.set_target_position(closest_point_on_navmesh,true)
				$GUI/PlayButton.set_button_icon(load("res://assets/Textures/GUI/Play_Button_Red_Playing.png"))
				pause = false
				play = false
				
				$GUI/InteractionButtons.visible = false
				
				highlighted_object = null
				if(selected_tool):
					selected_tool.visible = false
					selected_tool.area.process_mode = (
						ProcessMode.PROCESS_MODE_DISABLED
						if depositing_selected_item_in_car
						else ProcessMode.PROCESS_MODE_INHERIT
					)
					if not depositing_selected_item_in_car:
						selected_tool = null

	
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.is_pressed():
		
		if(active_burglar.bag.shown || burglar_switcher.shown):
			return
		
		if(highlighted_object != null && active_burglar.bag.shown):
			active_burglar.bag.shown = false

		if(Global.execute_plan || !recording || active_burglar.bag.shown || burglar_switcher.shown):
			return

		#_on_h_slider_value_changed(1.0)
	
		if(active_burglar.replay.size() > 0):
			if(active_burglar.replay[active_burglar.id][2] == "moveinsidecar"):
				return
			
			if (play_until_ticks != -1):
				return
			if((active_burglar.replay[active_burglar.id][2] == "open" || active_burglar.replay[active_burglar.id][2] == "use" || active_burglar.replay[active_burglar.id][2] == "movethroughwindow") && (active_burglar.replay[active_burglar.id][0] == -1 || active_burglar.id != active_burglar.replay.size() -1) && active_burglar.replay[active_burglar.id][0] != ticks):
				if(active_burglar.replay[active_burglar.id+1][2] != "move"):
					play_until_ticks = ticks - 1
					for i in range (active_burglar.id, active_burglar.replay.size()):
						if(active_burglar.replay[i][2] == "open" || active_burglar.replay[i][2] == "use" || active_burglar.replay[i][2] == "movethroughwindow"):
							play_until_ticks += 1
								
					_on_play_button_button_up()
					return				
#						

		if(highlighted_object != null):
			if(!highlighted_object.is_in_group("Item")):
				pause = true
				pause_animations()
				play = false
				if(!active_burglar.is_guard):
					if(!selected_tool):	
							$GUI/InteractionButtons.visible = true
							$GUI/InteractionButtons.global_position = get_viewport().get_camera_3d().unproject_position(highlighted_object.global_position)
					active_burglar.selected_interaction = 1
			else:
				selected_tool = highlighted_object
				active_burglar.bag.shown = false
		
		var closest_point_on_navmesh:Vector3
		
		if(true):
			
					# Get closest point on navmesh for the current mouse cursor position.
			var mouse_cursor_position = event.position
			
			
			var space_state = get_world_3d().direct_space_state
			
			var camera_ray_length := 1000.0
						
			var query = PhysicsRayQueryParameters3D.create(_camera.global_position,_camera.global_position + _camera.project_ray_normal(mouse_cursor_position) * camera_ray_length)
			
			for a in get_tree().get_nodes_in_group("Actor"):
				query.exclude = [a]
	
			query.collision_mask = left_click_collision_layers
			
			var result = space_state.intersect_ray(query)#actor.ray.get_collider()	
			var pos
			
			if(result):
				pos = result.position
			else:
				pos = active_burglar.global_position
				
		
			#var camera_ray_start := _camera.project_ray_origin(mouse_cursor_position)
			#var camera_ray_end := camera_ray_start + _camera.project_ray_normal(mouse_cursor_position) * camera_ray_length

			closest_point_on_navmesh = NavigationServer3D.map_get_closest_point(
				get_world_3d().navigation_map,
				pos
				)
		
			
		
		if(highlighted_object == null):
			if(active_burglar.is_zoomed_onto_object):
				active_burglar.is_zoomed_onto_object = false
				for object in get_tree().get_nodes_in_group("Interactable"):
					if(object.owner and object.owner.name == burglary_target_name):
						if(object.object_type != 4):
							object.area.process_mode = Node.PROCESS_MODE_INHERIT
						
				camera_base.global_position = active_burglar.camera_position_before_zoom_onto_object
				camera_base.global_rotation = active_burglar.camera_rotation_before_zoom_onto_object
				spring_arm.spring_length = spring_arm_length_before_zoom_in
				if(active_burglar.replay[active_burglar.id][2] != "moveinsidecar"):
					active_burglar.mesh_root.visible = true
				return
					
			
		#query_set_target_position = true
		#closest_point_on_navmesh_for_query = closest_point_on_navmesh
		if(highlighted_object == null):
			active_burglar.set_target_position(closest_point_on_navmesh,true)
			$GUI/PlayButton.set_button_icon(load("res://assets/Textures/GUI/Play_Button_Red_Playing.png"))
			#if(debug_mode):
				#$DebugSphere.global_position = closest_point_on_navmesh
			pause = false
			play = false
		

	elif (event is InputEventMouseMotion):
		if(((event.button_mask & (MOUSE_BUTTON_MASK_MIDDLE + MOUSE_BUTTON_MASK_RIGHT)) || first_person_mode)  && !active_burglar.is_zoomed_onto_object):
			if(!active_burglar.bag.shown && !burglar_switcher.shown):
				_cam_rotation_x -= event.relative.x * 0.005
				_cam_rotation_y += event.relative.y * 0.005
				
				_cam_rotation_y = clamp(_cam_rotation_y, -.3,.75)
				
				get_node(active_burglar.name+"/CameraBase").rotation.y = _cam_rotation_x
				get_node(active_burglar.name+"/CameraBase").rotation.x = _cam_rotation_y
				
				#Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
			#else:
				#if(!first_person_mode):
					#Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)			


	

func _refresh_replay_node_cache() -> void:
	_replay_actor_nodes = get_tree().get_nodes_in_group("Actor")
	_replay_interactable_nodes = get_tree().get_nodes_in_group("Interactable")
	_replay_alarm_nodes = get_tree().get_nodes_in_group("Alarm")
	_replay_animation_nodes = (
		_replay_interactable_nodes
		+ _replay_actor_nodes
		+ get_tree().get_nodes_in_group("moving")
	)

	_replay_noise_listener_nodes.clear()
	for actor in _replay_actor_nodes:
		if actor.is_guard:
			_replay_noise_listener_nodes.append(actor)
	for obj in _replay_interactable_nodes:
		if obj.object_type == 9:
			_replay_noise_listener_nodes.append(obj)

	_replay_node_cache_valid = true


func _get_replay_animation_nodes() -> Array:
	if _replay_node_cache_valid:
		return _replay_animation_nodes

	return (
		get_tree().get_nodes_in_group("Interactable")
		+ get_tree().get_nodes_in_group("Actor")
		+ get_tree().get_nodes_in_group("moving")
	)


func do_replay():
	
	_refresh_replay_node_cache()
	check_success()
	if was_success:
		return
	
	#for interactable in _replay_interactable_nodes:
		#interactable.process_interactable()
		
		
	#if(pause):
		#for object in _replay_interactable_nodes:
			#if(object.anim_player):
				#object.anim_player.pause()
	#else:
		#for object in _replay_interactable_nodes:
			#if(object.anim_player):
				#object.play_animation("Action", false)
		
	
	burglar_moved = false
	var any_burglar_has_replay_remaining := false
	for replay_actor in _replay_actor_nodes:
		if (
			replay_actor.is_guard
			or replay_actor.get_parent() != self
			or replay_actor.replay.is_empty()
			or _is_actor_stopped_at_failed_doorcheck(replay_actor)
		):
			continue
		if replay_actor.id < replay_actor.replay.size() - 1:
			any_burglar_has_replay_remaining = true
			break
		
	#check_and_fix_id()
	
	if(!backwards && !was_backwards):
		for actor in _replay_actor_nodes:
			#actor.replay.size() > 0 &&
			if(actor.id < actor.replay.size()):
				if(actor.id < actor.replay.size()-1):
					#TODO think about the >=, I changed it from == so that when a burglar is late they also move
					if(((ticks >= actor.replay[actor.id][0] || actor.replay[actor.id][0] == -1) && !was_forwards)|| (actor.is_guard && (ticks%(actor.max_ticks+1) >=  actor.replay[actor.id][0]) || (-1 ==  actor.replay[actor.id][0]))):	
											
						if (
							actor == active_burglar
							and not forwards
							and not _is_actor_stopped_at_failed_doorcheck(actor)
						):
							burglar_moved = true
						#print("id: " + str(active_burglar.id))
						var replay_entry_can_advance: bool = true
						if actor.replay[actor.id][2] == "doorcheck":
							replay_entry_can_advance = (
								actor.replay[actor.id].size() > 3
								and bool(actor.replay[actor.id][3])
							)

						if(!actor.is_opening && !actor.is_waiting && replay_entry_can_advance):
							actor.id += 1
							actor.last_ticks = ticks	
							#if(!actor.last_ticks.is_empty()):
								#if(forwards && actor.last_ticks[actor.last_ticks_index+1] == ticks):
									#actor.last_ticks_index += 1	
					
	if(backwards):
		for obj in _replay_interactable_nodes:
			obj.replay_door_animation()
			
	#REMINDER I split this and unsplit it again, hopefully it doesn't cause issues, then I can merge it again		
	if(!pause):
		if(backwards && ticks > 0):
			ticks -= 1
		elif((burglar_moved || (play && (recording || any_burglar_has_replay_remaining || schedule_replay_save)) || Global.load_replay || Global.execute_plan || forwards|| active_burglar.is_opening || active_burglar.is_waiting) && !backwards && !was_backwards):
			ticks += 1
		else:
			pause_recording()
	#TODO is this correct?
	else:
		pause_animations()
		
				
	#print_current_position_info()			
	
	
	#if($RobotBase.replay.size() > 0 && id!= currentid):
		#if($RobotBase.global_position == $RobotBase.replay[id][1]):
			#if(!backwards):
				#currentid +=1
			#else:
				#currentid -=1
	#print(delta)
	
	#FIXME this was commented out, but is probably important
	#if(active_burglar.id >= active_burglar.replay.size()):
		#active_burglar.id = active_burglar.replay.size()-1
		#if(active_burglar.id < 0):
			#active_burglar.id = 0
	max_loudness = 0.0
	
	#main part, this is where according to the current actor id (index in replay array) actions are performed
	for actor in _replay_actor_nodes:		
		actor.progress_bar.visible = false
		
		if(((actor.id < actor.replay.size()) || (backwards && actor.id < actor.replay.size()))  && actor.id != -1):
			
			#TODO hmm
			#if(!backwards && !forwards && !play && !load_replay):#actor.replay[actor.id][0]!= ticks):
				#actor.replay[actor.id][0]= ticks
				
				
			#var CMP_EPSILON = 0.00001
			
	#
			#var from = active_burglar.global_position
			#var to:Vector3
			#var vec:Vector3
			#if(true): 
				#to = active_burglar.replay[active_burglar.id][1]
				#vec = to
				##print("distance: " +str((to - from).length()))
	#
			#var ministep:Vector3
			#if(true):
				#newpoint = false
				##print("to: " +str(to))
				#while(vec != from):
					#
					#var diff = from - vec
					#var length = diff.length()
					#
					#ministep = from - vec
					##print("ministep length: " + str(ministep.length()))
					#
					#vec = from if length <= active_burglar.character_speed || length < CMP_EPSILON else vec + diff / length * active_burglar.character_speed
					#
					##print("vec: " + str(vec))
					##active_burglar.global_position = vec
					##pass
				#active_burglar.global_position -= ministep
			#else:
			if(actor.name == "Burglar1"):
				pass
			
					
			if(backwards):
				replay_backwards(actor)
			#forward direction		
			else:
				replay_forwards(actor)
				

			
			#if(actor.object_that_is_being_interacted_with):
				#print(actor.name + ", object in interaction: " + actor.object_that_is_being_interacted_with.name)
			
	#if((backwards && ticks > 0) || active_burglar.id != active_burglar.currentid && active_burglar.id != -1):		
		#counter += 1
		#if(!backwards):
			##for actor in _replay_actor_nodes:
				##if(actor != active_burglar):
					##actor.currentid +=1
			#ticks +=1
		#else:
			#ticks -=1
		if(!actor.replay.is_empty()):
			if(ticks != actor.replay[actor.id][0] && actor.replay[actor.id][0] != -1):
				if(actor.anim_player):	
					if(!pause):
						actor.previous_animation_position = actor.anim_player.current_animation_position
						#if(play_idle_anim_rng.randi_range(1,1000) > 999):
						if(backwards):
							actor.play_animation("idle", true, true)
						else:
							actor.play_animation("idle", false, true)
		else:
			#if(play_idle_anim_rng.randi_range(1,1000) > 999):
			if(backwards):
				actor.play_animation("idle", true, true)
			else:
				actor.play_animation("idle", false, true)					
	
	if(backwards):						
		for actor in _replay_actor_nodes:
			if(actor.replay.size()>0):
				if(actor.id != -1): #&&  actor.global_position.is_equal_approx(actor.replay[actor.id][1])):
					#backwards = false
					#newpoint = true
					#print("id: " + str(active_burglar.id))
					#print("ticks: " + str(ticks))
					#active_burglar.currentid +=1
					#active_burglar.id += 0
					#if(actor.replay[actor.id][0] >= ticks):
						#while(actor.replay[actor.id][0] != ticks-1 && actor.id != -1):
							#actor.id -=1
							#actor.currentid -=1
					
							
					#TODO is <= correct or is == better?
					if(ticks <= actor.last_ticks && (ticks <= actor.replay[actor.id][0] -1 || actor.replay[actor.id][0] == -1)||(actor.is_guard && ((ticks%(actor.max_ticks+1) <=  actor.replay[actor.id][0] -1) || (-1 ==  actor.replay[actor.id][0])))):#(ticks == actor.replay[actor.id][0] || actor.replay[actor.id][0] == -1)

						if(actor.name == "Burglar1"):
							if(actor.id == 620):
								pass
							pass#print(actor.last_ticks)
						if(!actor.is_opening && !actor.is_waiting && actor.id != 0):

							actor.id -= 1

							actor.currentid -= 1
		
						#else:
							#if(actor.name != "Burglar3"):
								#print("name: " + actor.name)
								#print("value at id " + str(actor.id) + ": "+ str(actor.replay[actor.id][0]))
								#print("ticks: "+ str(ticks))
								
						

		
		
	$GUI/NoiseLevelProgessBar.visible = false		
			
	for actor in _replay_actor_nodes:
		if (actor.progress_bar.visible):
			$GUI/NoiseLevelProgessBar.visible = true
			

	if(forwards && active_burglar.id == active_burglar.replay.size()-1 && !play && !active_burglar.is_guard):

		was_forwards = true
		forwards = false
		pause = true
		pause_animations()
	
	for actor in _replay_actor_nodes:
		if(!backwards):
			if(!actor.replay.is_empty()):
				if(typeof(actor.replay[actor.id][1]) == TYPE_VECTOR3 || actor.id == actor.replay.size() - 1 ):
					var found_changed_ticks = find_changed_ticks_at_current_id(actor)
					if(((actor.id == actor.replay.size() - 1 && actor.replay[actor.id][0] == -1) || (found_changed_ticks && actor.replay[actor.id][0] != actor.last_ticks)) && (actor.replay[actor.id][0] != actor.last_ticks || actor == active_burglar)):
						#print(str(found_changed_ticks) + ", " + str(actor.id) + ", " + str(actor.replay.size() - 1) + ", " + str(actor.replay[actor.id][0]) + ", " + str(actor.last_ticks))
						actor.last_ticks = ticks
						if(actor.replay[actor.id][0] == -1 || (found_changed_ticks && actor.replay[actor.id][0] < ticks)):
							if(!found_changed_ticks):
								actor.changed_replay_ids.append(actor.id)
							elif(actor.replay[actor.id][0] != -1 && actor.replay[actor.id][0] != ticks):
								if(actor.id != actor.replay.size() -1):
									actor.replay[actor.id +1][0] = ticks + actor.replay[actor.id +1][0]-actor.replay[actor.id][0]
							actor.replay[actor.id][0] = ticks
							if(actor == active_burglar && actor.id == actor.replay.size() - 1 ):
								if(!play && ! Global.execute_plan):
									pause_recording()
				
			if(actor.is_guard):	
				if(actor.id == actor.replay.size() -1 && !actor.record_guard):
					actor.id = 0
					actor.currentid = 0
			
		if(actor.is_guard && actor.id == 0 && ticks > 1 && backwards):
			actor.id = actor.replay.size() -1
			actor.currentid = actor.replay.size() -1

				#print("ticks: " + str(ticks))	


			if(active_burglar.finished_working):
				#pause
				if(!backwards && !forwards && !play):
					pause_recording()
				#REMINDER think this through
				active_burglar.finished_working = false

	
	#if(!backwards && was_backwards):
		#was_backwards = false		
	#if(burglar_moved):

		
func print_current_position_info():
	#print("active actor: " + active_burglar.name)
	for actor in get_tree().get_nodes_in_group("Actor"):
		if(actor.name == "Burglar1"):	#|| actor.name == "Burglar4" 
			if(!pause):
				if(backwards):
					debug_file.store_line("backwards: ")
				else:
					debug_file.store_line("forwards: ")
			else:
				debug_file.store_line("pause: ")
			debug_file.store_line("name: " + actor.name + ",ticks: "+str(ticks)+ ",id: "+str(actor.id)+ ",position: " +str(actor.position) + ",is waiting: " + str(actor.is_waiting) + ", " + str(actor.replay[actor.id][2]))
			
			for interactable in get_tree().get_nodes_in_group("Interactable"):
				if(interactable.anim_player):
					if(interactable.name == "Door2"):
						debug_file.store_line(interactable.name + ": " + str(interactable.anim_player.current_animation_position))
		#print("id: " + str(active_burglar.id))
		#print("current id: " + str(active_burglar.currentid))
		#print("counter: " + str(counter))	

	
func check_and_fix_id():
	#if(active_burglar.id >= active_burglar.replay.size()):
		#active_burglar.id -= active_burglar.replay.size()-1
	if(active_burglar.id < 0):
		active_burglar.id = 0
	
	#while(active_burglar.id < ticks):
		#active_burglar.id +=1


func _on_h_slider_value_changed(value: float) -> void:
	if Global.execute_plan and was_success:
		$GUI/SliderBackground/HSlider.set_value_no_signal(0.0)
		return

	if(burglar_switcher.shown || active_burglar.bag.shown):
		$GUI/SliderBackground/HSlider.set_value_no_signal(previous_slider_value)
		return

	var telemetry_previous_slider_value: float = float(previous_slider_value)
	var telemetry_previous_backwards: bool = backwards
	var telemetry_previous_forwards: bool = forwards
	
	#if(selected_tool):
		#$SliderBackground/HSlider.set_value_no_signal(previous_slider_value)
		#return
	
	#REMINDER HMMMM
	#if(!execute_plan && play):
		#pause_recording()
	#
	#if(abs(value - previous_slider_value) > 1):
		#if(value < previous_slider_value):
			#value = previous_slider_value - 1
		#else:
			#value = previous_slider_value + 1
		#$SliderBackground/HSlider.set_value_no_signal(value) 
		#
	change_game_speed(value)
	#if((previous_slider_value > 0 && value < 0)|| (previous_slider_value < 0 && value > 0)):
		#$SliderBackground/HSlider.value = 0
		#value = 0
	if((value < 0 && !backwards) || (value >= 0 && backwards)):
		direction_changed = true
		# Reservations describe forward switch interactions. Rebuild them
		# naturally if playback changes direction and later resumes forwards.
		_switch_use_reservations.clear()
		
		var nodes = (
		get_tree().get_nodes_in_group("Interactable")
		+ get_tree().get_nodes_in_group("Actor")
		)

		for node in nodes:
			if(node.anim_player):
				if(node.anim_player.is_active()):
					node.previous_animation_dir *= -1

	if(active_burglar.is_zoomed_onto_object):
		active_burglar.is_zoomed_onto_object = false
		for object in get_tree().get_nodes_in_group("Interactable"):
			if(object.owner and object.owner.name == burglary_target_name):
				if(object.object_type != 4):
						object.area.process_mode = Node.PROCESS_MODE_INHERIT
		camera_base.global_position = active_burglar.camera_position_before_zoom_onto_object
		camera_base.global_rotation = active_burglar.camera_rotation_before_zoom_onto_object
		spring_arm.spring_length = spring_arm_length_before_zoom_in
		active_burglar.object_that_is_being_interacted_with = null
		active_burglar.mesh_root.visible = true
	
	#value went from negative to 0 or above
	if(value >= 0 && previous_slider_value < 0 && backwards):
		if(!Global.execute_plan):
			backwards = false
			for actor in get_tree().get_nodes_in_group("Actor"):
				#actor.currentid =actor.id#+=1
				#actor.id += 0
				if(actor.id <= -1):
					actor.id = 0
					actor.currentid = 0
					
					
				
	#value changed to positive 	
	if(value > 0 && previous_slider_value <= 0 && active_burglar.id != active_burglar.replay.size() -1):
		if(!Global.execute_plan):
			#if(was_backwards):
				#for actor in get_tree().get_nodes_in_group("Actor"):
					#if(!actor.replay.is_empty()):
						#replay_forwards(actor)
			was_backwards = false
			was_forwards = false
			forwards = true
			backwards = false
			pause = false
			resume_animations()
	
	#value went from positive to 0 or below
	if(value <= 0 && previous_slider_value > 0 &&!backwards):
		if(!Global.execute_plan):
			was_forwards = true
			forwards = false
		
		

	#value changed to negative
	if(value < 0 && previous_slider_value >= 0 && !backwards && ticks > 0):
		if(!Global.execute_plan):
			#if(was_forwards):
				#for actor in get_tree().get_nodes_in_group("Actor"):
					#if(!actor.replay.is_empty()):
						#replay_backwards(actor)
			was_forwards = false
			was_backwards = true
			#for actor in get_tree().get_nodes_in_group("Actor"):
				#lines changed from -2 and -1 before, introduces some bugs probably
				#actor.currentid = actor.id- 1#-=1
				#actor.id -= 1
			backwards = true
			forwards = false
			pause = false
			#for actor in get_tree().get_nodes_in_group("Actor"):
				#actor.is_waiting = false
				
			play = false
			recording = false
			$GUI/PauseButton.set_button_icon(load("res://assets/Textures/GUI/Record_Button.png"))
			$GUI/PlayButton.set_button_icon(load("res://assets/Textures/GUI/Play_Button.png"))	
				
			resume_animations()
				
	
		
	
	#if(active_burglar.id != active_burglar.replay.size()):
		#pause = false
		
	if(value == 0 && !Global.execute_plan && !play):
		pause_recording()
		pause_animations()
		forwards = false
		backwards = false
	
	previous_slider_value = value
	if telemetry_previous_slider_value != value:
		_write_replay_telemetry(
			"slider_change",
			active_burglar,
			null,
			{
				"slider_from": telemetry_previous_slider_value,
				"slider_to": value,
				"backwards_before": telemetry_previous_backwards,
				"forwards_before": telemetry_previous_forwards,
				"backwards_after": backwards,
				"forwards_after": forwards
			}
		)
	_update_tool_work_sfx()


func _on_play_button_button_up() -> void:
	
	if Global.execute_plan:
		return

	if(!burglar_switcher.shown):
		#REMINDER I just changed this first line an kept the rest the same, so didn't think this through yet
		play = !play
		pause = false
		# Starting normal playback must leave any previous slider-scrub state.
		backwards = false
		forwards = false
		was_backwards = false
		was_forwards = false
		
		if(recording):
			$GUI/PlayButton.set_button_icon(load("res://assets/Textures/GUI/Play_Button_Red_Playing.png"))
			if(active_burglar.replay.size()-1 != active_burglar.id):
				if(!active_burglar.replay.is_empty() and active_burglar.replay[active_burglar.id][2] != "move"):
					play_until_ticks = ticks - 1
					for i in range (active_burglar.id, active_burglar.replay.size()):
						if(active_burglar.replay[i][0] == -1):
							play_until_ticks += 1
						else:
							play_until_ticks += 1
							break
				else:
					for i in range (active_burglar.id, active_burglar.replay.size()-1):
						active_burglar.replay.pop_back()
						active_burglar.replay[active_burglar.id][0] = ticks
						#active_burglar.replay.size() = active_burglar.id+1
						active_burglar.currentid = active_burglar.replay.size()


func _on_pause_button_button_up() -> void:
	
	if Global.execute_plan:
		return

	
	if(!burglar_switcher.shown):
		recording = !recording
	
		if(!recording):
			$GUI/PauseButton.set_button_icon(load("res://assets/Textures/GUI/Record_Button.png"))
			$GUI/PlayButton.set_button_icon(load("res://assets/Textures/GUI/Play_Button.png"))
			pause_recording()
		else:
			$GUI/PauseButton.set_button_icon(load("res://assets/Textures/GUI/Pause_Button.png"))
			$GUI/PlayButton.set_button_icon(load("res://assets/Textures/GUI/Play_Button_Red.png"))
	

func pause_recording():
	if(play_until_ticks == -1):
		if(!Global.execute_plan):
			play = false
			pause = true
			pause_animations()
			if(recording):
				$GUI/PlayButton.set_button_icon(load("res://assets/Textures/GUI/Play_Button_Red.png"))
	_update_tool_work_sfx()
				
func rotate_actor(actor,offset):
	offset.y = 0
	var mesh_root: Node3D = actor.mesh_root

	if not mesh_root.global_position.is_equal_approx(mesh_root.global_position - offset):
		mesh_root.look_at(mesh_root.global_position + offset, Vector3.UP)
			
func check_if_door_is_being_walked_through_backwards():
	pass

func pause_animations():
	for node in _get_replay_animation_nodes():
		if node.anim_player and node.anim_player.get_playing_speed() != 0.0:
			node.previous_animation_speed = node.anim_player.get_playing_speed()
			node.anim_player.pause()

func resume_animations():
	for node in _get_replay_animation_nodes():
		if (
			node.anim_player
			and is_equal_approx(node.previous_animation_position, node.anim_player.current_animation_position)
			and node.anim_player.is_animation_active()
			and node.anim_player.current_animation_position != 0.0
			and node.anim_player.current_animation_position != node.current_animation_clip_length
			and node.current_animation_clip != ""
		):
			if node.previous_animation_dir > 0:
				node.play_animation(node.current_animation_clip, false, true)
			elif node.previous_animation_dir < 0:
				node.play_animation(node.current_animation_clip, true, true)

func push_ticks_forward_while_waiting(actor):
	for i in range(actor.replay.size()-1-actor.id):
			##actor.change_ticks = true
			actor.replay[actor.id+i][0] += 1
			
func check_if_there_are_last_ticks_in_the_future_infront(actor):
	for i in range(actor.last_ticks.size()-1, -1,-1):
		if(actor.last_ticks[i] > ticks):
			actor.last_ticks.remove_at(i)
			actor.last_ticks_index -= 1

func caught(message:String):
	if typeof(message) == TYPE_BOOL:
		return

	var first_catch:bool = not was_caught
	caught_message = message
	if first_catch and Global.execute_plan and message != "you won!":
		_write_replay_telemetry(
			"replay_failure",
			active_burglar,
			_replay_telemetry_panzer_door,
			{
				"outcome": "failure",
				"failure_message": message,
				"cash": cash,
				"minimum_loot": min_loot
			}
		)
	if typeof(caught_message) != TYPE_BOOL:
		if previous_caught_message != caught_message:
			print(caught_message)
		was_caught = true
		previous_caught_message = caught_message

	if first_catch and Global.execute_plan and message != "you won!":
		Global.musicProgress = 0.0
		audio_player.stop()
		_stop_all_tool_work_sfx()
		_play_sfx_one_shot("Sfx_Burglary_Failure", null, false, 0.0)
		_play_alarm_sfx()

func _store_last_heist_result() -> void:
	var crew_shares: Array[float] = CharacterData.calculate_loot_shares(Global.crew)
	var crew_scores: Dictionary = {}

	for crew_index in range(Global.crew.size()):
		var data: CharacterData = Global.crew[crew_index]
		if data == null or crew_index >= crew_shares.size():
			continue

		var share_percent: float = crew_shares[crew_index]
		var score: int = roundi(float(cash) * share_percent / 100.0)
		crew_scores[data.resource_path] = {
			"share_percent": share_percent,
			"score": score
		}

	Global.last_heist_result = {
		"total_loot": int(cash),
		"crew_scores": crew_scores
	}

	var mission_highscore_key := Global.mission_target_path
	if mission_highscore_key.is_empty():
		mission_highscore_key = str(burglary_target)
	Global.record_mission_highscore(mission_highscore_key, int(cash))


func check_success():
	if not Global.execute_plan or was_success:
		return

	var all_burglars_are_in_car := true
	for actor in _replay_actor_nodes:
		if actor.is_guard or actor.process_mode == PROCESS_MODE_DISABLED:
			continue

		if (
			not is_instance_valid(selected_car)
			or actor.replay.is_empty()
			or actor.id < 0
			or actor.id >= actor.replay.size()
		):
			all_burglars_are_in_car = false
			break

		var replay_entry: Variant = actor.replay[actor.id]
		if not replay_entry is Array or replay_entry.size() < 3:
			all_burglars_are_in_car = false
			break
		if str(replay_entry[2]) != "moveinsidecar":
			all_burglars_are_in_car = false
			break

		var actor_is_at_car: bool = (
			actor.global_position.distance_squared_to(selected_car.global_position)
			<= 0.0001
		)
		if not actor_is_at_car or actor.mesh_root.visible:
			all_burglars_are_in_car = false
			break

	if(all_burglars_are_in_car && cash >= min_loot && Global.execute_plan):
		_write_replay_telemetry(
			"replay_success",
			active_burglar,
			_replay_telemetry_panzer_door,
			{
				"outcome": "success",
				"cash": cash,
				"minimum_loot": min_loot,
				"all_burglars_in_car": all_burglars_are_in_car
			}
		)
		was_success = true
		_store_last_heist_result()
		print_caught_message("you won!")
		Global.musicProgress = 0.0
		audio_player.stop()
		_play_sfx_one_shot("Sfx_Burglary_Success", null, false, 0.0)

		# A successful heist is the end of the replay: keep the result visible.
		play = false
		pause = true
		recording = false
		forwards = false
		backwards = false
		was_forwards = false
		was_backwards = false
		previous_slider_value = 0
		var replay_slider := get_node_or_null("GUI/SliderBackground/HSlider") as HSlider
		if replay_slider != null:
			replay_slider.set_value_no_signal(0.0)
		change_game_speed(0.0)
		pause_animations()
		_stop_all_tool_work_sfx()
		
func enable_spring_arm():
	spring_arm.collision_mask = 1|2
	
func disable_spring_arm():
	spring_arm.collision_mask = 32

func _advance_replay_animation(node, delta: float, is_actor: bool) -> void:
	if not node.anim_player or not node.anim_player.is_playing():
		return

	if (
		not is_actor
		and node.previous_animation_dir == 1
		and delta > (node.current_animation_clip_length - node.anim_player.current_animation_position)
	):
		node.anim_player.advance(
			node.current_animation_clip_length - node.anim_player.current_animation_position
		)
	else:
		if(node.current_animation_clip == "move"):
			var animation_position_frames: float = node.anim_player.current_animation_position * FPS
			if(is_equal_approx(animation_position_frames, 4.0)):
				node.move_step_sfx_threshold = 4.0		
			if(!backwards && !node.is_guard):
				if(animation_position_frames >= node.move_step_sfx_threshold && animation_position_frames < 12):
					_play_sfx_one_shot("Sfx_Step_Right", node)
					node.move_step_sfx_threshold = 12.0		
				elif(animation_position_frames >= node.move_step_sfx_threshold):
					_play_sfx_one_shot("Sfx_Step_Left", node)
					node.move_step_sfx_threshold = INF	
			node.anim_player.advance(node.character_speed * 10.0 * delta)
		else:
			node.anim_player.advance(delta)
			
	if is_equal_approx(node.anim_player.current_animation_position, node.current_animation_clip_length):
		node.anim_player.pause()

func _sync_burglar_switcher_animations() -> void:
	if not burglar_switcher.shown:
		return

	for mesh in get_tree().get_nodes_in_group("burglar_in_burglar_switcher"):
		var actor := mesh.get_meta("switcher_source_actor") as Node
		var preview_anim_player := mesh.get_meta("switcher_anim_player") as AnimationPlayer

		if not is_instance_valid(actor) or not is_instance_valid(preview_anim_player):
			continue

		if not actor.anim_player:
			continue

		preview_anim_player.seek(actor.anim_player.current_animation_position,true)

func update_interactables(delta):
	var interactables: Array = (
		_replay_interactable_nodes
		if _replay_node_cache_valid
		else get_tree().get_nodes_in_group("Interactable")
	)
	var actors: Array = (
		_replay_actor_nodes
		if _replay_node_cache_valid
		else get_tree().get_nodes_in_group("Actor")
	)

	for node in interactables:
		_advance_replay_animation(node, delta, false)
		node.update_interactable(delta)

	for node in actors:
		_advance_replay_animation(node, delta, true)

func print_caught_message(message):
	if(typeof(message) == TYPE_BOOL):
		return
	if(!backwards):
		if(message):
			caught(message)
			if(Global.execute_plan):
				var tooltip = get_node_or_null("GUI/HoverTooltip")
				if tooltip != null:
					if(was_success):
						tooltip.show_tooltip("Victory", message, false, active_burglar)
					else:
						tooltip.show_tooltip("Failure", message, false, active_burglar)
				

func change_game_speed(value: float):
	var requested_speed := 1.0
	if(value != 0.0 && !(Global.execute_plan && floor(value) <= 0.0)):
		actual_timescale = floor(value)
		requested_speed = maxf(1.0, absf(actual_timescale))
	else:
		actual_timescale = 1.0

	timescale = requested_speed
	var physics_multiplier := minf(requested_speed, MAX_REPLAY_PHYSICS_MULTIPLIER)
	_replay_steps_per_physics_frame = requested_speed / physics_multiplier

	# Engine time stays at 1x; only replay ticks are accelerated.
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = int(round(engine_speed * physics_multiplier))


func _get_replay_steps_for_physics_frame() -> int:
	_replay_step_accumulator += _replay_steps_per_physics_frame
	var replay_steps := int(floor(_replay_step_accumulator))
	_replay_step_accumulator -= replay_steps
	return replay_steps
		
func is_waiting(actor:Node3D):
	var actual_ticks = ticks
	#if (!backwards):
		#actual_ticks += 1
	#else:
		#actual_ticks -= 1
	if(actor.waiting_positions.size() > 0):
		var found_waiting_position = false
		for i in range(0,actual_ticks):
			if(i == actor.waiting_positions.size()):
				break
			#REMINDER changed from ticks + 2
			if(actor.waiting_positions[i][0] == actual_ticks):
				found_waiting_position = true
		if(!found_waiting_position):
			return false
		else:
			return true

func switch_to_actor(index: int):
	
	if(active_burglar.bag.shown):
		return
	
	if(index > number_of_burglars + number_of_guards):
		return
	
	if(active_burglar.is_zoomed_onto_object || active_burglar.bag.shown):
		return
	
	# Switching actors during replay playback must not pause the simulation
	# or toggle recording. Only stop an active manual recording.
	if recording and not Global.execute_plan:
		_on_pause_button_button_up()
	
	if(selected_tool):
		selected_tool.visible = false
		selected_tool.area.process_mode = ProcessMode.PROCESS_MODE_INHERIT
		selected_tool = null
	
	var child_node = get_node(active_burglar.name + "/CameraBase")
	active_burglar.remove_child(child_node)
	active_burglar_index = index
	
	var name_prefix:String
	var current_index = active_burglar_index
	if(active_burglar_index > number_of_burglars):
		name_prefix = "Guard"
		current_index -= number_of_burglars
	else:
		name_prefix = "Burglar"

	
	if(active_burglar_index > number_of_burglars+number_of_guards):
		active_burglar_index = 1
		current_index = active_burglar_index - number_of_burglars
		
	if((guards_are_recording || debug_mode) && active_burglar_index > number_of_burglars):
		while(!get_node(name_prefix+str(current_index)).record_guard && !debug_mode):
			active_burglar_index += 1
			current_index += 1
	else:
		if(active_burglar_index > number_of_burglars):
			active_burglar_index = 1
			
	if(active_burglar_index > number_of_burglars):
		name_prefix = "Guard"
		current_index = active_burglar_index - number_of_burglars
	else:
		name_prefix = "Burglar"		
			
	active_burglar = get_node(name_prefix+str(current_index))
	active_burglar.add_child(child_node)
	_camera = get_node(active_burglar.name+"/CameraBase/SpringArm3D/Camera3D")
	
	floor_visibility_check.change_visibility(active_burglar,null, false)
	if(active_burglar.inside):
		disable_spring_arm()
	else:
		enable_spring_arm()		


func _update_burglar_floors_from_positions() -> void:
	if not is_instance_valid(active_burglar):
		return

	# Restore the floor collision layers before probing any burglar. The skip
	# may have hidden upper floors again while replaying.
	floor_visibility_check.enable_floor()

	for actor in get_tree().get_nodes_in_group("Actor"):
		if actor.is_guard or actor.get_parent() != self:
			continue
		if actor.replay.is_empty():
			continue

		var world: World3D = actor.get_world_3d()
		if world == null:
			continue

		var from: Vector3 = actor.global_position + Vector3.UP * 0.5
		var to: Vector3 = actor.global_position + Vector3.DOWN * 20.0
		var query := PhysicsRayQueryParameters3D.create(from, to)
		query.collision_mask = 1
		query.collide_with_areas = false
		query.collide_with_bodies = true

		var excluded_rids: Array[RID] = []
		var resolved_floor := -1
		var hit_descriptions := PackedStringArray()

		for _attempt in range(8):
			query.exclude = excluded_rids
			var hit := world.direct_space_state.intersect_ray(query)
			if hit.is_empty():
				break

			var collider := hit.get("collider") as Node
			if collider == null:
				break

			var current: Node = collider
			var ancestor_chain := PackedStringArray()
			while current != null:
				ancestor_chain.append(str(current.get_path()))
				if current.get_parent() != null and current.get_parent().name == "Inside":
					var floor_name := str(current.name)
					if floor_name.begins_with("Floor"):
						var floor_suffix := floor_name.trim_prefix("Floor")
						if floor_suffix.is_valid_int():
							resolved_floor = int(floor_suffix)
					break
					break
				current = current.get_parent()

			hit_descriptions.append(
				"collider=%s position=%s chain=%s"
				% [str(collider.get_path()), str(hit.get("position", Vector3.ZERO)), " -> ".join(ancestor_chain)]
			)

			if resolved_floor >= 0:
				break

			if collider is CollisionObject3D:
				excluded_rids.append(collider.get_rid())
			else:
				break

		if resolved_floor >= 0:
			actor.current_floor = resolved_floor

		print(
			"[SKIP FLOOR DEBUG] burglar=%s position=%s resolved_floor=%d current_floor=%d hits=%s"
			% [
				str(actor.get_path()),
				str(actor.global_position),
				resolved_floor,
				int(actor.current_floor),
				" | ".join(hit_descriptions)
			]
		)


func _on_skip_to_start_button_button_up() -> void:
	if(pause && !burglar_switcher.shown):
		#_on_load_plan_button_up()
		_on_h_slider_value_changed(-1000.0)
		play_until_ticks = 0
		RenderingServer.render_loop_enabled = false
		#skip_to_start_or_end = true

func _on_skip_to_end_button_button_up() -> void:
	if(active_burglar.id != active_burglar.replay.size()-1 && !active_burglar.replay.is_empty() && pause && !burglar_switcher.shown):
		if(active_burglar.replay[active_burglar.replay.size()-1][0] != -1):
			# Keep all floors active while fast-forwarding so floor transition areas
			# are not hidden before the burglar reaches the final replay position.
			floor_visibility_check.enable_floor()
			_on_play_button_button_up()
			_on_h_slider_value_changed(1000.0)
			play_until_ticks = active_burglar.replay[active_burglar.replay.size()-1][0]
			RenderingServer.render_loop_enabled = false
	#skip_to_start_or_end = true


func _on_skip_to_previous_action_button_button_up() -> void:
	if(active_burglar.id != 0  && pause && !burglar_switcher.shown):
		play_until_ticks = -1
		var target_tick: int = -1
		for i in range(active_burglar.id -1, -1, -1):
			if(active_burglar.replay[i][0] != -1  && i != active_burglar.id - 1):
				target_tick = active_burglar.replay[i][0]
				break

		# Do not start a rewind when no reachable previous action exists.
		if target_tick < 0 or target_tick >= ticks:
			return

		play_until_ticks = target_tick
		_on_h_slider_value_changed(-100.0)
		RenderingServer.render_loop_enabled = false
		#skip_to_start_or_end = true


func _on_skip_to_next_action_button_button_up() -> void:
	if(active_burglar.id != active_burglar.replay.size() -1 && active_burglar.replay.size() != 0 && pause && !burglar_switcher.shown):
		play_until_ticks = -1
		var target_tick: int = -1
		for i in range(active_burglar.id + 1, active_burglar.replay.size(), 1):
			if(active_burglar.replay[i][0] != -1 && i != active_burglar.id + 1):
				target_tick = active_burglar.replay[i][0]
				break

		# Do not start fast-forwarding if the replay has no reachable next action.
		if target_tick <= ticks:
			return

		play_until_ticks = target_tick
		_on_play_button_button_up()
		_on_h_slider_value_changed(100.0)
		RenderingServer.render_loop_enabled = false
		#skip_to_start_or_end = true

func find_changed_ticks_at_current_id(actor:Node3D):
	return not actor.replay.is_empty() and actor.changed_replay_ids.has(actor.id)


func _close_plan_load_dialog() -> void:
	if is_instance_valid(_plan_load_dialog):
		_plan_load_dialog.queue_free()
	_plan_load_dialog = null


func _on_load_plan_button_up() -> void:
	_close_plan_load_dialog()
	PlanStorageScript.ensure_plan_directory()

	var dialog = PlanLoadDialogScript.new()
	dialog.plan_selected.connect(_on_plan_replay_path_selected)
	_plan_load_dialog = dialog
	add_child(dialog)


func _on_plan_replay_path_selected(path: String) -> void:
	var plan_data := PlanStorageScript.load_plan_file(path)
	if plan_data.is_empty():
		push_warning("Could not load the selected Clou! plan: " + path)
		return

	var saved_target_path := String(plan_data.get("mission_target_path", ""))
	var vehicle_path := String(plan_data.get("vehicle_data_path", ""))
	if saved_target_path.is_empty() or vehicle_path.is_empty():
		push_warning("The selected plan is missing its mission or getaway vehicle.")
		return

	var crew_paths: Variant = plan_data.get("crew_resource_paths", [])
	var tool_slots: Variant = plan_data.get("crew_tool_slots", [])
	if not crew_paths is Array or crew_paths.size() != 4 or not tool_slots is Array or tool_slots.size() != 4:
		push_warning("The selected plan does not contain four complete crew/tool slots.")
		return

	var restored_crew: Array[CharacterData] = []
	for character_path_value in crew_paths:
		var character_path := String(character_path_value)
		if character_path.is_empty():
			restored_crew.append(null)
			continue

		var character_data := load(character_path) as CharacterData
		if character_data == null:
			push_warning("Could not load character resource from plan: " + character_path)
			return
		character_data.apply_original_wld_data()
		restored_crew.append(character_data)

	if restored_crew[0] == null:
		push_warning("The selected plan has no crew leader.")
		return

	var restored_tool_slots: Array = []
	for crew_index in range(4):
		var source_slots: Variant = tool_slots[crew_index]
		if not source_slots is Array:
			push_warning("Invalid tool slots in the selected plan.")
			return

		var slots: Array[String] = ["", "", ""]
		for tool_index in range(mini(3, source_slots.size())):
			slots[tool_index] = String(source_slots[tool_index])
		restored_tool_slots.append(slots)

	var selected_vehicle_data := load(vehicle_path) as VehicleData
	if selected_vehicle_data == null or not selected_vehicle_data.is_valid_for_getaway():
		push_warning("The selected plan's getaway vehicle is missing or no longer valid.")
		return

	var required_tool_counts: Dictionary = {}
	for crew_index in range(4):
		for tool_id_value in restored_tool_slots[crew_index]:
			var tool_id := String(tool_id_value)
			if tool_id.is_empty():
				continue
			if ToolDataScript.get_by_id(tool_id) == null:
				push_warning("The selected plan refers to an unknown tool: " + tool_id)
				return
			if restored_crew[crew_index] == null:
				push_warning("The selected plan assigns a tool to an empty crew slot.")
				return
			required_tool_counts[tool_id] = int(required_tool_counts.get(tool_id, 0)) + 1

	for tool_id_value in required_tool_counts:
		var tool_id := String(tool_id_value)
		if PlayerInventory.get_tool_count(tool_id) < int(required_tool_counts[tool_id_value]):
			push_warning("Not enough %s in the player inventory to restore this plan." % tool_id)
			return

	var plan_id := String(plan_data.get("_plan_id", PlanStorageScript.get_plan_id_from_path(path)))
	if plan_id.is_empty():
		push_warning("The selected plan has no valid identifier.")
		return

	Global.current_plan_id = plan_id
	Global.mission_target_path = saved_target_path
	Global.selected_vehicle_data_path = vehicle_path
	Global.custom_mission_scene_path = String(plan_data.get("custom_mission_scene_path", ""))
	Global.custom_mission_node_name = String(plan_data.get("custom_mission_node_name", ""))
	Global.crew = restored_crew
	Global.crew_tools = restored_tool_slots
	Global.pre_heist_crew_slots = restored_crew.duplicate()
	Global.pre_heist_crew_tool_slots = restored_tool_slots.duplicate(true)

	Global.execute_plan = false
	Global.load_replay = false
	Global.replay_plan_loaded = true
	Global.casing_mode = false
	Global.return_to_pre_heist = true
	Global.musicProgress = audio_player.get_playback_position()

	# Reuse the proven Pre-Heist loading path for every Heist-side plan load.
	# It selects the saved mission and sets Global.load_replay when Start Heist
	# is pressed, avoiding a second, slightly different replay-file lookup here.
	get_tree().paused = false
	Global.control = null
	get_tree().change_scene_to_file("res://assets/Scenes/UI/pre_heist_menu.tscn")

func _on_execute_plan_button_up() -> void:
	get_tree().paused = false
	Global.return_to_pre_heist = false
	Global.execute_plan = true
	Global.load_replay = false
	get_tree().reload_current_scene()

func _on_restart_mission_button_up() -> void:
	get_tree().paused = false
	Global.load_replay = false
	Global.replay_plan_loaded = false
	Global.execute_plan = false
	Global.musicProgress = 0.0
	Global.return_to_pre_heist = true
	Global.debug_mode = debug_mode
	Global.control = null
	get_tree().change_scene_to_file("res://assets/Scenes/UI/pre_heist_menu.tscn")

func _on_quit_mission_button_up() -> void:
	if(!Global.execute_plan):
		$GUI/PauseMenu/QuitMission/QuitMissionConfirmationDialog.visible = true
	else:
		quit_plan()
	
func _on_quit_mission_confirmation_dialog_confirmed_button_up():
	_quit_after_replay_save = true
	_on_save_plan_button_up()

func _on_quit_mission_confirmation_dialog_canceled_button_up():
	quit_plan()
	
func _build_current_plan_snapshot(plan_name: String) -> Dictionary:
	var crew_paths: Array[String] = []
	var crew_source: Array = Global.crew if Global.crew.size() >= 4 else Global.pre_heist_crew_slots
	var tool_source: Array = Global.crew_tools if Global.crew_tools.size() >= 4 else Global.pre_heist_crew_tool_slots

	for slot in range(4):
		var character_data: CharacterData = crew_source[slot] if slot < crew_source.size() else null
		crew_paths.append(character_data.resource_path if character_data != null else "")

	return {
		"format_version": PlanStorageScript.PLAN_FORMAT_VERSION,
		"plan_name": plan_name,
		"mission_target_path": str(burglary_target),
		"custom_mission_scene_path": Global.custom_mission_scene_path,
		"custom_mission_node_name": Global.custom_mission_node_name,
		"vehicle_data_path": Global.selected_vehicle_data_path,
		"crew_resource_paths": crew_paths,
		"crew_tool_slots": tool_source.duplicate(true)
	}


func _on_save_plan_button_up() -> void:
	var plan_id := Global.current_plan_id
	if plan_id.is_empty():
		plan_id = PlanStorageScript.sanitize_plan_id("Plan_" + str(burglary_target_name))
		Global.current_plan_id = plan_id

	PlanStorageScript.ensure_plan_directory()
	var plan_path := PlanStorageScript.PLAN_DIRECTORY.path_join(plan_id + ".json")
	var plan_data := _build_current_plan_snapshot(plan_id)
	var plan_save_error := PlanStorageScript.save_plan_file(plan_path, plan_data)
	if plan_save_error != OK:
		push_error("Could not save plan metadata: " + error_string(plan_save_error))
		return

	# Verify the JSON file itself before beginning the longer replay-save sequence.
	var verified_plan := PlanStorageScript.load_plan_file(plan_path)
	if verified_plan.is_empty():
		push_error("The plan file was not readable after saving: " + plan_path)
		return

	print("Clou! plan saved to: " + ProjectSettings.globalize_path(plan_path))
	recording = false
	schedule_replay_save = true
	RenderingServer.render_loop_enabled = false
	_on_close_mission_menu_button_up()
	_on_h_slider_value_changed(100.0)
	_on_play_button_button_up()

func _save_replay() -> void:
	for actor in get_tree().get_nodes_in_group("Actor"):
		if(!actor.is_guard && !guards_are_recording):
			actor.save_replay()
		elif(actor.is_guard && actor.record_guard):
			actor.save_replay()

func _on_close_mission_menu_button_up() -> void:
	$GUI/PauseMenu.visible = false
	get_tree().paused = false
		
func quit_plan():
	debug_file.close()
	get_tree().quit()
	
func _on_bag_button_up() -> void:
	if burglar_switcher.shown or active_burglar.is_guard:
		return

	_on_pause_button_button_up()

	var bag = active_burglar.bag

	if bag.process_mode == PROCESS_MODE_DISABLED:
		bag.process_mode = PROCESS_MODE_INHERIT
		bag.mouse_filter = SubViewportContainer.MOUSE_FILTER_STOP
		$GUI/Bag/NextBagPage.visible = true
		$GUI/Bag/PreviousBagPage.visible = true
	else:
		active_burglar.bag.process_mode = PROCESS_MODE_DISABLED
		active_burglar.bag.mouse_filter = SubViewportContainer.MOUSE_FILTER_IGNORE
		$GUI/Bag/NextBagPage.visible = false
		$GUI/Bag/PreviousBagPage.visible = false	

	if !bag.shown:
		if selected_tool:
			selected_tool.visible = false
			selected_tool.area.process_mode = ProcessMode.PROCESS_MODE_INHERIT

		selected_tool = null
		bag.show_inventory()
	else:
		bag.hide_inventory()

func _on_burglar_switcher_button_up() -> void:
	
	if(active_burglar.bag.shown):
		return
	
	if(recording):
		_on_pause_button_button_up()
		
	var index = 0
	
	burglar_switcher.shown = !burglar_switcher.shown
	
	if(burglar_switcher.process_mode == PROCESS_MODE_DISABLED):
		burglar_switcher.process_mode = PROCESS_MODE_INHERIT
		burglar_switcher.mouse_filter = SubViewportContainer.MOUSE_FILTER_STOP
		_sync_burglar_switcher_animations()	
	else:
		burglar_switcher.process_mode = PROCESS_MODE_DISABLED
		burglar_switcher.mouse_filter = SubViewportContainer.MOUSE_FILTER_IGNORE
		
	# 1. Get the camera component
	var cam = get_viewport().get_camera_3d()
	# 2. Get screen-aligned directions (Right and Forward relative to the player's view)
	var cam_right = cam.global_transform.basis.x.normalized()
	var cam_up = cam.global_transform.basis.y.normalized()
	var cam_forward = cam.global_transform.basis.z.normalized()
	

	# 3. Calculate the center anchor point in world space
	#var center_anchor = cam.project_position(burglar_switcher.get_child(0).position, 5.5)

	var spacing: float = 1.5 
	var total_width = (burglar_switcher.get_child(0).get_child(0).get_child_count() - 2) * spacing

	for c in burglar_switcher.get_child(0).get_child(0).get_children():
		if(c.is_in_group("burglar_in_burglar_switcher")):
			var start_offset = -total_width / 2.0

			# Calculate the current item's distance from the center
			var horizontal_distance = start_offset + (index * spacing)

			# 4. Use global_position and offset it along the camera's local axes
			# Push along cam_right for horizontal spacing, and slightly along cam_forward to prevent clipping
			#c.global_position = center_anchor + (cam_right * horizontal_distance) + (cam_forward * 0.5) + cam_up
			c.position = Vector3(horizontal_distance, -0.5, -1.0)
			#c.global_rotation = _camera.global_rotation
			index += 1
		else:
			# Use the same anchor point for the background/quad elements
			c.global_position = Vector3(0.0, 0.0, -1.5)
			#c.global_rotation = _camera.global_rotation
			c.scale.x = total_width * 1.5
				
		c.visible = !c.visible

	if burglar_switcher.shown:
		_show_burglar_switcher_character_info(active_burglar)
	elif is_instance_valid(_burglar_switcher_info_panel):
		_burglar_switcher_info_panel.visible = false


func _create_burglar_switcher_info_ui() -> void:
	_burglar_switcher_info_layer = CanvasLayer.new()
	_burglar_switcher_info_layer.name = "BurglarSwitcherInfoLayer"
	_burglar_switcher_info_layer.layer = 20
	add_child(_burglar_switcher_info_layer)

	_burglar_switcher_info_panel = PanelContainer.new()
	_burglar_switcher_info_panel.name = "BurglarInfoPanel"
	_burglar_switcher_info_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_burglar_switcher_info_panel.offset_left = -405.0
	_burglar_switcher_info_panel.offset_top = 18.0
	_burglar_switcher_info_panel.offset_right = -18.0
	_burglar_switcher_info_panel.offset_bottom = 222.0
	_burglar_switcher_info_panel.visible = false

	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.025, 0.03, 0.027, 0.94)
	panel_style.border_color = Color(0.65, 0.52, 0.22, 0.95)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(4)
	panel_style.content_margin_left = 12.0
	panel_style.content_margin_top = 9.0
	panel_style.content_margin_right = 12.0
	panel_style.content_margin_bottom = 9.0
	_burglar_switcher_info_panel.add_theme_stylebox_override("panel", panel_style)
	_burglar_switcher_info_layer.add_child(_burglar_switcher_info_panel)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 5)
	_burglar_switcher_info_panel.add_child(layout)

	_burglar_switcher_info_name = Label.new()
	_burglar_switcher_info_name.add_theme_font_size_override("font_size", 17)
	_burglar_switcher_info_name.add_theme_color_override("font_color", Color(0.91, 0.75, 0.31))
	layout.add_child(_burglar_switcher_info_name)

	_burglar_switcher_info_details = Label.new()
	_burglar_switcher_info_details.add_theme_font_size_override("font_size", 12)
	_burglar_switcher_info_details.add_theme_color_override("font_color", Color(0.92, 0.89, 0.78))
	_burglar_switcher_info_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_burglar_switcher_info_details.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(_burglar_switcher_info_details)


func _on_burglar_switcher_preview_mouse_entered(actor: Node) -> void:
	if not burglar_switcher.shown:
		return
	_show_burglar_switcher_character_info(actor)


func _on_burglar_switcher_preview_mouse_exited() -> void:
	if is_instance_valid(_burglar_switcher_info_panel):
		_burglar_switcher_info_panel.visible = false


func _show_burglar_switcher_character_info(actor: Node) -> void:
	if not is_instance_valid(_burglar_switcher_info_panel) or not is_instance_valid(actor):
		return

	var data := actor.get("data") as CharacterData
	if data != null:
		_burglar_switcher_info_name.text = data.display_name
		_burglar_switcher_info_details.text = data.get_info_text() + "\n" + _get_burglar_switcher_tool_text(actor)
	else:
		var actor_name := String(actor.get("unique_name"))
		if actor_name.is_empty():
			actor_name = actor.name
		_burglar_switcher_info_name.text = actor_name
		_burglar_switcher_info_details.text = "Character information is unavailable."

	_burglar_switcher_info_panel.visible = true


func _get_burglar_switcher_tool_text(actor: Node) -> String:
	var slot_value: Variant = actor.get("slot")
	if slot_value == null:
		return "Tools: unavailable"

	var slot := int(slot_value)
	if slot < 0 or slot >= Global.crew_tools.size():
		return "Tools: None assigned"

	var selected_tools: Variant = Global.crew_tools[slot]
	if not selected_tools is Array:
		return "Tools: None assigned"

	var tool_names := PackedStringArray()
	for tool_id_value in selected_tools:
		var tool_id := String(tool_id_value)
		if tool_id.is_empty():
			continue

		var tool_data := ToolDataScript.get_by_id(tool_id)
		tool_names.append(
			tool_data.display_name if tool_data != null else tool_id
		)

	return "Tools: " + (", ".join(tool_names) if not tool_names.is_empty() else "None assigned")


func _initialize_casing_mode() -> void:
	Global.casing_mode = true
	Global.execute_plan = false
	Global.load_replay = false
	play = false
	pause = true
	recording = false
	caught_message = ""
	pause_animations()
	# Die Pre-Heist-Musik läuft auf Global weiter und überlebt den Szenenwechsel.
	# Deshalb darf hier weder der alte Player gestoppt noch Track11 neu gestartet werden.
	$GUI.visible = false

	# Die Einbrecher werden für die Übersicht ausgeblendet und ihre Simulation pausiert.
	for actor in get_tree().get_nodes_in_group("Actor"):
		actor.set_process(false)
		actor.set_physics_process(false)
		if not bool(actor.get("is_guard")):
			var actor_mesh := actor.get("mesh_root") as Node3D
			if actor_mesh != null:
				actor_mesh.visible = false

	var marker := burglary_target_node.get_node_or_null("MissionCenter/Marker3D") as Node3D
	if marker != null:
		_casing_camera_target = marker.global_position
	else:
		_casing_camera_target = burglary_target_node.global_position

	_casing_camera = Camera3D.new()
	_casing_camera.name = "CasingCamera"
	_casing_camera.near = 0.1
	_casing_camera.far = 1500.0
	# Match the gameplay camera's render layers. Hidden floors are moved from
	# layer 1 to layer 4, which the normal camera intentionally does not render.
	_casing_camera.cull_mask = _camera.cull_mask if is_instance_valid(_camera) else 1
	add_child(_casing_camera)
	_casing_camera.make_current()
	_camera = _casing_camera

	_create_casing_mode_ui()
	_collect_casing_interactables()
	_update_casing_camera(0.0)


func _create_casing_mode_ui() -> void:
	_casing_info_layer = CanvasLayer.new()
	_casing_info_layer.name = "CasingModeLayer"
	_casing_info_layer.layer = 30
	add_child(_casing_info_layer)

	_casing_info_panel = PanelContainer.new()
	_casing_info_panel.name = "CasingInfoPanel"
	_casing_info_panel.position = Vector2(18.0, 18.0)
	_casing_info_panel.size = Vector2(740.0, 280.0)
	_casing_info_panel.custom_minimum_size = Vector2(740.0, 280.0)

	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.025, 0.03, 0.027, 0.94)
	panel_style.border_color = Color(0.65, 0.52, 0.22, 0.95)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(4)
	panel_style.content_margin_left = 13.0
	panel_style.content_margin_top = 10.0
	panel_style.content_margin_right = 13.0
	panel_style.content_margin_bottom = 10.0
	_casing_info_panel.add_theme_stylebox_override("panel", panel_style)
	_casing_info_layer.add_child(_casing_info_panel)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 7)
	_casing_info_panel.add_child(layout)

	var heading := Label.new()
	heading.text = "CASING MODE"
	heading.add_theme_font_size_override("font_size", 19)
	heading.add_theme_color_override("font_color", Color(0.91, 0.75, 0.31))
	layout.add_child(heading)

	var controls := Label.new()
	controls.text = "← / → Select object  ·  Left click Select  ·  WASD Move  ·  Q / E Move down / up  ·  Right / middle mouse drag Rotate  ·  Mouse wheel Zoom\nOrange = selected  ·  Light blue = linked  ·  Guard actions: Eye = Inspect  /  Hand = Look at"
	controls.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	controls.add_theme_font_size_override("font_size", 11)
	controls.add_theme_color_override("font_color", Color(0.72, 0.69, 0.57))
	layout.add_child(controls)

	_casing_info_title = Label.new()
	_casing_info_title.text = "No interactable selected"
	_casing_info_title.add_theme_font_size_override("font_size", 16)
	_casing_info_title.add_theme_color_override("font_color", Color(0.94, 0.89, 0.71))
	layout.add_child(_casing_info_title)

	_casing_info_details = Label.new()
	_casing_info_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_casing_info_details.add_theme_font_size_override("font_size", 12)
	_casing_info_details.add_theme_color_override("font_color", Color(0.92, 0.89, 0.78))
	_casing_info_details.custom_minimum_size.y = 68.0
	layout.add_child(_casing_info_details)

	_casing_index_label = Label.new()
	_casing_index_label.add_theme_font_size_override("font_size", 11)
	_casing_index_label.add_theme_color_override("font_color", Color(0.72, 0.69, 0.57))
	layout.add_child(_casing_index_label)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 5)
	layout.add_child(buttons)

	var previous_button := Button.new()
	previous_button.text = "< PREVIOUS"
	previous_button.pressed.connect(_select_previous_casing_object)
	buttons.add_child(previous_button)

	var next_button := Button.new()
	next_button.text = "NEXT >"
	next_button.pressed.connect(_select_next_casing_object)
	buttons.add_child(next_button)

	_casing_route_button = Button.new()
	_casing_route_button.text = "GUARD ROUTES"
	_casing_route_button.toggle_mode = true
	_casing_route_button.toggled.connect(_set_casing_guard_routes_visible)
	buttons.add_child(_casing_route_button)

	_casing_link_button = Button.new()
	_casing_link_button.text = "OBJECT LINKS"
	_casing_link_button.toggle_mode = true
	_casing_link_button.toggled.connect(_set_casing_object_links_visible)
	buttons.add_child(_casing_link_button)

	_casing_sound_button = Button.new()
	_casing_sound_button.text = "MUSIC: OFF" if Global.sound_muted else "MUSIC: ON"
	_casing_sound_button.pressed.connect(_on_mute_sound_button_up)
	buttons.add_child(_casing_sound_button)

	var exit_button := Button.new()
	exit_button.text = "BACK"
	exit_button.pressed.connect(_exit_casing_mode)
	buttons.add_child(exit_button)

	_casing_highlight_material = StandardMaterial3D.new()
	_casing_highlight_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_casing_highlight_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_casing_highlight_material.albedo_color = Color(1.0, 0.48, 0.06, 0.48)
	_casing_highlight_material.no_depth_test = true
	_casing_highlight_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_casing_highlight_material.render_priority = 127

	_casing_link_highlight_material = StandardMaterial3D.new()
	_casing_link_highlight_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_casing_link_highlight_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_casing_link_highlight_material.albedo_color = Color(0.08, 0.72, 1.0, 0.42)
	_casing_link_highlight_material.no_depth_test = true
	_casing_link_highlight_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_casing_link_highlight_material.render_priority = 126


func _collect_casing_interactables() -> void:
	_casing_interactables.clear()
	for node in get_tree().get_nodes_in_group("Interactable"):
		if not node is Node3D:
			continue
		if not burglary_target_node.is_ancestor_of(node):
			continue
		_casing_interactables.append(node)

	_casing_interactables.sort_custom(
		func(a: Node3D, b: Node3D) -> bool:
			return String(a.get_path()).naturalnocasecmp_to(String(b.get_path())) < 0
	)

	if _casing_interactables.is_empty():
		_casing_info_title.text = "No interactable objects found"
		_casing_info_details.text = "This mission does not contain any nodes in the Interactable group."
		_casing_index_label.text = "0 / 0"
		return

	_select_casing_object(0)


func _select_previous_casing_object() -> void:
	_select_casing_object(_casing_selected_index - 1)


func _select_next_casing_object() -> void:
	_select_casing_object(_casing_selected_index + 1)


func _find_casing_interactable_from_node(node: Node) -> Node3D:
	var current := node
	while current != null:
		if current is Node3D and current.is_in_group("Interactable"):
			return current as Node3D
		if current == burglary_target_node:
			break
		current = current.get_parent()

	return null


func _select_casing_object_at_screen_position(screen_position: Vector2) -> void:
	if not is_instance_valid(_casing_camera) or _casing_interactables.is_empty():
		return

	var ray_origin := _casing_camera.project_ray_origin(screen_position)
	var ray_end := ray_origin + _casing_camera.project_ray_normal(screen_position) * _casing_camera.far
	var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_end)
	query.collision_mask = 0xFFFFFFFF
	query.collide_with_bodies = true
	query.collide_with_areas = true

	var result := get_world_3d().direct_space_state.intersect_ray(query)
	if result.is_empty():
		return

	var collider := result.get("collider") as Node
	if collider == null:
		return

	var selected := _find_casing_interactable_from_node(collider)
	if selected == null:
		return

	var selected_index := _casing_interactables.find(selected)
	if selected_index >= 0:
		_select_casing_object(selected_index)


func _select_casing_object(index: int) -> void:
	if _casing_interactables.is_empty():
		return

	_clear_casing_object_highlight()
	_clear_casing_link_highlights()
	_casing_selected_index = posmod(index, _casing_interactables.size())
	var selected := _casing_interactables[_casing_selected_index]
	_update_casing_floor_visibility(selected)
	_highlight_casing_object(selected)
	if is_instance_valid(_casing_camera):
		_casing_camera_target = selected.global_position

	var object_type_names := [
		"Door", "Window", "Switch", "Container", "Loot", "Other",
		"Car", "Camera", "Alarm", "Noise Detector", "Item", "Dropped Item"
	]
	var material_names := ["Wood", "Metal", "Glass", "Alarm systems"]
	var lock_names := ["Lock", "Safe", "Alarm", "None"]

	var object_type_value: Variant = selected.get("object_type")
	var object_material_value: Variant = selected.get("object_material")
	var lock_type_value: Variant = selected.get("lock_type")
	var object_type := int(object_type_value) if object_type_value != null else -1
	var object_material := int(object_material_value) if object_material_value != null else -1
	var lock_type := int(lock_type_value) if lock_type_value != null else -1
	var display_name := selected.name
	var unique_name_value: Variant = selected.get("unique_name")
	if unique_name_value != null and not String(unique_name_value).is_empty():
		display_name = String(unique_name_value)

	var detail_lines := PackedStringArray()
	detail_lines.append("Type: " + object_type_names[object_type] if object_type >= 0 and object_type < object_type_names.size() else "Type: Unknown")

	var breakable_value: Variant = selected.get("is_breakable")
	if bool(breakable_value) and object_material >= 0 and object_material < material_names.size():
		detail_lines.append("Material: " + material_names[object_material])

	if (
		(object_type == 0 or object_type == 1 or object_type == 3 or object_type == 8)
		and lock_type >= 0
		and lock_type < lock_names.size()
		and lock_type != 3
	):
		detail_lines.append("Security: " + lock_names[lock_type])

	var value: Variant = selected.get("value")
	var weight: Variant = selected.get("weight")
	if value != null:
		detail_lines.append("Value: $%d" % int(value))
	if weight != null:
		detail_lines.append("Weight: %.1f kg" % float(weight))

	var related_objects := _get_casing_visible_related_objects(selected)
	var related_count := related_objects.size()
	if related_count > 0:
		detail_lines.append("Linked objects: %d (toggle OBJECT LINKS to show them)" % related_count)

	_casing_info_title.text = display_name
	_casing_info_details.text = "\n".join(detail_lines)
	_casing_index_label.text = "%d / %d interactables" % [
		_casing_selected_index + 1,
		_casing_interactables.size()
	]

	if _casing_links_visible:
		_draw_casing_object_links(selected)


func _get_casing_floor_index(selected: Node3D) -> int:
	# Floors only exist inside the building's "Inside" branch. Outside/Floor0
	# must not trigger the interior cutaway.
	var inside_node: Node = null
	var ancestor: Node = selected
	while ancestor != null and ancestor != burglary_target_node:
		if ancestor.name == "Inside":
			inside_node = ancestor
			break
		ancestor = ancestor.get_parent()

	if inside_node == null:
		return -1

	ancestor = selected
	while ancestor != inside_node:
		var ancestor_name := String(ancestor.name)
		if ancestor_name.begins_with("Floor"):
			var floor_suffix := ancestor_name.trim_prefix("Floor")
			if floor_suffix.is_valid_int():
				return int(floor_suffix)
		ancestor = ancestor.get_parent()

	# Objects directly below Inside without a numbered floor belong to floor 0.
	return 0


func _update_casing_floor_visibility(selected: Node3D) -> void:
	var floor_index := _get_casing_floor_index(selected)
	if floor_index == _casing_floor_visibility_index:
		return

	floor_visibility_check.set_casing_floor_visibility(floor_index)
	_casing_floor_visibility_index = floor_index


func _get_casing_object_meshes(node: Node3D) -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	_append_casing_object_meshes(node, meshes)
	return meshes


func _append_casing_object_meshes(node: Node, meshes: Array[MeshInstance3D]) -> void:
	# Spotlight contains only the projected beam/illumination mesh. It should
	# remain visible in Casing Mode, but must not be part of object highlighting.
	if String(node.name).to_lower() == "spotlight":
		return

	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh != null:
			meshes.append(mesh_instance)

	for child in node.get_children():
		_append_casing_object_meshes(child, meshes)


func _apply_casing_overlay(
	node: Node3D,
	material: StandardMaterial3D,
	highlighted_meshes: Array[MeshInstance3D],
	previous_overlays: Dictionary
) -> void:
	for mesh in _get_casing_object_meshes(node):
		# Never replace the orange selection overlay with the blue link overlay.
		if (
			_casing_highlighted_meshes.has(mesh)
			or _casing_link_highlighted_meshes.has(mesh)
		):
			continue

		previous_overlays[mesh] = mesh.material_overlay
		mesh.material_overlay = material
		highlighted_meshes.append(mesh)


func _highlight_casing_object(selected: Node3D) -> void:
	_apply_casing_overlay(
		selected,
		_casing_highlight_material,
		_casing_highlighted_meshes,
		_casing_previous_overlays
	)


func _highlight_casing_linked_object(linked_node: Node3D) -> void:
	_apply_casing_overlay(
		linked_node,
		_casing_link_highlight_material,
		_casing_link_highlighted_meshes,
		_casing_link_previous_overlays
	)


func _restore_casing_overlays(
	highlighted_meshes: Array[MeshInstance3D],
	previous_overlays: Dictionary
) -> void:
	for mesh in highlighted_meshes:
		if is_instance_valid(mesh):
			var previous_overlay := previous_overlays.get(mesh) as Material
			mesh.material_overlay = previous_overlay

	highlighted_meshes.clear()
	previous_overlays.clear()


func _clear_casing_object_highlight() -> void:
	_restore_casing_overlays(_casing_highlighted_meshes, _casing_previous_overlays)


func _clear_casing_link_highlights() -> void:
	_restore_casing_overlays(_casing_link_highlighted_meshes, _casing_link_previous_overlays)


func _handle_casing_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var viewport := get_viewport()
		if is_instance_valid(viewport):
			viewport.set_input_as_handled()

		match event.keycode:
			KEY_LEFT:
				_select_previous_casing_object()
			KEY_RIGHT:
				_select_next_casing_object()
			KEY_R:
				_casing_route_button.button_pressed = not _casing_route_button.button_pressed
			KEY_T:
				_casing_link_button.button_pressed = not _casing_link_button.button_pressed
			KEY_ESCAPE:
				# Consume the event before leaving Casing Mode. The scene can
				# change immediately, making get_viewport() unavailable afterwards.
				_exit_casing_mode()
		return

	if event is InputEventMouseButton and event.pressed:
		var viewport := get_viewport()
		if is_instance_valid(viewport):
			viewport.set_input_as_handled()

		if event.button_index == MOUSE_BUTTON_LEFT:
			_select_casing_object_at_screen_position(event.position)
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_casing_camera_distance = maxf(_casing_camera_distance - 2.5, 5.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_casing_camera_distance = minf(_casing_camera_distance + 2.5, 140.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_LEFT:
			_select_previous_casing_object()
		elif event.button_index == MOUSE_BUTTON_WHEEL_RIGHT:
			_select_next_casing_object()
		return

	if event is InputEventMouseMotion:
		var mouse_event := event as InputEventMouseMotion
		if (mouse_event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE)) != 0:
			_casing_camera_yaw -= mouse_event.relative.x * 0.006
			_casing_camera_pitch = clampf(
				_casing_camera_pitch + mouse_event.relative.y * 0.004,
				deg_to_rad(10.0),
				deg_to_rad(78.0)
			)
			var viewport := get_viewport()
			if is_instance_valid(viewport):
				viewport.set_input_as_handled()


func _update_casing_camera(delta: float) -> void:
	if not is_instance_valid(_casing_camera):
		return

	var horizontal_forward := Vector3(sin(_casing_camera_yaw), 0.0, cos(_casing_camera_yaw))
	var horizontal_right := Vector3(cos(_casing_camera_yaw), 0.0, -sin(_casing_camera_yaw))
	var movement := Vector3.ZERO

	if Input.is_key_pressed(KEY_W):
		movement -= horizontal_forward
	if Input.is_key_pressed(KEY_S):
		movement += horizontal_forward
	if Input.is_key_pressed(KEY_A):
		movement -= horizontal_right
	if Input.is_key_pressed(KEY_D):
		movement += horizontal_right
	if Input.is_key_pressed(KEY_Q):
		movement.y -= 1.0
	if Input.is_key_pressed(KEY_E):
		movement.y += 1.0

	if movement.length_squared() > 0.0:
		var movement_speed := maxf(_casing_camera_distance * 0.45, 4.0)
		if Input.is_key_pressed(KEY_SHIFT):
			movement_speed *= 2.0
		_casing_camera_target += movement.normalized() * movement_speed * delta

	var horizontal_scale := cos(_casing_camera_pitch)
	var vertical_scale := sin(_casing_camera_pitch)
	var camera_offset := Vector3(
		sin(_casing_camera_yaw) * horizontal_scale,
		vertical_scale,
		cos(_casing_camera_yaw) * horizontal_scale
	) * _casing_camera_distance

	_casing_camera.global_position = _casing_camera_target + camera_offset
	_casing_camera.look_at(_casing_camera_target, Vector3.UP)


func _set_casing_guard_routes_visible(visible: bool) -> void:
	_casing_routes_visible = visible
	_clear_casing_route_lines()
	if not visible:
		return

	var route_index := 0
	for actor in get_tree().get_nodes_in_group("Actor"):
		if not bool(actor.get("is_guard")) or actor.process_mode == Node.PROCESS_MODE_DISABLED:
			continue

		var replay_value: Variant = actor.get("replay")
		if not replay_value is Array:
			continue

		var route_points := PackedVector3Array()
		var last_guard_position: Variant = null
		var previous_action_key := ""
		for replay_entry in replay_value:
			if not replay_entry is Array or replay_entry.size() < 3:
				continue

			var action_name := String(replay_entry[2])
			if replay_entry[1] is Vector3:
				var replay_position: Vector3 = replay_entry[1]
				last_guard_position = replay_position
				previous_action_key = ""

				if action_name == "move":
					var route_position := replay_position + Vector3.UP * 0.08
					if route_points.is_empty() or route_points[route_points.size() - 1].distance_to(route_position) >= 0.4:
						route_points.append(route_position)
				continue

			if action_name != "inspect" and action_name != "look at":
				previous_action_key = ""
				continue

			# Inspect/Look at is stored for 25 replay entries to keep the guard
			# at the object. Draw one icon for the whole consecutive action block.
			var action_target_path := String(replay_entry[1])
			var action_key := action_name + "|" + action_target_path
			if action_key == previous_action_key:
				continue
			previous_action_key = action_key

			var marker_position: Vector3
			if last_guard_position is Vector3:
				marker_position = last_guard_position + Vector3.UP * 0.85
			else:
				var target_node := get_node_or_null(NodePath(action_target_path)) as Node3D
				if target_node == null:
					continue
				marker_position = target_node.global_position + Vector3.UP * 1.25

			# Keep both action types readable when a guard performs them at
			# the same location.
			if action_name == "inspect":
				marker_position += Vector3.LEFT * 0.18
			else:
				marker_position += Vector3.RIGHT * 0.18
			_create_casing_route_action_marker(action_name, marker_position)

		if route_points.size() < 2:
			continue

		var route_color := Color.from_hsv(
			float(route_index) / maxf(float(number_of_guards), 1.0),
			0.82,
			1.0
		)
		_casing_route_nodes.append(_create_casing_line(route_points, route_color))
		route_index += 1

	if route_index == 0:
		_casing_index_label.text += " · no saved guard routes"


func _create_casing_route_action_marker(action_name: String, world_position: Vector3) -> void:
	var is_inspect := action_name == "inspect"
	var icon_texture: Texture2D

	if is_inspect:
		if _casing_inspect_icon_texture == null:
			var eye_svg := """
				<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 128 128">
					<path d="M 10 64 C 26 42 44 31 64 31 C 84 31 102 42 118 64 C 102 86 84 97 64 97 C 44 97 26 86 10 64 Z"
						fill="#ffffff" stroke="#101820" stroke-width="9" stroke-linejoin="round"/>
					<circle cx="64" cy="64" r="20" fill="#101820"/>
					<circle cx="70" cy="57" r="6" fill="#ffffff"/>
				</svg>
			"""
			_casing_inspect_icon_texture = _create_casing_action_icon_texture(eye_svg)
		icon_texture = _casing_inspect_icon_texture
	else:
		if _casing_look_at_icon_texture == null:
			var hand_svg := """
				<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 128 128">
					<path d="M 27 64
						L 27 56
						C 27 49 32 45 38 45
						C 44 45 48 49 48 56
						L 48 62
						L 48 25
						C 48 18 53 13 60 13
						C 67 13 72 18 72 25
						L 72 55
						L 72 19
						C 72 12 77 7 84 7
						C 91 7 96 12 96 19
						L 96 59
						L 96 34
						C 96 27 101 22 107 22
						C 113 22 118 27 118 34
						L 118 72
						C 118 81 115 90 110 98
						L 103 109
						C 99 116 92 120 84 120
						L 63 120
						C 51 120 43 115 38 105
						L 25 81
						C 21 74 22 68 27 64 Z"
						fill="#ffffff" stroke="#101820" stroke-width="8" stroke-linejoin="round" stroke-linecap="round"/>
				</svg>
			"""
			_casing_look_at_icon_texture = _create_casing_action_icon_texture(hand_svg)
		icon_texture = _casing_look_at_icon_texture

	if icon_texture == null:
		return

	var marker := Sprite3D.new()
	marker.name = "CasingGuardAction_%s" % ("Inspect" if is_inspect else "LookAt")
	marker.texture = icon_texture
	marker.pixel_size = 0.0015
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.fixed_size = false
	marker.shaded = false
	marker.double_sided = true
	marker.no_depth_test = true
	marker.render_priority = 20
	marker.modulate = Color(0.25, 0.88, 1.0, 1.0) if is_inspect else Color(1.0, 0.78, 0.28, 1.0)
	add_child(marker)
	marker.global_position = world_position
	_casing_route_action_markers.append(marker)


func _create_casing_action_icon_texture(svg_source: String) -> Texture2D:
	var icon_image := Image.new()
	var error := icon_image.load_svg_from_string(svg_source)
	if error != OK:
		push_warning("Could not create a Casing Mode guard action icon from SVG.")
		return null

	return ImageTexture.create_from_image(icon_image)


func _clear_casing_route_lines() -> void:
	for line in _casing_route_nodes:
		if is_instance_valid(line):
			line.queue_free()
	_casing_route_nodes.clear()

	for marker in _casing_route_action_markers:
		if is_instance_valid(marker):
			marker.queue_free()
	_casing_route_action_markers.clear()


func _set_casing_object_links_visible(visible: bool) -> void:
	_casing_links_visible = visible
	_clear_casing_link_line()
	_clear_casing_link_highlights()
	if not visible or _casing_selected_index < 0 or _casing_selected_index >= _casing_interactables.size():
		return

	_draw_casing_object_links(_casing_interactables[_casing_selected_index])


func _get_casing_visible_related_objects(node: Node3D) -> Array[Node3D]:
	var result: Array[Node3D] = []
	var related_value: Variant = node.get("related_objects")
	if not related_value is Array:
		return result

	for related_node in related_value:
		if not related_node is Node3D or not is_instance_valid(related_node):
			continue

		# Doors/windows also use the mission root as floor-visibility metadata.
		# This is not a real connection between two interactable objects.
		if related_node == burglary_target_node:
			continue

		if not result.has(related_node):
			result.append(related_node)

	return result


func _draw_casing_object_links(selected: Node3D) -> void:
	_clear_casing_link_line()
	_clear_casing_link_highlights()
	var linked_nodes := _get_casing_visible_related_objects(selected)

	for candidate in _casing_interactables:
		if candidate == selected:
			continue
		if _get_casing_visible_related_objects(candidate).has(selected) and not linked_nodes.has(candidate):
			linked_nodes.append(candidate)

	if linked_nodes.is_empty():
		_casing_index_label.text += " · no linked objects"
		return

	var points := PackedVector3Array()
	for linked_node in linked_nodes:
		_highlight_casing_linked_object(linked_node)
		points.append(selected.global_position + Vector3.UP * 0.15)
		points.append(linked_node.global_position + Vector3.UP * 0.15)
	_casing_link_line = _create_casing_line(points, Color(0.25, 0.85, 1.0, 1.0), true)


func _clear_casing_link_line() -> void:
	if is_instance_valid(_casing_link_line):
		_casing_link_line.queue_free()
	_casing_link_line = null


func _create_casing_line(
	points: PackedVector3Array,
	line_color: Color,
	use_segments: bool = false
) -> MeshInstance3D:
	var immediate_mesh := ImmediateMesh.new()
	immediate_mesh.surface_begin(
		Mesh.PRIMITIVE_LINES if use_segments else Mesh.PRIMITIVE_LINE_STRIP
	)
	for point in points:
		immediate_mesh.surface_add_vertex(point)
	immediate_mesh.surface_end()

	var line := MeshInstance3D.new()
	line.mesh = immediate_mesh
	line.top_level = true

	var line_material := StandardMaterial3D.new()
	line_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line_material.no_depth_test = true
	line_material.albedo_color = line_color
	line.material_override = line_material

	add_child(line)
	line.global_transform = Transform3D.IDENTITY
	return line


func _exit_casing_mode() -> void:
	Global.casing_mode = false
	Global.return_to_pre_heist = true
	get_tree().change_scene_to_file("res://assets/Scenes/UI/pre_heist_menu.tscn")


func play_music(name: String):
	audio_player.stream = load(name)
	_apply_music_mute_state()
	audio_player.play(Global.musicProgress)


func _apply_music_mute_state() -> void:
	var muted_volume := -80.0 if Global.sound_muted else 0.0
	if is_instance_valid(audio_player):
		audio_player.volume_db = muted_volume
	if is_instance_valid(Global.pre_heist_music_player):
		Global.pre_heist_music_player.volume_db = muted_volume


func _apply_sfx_mute_state() -> void:
	for player in _tool_work_sfx_players.values():
		if is_instance_valid(player):
			player.volume_db = -80.0 if Global.sound_muted else TOOL_WORK_SFX_VOLUME_DB

	for player in _one_shot_sfx_players:
		if is_instance_valid(player):
			var base_volume := float(player.get_meta("unmuted_volume_db", -4.0))
			player.set("volume_db", -80.0 if Global.sound_muted else base_volume)

	if is_instance_valid(_alarm_sfx_player):
		_alarm_sfx_player.volume_db = -80.0 if Global.sound_muted else 0.0


func _update_audio_settings_buttons() -> void:
	var sound_button := get_node_or_null("GUI/PauseMenu/AudioSettings/MuteSound") as Button
	if sound_button != null:
		sound_button.text = "Sound: OFF" if Global.sound_muted else "Sound: ON"
	if is_instance_valid(_casing_sound_button):
		_casing_sound_button.text = "MUSIC: OFF" if Global.sound_muted else "MUSIC: ON"


func _on_mute_sound_button_up() -> void:
	Global.sound_muted = not Global.sound_muted
	_apply_music_mute_state()
	_update_audio_settings_buttons()


func _on_mute_sfx_button_up() -> void:
	Global.sound_muted = not Global.sound_muted
	_apply_sfx_mute_state()
	_update_audio_settings_buttons()
	_update_tool_work_sfx()


func _is_normal_sfx_playback() -> bool:
	# _update_tool_work_sfx() runs after replay processing. The replay is active
	# whenever pause is false, regardless of which UI action caused the replay tick.
	# Keep tool SFX active at normal 1x speed and silent while scrubbing or fast-forwarding.
	return (
		not casing_mode
		and not get_tree().paused
		and not pause
		and not backwards
		and not forwards
		and not skip_to_start_or_end
		and is_equal_approx(timescale, 1.0)
		and not (Global.execute_plan and caught_message != "")
	)


func _get_looping_sfx_stream(sfx_name: String) -> AudioStreamWAV:
	if _looping_sfx_stream_cache.has(sfx_name):
		return _looping_sfx_stream_cache[sfx_name] as AudioStreamWAV

	var source_stream := load(SFX_LOOP_DIRECTORY + sfx_name + ".wav") as AudioStreamWAV
	if source_stream == null:
		push_warning("Could not load looping SFX: " + sfx_name)
		return null

	var loop_stream := source_stream.duplicate() as AudioStreamWAV
	if loop_stream == null:
		push_warning("Could not duplicate looping SFX: " + sfx_name)
		return null

	loop_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop_stream.loop_begin = 0
	loop_stream.loop_end = roundi(loop_stream.get_length() * loop_stream.mix_rate)
	if loop_stream.loop_end <= loop_stream.loop_begin:
		push_warning("Looping SFX has an invalid loop range: " + sfx_name)
		return null

	_looping_sfx_stream_cache[sfx_name] = loop_stream
	return loop_stream


func _get_one_shot_sfx_stream(sfx_name: String) -> AudioStream:
	if _one_shot_sfx_stream_cache.has(sfx_name):
		return _one_shot_sfx_stream_cache[sfx_name] as AudioStream

	var stream := load(SFX_ONESHOT_DIRECTORY + sfx_name + ".wav") as AudioStream
	if stream == null:
		push_warning("Could not load one-shot SFX: " + sfx_name)
		return null

	_one_shot_sfx_stream_cache[sfx_name] = stream
	return stream


func _play_sfx_one_shot(
	sfx_name: String,
	source: Node3D = null,
	only_during_normal_playback: bool = true,
	volume_db: float = -4.0
) -> void:
	if Global.sound_muted:
		return
	if only_during_normal_playback and not _is_normal_sfx_playback():
		return

	var stream := _get_one_shot_sfx_stream(sfx_name)
	if stream == null:
		return

	var player_node: Node
	if is_instance_valid(source):
		var spatial_player := AudioStreamPlayer3D.new()
		spatial_player.stream = stream
		spatial_player.unit_size = 20.0
		spatial_player.max_distance = 250.0
		spatial_player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		spatial_player.volume_db = volume_db
		spatial_player.process_mode = Node.PROCESS_MODE_ALWAYS
		source.add_child(spatial_player)
		player_node = spatial_player
	else:
		var ui_player := AudioStreamPlayer.new()
		ui_player.stream = stream
		ui_player.volume_db = volume_db
		ui_player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(ui_player)
		player_node = ui_player

	player_node.set_meta("unmuted_volume_db", volume_db)
	_one_shot_sfx_players.append(player_node)
	if player_node is AudioStreamPlayer3D:
		(player_node as AudioStreamPlayer3D).finished.connect(_on_one_shot_sfx_finished.bind(player_node))
	else:
		(player_node as AudioStreamPlayer).finished.connect(_on_one_shot_sfx_finished.bind(player_node))
	player_node.call("play")


func _on_one_shot_sfx_finished(player: Node) -> void:
	_one_shot_sfx_players.erase(player)
	if is_instance_valid(player):
		player.queue_free()


func _play_alarm_sfx() -> void:
	var stream := _get_looping_sfx_stream("Sfx_Alarm_Siren")
	if stream == null:
		return

	if not is_instance_valid(_alarm_sfx_player):
		_alarm_sfx_player = AudioStreamPlayer.new()
		_alarm_sfx_player.name = "AlarmSFXPlayer"
		_alarm_sfx_player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(_alarm_sfx_player)

	if _alarm_sfx_player.playing:
		return

	_alarm_sfx_player.stream = stream
	_alarm_sfx_player.volume_db = -80.0 if Global.sound_muted else 0.0
	_alarm_sfx_player.play()


func _update_tool_work_sfx() -> void:
	if Global.sound_muted or not _is_normal_sfx_playback():
		_stop_all_tool_work_sfx()
		return

	var desired_players: Dictionary = {}
	for actor in _replay_actor_nodes:
		if not is_instance_valid(actor) or bool(actor.get("is_guard")):
			continue

		var replay_value: Variant = actor.get("replay")
		if not replay_value is Array or actor.id < 0 or actor.id >= replay_value.size():
			continue

		var replay_entry: Variant = replay_value[actor.id]
		if not replay_entry is Array or replay_entry.size() < 6:
			continue
		if String(replay_entry[2]) != "break" or not bool(replay_entry[4]):
			continue

		var tool := replay_items.get(str(replay_entry[5])) as Node
		if tool == null or not is_instance_valid(tool):
			continue

		var tool_id_value: Variant = tool.get("tool_data_id")
		var tool_id := String(tool_id_value) if tool_id_value != null else ""
		var sfx_name := String(TOOL_WORK_SFX_BY_ID.get(tool_id, "Sfx_Work_General"))
		if sfx_name.is_empty():
			continue
		var stream := _get_looping_sfx_stream(sfx_name)
		if stream == null:
			continue

		desired_players[actor.get_instance_id()] = {
			"actor": actor,
			"stream": stream
		}

	for actor_id in _tool_work_sfx_players.keys().duplicate():
		var player := _tool_work_sfx_players[actor_id] as AudioStreamPlayer3D
		if not is_instance_valid(player):
			_tool_work_sfx_players.erase(actor_id)
			continue
		if not desired_players.has(actor_id):
			player.stop()

	for actor_id in desired_players:
		var info: Dictionary = desired_players[actor_id]
		var actor := info["actor"] as Node3D
		var stream := info["stream"] as AudioStreamWAV
		var player := _tool_work_sfx_players.get(actor_id) as AudioStreamPlayer3D

		if not is_instance_valid(player):
			player = AudioStreamPlayer3D.new()
			player.name = "ToolWorkSFX"
			player.unit_size = 20.0
			player.max_distance = 250.0
			player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
			player.process_mode = Node.PROCESS_MODE_ALWAYS
			actor.add_child(player)
			_tool_work_sfx_players[actor_id] = player

		player.volume_db = -80.0 if Global.sound_muted else TOOL_WORK_SFX_VOLUME_DB
		if player.stream != stream:
			player.stream = stream
			player.play()
		elif not player.playing:
			player.play()


func _stop_all_tool_work_sfx() -> void:
	for player in _tool_work_sfx_players.values():
		if is_instance_valid(player):
			player.stop()


func stop_tool_work_sfx() -> void:
	_stop_all_tool_work_sfx()


func _restore_inspect_window_floor() -> void:
	if not _inspect_disabled_floor:
		return

	if is_instance_valid(_inspect_floor_window) and _inspect_floor_window.has_method("enable_floor"):
		_inspect_floor_window.enable_floor()

	Global.floor_disabled = false
	_inspect_floor_window = null
	_inspect_disabled_floor = false

func _end_active_burglar_inspection(actor: Node3D) -> void:
	if actor != active_burglar: 
		return

	var tooltip = get_node_or_null("GUI/HoverTooltip")
	if tooltip != null and tooltip.has_method("is_node_tooltip_pinned") and tooltip.is_node_tooltip_pinned():
		tooltip.hide_tooltip()

	_restore_inspect_window_floor()


func _show_actor_message(actor, message: String) -> void:
	if actor == null or not is_instance_valid(actor):
		return

	# Guards retain their existing speech bubbles and never get burglar tooltips.
	if !actor.is_guard:
		if message == WINDOW_OCCUPIED_ACTOR_MESSAGE:
			var actor_id: int = actor.get_instance_id()
			var message_state: Dictionary = _window_occupied_actor_message_states.get(actor_id, {})
			# Repeated show calls during the same blocked traversal must not
			# restart the 50-tick minimum visibility period.
			if message_state.is_empty() or not bool(message_state.get("active", false)):
				message_state = {"start_tick": ticks, "active": true}
			_window_occupied_actor_message_states[actor_id] = message_state

		var tooltip = get_node_or_null("GUI/HoverTooltip")
		if tooltip != null:
			tooltip.show_tooltip(actor.unique_name, message, false, actor)
			return

	if actor.has_method("show_text_bubble"):
		actor.show_text_bubble(message)


func _hide_actor_message(actor, message: String) -> void:
	if actor == null or not is_instance_valid(actor) or actor.is_guard:
		return

	if message == WINDOW_OCCUPIED_ACTOR_MESSAGE:
		var actor_id: int = actor.get_instance_id()
		if _window_occupied_actor_message_states.has(actor_id):
			var message_state: Dictionary = _window_occupied_actor_message_states[actor_id]
			message_state["active"] = false
			var elapsed_ticks: int = ticks - int(message_state.get("start_tick", ticks))
			if elapsed_ticks < WINDOW_OCCUPIED_MESSAGE_MIN_TICKS && elapsed_ticks >= 0:
				_window_occupied_actor_message_states[actor_id] = message_state
				return
			_window_occupied_actor_message_states.erase(actor_id)

	var tooltip = get_node_or_null("GUI/HoverTooltip")
	if tooltip != null and tooltip.has_method("hide_actor_message"):
		tooltip.hide_actor_message(actor, message)

func _find_interactable_ancestor(collider: Object, requested_type: int) -> Node3D:
	var current := collider as Node
	while current != null:
		if current is Node3D and current.is_in_group("Interactable"):
			var object_type: Variant = current.get("object_type")
			if object_type != null and int(object_type) == requested_type:
				return current as Node3D
		current = current.get_parent()
	return null


func _find_replay_telemetry_panzer_door() -> Node3D:
	for interactable_value in get_tree().get_nodes_in_group("Interactable"):
		var interactable := interactable_value as Node3D
		if interactable == null:
			continue

		var object_type_value: Variant = interactable.get("object_type")
		if object_type_value == null or int(object_type_value) != 0:
			continue

		if str(interactable.name).to_lower().contains("panzer"):
			return interactable

		var pending_nodes: Array[Node] = []
		for child in interactable.get_children():
			pending_nodes.append(child)

		while not pending_nodes.is_empty():
			var current_node: Node = pending_nodes.pop_back()
			if str(current_node.name).to_lower().contains("panzer"):
				return interactable
			for child in current_node.get_children():
				pending_nodes.append(child)

	return null


func _telemetry_vector3(value: Vector3) -> Array:
	return [value.x, value.y, value.z]


func _write_panzer_replay_sample() -> void:
	if not replay_telemetry_enabled or not Global.execute_plan:
		return

	var details: Dictionary = {
		"sample_phase": "after_replay_and_interactable_update",
		"engine_physics_frames": Engine.get_physics_frames(),
		"engine_physics_ticks_per_second": Engine.physics_ticks_per_second,
		"base_engine_speed": engine_speed,
		"replay_steps_per_physics_frame": _replay_steps_per_physics_frame,
		"replay_step_accumulator": _replay_step_accumulator,
		"engine_time_scale": Engine.time_scale
	}

	var actor_snapshots: Array[Dictionary] = []
	for actor_value in _replay_actor_nodes:
		var actor := actor_value as Node3D
		if actor == null or actor.is_guard or actor.process_mode == Node.PROCESS_MODE_DISABLED:
			continue

		var actor_id: int = int(actor.get("id"))
		var replay_value: Variant = actor.get("replay")
		var actor_snapshot: Dictionary = {
			"name": str(actor.name),
			"id": actor_id,
			"position": _telemetry_vector3(actor.global_position),
			"inside": bool(actor.get("inside")),
			"waiting": bool(actor.get("is_waiting")),
			"opening": bool(actor.get("is_opening"))
		}

		if replay_value is Array:
			var replay_array: Array = replay_value
			actor_snapshot["replay_size"] = replay_array.size()
			if actor_id >= 0 and actor_id < replay_array.size():
				var replay_entry: Array = replay_array[actor_id]
				actor_snapshot["replay_action"] = str(replay_entry[2]) if replay_entry.size() > 2 else ""
				actor_snapshot["replay_entry_tick"] = int(replay_entry[0]) if replay_entry.size() > 0 else -1

		actor_snapshots.append(actor_snapshot)

	details["burglars"] = actor_snapshots

	var camera := get_viewport().get_camera_3d() as Camera3D
	if camera == null and is_instance_valid(_camera):
		camera = _camera

	var door := _replay_telemetry_panzer_door
	if is_instance_valid(door):
		details["panzer_door_found"] = true
		details["panzer_door_path"] = str(door.get_path())
		details["panzer_door_position"] = _telemetry_vector3(door.global_position)
		details["panzer_door_rotation_radians"] = _telemetry_vector3(door.global_rotation)
		details["panzer_door_rotation_degrees"] = _telemetry_vector3(door.global_rotation * (180.0 / PI))
		details["panzer_door_was_opened_by_burglar"] = bool(door.get("was_opened_by_burglar"))
		details["panzer_door_close_door"] = bool(door.get("close_door"))
		details["panzer_door_append"] = bool(door.get("append"))

		var closed_ticks_value: Variant = door.get("door_closed_at_ticks")
		if closed_ticks_value is Array:
			details["panzer_door_closed_at_ticks"] = closed_ticks_value.duplicate(true)

		var door_animation_player := door.get("anim_player") as AnimationPlayer
		if door_animation_player != null:
			details["panzer_door_animation"] = door_animation_player.current_animation
			details["panzer_door_animation_position"] = door_animation_player.current_animation_position
			details["panzer_door_animation_speed"] = door_animation_player.get_playing_speed()
			details["panzer_door_animation_playing"] = door_animation_player.is_playing()
			details["panzer_door_animation_clip"] = str(door.get("current_animation_clip"))
			details["panzer_door_animation_clip_length"] = float(door.get("current_animation_clip_length"))

		var door_damage_value: Variant = door.get("damage")
		if door_damage_value != null:
			details["panzer_door_damage"] = int(door_damage_value)
	else:
		details["panzer_door_found"] = false

	if camera != null:
		var camera_transform: Transform3D = camera.global_transform
		var camera_forward: Vector3 = -camera_transform.basis.z.normalized()
		var camera_rotation_quaternion: Quaternion = camera_transform.basis.orthonormalized().get_rotation_quaternion()
		details["player_camera_path"] = str(camera.get_path())
		details["player_camera_position"] = _telemetry_vector3(camera.global_position)
		details["player_camera_rotation_radians"] = _telemetry_vector3(camera.global_rotation)
		details["player_camera_rotation_degrees"] = _telemetry_vector3(camera.global_rotation * (180.0 / PI))
		details["player_camera_rotation_quaternion"] = [
			camera_rotation_quaternion.x,
			camera_rotation_quaternion.y,
			camera_rotation_quaternion.z,
			camera_rotation_quaternion.w
		]
		details["player_camera_forward"] = _telemetry_vector3(camera_forward)

		if is_instance_valid(door):
			var direction_to_door: Vector3 = door.global_position - camera.global_position
			details["player_camera_distance_to_panzer_door"] = direction_to_door.length()
			if direction_to_door.length_squared() > 0.000001:
				var normalized_direction_to_door := direction_to_door.normalized()
				var alignment_dot: float = clampf(camera_forward.dot(normalized_direction_to_door), -1.0, 1.0)
				details["player_camera_direction_to_panzer_door"] = _telemetry_vector3(normalized_direction_to_door)
				details["player_camera_panzer_door_alignment_dot"] = alignment_dot
				details["player_camera_panzer_door_angle_degrees"] = rad_to_deg(acos(alignment_dot))

	_write_replay_telemetry(
		"panzer_replay_sample",
		active_burglar,
		door if is_instance_valid(door) else null,
		details
	)


func _initialize_replay_telemetry() -> void:
	if not OS.has_feature("editor"):
		replay_telemetry_enabled = false

	if not replay_telemetry_enabled:
		return

	var log_suffix: String = "%d_%d" % [
		int(Time.get_unix_time_from_system()),
		Time.get_ticks_usec()
	]
	_replay_telemetry_run_id = log_suffix
	_replay_telemetry_panzer_door = _find_replay_telemetry_panzer_door()
	_replay_telemetry_path = "user://replay_telemetry_%s.jsonl" % log_suffix
	_replay_telemetry_file = FileAccess.open(_replay_telemetry_path, FileAccess.WRITE)
	if _replay_telemetry_file == null:
		replay_telemetry_enabled = false
		push_warning("Could not open replay telemetry file: " + _replay_telemetry_path)
		return

	print("Replay telemetry file: " + ProjectSettings.globalize_path(_replay_telemetry_path))
	if _replay_telemetry_panzer_door == null:
		push_warning("Replay telemetry could not find a Panzer door in the mission.")
	_write_replay_telemetry(
		"session_start",
		null,
		null,
		{
			"mission": str(burglary_target),
			"plan_id": str(Global.get("current_plan_id")),
			"execute_plan": Global.execute_plan,
			"panzer_door_found": is_instance_valid(_replay_telemetry_panzer_door),
			"panzer_door_path": str(_replay_telemetry_panzer_door.get_path()) if is_instance_valid(_replay_telemetry_panzer_door) else "",
			"physics_ticks_per_second": Engine.physics_ticks_per_second,
			"editor_build": OS.has_feature("editor")
		}
	)


func _exit_tree() -> void:
	Engine.physics_ticks_per_second = int(ProjectSettings.get_setting("physics/common/physics_ticks_per_second", 60))
	Engine.max_physics_steps_per_frame = int(ProjectSettings.get_setting("physics/common/max_physics_steps_per_frame", 8))
	Engine.time_scale = 1.0

	if _replay_telemetry_file != null:
		_write_replay_telemetry(
			"session_end",
			active_burglar,
			_replay_telemetry_panzer_door,
			{
				"outcome": "success" if was_success else ("failure" if was_caught else "incomplete"),
				"failure_message": caught_message,
				"cash": cash,
				"minimum_loot": min_loot
			}
		)
		_replay_telemetry_file.flush()
		_replay_telemetry_file.close()
		_replay_telemetry_file = null


func _get_replay_telemetry_object(actor: Node3D) -> Node3D:
	if not is_instance_valid(actor):
		return null

	var replay_value: Variant = actor.get("replay")
	if not replay_value is Array:
		return null

	var replay_array: Array = replay_value
	var actor_id: int = int(actor.get("id"))
	if actor_id < 0 or actor_id >= replay_array.size():
		return null

	var entry: Array = replay_array[actor_id]
	if entry.size() < 3:
		return null

	var action_name: String = str(entry[2])
	var object_path := ""
	if action_name == "break" or action_name == "open" or action_name == "use" or action_name == "doorcheck":
		object_path = str(entry[1])
	elif action_name == "movethroughwindow" and entry.size() > 3:
		object_path = str(entry[3])
	elif action_name == "move" and entry.size() > 5 and str(entry[4]) == "doorcheck":
		object_path = str(entry[5])

	if object_path.is_empty():
		return null
	return get_node_or_null(object_path) as Node3D


func _should_trace_replay_actor(actor: Node3D) -> bool:
	if not replay_telemetry_enabled or not is_instance_valid(actor):
		return false

	var replay_value: Variant = actor.get("replay")
	if not replay_value is Array:
		return false

	var replay_array: Array = replay_value
	var actor_id: int = int(actor.get("id"))
	if actor_id < 0 or actor_id >= replay_array.size():
		return false

	var first_index: int = maxi(actor_id - 1, 0)
	var last_index: int = mini(actor_id + 2, replay_array.size())
	for replay_index in range(first_index, last_index):
		var entry: Array = replay_array[replay_index]
		if entry.size() < 3:
			continue
		var action_name: String = str(entry[2])
		if (
			action_name == "break"
			or action_name == "movethroughwindow"
			or action_name == "doorcheck"
			or action_name == "open"
		):
			return true

	return false


func _write_replay_telemetry(
	event_name: String,
	actor: Node3D = null,
	object: Node3D = null,
	details: Dictionary = {}
) -> void:
	if not replay_telemetry_enabled or _replay_telemetry_file == null:
		return

	if object == null and is_instance_valid(actor):
		object = _get_replay_telemetry_object(actor)

	var record: Dictionary = {
		"time_ms": Time.get_ticks_msec(),
		"time_usec": Time.get_ticks_usec(),
		"run_id": _replay_telemetry_run_id,
		"event": event_name,
		"ticks": ticks,
		"direction": "backwards" if backwards else ("forwards" if forwards else "normal"),
		"pause": pause,
		"play": play,
		"timescale": timescale,
		"actual_timescale": actual_timescale,
		"engine_physics_frames": Engine.get_physics_frames(),
		"engine_physics_ticks_per_second": Engine.physics_ticks_per_second
	}

	if is_instance_valid(actor):
		var actor_id: int = int(actor.get("id"))
		var replay_value: Variant = actor.get("replay")
		record["actor"] = str(actor.name)
		record["actor_id"] = actor_id
		record["actor_position"] = str(actor.global_position)
		record["actor_inside"] = bool(actor.get("inside"))
		record["actor_waiting"] = bool(actor.get("is_waiting"))
		record["actor_opening"] = bool(actor.get("is_opening"))
		record["actor_interacting_with"] = str(actor.get("object_that_is_being_interacted_with"))
		record["wait_from_to_ticks"] = str(actor.get("wait_from_to_ticks"))

		if replay_value is Array:
			var replay_array: Array = replay_value
			record["replay_size"] = replay_array.size()
			if actor_id >= 0 and actor_id < replay_array.size():
				var entry: Array = replay_array[actor_id]
				record["replay_entry"] = str(entry)
				record["replay_entry_tick"] = int(entry[0]) if entry.size() > 0 else -1
				record["replay_action"] = str(entry[2]) if entry.size() > 2 else ""
				record["replay_available"] = str(entry[4]) if entry.size() > 4 else ""
				record["replay_applied"] = str(entry[6]) if entry.size() > 6 else ""
				record["replay_applied_damage"] = str(entry[7]) if entry.size() > 7 else ""

				if actor_id > 0 and replay_array[actor_id - 1].size() > 2:
					record["previous_action"] = str(replay_array[actor_id - 1][2])
				if actor_id + 1 < replay_array.size() and replay_array[actor_id + 1].size() > 2:
					record["next_action"] = str(replay_array[actor_id + 1][2])

	if is_instance_valid(object):
		record["object_path"] = str(object.get_path())
		record["object_position"] = str(object.global_position)
		record["object_rotation"] = str(object.global_rotation)
		var object_type_value: Variant = object.get("object_type")
		if object_type_value != null:
			record["object_type"] = int(object_type_value)
		var object_was_opened_by_burglar: Variant = object.get("was_opened_by_burglar")
		if object_was_opened_by_burglar != null:
			record["object_was_opened_by_burglar"] = bool(object_was_opened_by_burglar)
		var object_damage: Variant = object.get("damage")
		if object_damage != null:
			record["object_damage"] = int(object_damage)
		var object_damaged: Variant = object.get("damaged")
		if object_damaged != null:
			record["object_damaged"] = bool(object_damaged)
		var animation_player: AnimationPlayer = object.get("anim_player") as AnimationPlayer
		if animation_player != null:
			record["object_animation"] = animation_player.current_animation
			record["object_animation_position"] = animation_player.current_animation_position
			record["object_animation_speed"] = animation_player.get_playing_speed()
			record["object_animation_playing"] = animation_player.is_playing()
			record["object_animation_clip"] = str(object.get("current_animation_clip"))
			record["object_animation_clip_length"] = object.get("current_animation_clip_length")

	if not details.is_empty():
		record["details"] = details

	_replay_telemetry_file.store_line(JSON.stringify(record))
	_replay_telemetry_file.flush()


func _actor_replay_targets_object(actor: Node3D, object: Node3D) -> bool:
	if not is_instance_valid(actor) or not is_instance_valid(object):
		return false
	if actor.replay.is_empty() or actor.id < 0 or actor.id >= actor.replay.size():
		return false

	var replay_entry: Array = actor.replay[actor.id]
	if replay_entry.size() < 3:
		return false

	var object_path: String = str(object.get_path())
	var action_name: String = str(replay_entry[2])

	if action_name == "break" or action_name == "open" or action_name == "use":
		return str(replay_entry[1]) == object_path
	if action_name == "movethroughwindow":
		return replay_entry.size() > 3 and str(replay_entry[3]) == object_path
	if action_name == "doorcheck":
		return str(replay_entry[1]) == object_path
	if (
		action_name == "move"
		and replay_entry.size() > 5
		and str(replay_entry[4]) == "doorcheck"
	):
		return str(replay_entry[5]) == object_path

	return false


func _actor_marked_action_is_active(actor: Node3D) -> bool:
	if not is_instance_valid(actor):
		return false
	if actor.replay.is_empty() or actor.id < 0 or actor.id >= actor.replay.size():
		return false

	var entry: Array = actor.replay[actor.id]
	if entry.size() <= 3:
		return false

	var action_name: String = str(entry[2])
	if action_name != "open" and action_name != "use":
		return false

	var object_path: String = str(entry[1])
	var step_name: String = str(entry[3])
	if step_name == "first" or step_name == "last":
		return true
	if step_name != "intermediate":
		return false

	# If the next replay entry no longer belongs to this same action/object,
	# this intermediate entry is the trailing padding tick and the action is
	# already finished.
	if actor.id + 1 >= actor.replay.size():
		return false
	var next_entry: Array = actor.replay[actor.id + 1]
	if (
		next_entry.size() <= 3
		or next_entry[2] != action_name
		or str(next_entry[1]) != object_path
	):
		return false

	# "open" and "use" both have a padding tick after "last".
	# If the nearest previous marker is "last", the actual interaction
	# has already ended even though the replay cursor is still on the
	# same object/action.
	for replay_index in range(actor.id - 1, -1, -1):
		var previous_entry: Array = actor.replay[replay_index]
		if (
			previous_entry.size() <= 3
			or previous_entry[2] != action_name
			or str(previous_entry[1]) != object_path
			):
			break

		var previous_step_name: String = str(previous_entry[3])
		if previous_step_name == "last":
			return false
		if previous_step_name == "first":
			return true

	return false


func _actor_object_action_is_finished(actor: Node3D, object: Node3D) -> bool:
	if not is_instance_valid(actor) or not is_instance_valid(object):
		return true
	if actor.replay.is_empty() or actor.id < 0 or actor.id >= actor.replay.size():
		return true

	var entry: Array = actor.replay[actor.id]
	if entry.size() < 3 or not _actor_replay_targets_object(actor, object):
		return true

	var action_name: String = str(entry[2])
	if action_name == "break":
		# The final break tick has already reached the durable state.
		return object.damage == object_durability
	if action_name == "open" or action_name == "use":
		return not _actor_marked_action_is_active(actor)

	if action_name == "movethroughwindow":
		if actor.id >= actor.replay.size() - 1:
			return true
		var next_entry: Array = actor.replay[actor.id + 1]
		return (
			next_entry.size() <= 4
			or next_entry[2] != "movethroughwindow"
			or str(next_entry[3]) != str(object.get_path())
			or bool(next_entry[4]) != bool(entry[4])
		)

	return false


func object_occupied(actor:Node3D, object:Node3D):
	if not is_instance_valid(object):
		return false

	for other in _replay_actor_nodes:
		if (
			other == actor
			or other.is_guard
			or other.get_parent() != self
			or other.object_that_is_being_interacted_with != object
		):
			continue
		if not _actor_replay_targets_object(other, object):
			continue
		if _actor_object_action_is_finished(other, object):
			continue
		return true

	return false


func _is_actor_stopped_at_failed_doorcheck(actor: Node3D) -> bool:
	if not is_instance_valid(actor) or actor.is_guard:
		return false
	if actor.replay.is_empty() or actor.id < 0 or actor.id >= actor.replay.size():
		return false

	var entry: Array = actor.replay[actor.id]
	return (
		entry.size() > 5
		and entry[2] == "doorcheck"
		and not bool(entry[3])
		and bool(entry[4])
		and ticks >= int(entry[5])
	)


func _is_switch_use_reserved_by_other(actor: Node3D, switch_object: Node3D) -> bool:
	var switch_id: int = switch_object.get_instance_id()
	if not _switch_use_reservations.has(switch_id):
		return false

	var reservation: Dictionary = _switch_use_reservations[switch_id]
	var release_tick: int = int(reservation.get("release_tick", -1))
	if release_tick >= 0 and ticks >= release_tick:
		_switch_use_reservations.erase(switch_id)
		return false

	return int(reservation.get("actor_id", 0)) != actor.get_instance_id()


func _is_switch_use_active_replay_step(actor: Node3D) -> bool:
	if not is_instance_valid(actor) or actor.replay.is_empty():
		return false
	if actor.id < 0 or actor.id >= actor.replay.size():
		return false

	var entry: Array = actor.replay[actor.id]
	if entry.size() <= 3 or entry[2] != "use":
		return false

	var object_path: String = str(entry[1])
	var step_name: String = str(entry[3])
	if step_name == "first" or step_name == "last":
		return true
	if step_name != "intermediate":
		return false

	# Use replays have one padding tick before "first" and one after "last".
	# Only intermediate ticks between those markers belong to the actual press.
	for replay_index in range(actor.id - 1, -1, -1):
		var previous_entry: Array = actor.replay[replay_index]
		if (
			previous_entry.size() <= 3
			or previous_entry[2] != "use"
			or str(previous_entry[1]) != object_path
		):
			break

		var previous_step_name: String = str(previous_entry[3])
		if previous_step_name == "last":
			return false
		if previous_step_name == "first":
			return true

	return false


func _reserve_switch_use(actor: Node3D, switch_object: Node3D) -> void:
	_switch_use_reservations[switch_object.get_instance_id()] = {
		"actor_id": actor.get_instance_id(),
		"release_tick": -1
	}


func _finish_switch_use(actor: Node3D, switch_object: Node3D) -> void:
	var switch_id: int = switch_object.get_instance_id()
	if not _switch_use_reservations.has(switch_id):
		return

	var reservation: Dictionary = _switch_use_reservations[switch_id]
	if int(reservation.get("actor_id", 0)) == actor.get_instance_id():
		# Keep the reservation through the end of this replay tick so another
		# actor processed later in the same frame cannot trigger the switch too.
		reservation["release_tick"] = ticks + 1
		_switch_use_reservations[switch_id] = reservation


func _is_window_occupied_by_other_burglar(actor: Node3D, window: Node3D) -> bool:
	if not is_instance_valid(window):
		return false

	for other in _replay_actor_nodes:
		if (
			other == actor
			or other.is_guard
			or other.get_parent() != self
		):
			continue
		if other.replay.is_empty() or other.id < 0 or other.id >= other.replay.size():
			continue

		var other_entry: Array = other.replay[other.id]
		if other_entry.size() <= 4:
			continue

		# A break entry that is due now claims the window even if this
		# actor has not been processed yet in the current replay tick.
		# This keeps the result independent of actor processing order.
		if (
			other_entry[2] == "break"
			and (other_entry[0] == -1 or ticks >= int(other_entry[0]))
			and _actor_replay_targets_object(other, window)
			and not _actor_object_action_is_finished(other, window)
		):
			return true

		# An actor already performing an open interaction also owns the
		# window. A rejected traversal must keep its own object reference null;
		# otherwise object_occupied() could interrupt this interaction.
		if (
			other.object_that_is_being_interacted_with == window
			and other_entry[2] == "open"
			and _actor_replay_targets_object(other, window)
			and not _actor_object_action_is_finished(other, window)
		):
			return true

		if (
			other.object_that_is_being_interacted_with != window
			or other_entry[2] != "movethroughwindow"
		):
			continue

		# The final movethroughwindow tick is the arrival tick. The burglar
		# has completely passed the window during this tick, so it must not
		# block another burglar even if the actor has not been processed yet.
		var other_is_on_final_window_tick :bool= (
			other_entry[0] != -1
			or other.id == other.replay.size() - 1
			or other.replay[other.id + 1].size() <= 4
			or other.replay[other.id + 1][2] != "movethroughwindow"
			or str(other.replay[other.id + 1][3]) != str(window.get_path())
			or bool(other.replay[other.id + 1][4]) != bool(other_entry[4])
		)
		if other_is_on_final_window_tick:
			continue

		if _actor_replay_targets_object(other, window):
			return true

	return false

func replay_backwards(actor:Node3D):

	# A blocked door check holds the replay cursor in place during forward
	# playback. Releasing this wait while rewinding lets the cursor leave it.
	if actor.id >= 0 and actor.id < actor.replay.size():
		var replay_entry: Array = actor.replay[actor.id]
		var is_door_check_wait: bool = (
			(replay_entry.size() >= 3 and replay_entry[2] == "doorcheck")
			or (
				replay_entry.size() >= 6
				and replay_entry[2] == "move"
				and replay_entry[4] == "doorcheck"
			)
		)
		if actor.is_waiting and is_door_check_wait:
			actor.is_waiting = false
			actor.object_that_is_being_interacted_with = null

		if replay_entry.size() >= 3 and replay_entry[2] == "doorcheck":
			# Rewinding over a doorcheck starts a fresh timed attempt when
			# playback reaches it again.
			actor.is_waiting = false
			actor.object_that_is_being_interacted_with = null
			if replay_entry.size() > 3:
				replay_entry[3] = false
			if replay_entry.size() > 4:
				replay_entry[4] = false
			if replay_entry.size() > 5:
				replay_entry.resize(4)

	# Rewinding can leave the Inspect entries without passing through the
	# forward-only cleanup below. End the inspection as soon as the replay
	# cursor has moved back to an earlier, non-Inspect action.
	if actor == active_burglar and actor.id >= 0 and actor.id < actor.replay.size():
		var current_action := String(actor.replay[actor.id][2])
		if current_action != "inspect":
			var tooltip = get_node_or_null("GUI/HoverTooltip")
			var has_pinned_inspect_tooltip = (
				tooltip != null
				and tooltip.has_method("is_node_tooltip_pinned")
				and tooltip.is_node_tooltip_pinned()
			)
			if actor.is_inspecting or _inspect_disabled_floor or has_pinned_inspect_tooltip:
				actor.is_inspecting = false
				_end_active_burglar_inspection(actor)

	while(!actor.wait_from_to_ticks.is_empty()):
		if(actor.wait_from_to_ticks[actor.wait_from_to_ticks.size()-1][0] > ticks):
			actor.wait_from_to_ticks.pop_back()
		else:
			break

	var offset:Vector3
	var found_door_or_window := false
	var found_window := false
	var found_object:Node3D
	var window_is_occupied := false
	var found_waiting_position := false
	if((actor.replay[actor.id][2] != "move" && actor.replay[actor.id][2] != "movethroughwindow" && actor.replay[actor.id][2] != "droplootstart" && actor.replay[actor.id][2] != "droplootend" && actor.replay[actor.id][2] != "moveinsidecar") && (ticks <= actor.replay[actor.id][0] || actor.replay[actor.id][0] == -1)): 
		if(actor.replay[actor.id][2] == "use"):
			if(!actor.replay[actor.id][4]):
				actor.object_that_is_being_interacted_with = null
				_show_actor_message(actor, "That won't work")
			else:
				actor.object_that_is_being_interacted_with = get_node(str(actor.replay[actor.id][1]))
				#get_node(str(actor.replay[actor.id][1])).anim_player.current_animation = "Action"
				if(actor.replay[actor.id][3]== "last" && is_equal_approx(get_node(str(actor.replay[actor.id][1])).anim_player.current_animation_position,get_node(str(actor.replay[actor.id][1])).current_animation_clip_length)):
					get_node(str(actor.replay[actor.id][1])).play_animation(get_node(str(actor.replay[actor.id][1])).animation_name, true, true)
				elif(actor.replay[actor.id][3]== "last" && get_node(str(actor.replay[actor.id][1])).anim_player.current_animation_position == 0.0):
					get_node(str(actor.replay[actor.id][1])).play_animation(get_node(str(actor.replay[actor.id][1])).animation_name, false, true)
				if(actor.replay[actor.id][3] == "last"):
					if(actor.replay[actor.id][0] == ticks + 1 or actor.replay[actor.id][0] == -1):
						var switch_object: Node = get_node(str(actor.replay[actor.id][1]))
						var switch_activation_id: String = str(actor.get_instance_id()) + ":" + str(actor.id)
						var restored_timed_switch: bool = false
						if switch_object.has_method("erase_switch_timer"):
							restored_timed_switch = bool(
								switch_object.call("erase_switch_timer", switch_activation_id)
							)
						if not restored_timed_switch:
							for related_object in switch_object.related_objects:
								#is camera or light barrier
								if related_object.object_type == 7:
									related_object.toggle_power_state()
								#is alarm
								if related_object.object_type == 8 or related_object.object_type == 9:
									related_object.is_off = false
		if(actor.replay[actor.id][2]== "takeend" and actor.replay[actor.id][3]):
			found_object = replay_items.get(str(actor.replay[actor.id][4]))
			if(is_instance_valid(found_object) && !is_item_in_world(found_object)):
				found_object.process_mode = Node.PROCESS_MODE_ALWAYS
				found_object.visible = true
				cash -= found_object.value
				actor.current_carrying_weight -= found_object.weight
				actor.bag.get_child(0).get_child(0).remove_child(found_object)
				get_node("NavigationRegion3D/" + burglary_target_name + ("/Outside" if !actor.inside else ("/Inside" + "/Floor" + str(actor.current_floor)))).add_child(found_object)
				selected_car.current_load -= found_object.weight
				found_object.remove_from_group("Item")
				found_object.add_to_group("Interactable")
				found_object.global_position = actor.replay[actor.id][1]
				if(found_object.global_position.is_equal_approx(found_object.original_position)):
					found_object.object_type = 4
					found_object.global_rotation = found_object.base_rotation
				else:
					found_object.object_type = 11
				found_object.scale /= 4
				found_object.base_scale /= 4
				actor.update_bag()
				offset = actor.global_position - found_object.global_position
				rotate_actor(actor, offset)
		elif(actor.replay[actor.id][2] == "break" or actor.replay[actor.id][2] == "open"):
			found_object = get_node(str(actor.replay[actor.id][1]))
			offset = actor.global_position - found_object.global_position
			rotate_actor(actor,offset)
			#if(found_object.lock_type != 3):
			var replay_action_was_applied: bool = bool(actor.replay[actor.id][4])
			if actor.replay[actor.id][2] == "break":
				replay_action_was_applied = (
					actor.replay[actor.id].size() > 6
					and bool(actor.replay[actor.id][6])
				)
				_write_replay_telemetry(
					"break_rewind_check",
					actor,
					found_object,
					{
						"will_revert": replay_action_was_applied,
						"nominal_step": int(actor.replay[actor.id][3]),
						"recorded_applied_damage": int(actor.replay[actor.id][7]) if actor.replay[actor.id].size() > 7 else -1
					}
				)
			if replay_action_was_applied:
				if(actor.is_waiting):
					actor.is_waiting = false
					#REMINDER I disabled this without testing, maybe it is needed
					#actor.id += 1
					#actor.currentid = actor.id +1
				if(actor.replay[actor.id][2] == "break"):
					var tool = null
					if not actor.is_guard and actor.replay[actor.id].size() > 5:
						tool = replay_items.get(str(actor.replay[actor.id][5]))
					# Guard replays must never execute burglar-only tool actions.
					if actor.is_guard:
						tool = null
					if is_instance_valid(tool) and tool.tool_efficencies[found_object.lock_type] && tool.material_efficencies[found_object.object_material] != 0 and found_object.is_breakable and actor.skills[found_object.lock_type] != 0:
						if(found_object.damage == 0):
							actor.replay[actor.id][6] = false
							actor.replay[actor.id][7] = 0
							actor.finished_working = true
							actor.progress_bar.visible = false
						else:
							actor.finished_working = false
						if(!actor.finished_working):
							if(!bool(actor.replay[actor.id][6])):
								actor.object_that_is_being_interacted_with = null
							else:
								actor.object_that_is_being_interacted_with = found_object
								
								actor.progress_bar.visible = true
								var guard_that_hears_the_most:Node3D
								for listener in _replay_noise_listener_nodes:
									if not listener.is_in_group("Actor") and (listener.damage == object_durability or listener.is_off):
										continue
									var loudness = (hearing_base_line/((listener.global_position.distance_to(found_object.global_position))* (1.0/listener.hearing)))* (tool.loudness[found_object.object_material]/100.0)
									if(loudness > max_loudness):
										max_loudness = loudness
										guard_that_hears_the_most = listener				
									$GUI/NoiseLevelProgessBar.value = max_loudness
										
								if($GUI/NoiseLevelProgessBar.value > noise_threshold):
									$GUI/NoiseLevelProgessBar.get("theme_override_styles/fill").bg_color = Color(1,0,0)
								else:
									$GUI/NoiseLevelProgessBar.get("theme_override_styles/fill").bg_color = Color(0,1,0)
								#TODO do this stuff
								#var guard_that_hears_the_most:Node3D
								actor.progress_bar.value = found_object.damage
								var damage_before_rewind: int = int(found_object.damage)
								var damage_to_rewind: int = int(actor.replay[actor.id][7])
								found_object.damage -= damage_to_rewind
								actor.replay[actor.id][6] = false
								actor.replay[actor.id][7] = 0
								_write_replay_telemetry(
									"break_rewind_applied",
									actor,
									found_object,
									{
										"damage_before": damage_before_rewind,
										"damage_removed": damage_to_rewind,
										"damage_after": int(found_object.damage)
									}
								)
								if(found_object.damage <= 0):
									found_object.damage = 0
									found_object.damaged = false
								actor.progress_bar.value = found_object.damage
								#print("backwards, actor.progress_bar.value: " +str(actor.progress_bar.value)+" at id" + str(actor.id) + " at ticks" + str(ticks))
					else: 
						_show_actor_message(actor, "That won't work")
				elif(actor.replay[actor.id][2] == "open"):
					#TODO I disabled most of this, is this a good idea?
					if(!actor.replay[actor.id][4]): #&& (found_object.anim_player.current_animation_position != 0.0 && !is_equal_approx(found_object.anim_player.current_animation_position,found_object.current_animation_clip_length))):
						actor.object_that_is_being_interacted_with = null
						_show_actor_message(actor, "someone is already working here!")
					else:
						actor.object_that_is_being_interacted_with = found_object
					#get_node(str(actor.replay[actor.id][1])).anim_player.current_animation = "Action"
					#TODO ??? why does it check for object type 1 and 2, I added to allow it when going through windows from the inside, does it work?
						if(get_node(str(actor.replay[actor.id][1])).damage == object_durability || actor.is_guard): #&& get_node(str(actor.replay[actor.id][1])).object_type != 0 &&get_node(str(actor.replay[actor.id][1])).object_type != 1):
							if(actor.replay[actor.id][3]== "last" && get_node(str(actor.replay[actor.id][1])).anim_player.current_animation_position == 0.0):#if(get_node(str(actor.replay[actor.id][1])).anim_player.is_playing()): 
								pass#REMINDER I removed this, since the doors should record this themselves#get_node(str(actor.replay[actor.id][1])).play_animation(get_node(str(actor.replay[actor.id][1])).animation_name, false, true)
							elif(actor.replay[actor.id][3]== "last"):
								if(get_node(str(actor.replay[actor.id][1])).object_type != 0):
									pass#get_node(str(actor.replay[actor.id][1])).play_animation(get_node(str(actor.replay[actor.id][1])).animation_name, true, true)
						#REMINDER what is this for?
						elif(get_node(str(actor.replay[actor.id][1])).damage != object_durability && !(get_node(str(actor.replay[actor.id][1])).object_type == 1 && actor.inside)):
							_show_actor_message(actor, "the object is locked!")
						#get_node(str(actor.replay[actor.id][1])).anim_player.advance(-delta)
				#actor.is_opening = true
	elif(typeof(actor.replay[actor.id][1]) == TYPE_VECTOR3 && (ticks <= actor.replay[actor.id][0] || actor.replay[actor.id][0] == -1)):
		if(actor.replay[actor.id][2] == "droplootend"):
			var dropped_loot = replay_items.get(str(actor.replay[actor.id][4]))
			if actor.replay[actor.id].size() >= 6:
				var cargo_vehicle := get_node_or_null(str(actor.replay[actor.id][5])) as Node3D
				if dropped_loot and dropped_loot.object_type == 10 and cargo_vehicle != null:
					_restore_loot_from_vehicle(dropped_loot, actor, cargo_vehicle)
			elif dropped_loot and dropped_loot.object_type == 11:
				actor.current_carrying_weight += dropped_loot.weight
				cash += dropped_loot.value
				selected_car.current_load += dropped_loot.weight
				create_item_from_interactable(dropped_loot, actor)
		elif(actor.replay[actor.id][2] != "droplootstart"):
			actor.is_zoomed_onto_object = false
			
			#if(actor.replay[actor.id][2] != "idle"):
				#actor.text_bubble.visible = false
					
			if(actor.replay[actor.id][2] != "moveinsidecar"):
				actor.mesh_root.visible = true
					
			if(actor.replay[actor.id][2] == "movethroughwindow"):
		
				found_window = true
				found_object = get_node(str(actor.replay[actor.id][3]))
				_write_replay_telemetry(
					"window_rewind_step",
					actor,
					found_object,
					{
						"traversal_reservation": bool(actor.replay[actor.id][4]),
						"traversal_executed": bool(actor.replay[actor.id][6]) if actor.replay[actor.id].size() > 6 else null,
						"recorded_inside": bool(actor.replay[actor.id][5])
					}
				)
				
				var previous_is_window_sequence_end :bool= (
					actor.id > 0
					and actor.replay[actor.id - 1].size() > 0
					and actor.replay[actor.id - 1][0] != -1
				)
				if(
					actor.id == 0
					or previous_is_window_sequence_end
					or actor.replay[actor.id - 1].size() <= 3
					or actor.replay[actor.id - 1][2] != "movethroughwindow"
					or str(actor.replay[actor.id - 1][3]) != str(found_object.get_path())
				):
					actor.inside = actor.replay[actor.id][5]
					if(actor.inside):
						disable_spring_arm()
					else:
						enable_spring_arm()

				if(
					actor.id == 0
					or actor.id == actor.replay.size() - 1
					or previous_is_window_sequence_end
					or actor.replay[actor.id - 1].size() <= 3
					or actor.replay[actor.id - 1][2] != "movethroughwindow"
					or str(actor.replay[actor.id - 1][3]) != str(found_object.get_path())
				):
					actor.object_that_is_being_interacted_with = null
				else:
					if(actor.replay[actor.id][4]):
						actor.object_that_is_being_interacted_with = found_object
					else:
						actor.object_that_is_being_interacted_with = null
			else:
				actor.object_that_is_being_interacted_with = null
			
			#actor.text_bubble.visible = false
			#REMINDER I commented this out, dunno if it is needed
			#if(actor.is_waiting):
				#actor.is_waiting = false
				#actor.id -=1
				#actor.currentid = actor.id- 1
			actor.finished_working = false
			#actor.is_opening = false
			
			if(!found_object or is_equal_approx(found_object.anim_player.current_animation_position,found_object.current_animation_clip_length)):
				for i in range(actor.id, 0, -1):
					if(typeof(actor.replay[i][1]) == TYPE_VECTOR3):
						if(!(actor.global_position.is_equal_approx(actor.replay[i][1]))):
							offset = actor.replay[i][1] - actor.mesh_root.global_position
							break
					else:
						offset = actor.replay[actor.id][1] - actor.mesh_root.global_position
						break
			else:
				offset = actor.mesh_root.global_position - found_object.global_position
			
			
			var move = true
			var space_state = get_world_3d().direct_space_state
			
			var query:PhysicsRayQueryParameters3D
			
			var found_index = -1
			
			if(actor.id != actor.replay.size()-1):
				#if(typeof(actor.replay[actor.id+1][1]) == TYPE_VECTOR3):
				if(actor.waiting_positions.size() > 0):
					for i in range(0,ticks):
						if(i == actor.waiting_positions.size()):
							break
						#REMINDER changed from ticks + 2
						if(actor.waiting_positions[i][0] == ticks):
							found_waiting_position = true
							found_index = i
					if(found_waiting_position):
						#query = PhysicsRayQueryParameters3D.create(actor.global_position,actor.replay[actor.id+1][1])
						#query.collide_with_areas = true
						#for a in _replay_actor_nodes:
							#query.exclude = [a]
						#query.set_collide_with_bodies(false)
						found_door_or_window = true								
						#print(backwards)
						#print("found door at " + str(ticks) + " ticks" + "\n" + " while on position " +  str(actor.global_position))
							
							
					
			actor.ray.force_raycast_update()
			#var result = space_state.intersect_ray(query)#actor.ray.get_collider()	
			#if(result):
				##TODO currently it seems like actors arent correctly filtered out, so this might block the door from being detected in some cases
				#if(result.collider.get_parent().is_in_group("Interactable")):
					#if(result.collider.get_parent().is_breakable && result.collider.get_parent().object_type == 0):
						#found_door_or_window = true
			if(found_door_or_window):
				if(actor.waiting_positions.size() > 0):
					var object_being_waited_for = get_node(actor.waiting_positions[found_index][1])
					if(((object_being_waited_for.damage == object_durability || object_being_waited_for.object_type == 1) && !actor.is_guard) || (actor.is_guard && !object_being_waited_for.was_opened_by_burglar)):
						#if(get_node(actor.waiting_positions[actor.waiting_positions.size()-1][1]).anim_player.current_animation_position != 0 && get_node(actor.waiting_positions[actor.waiting_positions.size()-1][1]).anim_player.is_playing):
						#actor.is_opening = true
						if(actor.waiting_positions.size()> 0):
							actor.is_waiting = true
							move = false
							#print("waiting...\n")
						actor.waiting_positions.pop_back()
						#debug_file.store_line(str(ticks) + " ," + str(backwards))
					
						#FIXME this was not thought through
			
			
		
			
			# Field [4] is the live window reservation state.
			# Field [6] records whether a window or door movement step was actually executed.
			var replay_step_is_available = actor.replay[actor.id][3]
			if actor.replay[actor.id][2] == "movethroughwindow":
				replay_step_is_available = actor.replay[actor.id][6]
			elif(
				actor.replay[actor.id][2] == "move"
				and actor.replay[actor.id].size() >= 7
				and actor.replay[actor.id][4] == "doorcheck"
			):
				replay_step_is_available = actor.replay[actor.id][6]

			if(move && actor.replay[actor.id][2] != "idle" and replay_step_is_available):
				if(actor.is_waiting):
					actor.is_waiting = false
					#actor.id -=1
					#actor.currentid = actor.id- 1
				#actor.is_opening = false
				actor.is_opening = false
				
				if(found_window and !found_object.is_ground_floor_window):
					offset = actor.mesh_root.global_position - found_object.global_position
					_show_actor_message(actor, "I am not gonna jump out the window!")	
				else:		
					actor.global_position = actor.replay[actor.id][1]
					if(!debug_mode && actor.global_position.distance_squared_to(burglary_target_node.mission_center.global_position if burglary_target_node.mission_center else 0.0) > burglary_target_node.max_distance_squared_from_mission):
						_show_actor_message(actor, "I'm moving too far away from the mission")
				
			rotate_actor(actor,offset)
			actor.progress_bar.visible = false
			#$GUI/NoiseLevelProgessBar.visible = false
		
	# Finish the recorded backward movement before applying the wait interval.
	# The replay cursor is rewound by the caller after this function returns.
	if(!actor.wait_from_to_ticks.is_empty()):
		var active_wait:Array = actor.wait_from_to_ticks[actor.wait_from_to_ticks.size()-1]
		if(active_wait[0] <= ticks && active_wait[1] >= ticks):
			return

	if(!found_window):
		_hide_actor_message(actor, "Someone else is using that right now!")	

	if(actor.anim_player):	
		if(!actor.replay.is_empty()):
			if(!(ticks != actor.replay[actor.id][0] && actor.replay[actor.id][0] != -1)):
				if(!pause):
					actor.previous_animation_position = actor.anim_player.current_animation_position
					var open_interaction_direction := -1 if backwards else 1
					if actor.open_interaction_animation_direction != open_interaction_direction:
						actor.has_played_open_interaction_animation = false
						actor.open_interaction_animation_direction = open_interaction_direction
					var play_open_anim := false
					if(found_door_or_window):
						if(found_window and !is_equal_approx(get_node(actor.replay[actor.id][3]).anim_player.current_animation_position,get_node(actor.replay[actor.id][3]).current_animation_clip_length)):
							play_open_anim = true
						elif(!found_window and (found_door_or_window or !is_equal_approx(get_node(actor.replay[actor.id][1].anim_player).current_animation_position,get_node(actor.replay[actor.id][1]).current_animation_clip_length))):
							play_open_anim = true
					if found_window and not bool(actor.replay[actor.id][4]):
						# A traversal rejected during forward playback must also stay
						# visually idle while rewinding its recorded window points.
						actor.has_played_open_interaction_animation = false
						actor.play_animation("idle", true, true)
					elif(play_open_anim):
						if not actor.has_played_open_interaction_animation:
							actor.play_animation("open", true, true)
							actor.has_played_open_interaction_animation = true
						elif(found_waiting_position || (found_window and (window_is_occupied || !get_node(actor.replay[actor.id][3]).is_ground_floor_window))):
							actor.play_animation("idle", true, true)
						elif(actor.current_animation_clip == ""):
							actor.play_animation("idle", true, true)
					else:
						if actor.replay[actor.id][2] != "open":
							actor.has_played_open_interaction_animation = false
						if(found_waiting_position || (found_window and (window_is_occupied || !get_node(actor.replay[actor.id][3]).is_ground_floor_window))):
							actor.play_animation("idle", true, true)
						elif(actor.replay[actor.id][2] == "open"):
							found_object = get_node(str(actor.replay[actor.id][3])) if found_window else get_node(str(actor.replay[actor.id][1]))
							if(
								(found_object.anim_player.current_animation_position == 0.0 || is_equal_approx(found_object.anim_player.current_animation_position,found_object.current_animation_clip_length))
								and not actor.has_played_open_interaction_animation
							):
								actor.play_animation("open", true, true)
								actor.has_played_open_interaction_animation = true
							elif(actor.current_animation_clip == ""):
								actor.play_animation("idle", true, true)
						else:
							actor.play_animation(actor.replay[actor.id][2], true, true)
func replay_forwards(actor:Node3D):
	
	var move = true
	var skip_anim := false
	var offset:Vector3
	var found_door_or_window := false
	var found_window := false
	var found_object :Node3D
	var window_is_occupied := false
	var window_traversal_rejected := false
	var window_traversal_start := false
	var window_traversal_end := false
	var window_sequence_start_index := -1
	var window_sequence_end_index := -1
	var is_door_check :bool = (
		actor.replay[actor.id][2] == "move"
		and actor.replay[actor.id].size() >= 6
		and actor.replay[actor.id][4] == "doorcheck"
	)
	var is_door_check_wait: bool = (
		is_door_check or actor.replay[actor.id][2] == "doorcheck"
	)

	if(is_door_check_wait and !actor.wait_from_to_ticks.is_empty() and actor.wait_from_to_ticks[actor.wait_from_to_ticks.size()-1][1] == INT32_MAX):
		actor.wait_from_to_ticks[actor.wait_from_to_ticks.size()-1][1] = ticks

	if(!is_door_check_wait and !actor.wait_from_to_ticks.is_empty() and actor.wait_from_to_ticks[actor.wait_from_to_ticks.size()-1][1] == INT32_MAX):
		if(typeof(actor.replay[actor.id][1]) == TYPE_VECTOR3 and (is_equal_approx(actor.replay[actor.id][1].distance_to(actor.mesh_root.global_position), actor.character_speed) or actor.replay[actor.id][1].distance_to(actor.mesh_root.global_position) < actor.character_speed)):
			actor.wait_from_to_ticks[actor.wait_from_to_ticks.size()-1][1] = ticks	
	
	if(!is_door_check_wait and !actor.wait_from_to_ticks.is_empty()):
		if(actor.wait_from_to_ticks[actor.wait_from_to_ticks.size()-1][1] > ticks):
			skip_anim = true
			if(actor.replay[actor.id][2] == "move"):
				actor.replay[actor.id][3] = false
			elif(actor.replay[actor.id][2] == "movethroughwindow"):
				actor.replay[actor.id][6] = false
			return
	
	if((actor.replay[actor.id][2] != "move" && actor.replay[actor.id][2] != "movethroughwindow" && actor.replay[actor.id][2] != "droplootstart" && actor.replay[actor.id][2] != "droplootend" && actor.replay[actor.id][2] != "idle" && actor.replay[actor.id][2] != "moveinsidecar") && (ticks >= actor.replay[actor.id][0] || actor.replay[actor.id][0] == -1)):
		var object:Node3D
		if(actor.replay[actor.id][2] !="takestart" &&actor.replay[actor.id][2] != "takeend"):
			object = get_node(str(actor.replay[actor.id][1]))
		else:
			object = replay_items.get(str(actor.replay[actor.id][4]))
		if(actor.replay[actor.id][2] == "use"):
			var use_was_already_rejected: bool = not bool(actor.replay[actor.id][4])
			var is_switch_use_step: bool = (
				object.object_type != 2
				or _is_switch_use_active_replay_step(actor)
			)
			var switch_use_is_blocked: bool = (
				object.object_type == 2
				and is_switch_use_step
				and _is_switch_use_reserved_by_other(actor, object)
			)
			# The leading/trailing padding ticks consume replay time only. In
			# particular, the trailing tick must not reserve the switch again
			# after the "last" step has released it.
			if object.object_type == 2 and not is_switch_use_step:
				actor.object_that_is_being_interacted_with = null
			elif (
				use_was_already_rejected
				or switch_use_is_blocked
				or (object.object_type != 2 and object_occupied(actor, object))
			):
				actor.object_that_is_being_interacted_with = null
				_show_actor_message(actor, "That won't work")
				set_replay_not_occupied(actor, "use", false)
			else:
				if object.object_type == 2:
					# Claim only the actual press steps, from "first" through "last".
					_reserve_switch_use(actor, object)
				if(actor.replay[actor.id][3] == "first" and object.object_type == 2):
					_play_sfx_one_shot("Sfx_ClickClack", object)
				set_replay_not_occupied(actor, "use", true)
				actor.object_that_is_being_interacted_with = object
				if(actor.replay[actor.id][3]== "first" && object.anim_player.current_animation_position == 0.0):
					object.play_animation(object.animation_name, false, true)
					#get_node(str(actor.replay[actor.id][1])).append_door_opening("forwards")
				if(actor.replay[actor.id][3]== "first" && is_equal_approx(object.anim_player.current_animation_position,object.current_animation_clip_length)):
						object.play_animation(object.animation_name, true, true)
				if(actor.replay[actor.id][3]== "last"):
					if(actor.replay[actor.id][0] == ticks or actor.replay[actor.id][0] == -1):
						if(
							recording
							and !Global.load_replay
							and actor.replay[actor.id][0] == -1
						):
							# During the real recording, persist the exact tick at
							# which the switch has finished being pressed.
							# Playback can then reproduce this absolute moment.
							actor.replay[actor.id][0] = ticks
						var timed_switch_handled_targets: bool = false
						var switch_activation_is_new: bool = true
						if object.has_method("append_switch_timer"):
							var switch_activation_id: String = str(actor.get_instance_id()) + ":" + str(actor.id)
							var switch_result: Variant = object.call(
								"append_switch_timer",
								ticks,
								switch_activation_id
							)
							if switch_result is Dictionary:
								timed_switch_handled_targets = bool(switch_result.get("handled", false))
								switch_activation_is_new = bool(switch_result.get("new", true))
							else:
								timed_switch_handled_targets = bool(switch_result)

						if switch_activation_is_new:
							for related_object in object.related_objects:
								if not is_instance_valid(related_object):
									continue
								#is door
								if related_object.object_type == 0:
									related_object.toggle_open_state()
									related_object.was_opened_by_burglar = true
									if actor.id == actor.replay.size() - 2:
										for i in range(int(related_object.opening_time)):
											var parts = []
											parts.append(-1)
											parts.append(actor.global_position)
											parts.append("idle")
											actor.replay.append(parts.duplicate())
								#is camera or light barrier
								if related_object.object_type == 7 and not timed_switch_handled_targets:
									related_object.toggle_power_state()
								#is alarm
								if (
									(related_object.object_type == 8 or related_object.object_type == 9)
									and not timed_switch_handled_targets
								):
									related_object.is_off = true
						#get_node(str(actor.replay[actor.id][1])).append_door_opening("backwards")		
						if object.object_type == 2:
							_finish_switch_use(actor, object)
		if(actor.replay[actor.id][2] == "takeend"):
			var can_pick_up = true
			object = replay_items.get(str(actor.replay[actor.id][4]))
			if(!is_item_in_world(object) && !actor.bag.is_ancestor_of(object)):
				can_pick_up = false
				_show_actor_message(actor, "someone already picked it up")
				for i in range(actor.id,actor.id-actor.pickup_time,-1):
					if(actor.replay[i][2] == "takestart" or actor.replay[i][2] == "takeend"):
						actor.replay[i][3] = false
					else:
						break
			else:
				if((actor.current_carrying_weight + object.weight) > actor.max_capacity):
					can_pick_up = false
					if(is_item_in_world(object)):
						_show_actor_message(actor, "it doesn't fit in my bag anymore")
				if((selected_car.current_load + object.weight) > selected_car.max_capacity):
					can_pick_up = false
					if(is_item_in_world(object)):
						_show_actor_message(actor, "it doesn't fit in the car anymore")
				if(!actor.is_inspecting && object.is_in_container):
					can_pick_up = false
					_show_actor_message(actor, "I can't see anything from the outside")
				if(can_pick_up and is_item_in_world(object)):
					cash += object.value
					actor.current_carrying_weight += object.weight
					selected_car.current_load += object.weight
					object.visible = false
					object.global_position = actor.replay[actor.id][1]
					object.process_mode = Node.PROCESS_MODE_DISABLED
					create_item_from_interactable(object, actor)
					for i in range(actor.id, -1, -1):
						if(actor.replay[i][2] == "takestart" or actor.replay[i][2] == "takeend"):
							actor.replay[i][3] = true
						else:
							break
					actor.update_bag()
					_play_sfx_one_shot("Sfx_PickUp", actor)
				
		else:
		#FIXME this needs to be changed for loot as it is can be a child of interactables
			if(actor.replay[actor.id][2] == "doorcheck"):
				var door := get_node_or_null(str(actor.replay[actor.id][1])) as Node3D
				if(door == null):
					actor.is_waiting = true
				else:
					actor.object_that_is_being_interacted_with = door
					offset = actor.global_position - door.global_position
					var door_is_open := is_equal_approx(
						door.anim_player.current_animation_position,
						door.current_animation_clip_length
					)
					var door_can_be_opened :bool = actor.is_guard or door.damage == object_durability

					var door_is_opening :bool = (
						door.anim_player.is_playing()
						and door.anim_player.get_playing_speed() > 0.0
					)

					if(door_is_open):
						actor.is_waiting = false
						actor.replay[actor.id][3] = true
					elif(door_is_opening):
						# A switch or another actor may already be opening the
						# door. Wait for that animation instead of treating the
						# door as locked.
						actor.is_waiting = true
					elif(door_can_be_opened):
						if(!door.anim_player.is_playing()):
							door.play_animation(door.animation_name, false, true)
							if door.object_type == 0:
								_play_sfx_one_shot("Sfx_Door_Open", door)
							if(!actor.is_guard):
								door.was_opened_by_burglar = true
							else:
								door.was_opened_by_burglar = false
						actor.is_waiting = true
					else:
						# A closed door that this burglar cannot open still costs
						# the same replay time as a normal door-opening attempt.
						# Keep the timer on this doorcheck so playback can stop
						# cleanly after that duration instead of waiting forever.
						var doorcheck_entry: Array = actor.replay[actor.id]
						if doorcheck_entry.size() <= 4:
							doorcheck_entry.append(false)
						if not bool(doorcheck_entry[4]):
							_show_actor_message(actor, "the object is locked!")
							doorcheck_entry[4] = true
						if doorcheck_entry.size() <= 5:
							var opening_duration_ticks: int = maxi(ceili(float(door.opening_time)), 1)
							doorcheck_entry.append(ticks + opening_duration_ticks)

						actor.object_that_is_being_interacted_with = null
						actor.is_waiting = ticks < int(doorcheck_entry[5])
						if not actor.is_waiting:
							doorcheck_entry[3] = false
			elif(typeof(actor.replay[actor.id][1]) == TYPE_VECTOR3):
				offset = actor.global_position - actor.replay[actor.id][1]
			else:
				var pos: Vector3
				if(is_item_in_world(get_node(str(actor.replay[actor.id][1])))):
					pos = get_node(str(actor.replay[actor.id][1])).global_position
				else:
					pos = Vector3.ZERO
				offset = actor.global_position - pos
			rotate_actor(actor, offset)
			if(true):#object.lock_type != 3):
				if(actor.replay[actor.id][2] == "break"):
					var tool = null
					if not actor.is_guard and actor.replay[actor.id].size() > 5:
						tool = replay_items.get(str(actor.replay[actor.id][5]))
					#if tool efficiency is not 0 for this object
					# A malformed/stale guard replay must not execute a burglar tool action.
					if actor.is_guard:
						tool = null
					if is_instance_valid(tool) and tool.tool_efficencies[object.lock_type] and tool.material_efficencies[object.object_material] and object.is_breakable and actor.skills[object.lock_type] != 0:
						for alarm in _replay_alarm_nodes:
							if(alarm.damage != object_durability && !alarm.is_off):
								for obj in alarm.related_objects:
									if(obj == get_node(str(actor.replay[actor.id][1]))):
										print_caught_message("caught by " +alarm.name)
						if actor.replay[actor.id].size() <= 6:
							actor.replay[actor.id].append(false)
						if actor.replay[actor.id].size() <= 7:
							actor.replay[actor.id].append(0)
						var break_is_occupied: bool = object_occupied(actor, object)
						var break_was_already_complete: bool = object.damage == object_durability
						if(!break_is_occupied && !break_was_already_complete):
							# [4] controls availability; [6] and [7] track the damage applied by this tick.
							actor.replay[actor.id][4] = true
							actor.finished_working = false
							if(!actor.finished_working):
								actor.object_that_is_being_interacted_with = object
								
								#TODO this has to probably be adjusted for multiple burglars, so that the actual loudest value is shown
								actor.progress_bar.visible = true
								var guard_that_hears_the_most:Node3D
								for listener in _replay_noise_listener_nodes:
									if not listener.is_in_group("Actor") and (listener.damage == object_durability or listener.is_off):
										continue
									var loudness = (hearing_base_line/((listener.global_position.distance_to(object.global_position))* (1.0/listener.hearing)))* (tool.loudness[object.object_material]/100.0)
									if(loudness > max_loudness):
										max_loudness = loudness
										guard_that_hears_the_most = listener	
														
										$GUI/NoiseLevelProgessBar.value = max_loudness
											
								if($GUI/NoiseLevelProgessBar.value > noise_threshold):
									if(guard_that_hears_the_most):
										$GUI/NoiseLevelProgessBar.get("theme_override_styles/fill").bg_color = Color(1,0,0)
										var name
										if(guard_that_hears_the_most.is_in_group("Actor")):
											name = guard_that_hears_the_most.unique_name
										else:
											name = guard_that_hears_the_most.name
										print_caught_message("you have been heard by " + name + " at " + $GUI/TimerLabel.get_time_as_string())
								else:
									$GUI/NoiseLevelProgessBar.get("theme_override_styles/fill").bg_color = Color(0,1,0)
								actor.progress_bar.value = object.damage
								var damage_before_hit:int= object.damage
								object.damage += actor.replay[actor.id][3]
								object.damaged = tool.damaging
								if(object.damage > object_durability):
									object.damage = object_durability
								actor.replay[actor.id][7] = object.damage - damage_before_hit
								actor.replay[actor.id][6] = actor.replay[actor.id][7] > 0
								_write_replay_telemetry(
									"break_forward_applied",
									actor,
									object,
									{
										"damage_before": damage_before_hit,
										"requested_step": int(actor.replay[actor.id][3]),
										"damage_applied": int(actor.replay[actor.id][7]),
										"damage_after": int(object.damage)
									}
								)
								actor.progress_bar.value = object.damage
								#print("forwards, actor.progress_bar.value: " +str(actor.progress_bar.value)+" at id" + str(actor.id) + " at ticks" + str(ticks))
								if(actor.progress_bar.value == object_durability):
									actor.progress_bar.visible = false
									if damage_before_hit < object_durability:
										_play_sfx_one_shot("Sfx_CrackingFinished", object)
						else:
							_write_replay_telemetry(
								"break_forward_blocked",
								actor,
								object,
								{
									"blocked_by_occupancy": break_is_occupied,
									"already_at_durability": break_was_already_complete
								}
							)
							set_replay_not_occupied(actor, "break", false)
							if(object.damage != object_durability):
								#actor.is_waiting = true
								actor.object_that_is_being_interacted_with = null
								_show_actor_message(actor, "someone is already working here!")
							else:
								actor.is_waiting = false
								actor.finished_working = true
							#for i in range(actor.replay.size()-1-actor.id):
								###actor.change_ticks = true
								#actor.replay[actor.id+i][0] += 1
					else:
						_show_actor_message(actor, "That won't work")
				#TODO this is currently skipped, aka the first tick is skipped
				elif(actor.replay[actor.id][2] == "open"):
					var open_was_already_rejected: bool = (
						actor.replay[actor.id].size() > 4
						and not bool(actor.replay[actor.id][4])
					)
					if open_was_already_rejected:
						actor.object_that_is_being_interacted_with = null
					elif(get_node(str(actor.replay[actor.id][1])).damage == object_durability || actor.is_guard || (get_node(str(actor.replay[actor.id][1])).object_type == 1 && actor.inside)):
						#get_node(str(actor.replay[actor.id][1])).anim_player.current_animation = "Action"
						if(object_occupied(actor,object)): #&& (object.anim_player.current_animation_position != 0.0 && !is_equal_approx(object.anim_player.current_animation_position,object.current_animation_clip_length))):
							actor.object_that_is_being_interacted_with = null
							_show_actor_message(actor, "someone is already working here!")
							set_replay_not_occupied(actor, "open", false)
						else:
							if(actor.replay[actor.id][3]== "first"):
								set_replay_not_occupied(actor, "open", true)				
								actor.object_that_is_being_interacted_with = object 
								if(get_node(str(actor.replay[actor.id][1])).anim_player.current_animation_position == 0.0):
									object.play_animation(object.animation_name, false, true)
									if object.object_type == 0:
										_play_sfx_one_shot("Sfx_Door_Open", object)
									elif object.object_type == 1:
										_play_sfx_one_shot("Sfx_Window_Open", object)
									else:
										_play_sfx_one_shot("Sfx_Open_Misc", object)
									if(!actor.is_guard):
										get_node(str(actor.replay[actor.id][1])).was_opened_by_burglar = true
									else:
										get_node(str(actor.replay[actor.id][1])).was_opened_by_burglar = false
									#get_node(str(actor.replay[actor.id][1])).append_door_opening("forwards")
								#TODO add object closing when open
								elif(is_equal_approx(get_node(str(actor.replay[actor.id][1])).anim_player.current_animation_position, get_node(str(actor.replay[actor.id][1])).current_animation_clip_length) && (get_node(str(actor.replay[actor.id][1])).object_type == 0 || get_node(str(actor.replay[actor.id][1])).object_type == 3)):
										get_node(str(actor.replay[actor.id][1])).play_animation(get_node(str(actor.replay[actor.id][1])).animation_name, true, true)
										if object.object_type == 0:
											_play_sfx_one_shot("Sfx_Door_Shut", object)
										else:
											_play_sfx_one_shot("Sfx_Open_Misc", object)
										#get_node(str(actor.replay[actor.id][1])).append_door_opening("backwards")		
								#elif(get_node(str(actor.replay[actor.id][1])).anim_player.current_animation_position == get_node(str(actor.replay[actor.id][1])).current_animation_clip_length):
						#if door is already open or being opened while trying to go trough it, delete the opening record
						#TODO this is not working currently
						#elif(is_object_occupied || get_node(str(actor.replay[actor.id][1])).anim_player.current_animation_position == get_node(str(actor.replay[actor.id][1])).current_animation_clip_length):
							#for i in range(25):
								#actor.replay.remove_at(actor.id)
							#actor.replay.size() -= 25
							#for i in range(actor.replay.size()-actor.id):
								##actor.replay.remove_at(actor.id+i)
								##FIXME this whole code in this section is very questionable, I didn't think about it very much
								#actor.replay[actor.id + i][0] = ticks +i +1
							#TODO this fixes some issues (the id being to low for the burglar to move) but introduces others
							#actor.id += 1
					else:
						actor.object_that_is_being_interacted_with = null
						_show_actor_message(actor, "the object is locked!")
						# The recorded open action already contains opening_time
						# replay entries. Reject the remaining entries, but let them
						# consume their ticks rather than retrying the same open.
						set_replay_not_occupied(actor, "open", false)
						#get_node(str(actor.replay[actor.id][1])).anim_player.advance(delta)
		
				elif(actor.replay[actor.id][2] == "inspect"):
					var inspected_object = get_node(str(actor.replay[actor.id][1]))
					if(is_item_in_world(inspected_object) and inspected_object.object_type != 11):
						var is_open := false
						if(inspected_object.object_type != 4 && inspected_object.anim_player != null):
							is_open = is_equal_approx(inspected_object.anim_player.current_animation_position, inspected_object.current_animation_clip_length)
						if(is_open):
							actor.is_inspecting = true
							actor.object_that_is_being_interacted_with = inspected_object
						if(!play && !Global.load_replay && !forwards && !actor.is_guard):
							if(actor == active_burglar):
								# From outside, inspecting a window temporarily hides upper floors.
								# This does not move or zoom the camera.
								if(inspected_object.object_type == 1 && !actor.inside && !Global.floor_disabled):
									var related_targets = inspected_object.related_objects
									if(!related_targets.is_empty() && inspected_object.has_method("disable_floor") && inspected_object.has_method("enable_floor")):
										inspected_object.disable_floor()
										Global.floor_disabled = true
										_inspect_floor_window = inspected_object
										_inspect_disabled_floor = true
							if(is_open && inspected_object.object_type == 3):
								if(actor == active_burglar):
									actor.is_zoomed_onto_object = true
									for obj in _replay_interactable_nodes:
										if(obj.owner and obj.owner.name == burglary_target_name):
											if(obj.object_type != 4):
												obj.area.process_mode = Node.PROCESS_MODE_DISABLED
									if(!camera_base.global_position.is_equal_approx(inspected_object.zoom_in_position.global_position)):
										actor.camera_position_before_zoom_onto_object = camera_base.global_position
										actor.camera_rotation_before_zoom_onto_object = camera_base.global_rotation
										spring_arm_length_before_zoom_in = spring_arm.spring_length
									spring_arm.spring_length = zoom_in_spring_arm_length
									camera_base.global_position = inspected_object.zoom_in_position.global_position
									camera_base.global_rotation = inspected_object.zoom_in_position.global_rotation
									active_burglar.mesh_root.visible = false
								active_burglar.object_that_is_being_interacted_with = inspected_object
							else:
								var inspection_tooltip = get_node_or_null("GUI/HoverTooltip")
								if inspection_tooltip != null:
									inspection_tooltip.show_node_tooltip(inspected_object, true, actor)
						elif(actor.is_guard):
							# Guard inspection is used for detecting missing or damaged items.
							if(!is_item_in_world(inspected_object) || !inspected_object.global_position.is_equal_approx(inspected_object.original_position)):
								print_caught_message("missing object found at " + str(ticks)+" by "+ actor.unique_name)
							elif(inspected_object.damaged):
								print_caught_message("opened object found at " + str(ticks)+" by "+ actor.unique_name)
					elif(actor.is_guard):
						print_caught_message("missing object found at " + str(ticks)+" by "+ actor.unique_name)
				elif(actor.replay[actor.id][2] == "look at"):
					if(get_node(str(actor.replay[actor.id][1])).damage == object_durability):
						print_caught_message("damaged object found at " + str(ticks)+" by "+ actor.unique_name)
	
	elif(typeof(actor.replay[actor.id][1]) == TYPE_VECTOR3 && (ticks >= actor.replay[actor.id][0] || actor.replay[actor.id][0] == -1)):
		if(actor.replay[actor.id][2] == "droplootend"):
			var dropped_loot = replay_items.get(str(actor.replay[actor.id][4]))
		
			if actor.replay[actor.id].size() >= 6:
				var cargo_vehicle := get_node_or_null(str(actor.replay[actor.id][5])) as Node3D
				if dropped_loot and dropped_loot.object_type == 10 and cargo_vehicle != null:
					_store_loot_in_vehicle(dropped_loot, actor, cargo_vehicle)
			elif dropped_loot and dropped_loot.object_type == 10:
				actor.current_carrying_weight -= dropped_loot.weight
				cash -= dropped_loot.value
				selected_car.current_load -= dropped_loot.weight
				dropped_loot.get_parent().remove_child(dropped_loot)
				get_node("NavigationRegion3D/" + burglary_target_name + ("/Outside" if !actor.inside else ("/Inside" + "/Floor" + str(actor.current_floor)))).add_child(dropped_loot)
				dropped_loot.remove_from_group("Item")
				dropped_loot.add_to_group("Interactable")
				dropped_loot.object_type = 11
				dropped_loot.global_position = actor.replay[actor.id][1]
				dropped_loot.visible = true
				dropped_loot.area.process_mode = Node.PROCESS_MODE_INHERIT
				dropped_loot.scale /= 4
				dropped_loot.base_scale /= 4
				dropped_loot.global_rotation = Vector3.ZERO
				dropped_loot.owner = burglary_target_node
				selected_tool = null
		elif(actor.replay[actor.id][2] != "droplootstart"):
			actor.is_waiting = false
			
			if(actor.id + 1< actor.replay.size()-1 and typeof(actor.replay[actor.id+2][1]) == TYPE_VECTOR3):
				actor.is_inspecting = false
				if(actor == active_burglar):
					_end_active_burglar_inspection(actor)
							
			if(actor.replay[actor.id][2] == "moveinsidecar" || (actor.is_zoomed_onto_object && actor == active_burglar)):
				actor.mesh_root.visible = false
			else:
				actor.mesh_root.visible = true			
			
			#if(actor.replay[actor.id][2] != "idle"):
				#actor.text_bubble.visible = false
			actor.finished_working = false
			
			move = true

			if(is_door_check):
				found_door_or_window = true
				found_object = get_node_or_null(str(actor.replay[actor.id][5]))
				
			
			var found_waiting_position = false
			
			var found_index = -1
			
			#for i in range(0,ticks):
				#if(i == actor.waiting_positions.size()):
					#break
				#if(actor.waiting_positions[i][0] == ticks):
					##print("found waiting position at " + str(ticks))
					#found_waiting_position = true
					#found_index = i
			
			if(found_waiting_position):
				found_door_or_window = true
				found_object = get_node(actor.waiting_positions[found_index][1])
			
			if(actor.replay[actor.id][2] == "movethroughwindow"):
				found_window = true
				found_object = get_node(str(actor.replay[actor.id][3]))
				var window_path := str(found_object.get_path())
				window_traversal_start = (
					actor.id == 0
					or actor.replay[actor.id - 1].size() <= 4
					or actor.replay[actor.id - 1][0] != -1
					or actor.replay[actor.id - 1][2] != "movethroughwindow"
					or str(actor.replay[actor.id - 1][3]) != window_path
					or bool(actor.replay[actor.id - 1][4]) != bool(actor.replay[actor.id][4])
				)
				window_traversal_end = (
					actor.replay[actor.id][0] != -1
					or actor.id == actor.replay.size() - 1
					or actor.replay[actor.id + 1].size() <= 4
					or actor.replay[actor.id + 1][2] != "movethroughwindow"
					or str(actor.replay[actor.id + 1][3]) != window_path
					or bool(actor.replay[actor.id + 1][4]) != bool(actor.replay[actor.id][4])
				)

				window_sequence_start_index = actor.id
				while window_sequence_start_index > 0:
					var previous_window_entry: Array = actor.replay[window_sequence_start_index - 1]
					if (
						previous_window_entry.size() <= 4
						or previous_window_entry[0] != -1
						or previous_window_entry[2] != "movethroughwindow"
						or str(previous_window_entry[3]) != window_path
						or bool(previous_window_entry[4]) != bool(actor.replay[actor.id][4])
					):
						break
					window_sequence_start_index -= 1

				window_sequence_end_index = actor.id
				while window_sequence_end_index + 1 < actor.replay.size():
					var next_window_entry: Array = actor.replay[window_sequence_end_index + 1]
					if (
						actor.replay[window_sequence_end_index][0] != -1
						or next_window_entry.size() <= 4
						or next_window_entry[2] != "movethroughwindow"
						or str(next_window_entry[3]) != window_path
						or bool(next_window_entry[4]) != bool(actor.replay[actor.id][4])
					):
						break
					window_sequence_end_index += 1

				# The first entry decides whether this traversal is allowed.
				# A rejected traversal is marked on every entry via replay field [4].
				# Later entries then advance without waiting or moving, even after
				# another burglar has left the window.
				window_is_occupied = false
				if window_traversal_start:
					window_is_occupied = _is_window_occupied_by_other_burglar(actor, found_object)
					window_traversal_rejected = window_is_occupied
					set_replay_not_occupied(actor, "movethroughwindow", not window_is_occupied)
					if window_is_occupied:
						actor.object_that_is_being_interacted_with = null
					else:
						actor.object_that_is_being_interacted_with = found_object
				elif not bool(actor.replay[actor.id][4]):
					window_traversal_rejected = true
					actor.object_that_is_being_interacted_with = null
				else:
					actor.object_that_is_being_interacted_with = found_object

				if window_traversal_end and not window_traversal_rejected:
					# The last movethroughwindow entry is the arrival tick.
					# Release the reservation before other actors are processed.
					actor.object_that_is_being_interacted_with = null

				if window_traversal_rejected:
					# Do not hold the replay cursor here. Consume the remaining
					# points of this already-rejected traversal without moving.
					actor.object_that_is_being_interacted_with = null
					actor.is_waiting = false
					move = false
				else:
					if (
						found_object.is_ground_floor_window
						and (
							found_object.damage == object_durability
							or actor.inside
							or is_equal_approx(
								found_object.anim_player.current_animation_position,
								found_object.current_animation_clip_length
							)
						)
						and window_traversal_end
					):
						actor.inside = !actor.replay[actor.id][5]
						if actor.inside:
							disable_spring_arm()
						else:
							enable_spring_arm()

					if (
						not is_equal_approx(
							found_object.anim_player.current_animation_position,
							found_object.current_animation_clip_length
						)
						or window_is_occupied
					):
						found_door_or_window = true
			else:
				actor.object_that_is_being_interacted_with = null

			if found_window:
				if window_is_occupied:
					_show_actor_message(actor, "Someone else is using that right now!")
				else:
					_hide_actor_message(actor, "Someone else is using that right now!")

			if(found_door_or_window):
				#print("found door at: " + str(ticks))
				var object_is_passable = false
				if(actor.is_guard):
					object_is_passable = true
				if(found_object.damage == object_durability or is_equal_approx(found_object.anim_player.current_animation_position,found_object.current_animation_clip_length)):
					object_is_passable = true
				elif(found_object.object_type == 1):
					if(actor.replay[actor.id][5] == true):
						object_is_passable = true

				# Only the traversal's entry tick can be blocked by another burglar.
				if(found_window && window_is_occupied):
					object_is_passable = false

				if found_window:
					_write_replay_telemetry(
						"window_forward_check",
						actor,
						found_object,
						{
							"damage_is_durable": found_object.damage == object_durability,
							"animation_is_open": is_equal_approx(found_object.anim_player.current_animation_position, found_object.current_animation_clip_length),
							"recorded_inside_flag": bool(actor.replay[actor.id][5]),
							"other_burglar_occupies_window": window_is_occupied,
							"traversal_start": window_traversal_start if found_window else false,
							"traversal_end": window_traversal_end,
							"object_is_passable": object_is_passable,
							"skip_animation": skip_anim
						}
					)

				if(object_is_passable && !skip_anim):							
					if((!found_object.anim_player.is_playing() && !is_equal_approx(found_object.anim_player.current_animation_position,found_object.current_animation_clip_length)) || found_waiting_position):
						#print("playing animation at ticks " + str(ticks) + " and id " + str(active_burglar.id))
						found_object.play_animation(found_object.animation_name, false, true)
						if(found_window):
							_play_sfx_one_shot("Sfx_Window_Open")
						if(found_waiting_position):
							found_object.anim_player.seek(actor.waiting_positions[found_index][2])
						if(!actor.is_guard):
							found_object.was_opened_by_burglar = true
						else:
							found_object.was_opened_by_burglar = false
						#found_object.append_door_opening("forwards")
						#actor.is_opening = true
						actor.is_waiting = true
						#print("waiting...\n")
						var add_waiting_position = true
						for i in range(0,ticks):
							if(i == actor.waiting_positions.size()):
								break
							if(actor.waiting_positions[i][0] >= ticks%(actor.max_ticks+1)):
								add_waiting_position = false
								break
							if(actor.waiting_positions[i][0] == ticks%(actor.max_ticks+1)):
								add_waiting_position = false
						
						if (add_waiting_position):
							var array = []
							array.append(ticks)
							array.append(found_object.get_path())
							array.append(found_object.anim_player.current_animation_position)
							actor.waiting_positions.append(array.duplicate())
							#print("added waiting position for actor "+ actor.name + " while at position " + str(actor.global_position) + ", id: " + str(actor.id))
							
						move = false
						#var array = []
						#array.append(ticks)
						#array.append(actor.global_position)
						#actor.replay.insert(actor.id,array)
						#TODO need to check if the ticks have already been moved
						#TODO I commented this out to test setting it to is_waiting instead etc.
						#for i in range(actor.replay.size()-1-actor.id):
							#if(actor.replay[actor.id][0] == ticks || actor.change_ticks):
								#actor.change_ticks = true
								#actor.replay[actor.id+i][0] += 1
						#actor.replay.size() +=1
						#debug_file.store_line(str(ticks) + " ," + str(backwards))
						
							
					elif(!is_equal_approx(found_object.anim_player.current_animation_position,found_object.current_animation_clip_length) || window_is_occupied):
						#actor.is_opening = true
						#debug_file.store_line(str(ticks) + " ," + str(backwards))
						if(found_waiting_position):
							found_object.anim_player.seek(actor.waiting_positions[found_index][2])
						#var compute = true
						#if(actor.waiting_positions.size() == 0):
							#compute = true
						#if (ticks != actor.waiting_positions[actor.waiting_positions.size()-1][0]):
							#compute = true
						#for i in range(0,actor.waiting_positions.size()):
							#if(actor.waiting_positions[i][0]== ticks):
								#print("ticks at index " + str(i)+ " do already exist")
								#actor.waiting_positions.remove_at(i)
								#break
						
						var add_waiting_position = true
						for i in range(0,ticks):
							if(i == actor.waiting_positions.size()):
								break
							if(actor.waiting_positions[i][0]== ticks):
								add_waiting_position = false
						
						if (add_waiting_position):
							var array = []
							array.append(ticks)
							array.append(found_object.get_path())
							array.append(found_object.anim_player.current_animation_position)
							actor.waiting_positions.append(array.duplicate())
						
						actor.is_waiting = true
						move = false
						#var array = []
						#array.append(ticks)
						#array.append(actor.globafensterl_position)
						#actor.replay.insert(actor.id,array)
						#TODO need to check if the ticks have already been moved
						#TODO I commented this out to test setting it to is_waiting instead etc.
						#for i in range(actor.replay.size()-1-actor.id):
							#if(actor.replay[actor.id][0] == ticks || actor.change_ticks):
								#actor.change_ticks = true
								#actor.replay[actor.id+i][0] += 1
						#actor.replay.size() +=1
					elif(is_equal_approx(found_object.anim_player.current_animation_position,found_object.current_animation_clip_length)):
						#if(actor.change_ticks):
						pass
				else:
					if found_window and window_is_occupied:
						# Keep the replay cursor on this exact window-entry tick.
						# do_replay() must not advance through the remaining
						# traversal points while the burglar is still outside.
						actor.is_waiting = true
					else:
						if(is_door_check):
							if(!actor.is_waiting):
								_show_actor_message(actor, "the object is locked!")
						else:
							_show_actor_message(actor, "the object is locked!")
					move = false
					if(is_door_check):
						actor.is_waiting = true
					elif(not (found_window and window_is_occupied) and (actor.wait_from_to_ticks.is_empty() or (ticks > actor.wait_from_to_ticks[actor.wait_from_to_ticks.size()-1][1]))):
						var from_to:Array[int] = [ticks, INT32_MAX]
						actor.wait_from_to_ticks.append(from_to)
			
			if(!found_object or is_equal_approx(found_object.anim_player.current_animation_position,found_object.current_animation_clip_length)):
				offset = actor.mesh_root.global_position - actor.replay[actor.id][1]
			else:
				offset = actor.mesh_root.global_position - found_object.global_position

			
			# A window or door point blocked on this tick must not be replayed backwards.
			if(found_window && !move):
				actor.replay[actor.id][6] = false
			elif(is_door_check && !move):
				actor.replay[actor.id][6] = false

			if(move):
				if(actor.is_waiting):
					actor.is_waiting = false
					#REMINDER I disabled this without testing, maybe it is needed
					#actor.id += 1
					#actor.currentid = actor.id + 1
				if(actor.change_ticks):
					actor.change_ticks = false
					#if(!actor.is_opening):
						#actor.id +=1
						#actor.currentid = actor.id + 1
				if(actor.is_opening):
					actor.is_opening = false
					actor.id +=1
					actor.currentid = actor.id + 1
					
					
				if(found_window and !found_object.is_ground_floor_window):
					offset = actor.mesh_root.global_position - found_object.global_position
					_show_actor_message(actor, "I am not gonna jump out the window!")				
				else:	 
					actor.global_position = actor.replay[actor.id][1]
					if(actor.replay[actor.id][2] == "move"):
						actor.replay[actor.id][3] = true
						if(is_door_check and actor.replay[actor.id].size() >= 7):
							actor.replay[actor.id][6] = true
					elif(actor.replay[actor.id][2] == "movethroughwindow"):
						actor.replay[actor.id][6] = true
					if(!debug_mode &&  actor.global_position.distance_squared_to(burglary_target_node.mission_center.global_position if burglary_target_node.mission_center else Vector3.ZERO) > burglary_target_node.max_distance_squared_from_mission):
						_show_actor_message(actor, "I'm moving too far away from the mission")
						_on_pause_button_button_up()

			if found_window:
				_write_replay_telemetry(
					"window_forward_result",
					actor,
					found_object,
					{
						"movement_performed": move,
						"actor_is_waiting": actor.is_waiting,
						"traversal_executed": (
							bool(actor.replay[actor.id][6])
							if actor.id >= 0 and actor.id < actor.replay.size() and actor.replay[actor.id].size() > 6
							else null
						),
						"window_sequence_start_index": window_sequence_start_index,
						"window_sequence_end_index": window_sequence_end_index,
						"window_sequence_step": actor.id - window_sequence_start_index,
						"window_sequence_point_count": window_sequence_end_index - window_sequence_start_index + 1,
						"window_traversal_start": window_traversal_start,
						"window_traversal_end": window_traversal_end,
						"window_traversal_rejected": window_traversal_rejected,
						"window_reservation_active": actor.object_that_is_being_interacted_with == found_object,
						"wait_from_to_ticks": str(actor.wait_from_to_ticks)
					}
				)

			if(!skip_anim):
				rotate_actor(actor,offset)
			
			actor.progress_bar.visible = false
			#TODO how should I code this
			#$GUI/NoiseLevelProgessBar.visible = false
	
	if(!skip_anim):
	
		if(actor.anim_player):	
			if(!actor.replay.is_empty()):
				if(!(ticks != actor.replay[actor.id][0] && actor.replay[actor.id][0] != -1)):
					if(!pause):
						actor.previous_animation_position = actor.anim_player.current_animation_position
						var open_interaction_direction := -1 if backwards else 1
						if actor.open_interaction_animation_direction != open_interaction_direction:
							actor.has_played_open_interaction_animation = false
							actor.open_interaction_animation_direction = open_interaction_direction
						var play_open_anim := false
						if(found_door_or_window):
							if(found_window and !is_equal_approx(get_node(actor.replay[actor.id][3]).anim_player.current_animation_position,get_node(actor.replay[actor.id][3]).current_animation_clip_length)):
								play_open_anim = true
							elif(!found_window and !is_door_check and !is_equal_approx(found_object.anim_player.current_animation_position,found_object.current_animation_clip_length)):
								play_open_anim = true
							elif(is_door_check and is_instance_valid(found_object) and found_object.anim_player.is_playing()):
								play_open_anim = true
						if found_window and window_traversal_rejected:
							actor.has_played_open_interaction_animation = false
							actor.play_animation("idle", false, true)
						elif(play_open_anim):
							if not actor.has_played_open_interaction_animation:
								actor.play_animation("open", false, true)
								actor.has_played_open_interaction_animation = true
							elif(found_window and (window_is_occupied or !get_node(actor.replay[actor.id][3]).is_ground_floor_window)):
								actor.play_animation("idle", false, true)
							elif(actor.current_animation_clip == ""):
								actor.play_animation("idle", false, true)
						else:
							if actor.replay[actor.id][2] != "open" and actor.replay[actor.id][2] != "doorcheck":
								actor.has_played_open_interaction_animation = false
							if(found_window and (window_is_occupied or !get_node(actor.replay[actor.id][3]).is_ground_floor_window)):
								actor.play_animation("idle", false, true)
							elif(actor.replay[actor.id][2] == "open"):
								var found_open_object = get_node(str(actor.replay[actor.id][3])) if found_window else get_node(str(actor.replay[actor.id][1]))
								if(
									(found_open_object.anim_player.current_animation_position == 0.0 || is_equal_approx(found_open_object.anim_player.current_animation_position,found_open_object.current_animation_clip_length))
									and not actor.has_played_open_interaction_animation
								):
									actor.play_animation("open", false, true)
									actor.has_played_open_interaction_animation = true
								elif(actor.current_animation_clip == ""):
									actor.play_animation("idle", false, true)
							elif(is_door_check):
								actor.play_animation("move" if move else "idle", false, true)
							elif(actor.replay[actor.id][2] == "doorcheck"):
								var door := get_node_or_null(str(actor.replay[actor.id][1])) as Node3D
								if(door != null):
									# A doorcheck is an opening attempt too, even if the door is
									# locked and therefore does not play its own opening animation.
									if not actor.has_played_open_interaction_animation:
										actor.play_animation("open", false, true)
										actor.has_played_open_interaction_animation = true
									elif(actor.current_animation_clip == ""):
										actor.play_animation("idle", false, true)
								elif(actor.is_waiting):
									actor.has_played_open_interaction_animation = false
									actor.play_animation("idle", false, true)
								else:
									actor.has_played_open_interaction_animation = false
									actor.play_animation("move", false, true)
							else:
								actor.play_animation(actor.replay[actor.id][2], false, true)
	else:
		if(actor.current_animation_clip != ""):
			actor.play_animation("open", false, true)	
		
func _get_vehicle_cargo(vehicle: Node3D) -> Node3D:
	if not is_instance_valid(vehicle):
		return null

	var cargo := vehicle.get_node_or_null("Cargo") as Node3D
	if cargo == null:
		cargo = Node3D.new()
		cargo.name = "Cargo"
		cargo.visible = false
		vehicle.add_child(cargo)
	return cargo


func _store_loot_in_vehicle(item: Node3D, actor: Node3D, vehicle: Node3D) -> void:
	var cargo := _get_vehicle_cargo(vehicle)
	if cargo == null or item.get_parent() == null or item.get_parent() == cargo:
		return

	item.get_parent().remove_child(item)
	cargo.add_child(item)
	item.position = Vector3.ZERO
	item.rotation = Vector3.ZERO
	item.scale /= 4
	item.base_scale /= 4
	item.visible = false
	item.process_mode = Node.PROCESS_MODE_DISABLED

	var item_area := item.get("area") as Area3D
	if item_area != null:
		item_area.process_mode = Node.PROCESS_MODE_DISABLED

	item.owner = burglary_target_node
	actor.current_carrying_weight -= item.weight
	if selected_tool == item:
		selected_tool = null
	actor.bag.refresh()


func _restore_loot_from_vehicle(item: Node3D, actor: Node3D, vehicle: Node3D) -> void:
	var cargo := _get_vehicle_cargo(vehicle)
	var bag_camera := actor.bag.get_node_or_null("SubViewport/Camera") as Node3D
	if cargo == null or bag_camera == null or item.get_parent() != cargo:
		return

	cargo.remove_child(item)
	bag_camera.add_child(item)
	item.position = Vector3.ZERO
	item.rotation = Vector3.ZERO
	item.scale *= 4
	item.base_scale *= 4
	item.visible = actor.bag.shown
	item.process_mode = Node.PROCESS_MODE_PAUSABLE
	item.owner = null

	var item_area := item.get("area") as Area3D
	if item_area != null:
		item_area.process_mode = Node.PROCESS_MODE_INHERIT

	actor.current_carrying_weight += item.weight
	actor.bag.refresh()


func create_item_from_interactable(interactable:Node3D, actor:Node3D) -> void:
	interactable._on_area_3d_mouse_exited()
	var item = interactable
	for c in item.get_all_children(item):
		if(c is MeshInstance3D):
			c.layers = 1 << 2 | 1
		if(c is StaticBody3D):
			item.remove_child(c)
	item.remove_from_group("Interactable")
	item.add_to_group("Item")
	item.object_type = 10
	item.scale *= 4
	item.base_scale *= 4
	item.visible = actor.bag.shown
	item.process_mode = Node.PROCESS_MODE_PAUSABLE
	item.get_parent().remove_child(item)
	actor.bag.get_child(0).get_child(0).add_child(item)
				
#global_position = global_position.move_toward(next_position, delta * character_speed)

# Make the robot look at the direction we're traveling.
# Clamp y to 0 so the robot only looks left and right, not up/down.

#offset.x *= -1

#if(backwards || play):

#func get_aabb_global_endpoints(mesh_instance: MeshInstance3D) -> Array:
	#if	not	is_instance_valid(mesh_instance):
		#return	[]
#
	#var	mesh:	Mesh = mesh_instance.mesh
	#if	not	mesh:
		#return	[]
#
	#var	aabb:AABB = mesh.get_aabb()
	#var	global_endpoints:=	[]
	#for	i	in	range(8):
		#var	local_endpoint:	Vector3	=	aabb.get_endpoint(i)
		#var	global_endpoint:	Vector3	=	mesh_instance.to_global(local_endpoint)
		#global_endpoints.push_back(global_endpoint)
	#return	global_endpoints

func set_replay_not_occupied(actor:Node3D, action: String, flag:bool):
	var start_index :int = actor.id
	var window_path := ""
	var use_object_path := ""
	var sequence_availability:bool
	# A window crossing consists of many consecutive replay entries.
	# Find the beginning so the flag also applies to entries already passed.
	if action == "movethroughwindow":
		if start_index < 0 or start_index >= actor.replay.size():
			return

		window_path = str(actor.replay[start_index][3])
		sequence_availability = bool(actor.replay[start_index][4])
		while start_index > 0:
			var previous_entry: Array = actor.replay[start_index - 1]
			if (
				previous_entry.size() <= 4
				or previous_entry[0] != -1
				or previous_entry[2] != action
				or str(previous_entry[3]) != window_path
				or bool(previous_entry[4]) != sequence_availability
			):
				break
			start_index -= 1
	elif action == "use":
		if start_index < 0 or start_index >= actor.replay.size():
			return
		use_object_path = str(actor.replay[start_index][1])

		# A switch press is recorded as an intermediate entry before "first",
		# then the press steps, a "last" entry and one trailing intermediate.
		# If we're already on that trailing entry, update only it so we don't
		# spill into a later press of the same switch.
		if start_index > 0:
			var previous_use_entry: Array = actor.replay[start_index - 1]
			if (
				previous_use_entry.size() > 3
				and previous_use_entry[2] == "use"
				and str(previous_use_entry[1]) == use_object_path
				and str(previous_use_entry[3]) == "last"
			):
				var trailing_entry: Array = actor.replay[start_index]
				if trailing_entry.size() <= 4:
					trailing_entry.append(flag)
				else:
					trailing_entry[4] = flag
				return

	for i in range(start_index, actor.replay.size()):
		var entry: Array = actor.replay[i]
		if entry[2] != action:
			break
		if action == "movethroughwindow":
			if str(entry[3]) != window_path or bool(entry[4]) != sequence_availability:
				break
		elif action == "use" and str(entry[1]) != use_object_path:
			break
		if entry.size() <= 4:
			entry.append(flag)
		else:
			entry[4] = flag
		if action == "movethroughwindow" and entry[0] != -1:
			break
		if action == "use" and str(entry[3]) == "last":
			# Include the final padding tick of this press, but leave any
			# following press of the same switch untouched.
			var trailing_index: int = i + 1
			if trailing_index < actor.replay.size():
				var trailing_use_entry: Array = actor.replay[trailing_index]
				if (
					trailing_use_entry.size() > 3
					and trailing_use_entry[2] == "use"
					and str(trailing_use_entry[1]) == use_object_path
					and str(trailing_use_entry[3]) == "intermediate"
				):
					if trailing_use_entry.size() <= 4:
						trailing_use_entry.append(flag)
					else:
						trailing_use_entry[4] = flag
			break

func is_item_in_world(item: Node3D) -> bool:
	if !is_instance_valid(item):
		return false

	return burglary_target_node.is_ancestor_of(item)


func _on_next_bag_page_button_up() -> void:
	active_burglar.bag.next_page()


func _on_previous_bag_page_button_up() -> void:
	active_burglar.bag.previous_page()
