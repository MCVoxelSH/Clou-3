extends Node3D


var FPS := 24.0

const Builder = preload("res://assets/scripts/level_editor/level_editor_builder.gd")
const CollisionBuilder = preload("res://assets/scripts/level_editor/level_editor_collision.gd")
const CharacterStub = preload("res://assets/scripts/level_editor/level_editor_character_stub.gd")

const CUSTOM_LEVEL_DIRECTORY := "user://custom_missions"
const CUSTOM_ASSET_DIRECTORY := "user://custom_missions/assets"
const PRE_HEIST_SCENE := "res://assets/Scenes/UI/pre_heist_menu.tscn"
const FLOOR_HEIGHT := 3.0
const GRID_SIZE := 0.25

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
var _place_button: Button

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
	_set_status("Place objects: select an asset, press PLACE, then click in the 3D view.")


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


func _new_level() -> void:
	if is_instance_valid(_building_root):
		_building_root.free()

	_building_root = Builder.create_level("New Heist")
	_editor_navigation_region.add_child(_building_root)
	_assign_unowned_owners(_building_root)
	_set_editor_simulation_processing(_building_root, false)
	_saved_scene_path = ""
	_selected_instance = null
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

	var mission_settings := HBoxContainer.new()
	left_layout.add_child(mission_settings)
	mission_settings.add_child(_make_label("Minimum loot", 11))
	_minimum_loot_spin = _make_spin(0, 1000000, 100, 0)
	mission_settings.add_child(_minimum_loot_spin)

	_clear_getaway_vehicle_button = _make_button("CLEAR CUSTOM GETAWAY MODEL", 30)
	_clear_getaway_vehicle_button.pressed.connect(_clear_custom_getaway_vehicle)
	_clear_getaway_vehicle_button.disabled = true
	left_layout.add_child(_clear_getaway_vehicle_button)

	var getaway_scale_row := HBoxContainer.new()
	getaway_scale_row.add_child(_make_label("Getaway model scale", 10))
	_getaway_vehicle_scale_spin = _make_spin(0.01, 10.0, 0.01, 1.0)
	_getaway_vehicle_scale_spin.value_changed.connect(_on_getaway_vehicle_scale_changed)
	getaway_scale_row.add_child(_getaway_vehicle_scale_spin)
	left_layout.add_child(getaway_scale_row)

	var getaway_speed_row := HBoxContainer.new()
	getaway_speed_row.add_child(_make_label("Getaway speed (0 = vehicle data)", 10))
	_getaway_vehicle_speed_spin = _make_spin(0, 1000, 0.1, 0)
	getaway_speed_row.add_child(_getaway_vehicle_speed_spin)
	_getaway_vehicle_speed_spin.value_changed.connect(_on_getaway_vehicle_speed_changed)
	left_layout.add_child(getaway_speed_row)

	var getaway_capacity_row := HBoxContainer.new()
	getaway_capacity_row.add_child(_make_label("Getaway capacity kg (0 = vehicle data)", 10))
	_getaway_vehicle_capacity_spin = _make_spin(0, 100000, 1, 0)
	getaway_capacity_row.add_child(_getaway_vehicle_capacity_spin)
	_getaway_vehicle_capacity_spin.value_changed.connect(_on_getaway_vehicle_capacity_changed)
	left_layout.add_child(getaway_capacity_row)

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

	var snap_row := HBoxContainer.new()
	left_layout.add_child(snap_row)
	var snap_check := CheckBox.new()
	snap_check.text = "Grid snap (0.25 m)"
	snap_check.button_pressed = true
	snap_check.toggled.connect(func(enabled: bool) -> void: _grid_snap = enabled)
	snap_row.add_child(snap_check)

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
	left_layout.add_child(_asset_option)

	left_layout.add_child(_make_label("Place as", 10, Color(0.72, 0.68, 0.53)))
	_placement_kind_option = OptionButton.new()
	for kind_name in PLACEMENT_KINDS:
		_placement_kind_option.add_item(kind_name)
	_placement_kind_option.select(0)
	left_layout.add_child(_placement_kind_option)

	_place_button = _make_button("PLACE SELECTED", 38)
	_place_button.pressed.connect(_begin_placement)
	left_layout.add_child(_place_button)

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

	var lock_row := HBoxContainer.new()
	lock_row.add_child(_make_label("Lock type", 10))
	_lock_option = OptionButton.new()
	for label in LOCK_TYPES:
		_lock_option.add_item(label)
	_lock_option.item_selected.connect(_on_lock_type_selected)
	lock_row.add_child(_lock_option)
	right_layout.add_child(lock_row)

	var material_row := HBoxContainer.new()
	material_row.add_child(_make_label("Material", 10))
	_material_option = OptionButton.new()
	for label in MATERIAL_TYPES:
		_material_option.add_item(label)
	_material_option.item_selected.connect(_on_material_selected)
	material_row.add_child(_material_option)
	right_layout.add_child(material_row)

	var animation_row := HBoxContainer.new()
	animation_row.add_child(_make_label("Animation end", 10))
	_animation_end_spin = _make_spin(0, 10000, 1, 0)
	_animation_end_spin.value_changed.connect(_on_animation_end_changed)
	animation_row.add_child(_animation_end_spin)
	right_layout.add_child(animation_row)

	_loot_name_edit = LineEdit.new()
	_loot_name_edit.placeholder_text = "Loot display name"
	_loot_name_edit.text_submitted.connect(_on_loot_name_submitted)
	right_layout.add_child(_loot_name_edit)

	var loot_value_row := HBoxContainer.new()
	loot_value_row.add_child(_make_label("Loot value", 10))
	_loot_value_spin = _make_spin(0, 1000000, 1, 0)
	_loot_value_spin.value_changed.connect(_on_loot_value_changed)
	loot_value_row.add_child(_loot_value_spin)
	right_layout.add_child(loot_value_row)

	var loot_weight_row := HBoxContainer.new()
	loot_weight_row.add_child(_make_label("Loot weight", 10))
	_loot_weight_spin = _make_spin(0, 10000, 0.1, 1.0)
	_loot_weight_spin.value_changed.connect(_on_loot_weight_changed)
	loot_weight_row.add_child(_loot_weight_spin)
	right_layout.add_child(loot_weight_row)

	var vehicle_speed_row := HBoxContainer.new()
	vehicle_speed_row.add_child(_make_label("Vehicle speed", 10))
	_vehicle_speed_spin = _make_spin(0, 1000, 1, 90)
	_vehicle_speed_spin.value_changed.connect(_on_vehicle_speed_changed)
	vehicle_speed_row.add_child(_vehicle_speed_spin)
	right_layout.add_child(vehicle_speed_row)

	var vehicle_capacity_row := HBoxContainer.new()
	vehicle_capacity_row.add_child(_make_label("Vehicle capacity", 10))
	_vehicle_capacity_spin = _make_spin(0, 100000, 1, 100)
	_vehicle_capacity_spin.value_changed.connect(_on_vehicle_capacity_changed)
	vehicle_capacity_row.add_child(_vehicle_capacity_spin)
	right_layout.add_child(vehicle_capacity_row)

	_guard_inside_check = CheckBox.new()
	_guard_inside_check.text = "Guard starts inside"
	_guard_inside_check.toggled.connect(_on_guard_inside_toggled)
	right_layout.add_child(_guard_inside_check)

	var guard_floor_row := HBoxContainer.new()
	guard_floor_row.add_child(_make_label("Guard start floor", 10))
	_guard_floor_spin = _make_spin(0, 50, 1, 0)
	_guard_floor_spin.value_changed.connect(_on_guard_floor_changed)
	guard_floor_row.add_child(_guard_floor_spin)
	right_layout.add_child(guard_floor_row)

	var guard_hearing_row := HBoxContainer.new()
	guard_hearing_row.add_child(_make_label("Guard hearing (-1 = data)", 10))
	_guard_hearing_spin = _make_spin(-1, 1, 0.05, -1)
	_guard_hearing_spin.value_changed.connect(_on_guard_hearing_changed)
	guard_hearing_row.add_child(_guard_hearing_spin)
	right_layout.add_child(guard_hearing_row)

	var guard_interaction_row := HBoxContainer.new()
	guard_interaction_row.add_child(_make_label("Guard action", 10))
	_guard_interaction_option = OptionButton.new()
	for action_name in ["Talk", "Interact", "Inspect", "None", "Look at", "Break"]:
		_guard_interaction_option.add_item(action_name)
	_guard_interaction_option.select(3)
	_guard_interaction_option.item_selected.connect(_on_guard_interaction_selected)
	guard_interaction_row.add_child(_guard_interaction_option)
	right_layout.add_child(guard_interaction_row)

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

	_build_footer(full_screen)
	_create_file_dialogs()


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

	if _asset_option.item_count > 0:
		_asset_option.select(0)
		_selected_asset_index = int(_asset_option.get_item_metadata(0))
	else:
		_selected_asset_index = -1


