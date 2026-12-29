extends Node3D


var FPS := 24.0

const Builder = preload("res://assets/scripts/level_editor/level_editor_builder.gd")
const CollisionBuilder = preload("res://assets/scripts/level_editor/level_editor_collision.gd")
const CharacterStub = preload("res://assets/scripts/level_editor/level_editor_character_stub.gd")

const CUSTOM_LEVEL_DIRECTORY := "user://custom_missions"
const CUSTOM_ASSET_DIRECTORY := "user://custom_missions/assets"
const PRE_HEIST_SCENE := "res://assets/Scenes/UI/pre_heist_menu.tscn"
const FLOOR_HEIGHT := 3.0
const DEFAULT_GRID_SIZE := 0.25

enum TransformMode { MOVE, ROTATE, SCALE }

const MODEL_DIRECTORIES := [
	"res://Clou2/Clou2_unpack_new_textures/models",
	"res://Clou2/Custom",
	"res://assets/Meshes/Custom",
	"user://custom_missions/assets"
]

const MUSIC_TRACKS := [
	"res://assets/Clou original files/Audio/Music/Track02.ogg",
	"res://assets/Clou original files/Audio/Music/Track04.ogg",
	"res://assets/Clou original files/Audio/Music/Track07.ogg",
	"res://assets/Clou original files/Audio/Music/Track08.ogg",
	"res://assets/Clou original files/Audio/Music/Track11.ogg"
]

const CATEGORY_NAMES := [
	"All",
	"Floors",
	"Walls",
	"Open structures",
	"Doors",
	"Gates",
	"Windows",
	"Containers",
	"Alarms",
	"Loot",
	"Props",
	"Switches",
	"Vehicles"
]

const PLACEMENT_KINDS := [
	"Auto",
	"Geometry",
	"Door",
	"Gate",
	"Window",
	"Container",
	"Loot",
	"Prop",
	"Switch",
	"Camera",
	"Alarm System",
	"Noise Detector",
	"Vehicle",
	"Getaway Vehicle",
	"Guard"
]

const COLLISION_LABELS := [
	"Auto",
	"Bounding Box",
	"Convex",
	"Multiple Convex",
	"Trimesh (static)",
	"None"
]

const LOCK_TYPES := ["Lock", "Safe", "Alarm", "None"]
const MATERIAL_TYPES := ["Wood", "Metal", "Glass", "Alarm systems"]


var _building_root: Node3D
var _editor_navigation_region: NavigationRegion3D
var _marker_gizmo_root: Node3D
var _marker_gizmos: Array[MeshInstance3D] = []
var _camera: Camera3D
var _camera_target := Vector3.ZERO
var _transform_gizmo_root: Node3D
var _transform_gizmo_handles: Array[Area3D] = []
var _transform_mode := TransformMode.MOVE
var _select_tool_active := true
var _transform_mode_buttons: Dictionary = {}
var _gizmo_drag_active := false
var _gizmo_drag_axis := Vector3.ZERO
var _gizmo_drag_axis_index := 0
var _gizmo_drag_plane := Plane(Vector3.UP, 0.0)
var _gizmo_drag_mode := TransformMode.MOVE
var _gizmo_start_transform := Transform3D.IDENTITY
var _gizmo_start_position := Vector3.ZERO
var _gizmo_start_scale := Vector3.ONE
var _gizmo_start_axis_value := 0.0
var _gizmo_start_vector := Vector3.ZERO
var _gizmo_parent_scale := Vector3.ONE
var _placement_preview: Node3D
var _placement_preview_offset := Vector3.ZERO
var _camera_yaw := deg_to_rad(45.0)
var _camera_pitch := deg_to_rad(28.0)
var _camera_distance := 19.0
var _orbit_drag := false
var _pan_drag := false
var _last_mouse_position := Vector2.ZERO

var _is_inside := true
var _current_floor := 0
var _placement_mode := false
var _grid_snap := true
var _rotation_snap := true
var _scale_snap := true
var _grid_snap_step_spin: SpinBox
var _rotation_snap_step_spin: SpinBox
var _scale_snap_step_spin: SpinBox
var _vertex_snap_distance := 14.0
var _asset_entries: Array[Dictionary] = []
var _visible_entry_indices: Array[int] = []
var _selected_instance: Node3D
var _selected_asset_index := -1
var _saved_scene_path := ""
var _updating_inspector := false

var _canvas: CanvasLayer
var _status_label: Label
var _level_name_edit: LineEdit
var _description_edit: TextEdit
var _minimum_loot_spin: SpinBox
var _music_option: OptionButton

var _area_option: OptionButton
var _floor_option: OptionButton
var _spawn_marker_option: OptionButton
var _place_marker_button: Button
var _marker_placement_mode := false
var _category_option: OptionButton
var _placement_kind_option: OptionButton
var _asset_search: LineEdit
var _asset_option: OptionButton
var _select_mode_button: Button
var _transform_toolbar: Control

var _inspector_title: Label
var _object_name_edit: LineEdit
var _position_inputs: Dictionary = {}
var _rotation_inputs: Dictionary = {}
var _scale_inputs: Dictionary = {}
var _collision_option: OptionButton
var _breakable_check: CheckBox
var _lock_option: OptionButton
var _material_option: OptionButton
var _animation_end_spin: SpinBox
var _loot_name_edit: LineEdit
var _loot_value_spin: SpinBox
var _loot_weight_spin: SpinBox
var _vehicle_speed_spin: SpinBox
var _vehicle_capacity_spin: SpinBox
var _clear_getaway_vehicle_button: Button
var _getaway_vehicle_scale_spin: SpinBox
var _getaway_vehicle_speed_spin: SpinBox
var _getaway_vehicle_capacity_spin: SpinBox
var _guard_inside_check: CheckBox
var _guard_floor_spin: SpinBox
var _guard_hearing_spin: SpinBox
var _guard_interaction_option: OptionButton
var _related_target_option: OptionButton
var _related_link_option: OptionButton
var _add_related_link_button: Button
var _remove_related_link_button: Button

var _save_dialog: FileDialog
var _open_dialog: FileDialog
var _import_dialog: FileDialog


func _ready() -> void:
	Global.control = self
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CUSTOM_LEVEL_DIRECTORY))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CUSTOM_ASSET_DIRECTORY))
	_create_editor_world()
	_build_interface()
	_new_level()
	_scan_asset_catalog()
	_refresh_asset_list()
	_refresh_floor_options()
	_update_camera()
	_set_status("Select an asset to place copies. Q: Select | W/E/R: Move/Rotate/Scale | RMB: Orbit | MMB: Horizontal pan | Wheel: Zoom.")


func _exit_tree() -> void:
	if Global.control == self:
		Global.control = null


func _create_editor_world() -> void:
	var environment_node := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.055, 0.067, 0.071)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.7, 0.72, 0.68)
	environment.ambient_light_energy = 0.7
	environment_node.environment = environment
	add_child(environment_node)

	var sun := DirectionalLight3D.new()
	sun.name = "EditorSun"
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun.light_energy = 1.15
	add_child(sun)

	_camera = Camera3D.new()
	_camera.name = "EditorCamera"
	_camera.current = true
	_camera.fov = 55.0
	add_child(_camera)

	# The original guard script reads Control/Burglar1.starting_floor in _ready().
	# The editor supplies this tiny stub without creating a playable burglar.
	var burglar_stub := Node3D.new()
	burglar_stub.name = "Burglar1"
	burglar_stub.set_script(CharacterStub)
	add_child(burglar_stub)

	var ground := StaticBody3D.new()
	ground.name = "EditorGround"
	ground.collision_layer = 1
	ground.collision_mask = 1
	add_child(ground)

	var ground_mesh := MeshInstance3D.new()
	ground_mesh.name = "GroundVisual"
	var ground_plane := PlaneMesh.new()
	ground_plane.size = Vector2(250.0, 250.0)
	ground_mesh.mesh = ground_plane
	var ground_material := StandardMaterial3D.new()
	ground_material.albedo_color = Color(0.17, 0.19, 0.19)
	ground_material.roughness = 1.0
	ground_mesh.material_override = ground_material
	ground_mesh.position.y = -0.1
	ground.add_child(ground_mesh)

	var ground_shape := CollisionShape3D.new()
	ground_shape.name = "GroundCollision"
	var ground_box := BoxShape3D.new()
	ground_box.size = Vector3(250.0, 0.2, 250.0)
	ground_shape.shape = ground_box
	ground_shape.position.y = -0.1
	ground.add_child(ground_shape)

	var grid_mesh := ImmediateMesh.new()
	grid_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	var grid_material := StandardMaterial3D.new()
	grid_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	grid_material.albedo_color = Color(0.37, 0.4, 0.4, 0.55)
	grid_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	grid_mesh.surface_set_material(0, grid_material)

	for line_index in range(-50, 51):
		var offset := float(line_index)
		grid_mesh.surface_add_vertex(Vector3(offset, 0.002, -50.0))
		grid_mesh.surface_add_vertex(Vector3(offset, 0.002, 50.0))
		grid_mesh.surface_add_vertex(Vector3(-50.0, 0.002, offset))
		grid_mesh.surface_add_vertex(Vector3(50.0, 0.002, offset))
	grid_mesh.surface_end()

	var grid := MeshInstance3D.new()
	grid.name = "EditorGrid"
	grid.mesh = grid_mesh
	add_child(grid)

	_marker_gizmo_root = Node3D.new()
	_marker_gizmo_root.name = "MissionMarkerGizmos"
	add_child(_marker_gizmo_root)
	var gizmo_colors := [
		Color(0.95, 0.24, 0.19),
		Color(0.95, 0.55, 0.18),
		Color(0.26, 0.66, 0.96),
		Color(0.22, 0.86, 0.78),
		Color(0.25, 0.86, 0.35),
		Color(0.98, 0.78, 0.20)
	]
	for marker_index in range(6):
		var gizmo := MeshInstance3D.new()
		gizmo.name = "MissionMarker%d" % marker_index
		var sphere := SphereMesh.new()
		sphere.radius = 0.1
		sphere.height = 0.2
		gizmo.mesh = sphere
		var gizmo_material := StandardMaterial3D.new()
		gizmo_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gizmo_material.albedo_color = gizmo_colors[marker_index]
		gizmo.material_override = gizmo_material
		gizmo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_marker_gizmo_root.add_child(gizmo)
		_marker_gizmos.append(gizmo)

	_editor_navigation_region = NavigationRegion3D.new()
	_editor_navigation_region.name = "EditorNavigationRegion"
	var navigation_mesh := NavigationMesh.new()
	navigation_mesh.agent_radius = 0.25
	navigation_mesh.agent_height = 1.7
	navigation_mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	navigation_mesh.geometry_source_group_name = "level_editor_nav_source"
	navigation_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	navigation_mesh.geometry_collision_mask = 1
	navigation_mesh.cell_size = 0.15
	navigation_mesh.cell_height = 0.1
	_editor_navigation_region.navigation_mesh = navigation_mesh
	add_child(_editor_navigation_region)
	_create_transform_gizmos()


func _new_level() -> void:
	_clear_placement_preview()
	if is_instance_valid(_building_root):
		_building_root.free()

	_building_root = Builder.create_level("New Heist")
	_editor_navigation_region.add_child(_building_root)
	_assign_unowned_owners(_building_root)
	_set_editor_simulation_processing(_building_root, false)
	_saved_scene_path = ""
	_selected_instance = null
	_selected_asset_index = -1
	_placement_mode = false
	_marker_placement_mode = false
	_camera_target = Vector3.ZERO

	if is_instance_valid(_level_name_edit):
		_level_name_edit.text = "New Heist"
		_description_edit.text = ""
		_minimum_loot_spin.value = 0
		_music_option.select(2)
		_clear_getaway_vehicle_button.disabled = true
		_getaway_vehicle_scale_spin.value = 1.0
		_getaway_vehicle_speed_spin.value = 0.0
		_getaway_vehicle_capacity_spin.value = 0.0

	_refresh_floor_options()
	_update_inspector()
	_update_marker_gizmos()