func _on_asset_search_changed(_text: String) -> void:
	_refresh_asset_list()


func _begin_placement() -> void:
	if _asset_option.item_count == 0:
		_set_status("No model is available in this category.")
		return

	var selected_row := _asset_option.selected
	if selected_row < 0:
		return

	_selected_asset_index = int(_asset_option.get_item_metadata(selected_row))
	_placement_mode = true
	_place_button.text = "CLICK IN 3D VIEW..."
	_set_status("Click in the 3D view to place the selected model. Right-click or Escape cancels.")


func _begin_marker_placement() -> void:
	if _spawn_marker_option.selected < 0:
		return

	_marker_placement_mode = true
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
	instance.owner = _building_root
	if resolved_kind == "loot":
		Builder.setup_loot_after_placement(instance, _building_root)
	_assign_unowned_owners(instance)
	_set_editor_mouse_pickable(instance, false)
	_set_editor_simulation_processing(instance, false)
	_selected_instance = instance
	_placement_mode = false
	_marker_placement_mode = false
	_place_button.text = "PLACE SELECTED"
	_place_marker_button.text = "MOVE SELECTED MARKER"
	_update_inspector()
	_set_status("Placed %s in %s/Floor%d." % [instance.name, "Inside" if _is_inside else "Outside", _current_floor])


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

	spawn_marker.position = _building_root.to_local(world_position)
	_update_marker_gizmos()
	_clear_getaway_vehicle_button.disabled = false
	_placement_mode = false
	_place_button.text = "PLACE SELECTED"
	_set_status(
		"Set %s as the custom getaway vehicle. The selected vehicle's speed and capacity remain in use."
		% String(entry.get("name", "Custom vehicle"))
	)