func _build_interface() -> void:
	_canvas = CanvasLayer.new()
	_canvas.layer = 10
	add_child(_canvas)

	var full_screen := Control.new()
	full_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	full_screen.mouse_filter = Control.MOUSE_FILTER_PASS
	_canvas.add_child(full_screen)

	var left_panel := _make_panel()
	left_panel.anchor_left = 0.0
	left_panel.anchor_right = 0.0
	left_panel.anchor_top = 0.0
	left_panel.anchor_bottom = 1.0
	left_panel.offset_left = 12.0
	left_panel.offset_top = 12.0
	left_panel.offset_right = 318.0
	left_panel.offset_bottom = -12.0
	full_screen.add_child(left_panel)

	var left_scroll := ScrollContainer.new()
	left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_panel.add_child(left_scroll)

	var left_layout := VBoxContainer.new()
	left_layout.add_theme_constant_override("separation", 7)
	left_layout.custom_minimum_size.x = 280.0
	left_scroll.add_child(left_layout)

	left_layout.add_child(_make_label("CLOU! LEVEL EDITOR", 18, Color(0.94, 0.78, 0.36)))
	left_layout.add_child(_make_label("BUILDING", 11, Color(0.72, 0.68, 0.53)))

	_level_name_edit = LineEdit.new()
	_level_name_edit.placeholder_text = "Mission name"
	_level_name_edit.text = "New Heist"
	left_layout.add_child(_level_name_edit)

	_description_edit = TextEdit.new()
	_description_edit.custom_minimum_size.y = 62.0
	_description_edit.placeholder_text = "Mission description"
	left_layout.add_child(_description_edit)

	_minimum_loot_spin = _make_spin(0, 1000000, 100, 0)
	_add_labeled_control(left_layout, "Minimum loot required", _minimum_loot_spin,
		"Minimum total loot value required to complete the mission objective.")

	_clear_getaway_vehicle_button = _make_button("CLEAR CUSTOM GETAWAY MODEL", 30)
	_clear_getaway_vehicle_button.pressed.connect(_clear_custom_getaway_vehicle)
	_clear_getaway_vehicle_button.disabled = true
	left_layout.add_child(_clear_getaway_vehicle_button)

	_getaway_vehicle_scale_spin = _make_spin(0.01, 10.0, 0.01, 1.0)
	_getaway_vehicle_scale_spin.value_changed.connect(_on_getaway_vehicle_scale_changed)
	_add_labeled_control(left_layout, "Custom getaway vehicle scale", _getaway_vehicle_scale_spin,
		"Size multiplier for the optional custom getaway model. It does not change speed or capacity.")

	_getaway_vehicle_speed_spin = _make_spin(0, 1000, 0.1, 0)
	_getaway_vehicle_speed_spin.value_changed.connect(_on_getaway_vehicle_speed_changed)
	_add_labeled_control(left_layout, "Speed override (0 = default)", _getaway_vehicle_speed_spin,
		"Use 0 to keep the speed from the vehicle selected in Pre-Heist.")

	_getaway_vehicle_capacity_spin = _make_spin(0, 100000, 1, 0)
	_getaway_vehicle_capacity_spin.value_changed.connect(_on_getaway_vehicle_capacity_changed)
	_add_labeled_control(left_layout, "Capacity override in kg (0 = default)", _getaway_vehicle_capacity_spin,
		"Use 0 to keep the capacity from the vehicle selected in Pre-Heist.")


	left_layout.add_child(_make_label(
		"Choose an asset, set Place as: Getaway Vehicle, then click its spawn point outside.",
		9,
		Color(0.66, 0.65, 0.59)
	))

	var music_row := HBoxContainer.new()
	left_layout.add_child(music_row)
	music_row.add_child(_make_label("Music", 11))
	_music_option = OptionButton.new()
	_music_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for track_path in MUSIC_TRACKS:
		_music_option.add_item(track_path.get_file().get_basename())
	_music_option.select(2)
	music_row.add_child(_music_option)

	left_layout.add_child(_make_divider())
	left_layout.add_child(_make_label("BUILD AREA", 12, Color(0.94, 0.78, 0.36)))

	_area_option = OptionButton.new()
	_area_option.add_item("Inside")
	_area_option.add_item("Outside")
	_area_option.select(0)
	_area_option.item_selected.connect(_on_area_selected)
	left_layout.add_child(_area_option)

	var floor_row := HBoxContainer.new()
	left_layout.add_child(floor_row)
	_floor_option = OptionButton.new()
	_floor_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_floor_option.item_selected.connect(_on_floor_selected)
	floor_row.add_child(_floor_option)

	var add_floor_button := _make_button("+ FLOOR", 30)
	add_floor_button.pressed.connect(_add_floor)
	floor_row.add_child(add_floor_button)

	var remove_floor_button := _make_button("−", 30)
	remove_floor_button.custom_minimum_size.x = 34.0
	remove_floor_button.pressed.connect(_remove_floor)
	floor_row.add_child(remove_floor_button)

	left_layout.add_child(_make_divider())
	left_layout.add_child(_make_label("MISSION MARKERS", 12, Color(0.94, 0.78, 0.36)))

	_spawn_marker_option = OptionButton.new()
	for marker_name in [
		"Burglar 1 Spawn",
		"Burglar 2 Spawn",
		"Burglar 3 Spawn",
		"Burglar 4 Spawn",
		"Getaway Vehicle Spawn",
		"Mission Center"
	]:
		_spawn_marker_option.add_item(marker_name)
	_spawn_marker_option.select(0)
	_spawn_marker_option.item_selected.connect(_update_marker_gizmos)
	left_layout.add_child(_spawn_marker_option)

	_place_marker_button = _make_button("MOVE SELECTED MARKER", 34)
	_place_marker_button.pressed.connect(_begin_marker_placement)
	left_layout.add_child(_place_marker_button)

	left_layout.add_child(_make_label(
		"Burglar markers inherit the selected Inside/Outside area and Floor.",
		9,
		Color(0.66, 0.65, 0.59)
	))


	left_layout.add_child(_make_divider())
	left_layout.add_child(_make_label("ASSET LIBRARY", 12, Color(0.94, 0.78, 0.36)))

	_category_option = OptionButton.new()
	for category_name in CATEGORY_NAMES:
		_category_option.add_item(category_name)
	_category_option.select(0)
	_category_option.item_selected.connect(_refresh_asset_list)
	left_layout.add_child(_category_option)

	_asset_search = LineEdit.new()
	_asset_search.placeholder_text = "Search models..."
	_asset_search.text_changed.connect(_on_asset_search_changed)
	left_layout.add_child(_asset_search)

	_asset_option = OptionButton.new()
	_asset_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_asset_option.custom_minimum_size.y = 30.0
	_asset_option.item_selected.connect(_on_asset_selected)
	left_layout.add_child(_asset_option)

	left_layout.add_child(_make_label("Place as", 10, Color(0.72, 0.68, 0.53)))
	_placement_kind_option = OptionButton.new()
	for kind_name in PLACEMENT_KINDS:
		_placement_kind_option.add_item(kind_name)
	_placement_kind_option.select(0)
	_placement_kind_option.item_selected.connect(_on_placement_kind_changed)
	left_layout.add_child(_placement_kind_option)

	left_layout.add_child(_make_label(
		"Selecting an asset starts placement. Left-click places it repeatedly; press Q for object selection.",
		9,
		Color(0.66, 0.65, 0.59)
	))

	var import_button := _make_button("IMPORT 3D MODEL", 34)
	import_button.pressed.connect(_open_import_dialog)
	left_layout.add_child(import_button)

	left_layout.add_child(_make_label("Supported runtime imports: GLB, glTF and FBX.", 9, Color(0.66, 0.65, 0.59)))

	var right_panel := _make_panel()
	right_panel.anchor_left = 1.0
	right_panel.anchor_right = 1.0
	right_panel.anchor_top = 0.0
	right_panel.anchor_bottom = 1.0
	right_panel.offset_left = -312.0
	right_panel.offset_top = 12.0
	right_panel.offset_right = -12.0
	right_panel.offset_bottom = -12.0
	full_screen.add_child(right_panel)

	var right_scroll := ScrollContainer.new()
	right_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_panel.add_child(right_scroll)

	var right_layout := VBoxContainer.new()
	right_layout.add_theme_constant_override("separation", 6)
	right_layout.custom_minimum_size.x = 275.0
	right_scroll.add_child(right_layout)

	right_layout.add_child(_make_label("INSPECTOR", 16, Color(0.94, 0.78, 0.36)))
	_inspector_title = _make_label("No object selected", 11, Color(0.72, 0.68, 0.53))
	right_layout.add_child(_inspector_title)

	_object_name_edit = LineEdit.new()
	_object_name_edit.placeholder_text = "Object name"
	_object_name_edit.text_submitted.connect(_on_object_name_submitted)
	right_layout.add_child(_object_name_edit)

	right_layout.add_child(_make_divider())
	right_layout.add_child(_make_label("POSITION", 10, Color(0.94, 0.78, 0.36)))
	_add_vector_inputs(right_layout, "position", _position_inputs, -10000.0, 10000.0, 0.1)

	right_layout.add_child(_make_label("ROTATION (DEGREES)", 10, Color(0.94, 0.78, 0.36)))
	_add_vector_inputs(right_layout, "rotation", _rotation_inputs, -3600.0, 3600.0, 1.0)

	right_layout.add_child(_make_label("SCALE", 10, Color(0.94, 0.78, 0.36)))
	_add_vector_inputs(right_layout, "scale", _scale_inputs, 0.01, 100.0, 0.05)

	right_layout.add_child(_make_divider())
	right_layout.add_child(_make_label("COLLISION", 10, Color(0.94, 0.78, 0.36)))
	_collision_option = OptionButton.new()
	for label in COLLISION_LABELS:
		_collision_option.add_item(label)
	_collision_option.item_selected.connect(_on_collision_mode_selected)
	right_layout.add_child(_collision_option)

	_breakable_check = CheckBox.new()
	_breakable_check.text = "Breakable"
	_breakable_check.toggled.connect(_on_breakable_toggled)
	right_layout.add_child(_breakable_check)

	_lock_option = OptionButton.new()
	for label in LOCK_TYPES:
		_lock_option.add_item(label)
	_lock_option.item_selected.connect(_on_lock_type_selected)
	_add_labeled_control(right_layout, "Lock type", _lock_option)

	_material_option = OptionButton.new()
	for label in MATERIAL_TYPES:
		_material_option.add_item(label)
	_material_option.item_selected.connect(_on_material_selected)
	_add_labeled_control(right_layout, "Material", _material_option)

	_animation_end_spin = _make_spin(0, 10000, 1, 0)
	_animation_end_spin.value_changed.connect(_on_animation_end_changed)
	_add_labeled_control(right_layout, "Animation end frame", _animation_end_spin)


	_loot_name_edit = LineEdit.new()
	_loot_name_edit.placeholder_text = "Loot display name"
	_loot_name_edit.text_submitted.connect(_on_loot_name_submitted)
	right_layout.add_child(_loot_name_edit)

	_loot_value_spin = _make_spin(0, 1000000, 1, 0)
	_loot_value_spin.value_changed.connect(_on_loot_value_changed)
	_add_labeled_control(right_layout, "Loot value", _loot_value_spin)

	_loot_weight_spin = _make_spin(0, 10000, 0.1, 1.0)
	_loot_weight_spin.value_changed.connect(_on_loot_weight_changed)
	_add_labeled_control(right_layout, "Loot weight", _loot_weight_spin)

	_vehicle_speed_spin = _make_spin(0, 1000, 1, 90)
	_vehicle_speed_spin.value_changed.connect(_on_vehicle_speed_changed)
	_add_labeled_control(right_layout, "Vehicle speed", _vehicle_speed_spin)

	_vehicle_capacity_spin = _make_spin(0, 100000, 1, 100)
	_vehicle_capacity_spin.value_changed.connect(_on_vehicle_capacity_changed)
	_add_labeled_control(right_layout, "Vehicle capacity (kg)", _vehicle_capacity_spin)


	_guard_inside_check = CheckBox.new()
	_guard_inside_check.text = "Guard starts inside"
	_guard_inside_check.toggled.connect(_on_guard_inside_toggled)
	right_layout.add_child(_guard_inside_check)

	_guard_floor_spin = _make_spin(0, 50, 1, 0)
	_guard_floor_spin.value_changed.connect(_on_guard_floor_changed)
	_add_labeled_control(right_layout, "Guard start floor", _guard_floor_spin)

	_guard_hearing_spin = _make_spin(-1, 1, 0.05, -1)
	_guard_hearing_spin.value_changed.connect(_on_guard_hearing_changed)
	_add_labeled_control(right_layout, "Guard hearing (-1 = data)", _guard_hearing_spin)

	_guard_interaction_option = OptionButton.new()
	for action_name in ["Talk", "Interact", "Inspect", "None", "Look at", "Break"]:
		_guard_interaction_option.add_item(action_name)
	_guard_interaction_option.select(3)
	_guard_interaction_option.item_selected.connect(_on_guard_interaction_selected)
	_add_labeled_control(right_layout, "Guard action", _guard_interaction_option)


	right_layout.add_child(_make_divider())
	right_layout.add_child(_make_label("RELATED OBJECTS", 10, Color(0.94, 0.78, 0.36)))

	_related_target_option = OptionButton.new()
	_related_target_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_layout.add_child(_related_target_option)

	_add_related_link_button = _make_button("ADD LINK", 30)
	_add_related_link_button.pressed.connect(_add_related_object_link)
	right_layout.add_child(_add_related_link_button)

	_related_link_option = OptionButton.new()
	_related_link_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_layout.add_child(_related_link_option)

	_remove_related_link_button = _make_button("REMOVE LINK", 30)
	_remove_related_link_button.pressed.connect(_remove_related_object_link)
	right_layout.add_child(_remove_related_link_button)

	var object_actions := HBoxContainer.new()
	var duplicate_button := _make_button("DUPLICATE", 30)
	duplicate_button.pressed.connect(_duplicate_selected)
	object_actions.add_child(duplicate_button)
	var delete_button := _make_button("DELETE", 30)
	delete_button.pressed.connect(_delete_selected)
	object_actions.add_child(delete_button)
	right_layout.add_child(object_actions)

	_build_transform_toolbar(full_screen)
	_build_footer(full_screen)
	_create_file_dialogs()


func _build_transform_toolbar(parent: Control) -> void:
	var panel := _make_panel()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.0
	panel.anchor_bottom = 0.0
	panel.offset_left = -450.0
	panel.offset_right = 450.0
	panel.offset_top = 10.0
	panel.offset_bottom = 58.0
	parent.add_child(panel)
	_transform_toolbar = panel

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	panel.add_child(row)

	var group := ButtonGroup.new()
	_select_mode_button = _make_button("Select (Q)", 30)
	_select_mode_button.toggle_mode = true
	_select_mode_button.button_group = group
	_select_mode_button.button_pressed = true
	_select_mode_button.pressed.connect(_activate_select_mode)
	row.add_child(_select_mode_button)

	for mode_data in [
		{"mode": TransformMode.MOVE, "text": "Move (W)"},
		{"mode": TransformMode.ROTATE, "text": "Rotate (E)"},
		{"mode": TransformMode.SCALE, "text": "Scale (R)"}
	]:
		var mode: int = int(mode_data["mode"])
		var button := _make_button(String(mode_data["text"]), 30)
		button.toggle_mode = true
		button.button_group = group
		button.pressed.connect(_set_transform_mode.bind(mode))
		_transform_mode_buttons[mode] = button
		row.add_child(button)

	var grid_check := CheckBox.new()
	grid_check.text = "Grid"
	grid_check.button_pressed = true
	grid_check.toggled.connect(func(enabled: bool) -> void: _grid_snap = enabled)
	row.add_child(grid_check)

	_grid_snap_step_spin = _make_spin(0.01, 10.0, 0.05, DEFAULT_GRID_SIZE)
	_grid_snap_step_spin.custom_minimum_size.x = 68.0
	row.add_child(_grid_snap_step_spin)

	var rotation_check := CheckBox.new()
	rotation_check.text = "Rot"
	rotation_check.button_pressed = true
	rotation_check.toggled.connect(func(enabled: bool) -> void: _rotation_snap = enabled)
	row.add_child(rotation_check)

	_rotation_snap_step_spin = _make_spin(1.0, 90.0, 1.0, 15.0)
	_rotation_snap_step_spin.custom_minimum_size.x = 58.0
	row.add_child(_rotation_snap_step_spin)

	var scale_check := CheckBox.new()
	scale_check.text = "Scale"
	scale_check.button_pressed = true
	scale_check.toggled.connect(func(enabled: bool) -> void: _scale_snap = enabled)
	row.add_child(scale_check)

	_scale_snap_step_spin = _make_spin(0.01, 2.0, 0.01, 0.1)
	_scale_snap_step_spin.custom_minimum_size.x = 58.0
	row.add_child(_scale_snap_step_spin)

	var vertex_label := _make_label("V: Vertex", 10, Color(0.94, 0.78, 0.36))
	vertex_label.tooltip_text = "Hold V while placing to snap to the nearest visible mesh vertex."
	row.add_child(vertex_label)


func _create_placement_preview() -> void:
	_clear_placement_preview()
	_placement_preview_offset = Vector3.ZERO
	if not _placement_mode or _selected_asset_index < 0 or _selected_asset_index >= _asset_entries.size():
		return

	var entry: Dictionary = _asset_entries[_selected_asset_index]
	var placement_kind := _selected_placement_kind()
	var resolved_kind := String(entry.get("kind", "prop")) if placement_kind == "auto" else placement_kind
	var preview_node: Node3D
	var destination: Node3D

	if resolved_kind == "getaway_vehicle":
		var packed := load(String(entry.get("path", ""))) as PackedScene
		if packed == null:
			_set_status("Could not load the custom getaway vehicle preview.")
			return
		preview_node = packed.instantiate() as Node3D
		destination = _building_root
		if preview_node != null:
			preview_node.scale = Vector3.ONE * float(_getaway_vehicle_scale_spin.value)
	else:
		var floor_node := Builder.get_floor(_building_root, _is_inside, _current_floor)
		if floor_node == null:
			_set_status("The selected floor does not exist.")
			return
		destination = Builder.get_folder_for_kind(floor_node, resolved_kind)
		if destination == null:
			destination = floor_node
		preview_node = Builder.create_placed_node(
			entry, placement_kind, _is_inside, Vector3.ZERO, _building_root
		)

	if preview_node == null:
		_set_status("Could not create a placement preview for this asset.")
		return

	_prepare_placement_preview(preview_node)
	preview_node.name = "__PlacementPreview"
	preview_node.remove_from_group("LevelEditorPlacedObject")
	# Keep the ghost outside the mission/navigation trees, but inherit the destination
	# basis (including the mission's 10x scale and the selected floor orientation).
	var preview_basis := destination.global_basis * preview_node.basis
	add_child(preview_node)
	preview_node.global_basis = preview_basis
	preview_node.owner = null
	_set_preview_owner_null(preview_node)
	_placement_preview = preview_node
	_update_transform_gizmo()


func _clear_placement_preview() -> void:
	if is_instance_valid(_placement_preview):
		_placement_preview.free()
	_placement_preview = null
	_placement_preview_offset = Vector3.ZERO


func _prepare_placement_preview(node: Node) -> void:
	for child in node.get_children():
		if child is CollisionObject3D:
			node.remove_child(child)
			child.free()
		else:
			_prepare_placement_preview(child)

	if node is VisualInstance3D:
		node.set_meta("_editor_preview_original_visible", (node as VisualInstance3D).visible)
	node.set_script(null)
	node.process_mode = Node.PROCESS_MODE_DISABLED
	node.set_process(false)
	node.set_physics_process(false)

	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mesh_instance.mesh != null:
			for surface_index in range(mesh_instance.mesh.get_surface_count()):
				var source_material := mesh_instance.get_active_material(surface_index)
				var ghost_material: StandardMaterial3D
				if source_material is StandardMaterial3D:
					ghost_material = (source_material as StandardMaterial3D).duplicate() as StandardMaterial3D
				else:
					ghost_material = StandardMaterial3D.new()
				var tint := ghost_material.albedo_color
				ghost_material.albedo_color = Color(
					maxf(tint.r, 0.42), maxf(tint.g, 0.72), maxf(tint.b, 0.88), 0.34
				)
				ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				ghost_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mesh_instance.set_surface_override_material(surface_index, ghost_material)


func _set_preview_owner_null(node: Node) -> void:
	node.owner = null
	for child in node.get_children():
		_set_preview_owner_null(child)


func _process(_delta: float) -> void:
	if _placement_mode and not _gizmo_drag_active and not _orbit_drag and not _pan_drag:
		_update_placement_preview_position(get_viewport().get_mouse_position())
	_update_transform_gizmo()


func _update_placement_preview_position(mouse_position: Vector2) -> void:
	if not is_instance_valid(_placement_preview):
		return

	var viewport_size := get_viewport().get_visible_rect().size
	if (
		mouse_position.x < 330.0
		or mouse_position.x > viewport_size.x - 325.0
		or mouse_position.y < 68.0
		or mouse_position.y > viewport_size.y - 78.0
	):
		_set_placement_preview_visible(false)
		_update_transform_gizmo()
		return

	if is_instance_valid(_transform_toolbar) and _transform_toolbar.get_global_rect().has_point(mouse_position):
		_set_placement_preview_visible(false)
		_update_transform_gizmo()
		return

	var placement_position := _get_placement_position(mouse_position)
	if placement_position == Vector3.INF:
		_set_placement_preview_visible(false)
		_update_transform_gizmo()
		return

	_set_placement_preview_visible(true)
	_placement_preview.global_position = (
		_apply_placement_snapping(placement_position, mouse_position)
		+ _placement_preview_offset
	)


func _create_transform_gizmos() -> void:
	_transform_gizmo_root = Node3D.new()
	_transform_gizmo_root.name = "EditorTransformGizmo"
	add_child(_transform_gizmo_root)

	var axis_colors := [
		Color(0.95, 0.2, 0.18), Color(0.25, 0.9, 0.3), Color(0.2, 0.52, 1.0)
	]
	var axis_vectors := [Vector3.RIGHT, Vector3.UP, Vector3(0.0, 0.0, 1.0)]
	# The gizmo meshes point along their local +Y axis. Rotate that axis onto X/Y/Z.
	var axis_bases := [
		Basis(Vector3(0.0, 0.0, -1.0), -PI / 2.0),
		Basis.IDENTITY,
		Basis(Vector3(1.0, 0.0, 0.0), PI / 2.0)
	]

	for mode in [TransformMode.MOVE, TransformMode.ROTATE, TransformMode.SCALE]:
		for axis_index in range(3):
			var area := Area3D.new()
			area.name = "Gizmo_%d_%d" % [mode, axis_index]
			area.set_meta("transform_mode", mode)
			area.set_meta("axis_index", axis_index)
			area.collision_layer = 0
			area.collision_mask = 0
			area.monitoring = false
			area.monitorable = true
			area.input_ray_pickable = true
			area.transform = Transform3D(axis_bases[axis_index], Vector3.ZERO)
			_transform_gizmo_root.add_child(area)

			var material := StandardMaterial3D.new()
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.albedo_color = axis_colors[axis_index]
			material.emission_enabled = true
			material.emission = axis_colors[axis_index] * 0.35

			if mode == TransformMode.ROTATE:
				var ring_instance := MeshInstance3D.new()
				var ring_mesh := TorusMesh.new()
				ring_mesh.inner_radius = 0.92
				ring_mesh.outer_radius = 0.98
				ring_mesh.rings = 48
				ring_mesh.ring_segments = 8
				ring_instance.mesh = ring_mesh
				ring_instance.material_override = material
				area.add_child(ring_instance)

				for segment in range(32):
					var angle := TAU * float(segment) / 32.0
					var collision := CollisionShape3D.new()
					var sphere := SphereShape3D.new()
					sphere.radius = 0.09
					collision.shape = sphere
					collision.position = Vector3(cos(angle), 0.0, sin(angle))
					area.add_child(collision)
			else:
				var capsule_collision := CollisionShape3D.new()
				var capsule := CapsuleShape3D.new()
				capsule.radius = 0.095
				capsule.height = 1.55
				capsule_collision.shape = capsule
				capsule_collision.position.y = 0.78
				area.add_child(capsule_collision)

				var shaft := MeshInstance3D.new()
				var cylinder := CylinderMesh.new()
				cylinder.top_radius = 0.025
				cylinder.bottom_radius = 0.025
				cylinder.height = 1.35
				shaft.mesh = cylinder
				shaft.position.y = 0.78
				shaft.material_override = material
				area.add_child(shaft)

				var end_mesh := MeshInstance3D.new()
				if mode == TransformMode.MOVE:
					var cone := CylinderMesh.new()
					cone.top_radius = 0.0
					cone.bottom_radius = 0.105
					cone.height = 0.24
					cone.radial_segments = 8
					end_mesh.mesh = cone
					end_mesh.position.y = 1.55
				else:
					var cube := BoxMesh.new()
					cube.size = Vector3.ONE * 0.16
					end_mesh.mesh = cube
					end_mesh.position.y = 1.5
				end_mesh.material_override = material
				area.add_child(end_mesh)

			_transform_gizmo_handles.append(area)

	_update_transform_gizmo()