func _on_getaway_vehicle_scale_changed(value: float) -> void:
	if is_instance_valid(_building_root):
		_building_root.set("custom_getaway_vehicle_scale", value)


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
	var hit_position := _get_placement_position(mouse_position)
	if hit_position == Vector3.INF:
		return

	if _grid_snap:
		hit_position.x = snappedf(hit_position.x, GRID_SIZE)
		hit_position.z = snappedf(hit_position.z, GRID_SIZE)

	if _marker_placement_mode:
		_place_selected_marker_at(hit_position)
		return

	if _placement_mode:
		_place_selected_at(hit_position)
		return

	var hit := _raycast(mouse_position)
	if not hit.is_empty():
		var candidate := hit.get("collider") as Node
		while candidate != null and candidate != self:
			if candidate is Node3D and candidate.is_in_group("LevelEditorPlacedObject"):
				_selected_instance = candidate as Node3D
				_update_inspector()
				return
			candidate = candidate.get_parent()

	_selected_instance = null
	_update_inspector()


func _get_placement_position(mouse_position: Vector2) -> Vector3:
	var origin := _camera.project_ray_origin(mouse_position)
	var direction := _camera.project_ray_normal(mouse_position)
	var hit := _raycast(mouse_position)
	if not hit.is_empty():
		var hit_position: Variant = hit.get("position")
		if hit_position is Vector3:
			return hit_position

	var plane := Plane(Vector3.UP, _active_floor_height())
	var point: Variant = plane.intersects_ray(origin, direction)
	if point is Vector3:
		return point
	return Vector3.INF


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
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_orbit_drag = event.pressed
			_last_mouse_position = event.position
			if event.pressed:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			else:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			get_viewport().set_input_as_handled()
			return

		if event.button_index == MOUSE_BUTTON_MIDDLE:
			_pan_drag = event.pressed
			_last_mouse_position = event.position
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

		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			_handle_world_click(event.position)
			get_viewport().set_input_as_handled()
			return

	if event is InputEventMouseMotion:
		if _orbit_drag:
			_camera_yaw -= event.relative.x * 0.004
			_camera_pitch = clampf(_camera_pitch - event.relative.y * 0.004, deg_to_rad(5.0), deg_to_rad(82.0))
			_update_camera()
			get_viewport().set_input_as_handled()
		elif _pan_drag:
			var right := _camera.global_basis.x
			var forward := -_camera.global_basis.z
			_camera_target += right * -event.relative.x * _camera_distance * 0.0015
			_camera_target += forward * event.relative.y * _camera_distance * 0.0015
			_update_camera()
			get_viewport().set_input_as_handled()
		elif Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_D):
			var movement := Vector3.ZERO
			if Input.is_key_pressed(KEY_W):
				movement -= _camera.global_basis.z
			if Input.is_key_pressed(KEY_S):
				movement += _camera.global_basis.z
			if Input.is_key_pressed(KEY_A):
				movement -= _camera.global_basis.x
			if Input.is_key_pressed(KEY_D):
				movement += _camera.global_basis.x
			if movement.length_squared() > 0.0:
				_camera_target += movement.normalized() * 0.12
				_update_camera()

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if _marker_placement_mode:
				_marker_placement_mode = false
				_place_marker_button.text = "MOVE SELECTED MARKER"
				_set_status("Marker placement cancelled.")
			elif _placement_mode:
				_placement_mode = false
				_place_button.text = "PLACE SELECTED"
				_set_status("Placement cancelled.")
			else:
				_return_to_pre_heist()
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