func _get_transform_target() -> Node3D:
	if _placement_mode and is_instance_valid(_placement_preview):
		return _placement_preview
	if is_instance_valid(_selected_instance):
		return _selected_instance
	return null


func _set_transform_mode(mode: int) -> void:
	_select_tool_active = false
	_transform_mode = clampi(mode, TransformMode.MOVE, TransformMode.SCALE)
	for button_mode in _transform_mode_buttons:
		var button := _transform_mode_buttons[button_mode] as Button
		if is_instance_valid(button):
			button.button_pressed = int(button_mode) == _transform_mode
	if is_instance_valid(_select_mode_button):
		_select_mode_button.button_pressed = false
	_update_transform_gizmo()


func _update_transform_gizmo() -> void:
	if not is_instance_valid(_transform_gizmo_root):
		return

	var target := _get_transform_target()
	if _select_tool_active or target == null or _marker_placement_mode:
		for handle in _transform_gizmo_handles:
			_set_gizmo_handle_active(handle, false)
		return

	var visual_scale := clampf(_camera_distance * 0.045, 0.55, 2.0)
	var oriented_basis := target.global_basis.orthonormalized().scaled(Vector3.ONE * visual_scale)
	_transform_gizmo_root.global_transform = Transform3D(oriented_basis, target.global_position)

	for handle in _transform_gizmo_handles:
		var active := int(handle.get_meta("transform_mode", -1)) == _transform_mode
		_set_gizmo_handle_active(handle, active)


func _set_gizmo_handle_active(handle: Area3D, active: bool) -> void:
	handle.collision_layer = 2 if active else 0
	handle.monitorable = active
	for child in handle.get_children():
		if child is VisualInstance3D:
			(child as VisualInstance3D).visible = active
		elif child is CollisionShape3D:
			(child as CollisionShape3D).disabled = not active


func _set_placement_preview_visible(visible: bool) -> void:
	if is_instance_valid(_placement_preview):
		_set_visual_tree_visible(_placement_preview, visible)


func _set_visual_tree_visible(node: Node, visible: bool) -> void:
	if node is VisualInstance3D:
		var original_visible := bool(node.get_meta("_editor_preview_original_visible", true))
		(node as VisualInstance3D).visible = visible and original_visible
	for child in node.get_children():
		_set_visual_tree_visible(child, visible)


func _try_begin_transform_drag(mouse_position: Vector2) -> bool:
	if not is_instance_valid(_transform_gizmo_root) or _select_tool_active or _marker_placement_mode:
		return false
	if _get_transform_target() == null:
		return false

	var origin := _camera.project_ray_origin(mouse_position)
	var direction := _camera.project_ray_normal(mouse_position)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * 500.0)
	query.collision_mask = 2
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false

	var handle := hit.get("collider") as Area3D
	if handle == null or not handle.has_meta("axis_index"):
		return false
	if int(handle.get_meta("transform_mode", -1)) != _transform_mode:
		return false

	var target := _get_transform_target()
	if target == null:
		return false

	_gizmo_drag_axis_index = int(handle.get_meta("axis_index"))
	var local_axis :Vector3= [Vector3.RIGHT, Vector3.UP, Vector3(0.0, 0.0, 1.0)][_gizmo_drag_axis_index]
	_gizmo_drag_axis = target.global_basis.orthonormalized() * local_axis
	_gizmo_drag_mode = _transform_mode
	_gizmo_start_transform = target.global_transform
	_gizmo_start_position = target.global_position
	_gizmo_start_scale = target.scale
	var parent_node := target.get_parent() as Node3D
	_gizmo_parent_scale = parent_node.global_basis.get_scale() if parent_node != null else Vector3.ONE

	if _gizmo_drag_mode == TransformMode.ROTATE:
		_gizmo_drag_plane = Plane(_gizmo_drag_axis, _gizmo_drag_axis.dot(_gizmo_start_position))
	else:
		var camera_forward := -_camera.global_basis.z
		var plane_normal := camera_forward - _gizmo_drag_axis * camera_forward.dot(_gizmo_drag_axis)
		if plane_normal.length_squared() < 0.001:
			var camera_up := _camera.global_basis.y
			plane_normal = camera_up - _gizmo_drag_axis * camera_up.dot(_gizmo_drag_axis)
		plane_normal = plane_normal.normalized()
		_gizmo_drag_plane = Plane(plane_normal, plane_normal.dot(_gizmo_start_position))

	var start_point: Variant = _gizmo_drag_plane.intersects_ray(origin, direction)
	if not start_point is Vector3:
		return false

	if _gizmo_drag_mode == TransformMode.ROTATE:
		var start_vector :Vector3= start_point - _gizmo_start_position
		start_vector -= _gizmo_drag_axis * start_vector.dot(_gizmo_drag_axis)
		if start_vector.length_squared() < 0.0001:
			return false
		_gizmo_start_vector = start_vector.normalized()
	else:
		_gizmo_start_axis_value = (start_point - _gizmo_start_position).dot(_gizmo_drag_axis)

	_gizmo_drag_active = true
	return true


func _update_transform_drag(mouse_position: Vector2) -> void:
	var target := _get_transform_target()
	if target == null:
		_cancel_transform_drag()
		return

	var origin := _camera.project_ray_origin(mouse_position)
	var direction := _camera.project_ray_normal(mouse_position)
	var point: Variant = _gizmo_drag_plane.intersects_ray(origin, direction)
	if not point is Vector3:
		return

	if _gizmo_drag_mode == TransformMode.MOVE:
		var current_value :float= (point - _gizmo_start_position).dot(_gizmo_drag_axis)
		var delta_value :float= current_value - _gizmo_start_axis_value
		var new_position :Vector3= _gizmo_start_position + _gizmo_drag_axis * delta_value
		var snapped_to_vertex := false
		if Input.is_key_pressed(KEY_V):
			var vertex_position := _find_nearest_vertex(mouse_position)
			if vertex_position != Vector3.INF:
				new_position = vertex_position
				snapped_to_vertex = true
		if _grid_snap and not snapped_to_vertex and is_instance_valid(_grid_snap_step_spin):
			var step := maxf(float(_grid_snap_step_spin.value), 0.001)
			new_position.x = snappedf(new_position.x, step)
			new_position.y = snappedf(new_position.y, step)
			new_position.z = snappedf(new_position.z, step)
		target.global_position = new_position
		if _placement_mode and target == _placement_preview:
			var cursor_position := _get_placement_position(mouse_position)
			if cursor_position != Vector3.INF:
				_placement_preview_offset = target.global_position - _apply_placement_snapping(cursor_position, mouse_position)

	elif _gizmo_drag_mode == TransformMode.ROTATE:
		var current_vector :Vector3= point - _gizmo_start_position
		current_vector -= _gizmo_drag_axis * current_vector.dot(_gizmo_drag_axis)
		if current_vector.length_squared() < 0.0001:
			return
		current_vector = current_vector.normalized()
		var angle := atan2(
			_gizmo_drag_axis.dot(_gizmo_start_vector.cross(current_vector)),
			_gizmo_start_vector.dot(current_vector)
		)
		if _rotation_snap and is_instance_valid(_rotation_snap_step_spin):
			angle = snappedf(angle, deg_to_rad(maxf(float(_rotation_snap_step_spin.value), 1.0)))
		var transform := _gizmo_start_transform
		transform.basis = Basis(_gizmo_drag_axis, angle) * _gizmo_start_transform.basis
		target.global_transform = transform

	elif _gizmo_drag_mode == TransformMode.SCALE:
		var current_value :float= (point - _gizmo_start_position).dot(_gizmo_drag_axis)
		var delta_value :float= current_value - _gizmo_start_axis_value
		var parent_scale := maxf(absf(_gizmo_parent_scale[_gizmo_drag_axis_index]), 0.001)
		var new_component := _gizmo_start_scale[_gizmo_drag_axis_index] + delta_value / parent_scale
		if _scale_snap and is_instance_valid(_scale_snap_step_spin):
			new_component = snappedf(new_component, maxf(float(_scale_snap_step_spin.value), 0.001))
		var new_scale := _gizmo_start_scale
		new_scale[_gizmo_drag_axis_index] = maxf(0.01, new_component)
		target.scale = new_scale


func _finish_transform_drag() -> void:
	_gizmo_drag_active = false
	_update_inspector()
	_update_transform_gizmo()


func _cancel_transform_drag() -> void:
	var target := _get_transform_target()
	if target != null:
		target.global_transform = _gizmo_start_transform
		_gizmo_drag_active = false
		_update_inspector()
		_update_transform_gizmo()




func _build_footer(parent: Control) -> void:
	var footer := PanelContainer.new()
	footer.anchor_left = 0.0
	footer.anchor_right = 1.0
	footer.anchor_top = 1.0
	footer.anchor_bottom = 1.0
	footer.offset_left = 340.0
	footer.offset_right = -334.0
	footer.offset_top = -64.0
	footer.offset_bottom = -10.0
	parent.add_child(footer)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	footer.add_child(row)

	_status_label = _make_label("Ready", 10, Color(0.83, 0.81, 0.72))
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_status_label)

	var new_button := _make_button("NEW", 34)
	new_button.pressed.connect(_new_level)
	row.add_child(new_button)

	var open_button := _make_button("OPEN", 34)
	open_button.pressed.connect(_open_level_dialog)
	row.add_child(open_button)

	var save_button := _make_button("SAVE", 34)
	save_button.pressed.connect(_save_level)
	row.add_child(save_button)

	var bake_button := _make_button("BAKE NAV", 34)
	bake_button.pressed.connect(_bake_navigation)
	row.add_child(bake_button)

	var return_button := _make_button("PRE-HEIST", 34)
	return_button.pressed.connect(_return_to_pre_heist)
	row.add_child(return_button)


func _create_file_dialogs() -> void:
	_save_dialog = FileDialog.new()
	_save_dialog.title = "Save Clou Mission"
	_save_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_save_dialog.access = FileDialog.ACCESS_USERDATA
	_save_dialog.current_dir = CUSTOM_LEVEL_DIRECTORY
	_save_dialog.add_filter("*.tscn ; Clou mission scene")
	_save_dialog.file_selected.connect(_on_save_path_selected)
	add_child(_save_dialog)

	_open_dialog = FileDialog.new()
	_open_dialog.title = "Open Clou Mission"
	_open_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_open_dialog.access = FileDialog.ACCESS_USERDATA
	_open_dialog.current_dir = CUSTOM_LEVEL_DIRECTORY
	_open_dialog.add_filter("*.tscn ; Clou mission scene")
	_open_dialog.file_selected.connect(_on_open_path_selected)
	add_child(_open_dialog)

	_import_dialog = FileDialog.new()
	_import_dialog.title = "Import a 3D model"
	_import_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_import_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_import_dialog.add_filter("*.glb ; glTF Binary")
	_import_dialog.add_filter("*.gltf ; glTF Scene")
	_import_dialog.add_filter("*.fbx ; FBX Scene")
	_import_dialog.file_selected.connect(_on_import_path_selected)
	add_child(_import_dialog)