func _on_area_selected(index: int) -> void:
	_is_inside = index == 0
	_current_floor = 0
	_refresh_floor_options()
	_camera_target.y = _active_floor_height()
	_update_camera()


func _on_floor_selected(index: int) -> void:
	_current_floor = index
	_camera_target.y = _active_floor_height()
	_update_camera()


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

	if is_instance_valid(_building_root):
		_building_root.free()

	_building_root = opened
	_editor_navigation_region.add_child(_building_root)
	_assign_unowned_owners(_building_root)
	_set_editor_mouse_pickable(_building_root, false)
	_set_editor_simulation_processing(_building_root, false)
	_saved_scene_path = path
	_selected_instance = null
	_placement_mode = false
	_marker_placement_mode = false
	_place_button.text = "PLACE SELECTED"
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
			_selected_asset_index = entry_index
			break

	_set_status("Imported %s with its model hierarchy and animation tracks." % path.get_file())


func _return_to_pre_heist() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Global.return_to_pre_heist = true
	get_tree().change_scene_to_file(PRE_HEIST_SCENE)


func _set_editor_mouse_pickable(node: Node, enabled: bool) -> void:
	if node is CollisionObject3D:
		(node as CollisionObject3D).input_ray_pickable = enabled
	for child in node.get_children():
		_set_editor_mouse_pickable(child, enabled)


func _set_editor_simulation_processing(node: Node, enabled: bool) -> void:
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