func _scan_asset_catalog() -> void:
	_asset_entries.clear()
	for directory in MODEL_DIRECTORIES:
		_scan_directory_recursive(directory)

	_asset_entries.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			return String(a.get("name", "")).naturalnocasecmp_to(String(b.get("name", ""))) < 0
	)


func _scan_directory_recursive(directory_path: String) -> void:
	var directory := DirAccess.open(directory_path)
	if directory == null:
		return

	directory.list_dir_begin()
	var file_name := directory.get_next()
	while not file_name.is_empty():
		if file_name == "." or file_name == "..":
			file_name = directory.get_next()
			continue

		var full_path := directory_path.path_join(file_name)
		if directory.current_is_dir():
			_scan_directory_recursive(full_path)
		elif _is_supported_project_model(file_name):
			var entry := _make_asset_entry(full_path)
			if not entry.is_empty():
				_asset_entries.append(entry)

		file_name = directory.get_next()
	directory.list_dir_end()


func _is_supported_project_model(file_name: String) -> bool:
	var lower_name := file_name.to_lower()
	return (
		lower_name.ends_with(".glb")
		or lower_name.ends_with(".gltf")
		or lower_name.ends_with(".tscn")
		or lower_name.ends_with(".fbx")
	)


func _make_asset_entry(path: String) -> Dictionary:
	var lower_path := path.to_lower()
	var kind := "prop"
	var category := "Props"
	var collision_category := ""

	if "/böden/" in lower_path or "/boden" in lower_path:
		kind = "floor"
		category = "Floors"
	elif "/wände/" in lower_path or "/wande/" in lower_path:
		kind = "wall"
		category = "Walls"
	elif (
		"/geländer/" in lower_path
		or "/treppen/" in lower_path
		or "/zäune/" in lower_path
		or "/gewölbebogen/" in lower_path
		or "/brücken/" in lower_path
		or "/brückenteile/" in lower_path
	):
		kind = "prop"
		category = "Open structures"
		collision_category = "open"
	elif "/türen/" in lower_path:
		kind = "door"
		category = "Doors"
	elif "/tore/" in lower_path:
		kind = "gate"
		category = "Gates"
		collision_category = "open"
	elif "/fenster/" in lower_path:
		kind = "window"
		category = "Windows"
	elif "/container/" in lower_path or lower_path.contains("geldschrank") or lower_path.contains("tresor"):
		kind = "container"
		category = "Containers"
	elif "/alarm/" in lower_path:
		category = "Alarms"
		if lower_path.contains("noise") or lower_path.contains("detector"):
			kind = "noise_detector"
		else:
			kind = "alarm_system"
	elif "/items/beute/" in lower_path:
		kind = "loot"
		category = "Loot"
	elif "/schalter/" in lower_path:
		kind = "switch"
		category = "Switches"
	elif (
		"/fahrzeuge/" in lower_path
		or "/autos/" in lower_path
		or "/cars/" in lower_path
		or "/cars_2209/" in lower_path
	):
		kind = "vehicle"
		category = "Vehicles"

	return {
		"path": path,
		"name": path.get_file().get_basename(),
		"kind": kind,
		"category": category,
		"collision_category": collision_category
	}


func _refresh_asset_list(_index: int = 0) -> void:
	if not is_instance_valid(_asset_option):
		return

	var selected_category := String(_category_option.get_item_text(_category_option.selected)).to_lower()
	var search_text := _asset_search.text.strip_edges().to_lower()
	_visible_entry_indices.clear()
	_asset_option.clear()

	for entry_index in range(_asset_entries.size()):
		var entry: Dictionary = _asset_entries[entry_index]
		var entry_category := String(entry.get("category", "Props")).to_lower()
		var entry_name := String(entry.get("name", "")).to_lower()

		if selected_category != "all" and selected_category != entry_category:
			continue
		if not search_text.is_empty() and not entry_name.contains(search_text):
			continue

		_visible_entry_indices.append(entry_index)
		_asset_option.add_item(String(entry.get("name", "Unknown")))
		_asset_option.set_item_metadata(_asset_option.item_count - 1, entry_index)

	_asset_option.select(-1)
	_selected_asset_index = -1
	_placement_mode = false
	_clear_placement_preview()


func _on_asset_search_changed(_text: String) -> void:
	_refresh_asset_list()


func _on_asset_selected(selected_row: int) -> void:
	if selected_row < 0 or selected_row >= _asset_option.item_count:
		return

	_selected_asset_index = int(_asset_option.get_item_metadata(selected_row))
	_selected_instance = null
	_update_inspector()
	_placement_mode = true
	_marker_placement_mode = false
	_set_transform_mode(TransformMode.MOVE)
	_create_placement_preview()
	_set_status(
		"Placing %s: left-click to place repeatedly. Q switches to Select; W/E/R choose transform gizmos; hold V for vertex snapping."
		% String(_asset_entries[_selected_asset_index].get("name", "asset"))
	)


func _on_placement_kind_changed(_index: int) -> void:
	if _placement_mode:
		_create_placement_preview()


func _activate_select_mode() -> void:
	_select_tool_active = true
	_placement_mode = false
	_marker_placement_mode = false
	_selected_asset_index = -1
	if is_instance_valid(_asset_option):
		_asset_option.select(-1)
	_clear_placement_preview()
	if is_instance_valid(_select_mode_button):
		_select_mode_button.button_pressed = true
	_update_transform_gizmo()
	_set_status("Select mode: click an object, then use W/E/R or the inspector to edit it.")


func _begin_marker_placement() -> void:
	if _spawn_marker_option.selected < 0:
		return

	_marker_placement_mode = true
	_select_tool_active = true
	_placement_mode = false
	_clear_placement_preview()
	if is_instance_valid(_select_mode_button):
		_select_mode_button.button_pressed = true
	_update_transform_gizmo()
	_place_marker_button.text = "CLICK TO PLACE MARKER..."
	_set_status("Click in the 3D view to move " + _spawn_marker_option.get_item_text(_spawn_marker_option.selected) + ".")


func _update_marker_gizmos(_selected_index: int = -1) -> void:
	if not is_instance_valid(_building_root) or _spawn_marker_option == null:
		return

	for marker_index in range(_marker_gizmos.size()):
		var gizmo := _marker_gizmos[marker_index]
		var marker := _get_spawn_marker_by_index(marker_index)
		if marker == null:
			gizmo.visible = false
			continue

		gizmo.visible = true
		gizmo.global_position = marker.global_position + Vector3.UP * 0.15
		gizmo.scale = Vector3.ONE * (1.35 if marker_index == _spawn_marker_option.selected else 1.0)


func _get_spawn_marker_by_index(marker_index: int) -> Marker3D:
	match marker_index:
		0:
			return _building_root.get_node_or_null("MissionStart/BurglarSpawns/Burglar1Spawn") as Marker3D
		1:
			return _building_root.get_node_or_null("MissionStart/BurglarSpawns/Burglar2Spawn") as Marker3D
		2:
			return _building_root.get_node_or_null("MissionStart/BurglarSpawns/Burglar3Spawn") as Marker3D
		3:
			return _building_root.get_node_or_null("MissionStart/BurglarSpawns/Burglar4Spawn") as Marker3D
		4:
			return _building_root.get_node_or_null("MissionStart/GetawayVehicleSpawn") as Marker3D
		5:
			return _building_root.get_node_or_null("MissionCenter/Marker3D") as Marker3D
	return null


func _get_selected_spawn_marker() -> Marker3D:
	if _spawn_marker_option == null or _spawn_marker_option.selected < 0:
		return null

	match _spawn_marker_option.selected:
		0:
			return _building_root.get_node_or_null("MissionStart/BurglarSpawns/Burglar1Spawn") as Marker3D
		1:
			return _building_root.get_node_or_null("MissionStart/BurglarSpawns/Burglar2Spawn") as Marker3D
		2:
			return _building_root.get_node_or_null("MissionStart/BurglarSpawns/Burglar3Spawn") as Marker3D
		3:
			return _building_root.get_node_or_null("MissionStart/BurglarSpawns/Burglar4Spawn") as Marker3D
		4:
			return _building_root.get_node_or_null("MissionStart/GetawayVehicleSpawn") as Marker3D
		5:
			return _building_root.get_node_or_null("MissionCenter/Marker3D") as Marker3D
	return null


func _place_selected_marker_at(world_position: Vector3) -> void:
	var marker := _get_selected_spawn_marker()
	if marker == null:
		_set_status("The selected mission marker could not be found.")
		return

	marker.global_position = world_position
	if _spawn_marker_option.selected <= 3:
		marker.set_meta("starting_floor", _current_floor if _is_inside else 0)
		marker.set_meta("starts_inside", _is_inside)

	_update_marker_gizmos()
	_marker_placement_mode = false
	_place_marker_button.text = "MOVE SELECTED MARKER"
	_set_status("Moved " + _spawn_marker_option.get_item_text(_spawn_marker_option.selected) + ".")


func _place_selected_at(position: Vector3) -> void:
	if _selected_asset_index < 0 or _selected_asset_index >= _asset_entries.size():
		return

	var entry := _asset_entries[_selected_asset_index]
	var placement_kind := _selected_placement_kind()
	var resolved_kind := String(entry.get("kind", "prop")) if placement_kind == "auto" else placement_kind
	if resolved_kind == "getaway_vehicle":
		_set_custom_getaway_vehicle(entry, position)
		return

	var floor_node := Builder.get_floor(_building_root, _is_inside, _current_floor)
	if floor_node == null:
		_set_status("The selected floor does not exist.")
		return

	var destination := Builder.get_folder_for_kind(floor_node, resolved_kind)
	if destination == null:
		destination = floor_node

	var instance := Builder.create_placed_node(
		entry,
		placement_kind,
		_is_inside,
		destination.to_local(position),
		_building_root
	)
	if instance == null:
		_set_status("The selected model could not be instantiated.")
		return

	instance.name = _make_unique_child_name(destination, instance.name)
	instance.process_mode = Node.PROCESS_MODE_DISABLED
	if resolved_kind == "guard":
		instance.set("starts_inside", _is_inside)
		instance.set("starting_floor", _current_floor)

	destination.add_child(instance)
	if is_instance_valid(_placement_preview):
		instance.global_transform = _placement_preview.global_transform
	instance.owner = _building_root
	_assign_unowned_owners(instance)
	if resolved_kind == "loot":
		Builder.setup_loot_after_placement(instance, _building_root)
	_set_editor_mouse_pickable(instance, false)
	_set_editor_simulation_processing(instance, false)
	_set_status("Placed %s. Left-click again to place another copy." % instance.name)


func _set_custom_getaway_vehicle(entry: Dictionary, world_position: Vector3) -> void:
	if _is_inside:
		_set_status("Switch to Outside before placing the getaway vehicle spawn.")
		return

	var model_path := String(entry.get("path", ""))
	var model := load(model_path) as PackedScene
	if model == null:
		_set_status("The selected vehicle model could not be loaded as a scene.")
		return

	_building_root.set("custom_getaway_vehicle_model", model)
	_building_root.set("custom_getaway_vehicle_name", String(entry.get("name", "Custom vehicle")))
	_building_root.set("custom_getaway_vehicle_scale", float(_getaway_vehicle_scale_spin.value))

	var spawn_marker := _building_root.get_node_or_null("MissionStart/GetawayVehicleSpawn") as Node3D
	if spawn_marker == null:
		_set_status("The mission has no GetawayVehicleSpawn marker.")
		return

	spawn_marker.global_position = world_position
	if is_instance_valid(_placement_preview):
		spawn_marker.global_basis = _placement_preview.global_basis.orthonormalized()
	_update_marker_gizmos()
	_clear_getaway_vehicle_button.disabled = false
	_set_status(
		"Set %s as the custom getaway vehicle. The selected vehicle's speed and capacity remain in use."
		% String(entry.get("name", "Custom vehicle"))
	)


func _on_getaway_vehicle_scale_changed(value: float) -> void:
	if is_instance_valid(_building_root):
		_building_root.set("custom_getaway_vehicle_scale", value)

	if not _placement_mode or not is_instance_valid(_placement_preview):
		return
	if _selected_asset_index < 0 or _selected_asset_index >= _asset_entries.size():
		return

	var entry: Dictionary = _asset_entries[_selected_asset_index]
	var placement_kind := _selected_placement_kind()
	var resolved_kind := String(entry.get("kind", "prop")) if placement_kind == "auto" else placement_kind
	if resolved_kind == "getaway_vehicle":
		_placement_preview.scale = Vector3.ONE * value


func _on_getaway_vehicle_speed_changed(value: float) -> void:
	if is_instance_valid(_building_root):
		_building_root.set("custom_getaway_vehicle_speed", value)


func _on_getaway_vehicle_capacity_changed(value: float) -> void:
	if is_instance_valid(_building_root):
		_building_root.set("custom_getaway_vehicle_capacity", value)


func _clear_custom_getaway_vehicle() -> void:
	if not is_instance_valid(_building_root):
		return

	_building_root.set("custom_getaway_vehicle_model", null)
	_building_root.set("custom_getaway_vehicle_name", "")
	_building_root.set("custom_getaway_vehicle_scale", 1.0)
	_building_root.set("custom_getaway_vehicle_speed", 0.0)
	_building_root.set("custom_getaway_vehicle_capacity", 0.0)
	_getaway_vehicle_scale_spin.value = 1.0
	_getaway_vehicle_speed_spin.value = 0.0
	_getaway_vehicle_capacity_spin.value = 0.0
	_clear_getaway_vehicle_button.disabled = true
	_set_status("Removed the custom getaway model. The selected Pre-Heist vehicle model will be used.")


func _selected_placement_kind() -> String:
	if _placement_kind_option == null or _placement_kind_option.selected <= 0:
		return "auto"
	return String(PLACEMENT_KINDS[_placement_kind_option.selected]).to_lower().replace(" ", "_")


func _handle_world_click(mouse_position: Vector2) -> void:
	if _marker_placement_mode:
		var marker_position := _get_placement_position(mouse_position)
		if marker_position != Vector3.INF:
			_place_selected_marker_at(_apply_placement_snapping(marker_position, mouse_position))
		return

	if _placement_mode:
		if not is_instance_valid(_placement_preview):
			_create_placement_preview()
		if not is_instance_valid(_placement_preview):
			return
		var placement_position := _get_placement_position(mouse_position)
		if placement_position == Vector3.INF:
			return
		placement_position = _apply_placement_snapping(placement_position, mouse_position)
		_placement_preview.global_position = placement_position + _placement_preview_offset
		_place_selected_at(placement_position)
		return

	var hit := _raycast(mouse_position)
	if not hit.is_empty():
		var candidate := hit.get("collider") as Node
		while candidate != null and candidate != self:
			if candidate is Node3D and candidate.is_in_group("LevelEditorPlacedObject"):
				_selected_instance = candidate as Node3D
				_update_inspector()
				_update_transform_gizmo()
				return
			candidate = candidate.get_parent()

	_selected_instance = null
	_update_inspector()
	_update_transform_gizmo()


func _get_placement_position(mouse_position: Vector2) -> Vector3:
	var origin := _camera.project_ray_origin(mouse_position)
	var direction := _camera.project_ray_normal(mouse_position)
	var hit := _raycast(mouse_position)
	if not hit.is_empty():
		var collider := hit.get("collider") as Node
		# EditorGround spans the whole scene at y=0. Ignore it for higher floors,
		# otherwise it always wins over the selected floor's placement plane.
		if collider != get_node_or_null("EditorGround"):
			var hit_position: Variant = hit.get("position")
			if hit_position is Vector3:
				return hit_position

	var plane := Plane(Vector3.UP, _active_floor_height())
	var point: Variant = plane.intersects_ray(origin, direction)
	if point is Vector3:
		return point
	return Vector3.INF


func _apply_placement_snapping(position: Vector3, mouse_position: Vector2) -> Vector3:
	if Input.is_key_pressed(KEY_V):
		var vertex_position := _find_nearest_vertex(mouse_position)
		if vertex_position != Vector3.INF:
			return vertex_position

	if _grid_snap and is_instance_valid(_grid_snap_step_spin):
		var step := maxf(float(_grid_snap_step_spin.value), 0.001)
		position.x = snappedf(position.x, step)
		position.z = snappedf(position.z, step)
	return position


func _find_nearest_vertex(mouse_position: Vector2) -> Vector3:
	if not is_instance_valid(_building_root):
		return Vector3.INF

	var best_position := Vector3.INF
	var best_distance := _vertex_snap_distance
	for mesh_instance in _building_root.find_children("*", "MeshInstance3D", true, false):
		if not mesh_instance.visible or mesh_instance.mesh == null:
			continue
		if is_instance_valid(_selected_instance) and (
			mesh_instance == _selected_instance or _selected_instance.is_ancestor_of(mesh_instance)
		):
			continue
		if is_instance_valid(_placement_preview) and _placement_preview.is_ancestor_of(mesh_instance):
			continue

		var mesh :Mesh= mesh_instance.mesh
		for surface_index in range(mesh.get_surface_count()):
			var arrays := mesh.surface_get_arrays(surface_index)
			var vertices: Variant = arrays[Mesh.ARRAY_VERTEX]
			if not vertices is PackedVector3Array:
				continue

			for vertex in vertices:
				var world_vertex: Vector3 = mesh_instance.global_transform * vertex
				if _camera.is_position_behind(world_vertex):
					continue
				var screen_position := _camera.unproject_position(world_vertex)
				var screen_distance := screen_position.distance_to(mouse_position)
				if screen_distance < best_distance:
					best_distance = screen_distance
					best_position = world_vertex

	return best_position


func _raycast(mouse_position: Vector2) -> Dictionary:
	var origin := _camera.project_ray_origin(mouse_position)
	var direction := _camera.project_ray_normal(mouse_position)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * 500.0)
	query.collision_mask = 1
	query.collide_with_areas = true
	return get_world_3d().direct_space_state.intersect_ray(query)


func _active_floor_height() -> float:
	return float(_current_floor) * FLOOR_HEIGHT if _is_inside else 0.0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				if _try_begin_transform_drag(event.position):
					get_viewport().set_input_as_handled()
					return
				_handle_world_click(event.position)
				get_viewport().set_input_as_handled()
			elif _gizmo_drag_active:
				_finish_transform_drag()
				get_viewport().set_input_as_handled()
			return

		if event.button_index == MOUSE_BUTTON_RIGHT:
			_orbit_drag = event.pressed
			if event.pressed:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			else:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			get_viewport().set_input_as_handled()
			return

		if event.button_index == MOUSE_BUTTON_MIDDLE:
			_pan_drag = event.pressed
			get_viewport().set_input_as_handled()
			return

		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_camera_distance = maxf(3.0, _camera_distance * 0.88)
			_update_camera()
			get_viewport().set_input_as_handled()
			return

		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_camera_distance = minf(100.0, _camera_distance * 1.12)
			_update_camera()
			get_viewport().set_input_as_handled()
			return

	if event is InputEventMouseMotion:
		if _gizmo_drag_active:
			_update_transform_drag(event.position)
			get_viewport().set_input_as_handled()
		elif _orbit_drag:
			_camera_yaw -= event.relative.x * 0.004
			_camera_pitch = clampf(_camera_pitch - event.relative.y * 0.004, deg_to_rad(5.0), deg_to_rad(82.0))
			_update_camera()
			get_viewport().set_input_as_handled()
		elif _pan_drag:
			var horizontal_right := Vector3(_camera.global_basis.x.x, 0.0, _camera.global_basis.x.z).normalized()
			if horizontal_right.length_squared() > 0.001:
				_camera_target += horizontal_right * -event.relative.x * _camera_distance * 0.0015
				_update_camera()
			get_viewport().set_input_as_handled()

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if _gizmo_drag_active:
				_cancel_transform_drag()
			elif _marker_placement_mode:
				_marker_placement_mode = false
				_place_marker_button.text = "MOVE SELECTED MARKER"
				_set_status("Marker placement cancelled.")
			elif _placement_mode:
				_activate_select_mode()
			else:
				_return_to_pre_heist()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_Q:
			_activate_select_mode()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_W:
			_set_transform_mode(TransformMode.MOVE)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_E:
			_set_transform_mode(TransformMode.ROTATE)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_R:
			_set_transform_mode(TransformMode.SCALE)
			get_viewport().set_input_as_handled()
		elif event.ctrl_pressed and event.keycode == KEY_S:
			_save_level()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_DELETE or event.keycode == KEY_BACKSPACE:
			_delete_selected()
			get_viewport().set_input_as_handled()
		elif event.ctrl_pressed and event.keycode == KEY_D:
			_duplicate_selected()
			get_viewport().set_input_as_handled()


func _update_camera() -> void:
	if not is_instance_valid(_camera):
		return

	var direction := Vector3(
		cos(_camera_pitch) * cos(_camera_yaw),
		sin(_camera_pitch),
		cos(_camera_pitch) * sin(_camera_yaw)
	)
	_camera.global_position = _camera_target + direction * _camera_distance
	_camera.look_at(_camera_target, Vector3.UP)
	_update_transform_gizmo()


func _on_area_selected(index: int) -> void:
	_is_inside = index == 0
	_current_floor = 0
	_refresh_floor_options()
	_camera_target.y = _active_floor_height()
	_update_camera()
	if _placement_mode:
		_create_placement_preview()


func _on_floor_selected(index: int) -> void:
	_current_floor = index
	_camera_target.y = _active_floor_height()
	_update_camera()
	if _placement_mode:
		_create_placement_preview()


func _refresh_floor_options() -> void:
	if not is_instance_valid(_floor_option) or not is_instance_valid(_building_root):
		return

	_floor_option.clear()
	var branch_name := "Inside" if _is_inside else "Outside"
	var branch := _building_root.get_node_or_null(branch_name) as Node3D
	if branch == null:
		return

	var floors: Array[int] = []
	for child in branch.get_children():
		if child.name.begins_with("Floor"):
			var suffix := child.name.trim_prefix("Floor")
			if suffix.is_valid_int():
				floors.append(int(suffix))
	floors.sort()

	for floor_index in floors:
		_floor_option.add_item("Floor%d" % floor_index, floor_index)
	_floor_option.select(clampi(_current_floor, 0, maxi(0, _floor_option.item_count - 1)))


func _add_floor() -> void:
	if not _is_inside:
		_set_status("New floors can only be added to the Inside section.")
		return

	var new_index := Builder.add_floor(_building_root)
	if new_index < 0:
		_set_status("Could not create the next floor.")
		return

	var new_floor := Builder.get_floor(_building_root, true, new_index)
	if new_floor != null:
		_assign_unowned_owners(new_floor)

	_current_floor = new_index
	_refresh_floor_options()
	_floor_option.select(new_index)
	_camera_target.y = _active_floor_height()
	_update_camera()
	if _placement_mode:
		_create_placement_preview()
	_set_status("Created Inside/Floor%d with Geometry, Interactables/Loot and Actors folders." % new_index)


func _remove_floor() -> void:
	if not _is_inside or _current_floor <= 0:
		_set_status("Floor0 cannot be removed.")
		return

	if Builder.remove_floor(_building_root, _current_floor):
		_current_floor -= 1
		_refresh_floor_options()
		_floor_option.select(_current_floor)
		_camera_target.y = _active_floor_height()
		_update_camera()
		if _placement_mode:
			_create_placement_preview()
		_set_status("Removed the selected upper floor.")


func _add_vector_inputs(
	parent: VBoxContainer,
	prefix: String,
	target: Dictionary,
	minimum: float,
	maximum: float,
	step: float
) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	for axis in ["x", "y", "z"]:
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(column)
		column.add_child(_make_label(axis.to_upper(), 9, Color(0.72, 0.68, 0.53)))
		var spin := _make_spin(minimum, maximum, step, 0.0)
		spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spin.value_changed.connect(_on_transform_input_changed)
		column.add_child(spin)
		target[axis] = spin


func _update_inspector() -> void:
	_updating_inspector = true
	var has_selection := is_instance_valid(_selected_instance)

	for control in [
		_object_name_edit,
		_collision_option,
		_breakable_check,
		_lock_option,
		_material_option,
		_animation_end_spin,
		_loot_name_edit,
		_loot_value_spin,
		_loot_weight_spin,
		_vehicle_speed_spin,
		_vehicle_capacity_spin,
		_guard_inside_check,
		_guard_floor_spin,
		_guard_hearing_spin,
		_guard_interaction_option,
		_related_target_option,
		_related_link_option,
		_add_related_link_button,
		_remove_related_link_button
	]:
		if not is_instance_valid(control):
			continue
		if control is LineEdit or control is SpinBox:
			control.editable = has_selection
		elif control is BaseButton:
			control.disabled = not has_selection

	for input_group in [_position_inputs, _rotation_inputs, _scale_inputs]:
		for control in input_group.values():
			# SpinBox inherits Control and exposes editable, not disabled.
			control.editable = has_selection

	if not has_selection:
		_inspector_title.text = "No object selected"
		_object_name_edit.text = ""
		_refresh_related_object_options()
		_updating_inspector = false
		return

	_inspector_title.text = String(_selected_instance.get_meta("level_editor_kind", "object")).to_upper()
	_object_name_edit.text = _selected_instance.name
	_set_vector_inputs(_position_inputs, _selected_instance.position)
	_set_vector_inputs(_rotation_inputs, _selected_instance.rotation_degrees)
	_set_vector_inputs(_scale_inputs, _selected_instance.scale)

	var collision_mode := int(_selected_instance.get_meta("level_editor_collision_mode", CollisionBuilder.Mode.AUTO))
	_collision_option.select(clampi(collision_mode, 0, COLLISION_LABELS.size() - 1))
	_breakable_check.button_pressed = bool(_selected_instance.get("is_breakable")) if _has_property(_selected_instance, "is_breakable") else false

	var lock_value := int(_selected_instance.get("lock_type")) if _has_property(_selected_instance, "lock_type") else 0
	_lock_option.select(clampi(lock_value, 0, LOCK_TYPES.size() - 1))

	var material_value := int(_selected_instance.get("object_material")) if _has_property(_selected_instance, "object_material") else 0
	_material_option.select(clampi(material_value, 0, MATERIAL_TYPES.size() - 1))

	_animation_end_spin.value = float(_selected_instance.get("animation_end")) if _has_property(_selected_instance, "animation_end") else 0.0
	_loot_name_edit.text = String(_selected_instance.get("unique_name")) if _has_property(_selected_instance, "unique_name") else ""
	_loot_value_spin.value = float(_selected_instance.get("value")) if _has_property(_selected_instance, "value") else 0.0
	_loot_weight_spin.value = float(_selected_instance.get("weight")) if _has_property(_selected_instance, "weight") else 1.0
	_vehicle_speed_spin.value = float(_selected_instance.get("speed")) if _has_property(_selected_instance, "speed") else 90.0
	_vehicle_capacity_spin.value = float(_selected_instance.get("max_capacity")) if _has_property(_selected_instance, "max_capacity") else 100.0
	_guard_inside_check.button_pressed = bool(_selected_instance.get("starts_inside")) if _has_property(_selected_instance, "starts_inside") else false
	_guard_floor_spin.value = float(_selected_instance.get("starting_floor")) if _has_property(_selected_instance, "starting_floor") else 0.0
	_guard_hearing_spin.value = float(_selected_instance.get("hearing_override")) if _has_property(_selected_instance, "hearing_override") else -1.0
	_guard_interaction_option.select(
		clampi(int(_selected_instance.get("selected_interaction")), 0, 5)
		if _has_property(_selected_instance, "selected_interaction")
		else 3
	)
	_refresh_related_object_options()

	_updating_inspector = false


func _set_vector_inputs(inputs: Dictionary, vector: Vector3) -> void:
	inputs["x"].value = vector.x
	inputs["y"].value = vector.y
	inputs["z"].value = vector.z


func _on_transform_input_changed(_value: float) -> void:
	if _updating_inspector or not is_instance_valid(_selected_instance):
		return

	_selected_instance.position = Vector3(
		float(_position_inputs["x"].value),
		float(_position_inputs["y"].value),
		float(_position_inputs["z"].value)
	)
	_selected_instance.rotation_degrees = Vector3(
		float(_rotation_inputs["x"].value),
		float(_rotation_inputs["y"].value),
		float(_rotation_inputs["z"].value)
	)
	_selected_instance.scale = Vector3(
		float(_scale_inputs["x"].value),
		float(_scale_inputs["y"].value),
		float(_scale_inputs["z"].value)
	)
	_update_transform_gizmo()


func _on_object_name_submitted(new_name: String) -> void:
	if is_instance_valid(_selected_instance) and not new_name.strip_edges().is_empty():
		_selected_instance.name = _make_unique_child_name(_selected_instance.get_parent(), new_name.strip_edges())
		_update_inspector()


func _on_collision_mode_selected(index: int) -> void:
	if _updating_inspector or not is_instance_valid(_selected_instance):
		return

	_selected_instance.set_meta("level_editor_collision_mode", index)
	var collision_root := _get_visual_root(_selected_instance)
	var category := String(
		_selected_instance.get_meta(
			"level_editor_collision_category",
			_selected_instance.get_meta("level_editor_kind", "")
		)
	)
	CollisionBuilder.rebuild(collision_root, index, category, _building_root)
	_assign_unowned_owners(collision_root)
	_set_status("Collision rebuilt using: " + COLLISION_LABELS[index])


func _on_breakable_toggled(enabled: bool) -> void:
	if not _updating_inspector and is_instance_valid(_selected_instance) and _has_property(_selected_instance, "is_breakable"):
		_selected_instance.set("is_breakable", enabled)


func _on_lock_type_selected(index: int) -> void:
	if not _updating_inspector and is_instance_valid(_selected_instance) and _has_property(_selected_instance, "lock_type"):
		_selected_instance.set("lock_type", index)


func _on_material_selected(index: int) -> void:
	if not _updating_inspector and is_instance_valid(_selected_instance) and _has_property(_selected_instance, "object_material"):
		_selected_instance.set("object_material", index)


func _on_animation_end_changed(value: float) -> void:
	if not _updating_inspector and is_instance_valid(_selected_instance) and _has_property(_selected_instance, "animation_end"):
		_selected_instance.set("animation_end", int(value))


func _on_loot_name_submitted(value: String) -> void:
	if not _updating_inspector and is_instance_valid(_selected_instance) and _has_property(_selected_instance, "unique_name"):
		_selected_instance.set("unique_name", value.strip_edges())


func _on_loot_value_changed(value: float) -> void:
	if not _updating_inspector and is_instance_valid(_selected_instance) and _has_property(_selected_instance, "value"):
		_selected_instance.set("value", int(value))


func _on_loot_weight_changed(value: float) -> void:
	if not _updating_inspector and is_instance_valid(_selected_instance) and _has_property(_selected_instance, "weight"):
		_selected_instance.set("weight", value)


func _on_vehicle_speed_changed(value: float) -> void:
	if not _updating_inspector and is_instance_valid(_selected_instance) and _has_property(_selected_instance, "speed"):
		_selected_instance.set("speed", value)


func _on_vehicle_capacity_changed(value: float) -> void:
	if not _updating_inspector and is_instance_valid(_selected_instance) and _has_property(_selected_instance, "max_capacity"):
		_selected_instance.set("max_capacity", value)


func _on_guard_inside_toggled(enabled: bool) -> void:
	if not _updating_inspector and is_instance_valid(_selected_instance) and _has_property(_selected_instance, "starts_inside"):
		_selected_instance.set("starts_inside", enabled)


func _on_guard_floor_changed(value: float) -> void:
	if not _updating_inspector and is_instance_valid(_selected_instance) and _has_property(_selected_instance, "starting_floor"):
		_selected_instance.set("starting_floor", int(value))


func _on_guard_hearing_changed(value: float) -> void:
	if not _updating_inspector and is_instance_valid(_selected_instance) and _has_property(_selected_instance, "hearing_override"):
		_selected_instance.set("hearing_override", value)


func _on_guard_interaction_selected(index: int) -> void:
	if not _updating_inspector and is_instance_valid(_selected_instance) and _has_property(_selected_instance, "selected_interaction"):
		_selected_instance.set("selected_interaction", index)


func _refresh_related_object_options() -> void:
	if not is_instance_valid(_related_target_option) or not is_instance_valid(_related_link_option):
		return

	_related_target_option.clear()
	_related_link_option.clear()

	var can_link := (
		is_instance_valid(_selected_instance)
		and _has_property(_selected_instance, "related_objects")
	)
	_related_target_option.disabled = not can_link
	_related_link_option.disabled = not can_link
	_add_related_link_button.disabled = not can_link
	_remove_related_link_button.disabled = not can_link

	if not can_link:
		return

	for candidate in _building_root.find_children("*", "Node3D", true, false):
		if candidate == _selected_instance or not candidate.is_in_group("Interactable"):
			continue

		_related_target_option.add_item(_get_related_object_label(candidate))
		_related_target_option.set_item_metadata(
			_related_target_option.item_count - 1,
			candidate
		)

	var related_value: Variant = _selected_instance.get("related_objects")
	if related_value is Array:
		for related_node in related_value:
			if not is_instance_valid(related_node) or not related_node is Node3D:
				continue

			_related_link_option.add_item(_get_related_object_label(related_node))
			_related_link_option.set_item_metadata(
				_related_link_option.item_count - 1,
				related_node
			)

	_add_related_link_button.disabled = _related_target_option.item_count == 0
	_remove_related_link_button.disabled = _related_link_option.item_count == 0


func _get_related_object_label(node: Node) -> String:
	if is_instance_valid(_building_root) and _building_root.is_ancestor_of(node):
		return String(_building_root.get_path_to(node))
	return node.name


func _add_related_object_link() -> void:
	if not is_instance_valid(_selected_instance) or not _has_property(_selected_instance, "related_objects"):
		return
	if _related_target_option.selected < 0:
		return

	var target := _related_target_option.get_item_metadata(_related_target_option.selected) as Node3D
	if not is_instance_valid(target):
		return

	var links: Array[Node3D] = _selected_instance.get("related_objects")
	if links.has(target):
		_set_status("That object is already linked.")
		return

	links.append(target)
	_selected_instance.set("related_objects", links)
	_refresh_related_object_options()
	_set_status("Linked %s to %s." % [_selected_instance.name, target.name])


func _remove_related_object_link() -> void:
	if not is_instance_valid(_selected_instance) or not _has_property(_selected_instance, "related_objects"):
		return
	if _related_link_option.selected < 0:
		return

	var target := _related_link_option.get_item_metadata(_related_link_option.selected) as Node3D
	if not is_instance_valid(target):
		return

	var links: Array[Node3D] = _selected_instance.get("related_objects")
	links.erase(target)
	_selected_instance.set("related_objects", links)
	_refresh_related_object_options()
	_set_status("Removed link to %s." % target.name)


func _get_visual_root(node: Node3D) -> Node3D:
	var visual := node.get_node_or_null("Visual") as Node3D
	return visual if visual != null else node


func _has_property(node: Object, property_name: String) -> bool:
	for property_info in node.get_property_list():
		if String(property_info.get("name", "")) == property_name:
			return true
	return false


func _duplicate_selected() -> void:
	if not is_instance_valid(_selected_instance):
		return

	var parent := _selected_instance.get_parent()
	if parent == null:
		return

	var copy := _selected_instance.duplicate() as Node3D
	if copy == null:
		return
	copy.name = _make_unique_child_name(parent, _selected_instance.name + "_Copy")
	parent.add_child(copy)
	copy.owner = _building_root
	copy.position += Vector3(1.0, 0.0, 0.0)
	_assign_unowned_owners(copy)
	_selected_instance = copy
	_update_inspector()
	_set_status("Duplicated object.")


func _delete_selected() -> void:
	if not is_instance_valid(_selected_instance):
		return

	var removed_name := _selected_instance.name
	_remove_deleted_object_references(_selected_instance)
	_selected_instance.free()
	_selected_instance = null
	_update_inspector()
	_set_status("Deleted " + removed_name + ".")


func _remove_deleted_object_references(deleted_node: Node3D) -> void:
	for candidate in _building_root.find_children("*", "Node3D", true, false):
		if candidate == deleted_node or not _has_property(candidate, "related_objects"):
			continue

		var related_value: Variant = candidate.get("related_objects")
		if not related_value is Array:
			continue

		var related_objects: Array = related_value
		if related_objects.has(deleted_node):
			related_objects.erase(deleted_node)
			candidate.set("related_objects", related_objects)


func _bake_navigation() -> void:
	if not is_instance_valid(_editor_navigation_region) or _editor_navigation_region.navigation_mesh == null:
		_set_status("The editor navigation region or NavigationMesh is missing.")
		return

	_set_status("Baking navigation mesh from the level's static colliders...")
	_editor_navigation_region.bake_navigation_mesh(false)
	_set_status("Navigation mesh baked. Save the mission to keep the baked data.")


func _save_level() -> void:
	if not is_instance_valid(_building_root):
		return

	_building_root.set("mission_display_name", _level_name_edit.text.strip_edges())
	_building_root.set("mission_description", _description_edit.text)
	_building_root.set("min_loot", int(_minimum_loot_spin.value))
	if _music_option.selected >= 0 and _music_option.selected < MUSIC_TRACKS.size():
		_building_root.set("music_track", load(MUSIC_TRACKS[_music_option.selected]))

	if _saved_scene_path.is_empty():
		var default_name := _sanitize_file_name(_level_name_edit.text)
		_save_dialog.current_file = default_name + ".tscn"
		_save_dialog.popup_centered_ratio(0.72)
		return

	_write_scene_file(_saved_scene_path)


func _on_save_path_selected(path: String) -> void:
	_saved_scene_path = path
	_write_scene_file(path)


func _write_scene_file(path: String) -> void:
	_bake_navigation()
	_assign_unowned_owners(_building_root)
	_set_editor_mouse_pickable(_building_root, true)
	_set_editor_simulation_processing(_building_root, true)

	var packed := PackedScene.new()
	var pack_error := packed.pack(_building_root)
	_set_editor_mouse_pickable(_building_root, false)
	_set_editor_simulation_processing(_building_root, false)
	if pack_error != OK:
		_set_status("Could not pack the mission scene: " + error_string(pack_error))
		return

	var save_error := ResourceSaver.save(packed, path)
	if save_error != OK:
		_set_status("Could not save mission: " + error_string(save_error))
		return

	_saved_scene_path = path
	_set_status("Saved mission: " + path.get_file())


func _open_level_dialog() -> void:
	_open_dialog.current_dir = CUSTOM_LEVEL_DIRECTORY
	_open_dialog.popup_centered_ratio(0.72)


func _on_open_path_selected(path: String) -> void:
	var packed := load(path) as PackedScene
	if packed == null:
		_set_status("Could not load mission scene: " + path)
		return

	var opened := packed.instantiate() as Node3D
	if opened == null or not _has_property(opened, "mission_display_name"):
		if is_instance_valid(opened):
			opened.free()
		_set_status("The selected scene is not a Clou! custom mission.")
		return

	_clear_placement_preview()
	if is_instance_valid(_building_root):
		_building_root.free()

	_building_root = opened
	_editor_navigation_region.add_child(_building_root)
	_assign_unowned_owners(_building_root)
	_set_editor_mouse_pickable(_building_root, false)
	_set_editor_simulation_processing(_building_root, false)
	_saved_scene_path = path
	_selected_instance = null
	_selected_asset_index = -1
	_placement_mode = false
	_marker_placement_mode = false
	_place_marker_button.text = "MOVE SELECTED MARKER"

	_level_name_edit.text = String(_building_root.get("mission_display_name"))
	_description_edit.text = String(_building_root.get("mission_description"))
	_update_marker_gizmos()
	_minimum_loot_spin.value = int(_building_root.get("min_loot"))
	_clear_getaway_vehicle_button.disabled = _building_root.get("custom_getaway_vehicle_model") == null
	var custom_vehicle_scale: Variant = _building_root.get("custom_getaway_vehicle_scale")
	_getaway_vehicle_scale_spin.value = float(custom_vehicle_scale) if custom_vehicle_scale != null else 1.0
	var custom_vehicle_speed: Variant = _building_root.get("custom_getaway_vehicle_speed")
	_getaway_vehicle_speed_spin.value = float(custom_vehicle_speed) if custom_vehicle_speed != null else 0.0
	var custom_vehicle_capacity: Variant = _building_root.get("custom_getaway_vehicle_capacity")
	_getaway_vehicle_capacity_spin.value = float(custom_vehicle_capacity) if custom_vehicle_capacity != null else 0.0

	var track_path := ""
	var track_value: Variant = _building_root.get("music_track")
	if track_value is AudioStream:
		track_path = (track_value as AudioStream).resource_path
	for i in range(MUSIC_TRACKS.size()):
		if MUSIC_TRACKS[i] == track_path:
			_music_option.select(i)
			break

	_refresh_floor_options()
	_update_inspector()
	_set_status("Opened " + path.get_file())


func _open_import_dialog() -> void:
	_import_dialog.popup_centered_ratio(0.72)


func _on_import_path_selected(path: String) -> void:
	var lower_path := path.to_lower()
	var imported_root: Node3D
	var import_error := OK

	if lower_path.ends_with(".glb") or lower_path.ends_with(".gltf"):
		var document := GLTFDocument.new()
		var state := GLTFState.new()
		import_error = document.append_from_file(path, state)
		if import_error == OK:
			imported_root = document.generate_scene(state) as Node3D
	elif lower_path.ends_with(".fbx"):
		var document := FBXDocument.new()
		var state := FBXState.new()
		import_error = document.append_from_file(path, state)
		if import_error == OK:
			imported_root = document.generate_scene(state) as Node3D
	else:
		_set_status("Only GLB, glTF and FBX files are supported for runtime import.")
		return

	if import_error != OK or imported_root == null:
		_set_status("Could not import model: " + error_string(import_error))
		return

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CUSTOM_ASSET_DIRECTORY))
	var base_name := _sanitize_file_name(path.get_file().get_basename())
	var output_name := base_name + ".tscn"
	var output_path := CUSTOM_ASSET_DIRECTORY.path_join(output_name)
	var duplicate_index := 2
	while FileAccess.file_exists(output_path):
		output_name = "%s_%d.tscn" % [base_name, duplicate_index]
		output_path = CUSTOM_ASSET_DIRECTORY.path_join(output_name)
		duplicate_index += 1

	var imported_scene := PackedScene.new()
	_assign_scene_owners(imported_root, imported_root)
	var pack_error := imported_scene.pack(imported_root)
	if pack_error != OK:
		imported_root.free()
		_set_status("Could not package imported model: " + error_string(pack_error))
		return

	var save_error := ResourceSaver.save(imported_scene, output_path)
	imported_root.free()
	if save_error != OK:
		_set_status("Could not store imported model: " + error_string(save_error))
		return

	var entry := {
		"path": output_path,
		"name": path.get_file().get_basename(),
		"kind": "prop",
		"category": "Props",
		"collision_category": ""
	}
	_asset_entries.append(entry)
	_category_option.select(0)
	_refresh_asset_list()
	for i in range(_asset_option.item_count):
		var entry_index := int(_asset_option.get_item_metadata(i))
		if String(_asset_entries[entry_index].get("path", "")) == output_path:
			_asset_option.select(i)
			_on_asset_selected(i)
			break

	_set_status("Imported %s with its model hierarchy and animation tracks." % path.get_file())


func _return_to_pre_heist() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Global.return_to_pre_heist = true
	get_tree().change_scene_to_file(PRE_HEIST_SCENE)


func _set_editor_mouse_pickable(node: Node, enabled: bool) -> void:
	if node == _placement_preview:
		return
	if node is CollisionObject3D:
		(node as CollisionObject3D).input_ray_pickable = enabled
	for child in node.get_children():
		_set_editor_mouse_pickable(child, enabled)


func _set_editor_simulation_processing(node: Node, enabled: bool) -> void:
	if node == _placement_preview:
		return
	if node.is_in_group("Actor") or node.is_in_group("LevelEditorPlacedObject"):
		node.process_mode = Node.PROCESS_MODE_INHERIT if enabled else Node.PROCESS_MODE_DISABLED
	for child in node.get_children():
		_set_editor_simulation_processing(child, enabled)


func _assign_scene_owners(node: Node, owner_node: Node) -> void:
	for child in node.get_children():
		child.owner = owner_node
		_assign_scene_owners(child, owner_node)


func _assign_unowned_owners(node: Node) -> void:
	for child in node.get_children():
		# Skip before assigning owner: previews must never enter the saved PackedScene.
		if child == _placement_preview:
			continue
		if child.owner == null:
			child.owner = _building_root
		_assign_unowned_owners(child)


func _make_unique_child_name(parent: Node, wanted_name: String) -> String:
	var candidate := _sanitize_node_name(wanted_name)
	var suffix := 2
	while parent.get_node_or_null(candidate) != null:
		candidate = "%s_%d" % [_sanitize_node_name(wanted_name), suffix]
		suffix += 1
	return candidate


func _sanitize_node_name(value: String) -> String:
	var safe := value.strip_edges().replace(" ", "_")
	for character in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|"]:
		safe = safe.replace(character, "_")
	return safe if not safe.is_empty() else "Object"


func _sanitize_file_name(value: String) -> String:
	var safe := _sanitize_node_name(value)
	return safe.replace(".", "_")


func _set_status(message: String) -> void:
	if is_instance_valid(_status_label):
		_status_label.text = message


func _make_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.034, 0.034, 0.97)
	style.border_color = Color(0.43, 0.36, 0.18)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.content_margin_left = 10
	style.content_margin_top = 9
	style.content_margin_right = 10
	style.content_margin_bottom = 9
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _make_label(value: String, size: int, color: Color = Color(0.88, 0.86, 0.78)) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _add_labeled_control(parent: Container, label_text: String, control: Control, tooltip: String = "") -> void:
	var field := VBoxContainer.new()
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.add_theme_constant_override("separation", 3)
	var label := _make_label(label_text, 10, Color(0.72, 0.68, 0.53))
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.clip_text = true
	label.tooltip_text = tooltip if not tooltip.is_empty() else label_text
	field.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.add_child(control)
	parent.add_child(field)


func _make_button(value: String, minimum_height: float) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size.y = minimum_height
	button.add_theme_font_size_override("font_size", 11)
	button.add_theme_color_override("font_color", Color(0.91, 0.87, 0.75))
	button.add_theme_color_override("font_hover_color", Color(0.98, 0.82, 0.37))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.12, 0.13, 0.11)
	normal.border_color = Color(0.43, 0.36, 0.18)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(2)
	button.add_theme_stylebox_override("normal", normal)
	return button


func _make_spin(minimum: float, maximum: float, step: float, initial: float) -> SpinBox:
	var spin := SpinBox.new()
	spin.min_value = minimum
	spin.max_value = maximum
	spin.step = step
	spin.value = initial
	spin.rounded = false
	spin.custom_minimum_size.x = 72.0
	spin.add_theme_font_size_override("font_size", 10)
	return spin


func _make_divider() -> HSeparator:
	var divider := HSeparator.new()
	return divider
