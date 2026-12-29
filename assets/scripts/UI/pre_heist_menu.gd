extends Control
## Einsatzplanung mit einem gemeinsamen Bag-Inventar für Werkzeuge, Komplizen und Fluchtfahrzeuge.

const MISSION_SCENE := "res://assets/Scenes/Missions/Test Scene.tscn"
const PRE_HEIST_MUSIC_PATH := "res://assets/Clou original files/Audio/Music/Track11.ogg"
const LEVEL_EDITOR_SCENE := "res://assets/Scenes/UI/level_editor.tscn"
const CUSTOM_MISSION_DIRECTORY := "user://custom_missions"
const LEADER_RESOURCE := "res://data/characters/Hero_2777.tres"
const BagScript = preload("res://assets/scripts/bag.gd")
const HoverTooltip = preload("res://assets/scripts/UI/hover_tooltip.gd")
const PlanStorageScript = preload("res://assets/scripts/plan_storage.gd")

const CREW_SIZE := 4
const MAX_TOOLS_PER_PERSON := 3
const INVENTORY_ITEMS_PER_PAGE := 12
const INVENTORY_COLUMNS := 6

# Jede gleichzeitig sichtbare 3D-Vorschau bekommt einen eigenen Visual-Layer.
# Damit können sich Viewports auch dann nicht gegenseitig sehen, falls sie
# entgegen der Erwartung dieselbe World3D verwenden sollten.
const INVENTORY_PREVIEW_LAYER := 4
const CREW_PREVIEW_LAYER_BASE := 8
const HELD_TOOL_PREVIEW_LAYER := 128
const SELECTED_VEHICLE_PREVIEW_LAYER := 256
const TOOL_SLOT_PREVIEW_LAYER := 512

# Die Charakteranimationen verwenden dieselbe Take-001-Zeitachse wie character.gd.
const ANIMATION_FPS := 24.0
const MOVE_START_FRAME := 6.0
const MOVE_LOOP_START_FRAME := 4.0
const MOVE_END_FRAME := 19.0
const PREVIEW_ANIMATION_SPEED := 1.0

var TARGETS: Array[Dictionary] = [
	{
		"name": "The Last Show",
		"subtitle": "Amusement Park",
		"path": "NavigationRegion3D/TheLastShow",
		"scene_path": "res://assets/Scenes/Missions/TheLastShow.tscn",
		"description": "The amusement park was once the loudest place in the district. These days the curfew empties the streets long before the lights go out, and the owner, Silas Merriweather, is preparing to sell the grounds. He claims the park has nothing left to offer, yet the carousel still turns after closing and a few workers are paid to keep visitors away. A former mechanic says the last season's takings were never deposited; the money is supposedly hidden somewhere among the attractions, together with the owner's private accounts. This may be the final night the gates remain unattended — but the park is not quite as deserted as it looks."
	},
	{
		"name": "Clothing Store",
		"subtitle": "Tailored Goods & Private Orders",
		"path": "NavigationRegion3D/ClothingStore",
		"scene_path": "res://assets/Scenes/Missions/Clothing Store.tscn",
		"description": "The boutique on Mercer Street caters to the city's wealthiest residents. Since the night curfew was introduced, its owner, Evelyn Threadwell, has kept the doors shut after dusk — but the shop's back rooms are still busy. A private collection of imported evening clothes has just arrived, and several regular customers have paid in cash to keep their purchases out of the public eye. The delivery was recorded in a ledger that is said to be more valuable than the garments themselves: it lists names, sums, and a few orders that were never meant to be written down. Getting inside should be straightforward; leaving without attracting attention is another matter."
	},
	{
		"name": "Harbor Warehouse",
		"subtitle": "The Docks",
		"path": "NavigationRegion3D/Clou2CustomMission",
		"scene_path": "res://assets/Scenes/Missions/Docks.tscn",
		"description": "The harbor is the city's lifeline, and the curfew has done little to quiet it. Ships still arrive from distant ports, while tired sailors trade rumours in the old waterfront bar. Daisy has heard that the prisms she is looking for were unloaded here, but the official cargo lists show no such shipment. One warehouse has been taking deliveries after midnight under the name of a transport company that rarely appears in public records. The foreman insists every crate is accounted for. Someone is lying — and the missing cargo may be worth far more than the ordinary stock surrounding it. The night crew knows the building well, so don't mistake the empty loading bays for an easy entrance."
	}
]


const ToolDataScript = preload("res://assets/scripts/tool_data.gd")
var TOOLS: Array[Dictionary] = []

const BG := Color(0.018, 0.025, 0.027, 1.0)
const PANEL := Color(0.035, 0.043, 0.037, 0.98)
const PANEL_ALT := Color(0.075, 0.073, 0.052, 1.0)
const GOLD := Color(0.91, 0.75, 0.31, 1.0)
const GOLD_DARK := Color(0.49, 0.37, 0.14, 1.0)
const TEXT := Color(0.94, 0.89, 0.71, 1.0)
const MUTED := Color(0.68, 0.64, 0.48, 1.0)
const GREEN := Color(0.15, 0.39, 0.19, 1.0)
const RED := Color(0.43, 0.13, 0.10, 1.0)


class ToolDropSlot extends PanelContainer:
	var controller: Node
	var crew_index := 0
	var tool_index := 0
	var caption: Label
	var remove_button: Button
	var preview_holder: Control
	var preview_tool_id := ""

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
				if is_instance_valid(controller):
					controller.call("_drop_held_tool", crew_index, tool_index)
					accept_event()

var _leader: CharacterData
var _available_accomplices: Array[CharacterData] = []
var _crew_slots: Array[CharacterData] = []
var _crew_tool_slots: Array = []

var _editing_crew_slot := -1
var _active_crew_index := 0
var _selected_target := 0
var _selected_vehicle_index := 0

var _available_vehicles: Array[VehicleData] = []
var _tool_weight_cache: Dictionary = {}
var _animated_previews: Array[Dictionary] = []
var _rotating_preview_models: Array[WeakRef] = []
var _preview_rotation := 0.0

# Ein gemeinsamer Bag-Viewport für Werkzeuge, Komplizen und Fahrzeuge.
var _inventory_context := "tools"
var _inventory_context_crew_slot := -1
var _shared_inventory_bag: SubViewportContainer
var _shared_inventory_viewport: SubViewport
var _shared_inventory_wrapper: Control
var _shared_inventory_wrapper_saved_minimum_size := Vector2.ZERO
var _shared_inventory_wrapper_saved_vertical_flags := Control.SIZE_FILL
var _shared_inventory_entries: Array[Dictionary] = []
var _inventory_hint: Label
var _inventory_page_label: Label
var _inventory_back_button: Button
var _inventory_previous_button: Button
var _inventory_next_button: Button
var _shared_inventory_scale := 1.0

# Das ausgewählte Werkzeug hängt wie im normalen Spiel am Mauszeiger.
var _held_tool_id := ""
var _held_tool_cursor: SubViewportContainer
var _held_tool_camera: Camera3D
var _held_tool_preview_model: Node3D

var _crew_card_panels: Array[PanelContainer] = []
var _crew_preview_holders: Array[Control] = []
var _crew_preview_data: Array[CharacterData] = []
var _crew_name_labels: Array[Label] = []
var _crew_stats_labels: Array[Label] = []
var _crew_remove_buttons: Array[Button] = []

var _crew_tool_headers: Array[Label] = []
var _tool_drop_slots: Array = []

var _target_button: Button
var _vehicle_panel: PanelContainer
var _vehicle_preview_holder: Control
var _vehicle_info_label: Label
var _vehicle_load_label: Label
var _vehicle_load_bar: ProgressBar
var _inventory_panel: PanelContainer
var _inventory_panel_parent: Node
var _inventory_panel_index := -1
var _inventory_navigation: HBoxContainer
var _inventory_navigation_parent: Node
var _inventory_navigation_index := -1
var _inventory_panel_original_minimum_size := Vector2.ZERO
var _inventory_panel_original_horizontal_flags := Control.SIZE_FILL
var _inventory_panel_original_vertical_flags := Control.SIZE_FILL
var _ui_slide_viewport: Control
var _ui_slide_layout: VBoxContainer
var _tool_inventory_open_button: Button
var _tool_inventory_slide_tween: Tween
var _tool_inventory_slide_open := false
var _selection_overlay: ColorRect
var _selection_panel: PanelContainer
var _tooltip: CanvasLayer
var _pre_heist_music_player: AudioStreamPlayer
var _music_mute_button: Button
var _vehicle_preview_data: VehicleData
var _hovered_inventory_preview: Node3D
var _inventory_header: Label
var _status: Label
var _start_button: Button
var _plan_load_dialog: FileDialog
var _plan_save_dialog: FileDialog
var _casing_button: Button
var _target_loot_cache: Dictionary = {}

var _modal_overlay: ColorRect
var _modal_body: VBoxContainer
var _modal_footer: HBoxContainer

func _load_custom_missions() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CUSTOM_MISSION_DIRECTORY))
	var directory := DirAccess.open(CUSTOM_MISSION_DIRECTORY)
	if directory == null:
		return

	var custom_targets: Array[Dictionary] = []
	directory.list_dir_begin()
	var file_name := directory.get_next()
	while not file_name.is_empty():
		if not directory.current_is_dir() and file_name.to_lower().ends_with(".tscn"):
			var scene_path := CUSTOM_MISSION_DIRECTORY.path_join(file_name)
			var packed := load(scene_path) as PackedScene
			if packed != null:
				var level_root := packed.instantiate() as Node3D
				if level_root != null:
					var title_value: Variant = level_root.get("mission_display_name")
					var description_value: Variant = level_root.get("mission_description")
					if title_value != null:
						var display_name := String(title_value).strip_edges()
						if display_name.is_empty():
							display_name = level_root.name

						var node_name := level_root.name
						var unique_node_name := node_name
						var suffix := 2
						while _custom_target_path_exists("NavigationRegion3D/" + unique_node_name, custom_targets):
							unique_node_name = "%s_Custom%d" % [node_name, suffix]
							suffix += 1

						custom_targets.append({
							"name": display_name,
							"subtitle": "PLAYER-CREATED HEIST",
							"path": "NavigationRegion3D/" + unique_node_name,
							"scene_path": scene_path,
							"description": String(description_value) if description_value != null else "",
							"custom_scene_path": scene_path,
							"custom_node_name": unique_node_name
						})
					level_root.free()

		file_name = directory.get_next()
	directory.list_dir_end()

	custom_targets.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			return String(a.get("name", "")).nocasecmp_to(String(b.get("name", ""))) < 0
	)
	TARGETS.append_array(custom_targets)


func _custom_target_path_exists(path: String, extra_targets: Array[Dictionary]) -> bool:
	for target in TARGETS:
		if String(target.get("path", "")) == path:
			return true
	for target in extra_targets:
		if String(target.get("path", "")) == path:
			return true
	return false


func _ready() -> void:
	TOOLS.clear()
	for tool_data in ToolDataScript.load_all():
		if tool_data.scene == null:
			push_warning("Tool has no item scene assigned: " + tool_data.tool_id)
			continue
		TOOLS.append({
			"id": tool_data.tool_id,
			"name": tool_data.display_name,
			"scene": tool_data.scene.resource_path
		})
	if TOOLS.is_empty():
		push_error("No tools were loaded from " + ToolDataScript.DATA_FOLDER)

	var restore_previous_setup := Global.return_to_pre_heist
	Global.return_to_pre_heist = false

	_leader = load(LEADER_RESOURCE) as CharacterData
	if _leader != null:
		_leader.apply_original_wld_data()
	if _leader == null:
		push_error("The leader could not be loaded: " + LEADER_RESOURCE)

	_crew_slots.resize(CREW_SIZE)
	_crew_slots.fill(null)
	_crew_slots[0] = _leader

	for i in range(CREW_SIZE):
		_crew_tool_slots.append(["", "", ""])

	_load_accomplices()
	_available_vehicles = VehicleData.load_all()
	if not Global.debug_mode:
		var valid_vehicles: Array[VehicleData] = []
		for vehicle_data in _available_vehicles:
			if vehicle_data.is_valid_for_getaway():
				valid_vehicles.append(vehicle_data)
		_available_vehicles = valid_vehicles
	_select_default_vehicle()
	_load_custom_missions()

	if restore_previous_setup:
		_restore_previous_setup()

	_build_interface()
	_create_plan_dialogs()
	_start_pre_heist_music()
	_create_held_tool_cursor()
	_set_inventory_context("tools", -1, true)
	PlayerInventory.inventory_changed.connect(_on_player_inventory_changed)
	_refresh_all()

func _restore_previous_setup() -> void:
	# Restart returns to this menu without discarding the exact crew slots.
	for crew_index in range(1, CREW_SIZE):
		if crew_index < Global.pre_heist_crew_slots.size():
			var restored_character := Global.pre_heist_crew_slots[crew_index] as CharacterData
			if restored_character == null:
				continue
			restored_character.apply_original_wld_data()
			if Global.debug_mode or (restored_character.playable and _has_required_original_character_data(restored_character)):
				_crew_slots[crew_index] = restored_character

	for crew_index in range(CREW_SIZE):
		if _crew_slots[crew_index] == null:
			_crew_tool_slots[crew_index] = ["", "", ""]
			continue

		var restored_tools: Array[String] = ["", "", ""]
		if crew_index < Global.pre_heist_crew_tool_slots.size():
			var saved_tools: Array = Global.pre_heist_crew_tool_slots[crew_index]
			for tool_index in range(mini(MAX_TOOLS_PER_PERSON, saved_tools.size())):
				restored_tools[tool_index] = String(saved_tools[tool_index])
		_crew_tool_slots[crew_index] = restored_tools

	for target_index in range(TARGETS.size()):
		if String(TARGETS[target_index]["path"]) == Global.mission_target_path:
			_selected_target = target_index
			break

	if not Global.selected_vehicle_data_path.is_empty():
		for vehicle_index in range(_available_vehicles.size()):
			if _available_vehicles[vehicle_index].resource_path == Global.selected_vehicle_data_path:
				_selected_vehicle_index = vehicle_index
				break

	_active_crew_index = 0
	for crew_index in range(CREW_SIZE):
		if _crew_slots[crew_index] != null:
			_active_crew_index = crew_index
			break


func _toggle_music_mute() -> void:
	Global.music_muted = not Global.music_muted
	if is_instance_valid(_pre_heist_music_player):
		_pre_heist_music_player.volume_db = -80.0 if Global.music_muted else 0.0
	_update_music_mute_button()


func _update_music_mute_button() -> void:
	if is_instance_valid(_music_mute_button):
		_music_mute_button.text = "MUSIC: OFF" if Global.music_muted else "MUSIC: ON"


func _start_pre_heist_music() -> void:
	var music_stream := load(PRE_HEIST_MUSIC_PATH) as AudioStreamOggVorbis
	if music_stream == null:
		push_error("Could not load Pre-Heist music: " + PRE_HEIST_MUSIC_PATH)
		return

	if is_instance_valid(Global.pre_heist_music_player):
		_pre_heist_music_player = Global.pre_heist_music_player
		_update_music_mute_button()
		return

	music_stream.loop = true
	var player := AudioStreamPlayer.new()
	player.name = "PreHeistMusicPlayer"
	player.stream = music_stream
	player.volume_db = -80.0 if Global.music_muted else 0.0
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	Global.add_child(player)
	Global.pre_heist_music_player = player
	_pre_heist_music_player = player
	player.play()
	_update_music_mute_button()


func _process(delta: float) -> void:
	# Alle Figuren und Fahrzeugmodelle teilen sich einen Rotationswinkel.
	# Dadurch springt die Drehung beim Seitenwechsel nicht auf Anfang zurück.
	_preview_rotation = fposmod(
		_preview_rotation - delta * 1.25,
		TAU
	)

	if is_instance_valid(_shared_inventory_bag):
		_shared_inventory_bag.call("set_preview_rotation", _preview_rotation)

	_update_shared_inventory_layout()
	_update_ui_slide_layout_size()
	_update_held_tool_cursor()

	for i in range(_rotating_preview_models.size() - 1, -1, -1):
		var model_object: Object = _rotating_preview_models[i].get_ref()
		if model_object == null or not is_instance_valid(model_object):
			_rotating_preview_models.remove_at(i)
			continue

		var model := model_object as Node3D
		if model == null:
			_rotating_preview_models.remove_at(i)
			continue

		var total_rotation := float(model.get_meta("preview_base_rotation", 0.0)) + _preview_rotation
		var base_position: Vector3 = model.get_meta(
			"preview_base_position",
			model.position
		)
		var bounds_center: Vector3 = model.get_meta(
			"preview_bounds_center",
			Vector3.ZERO
		)
		var fit_scale := float(model.get_meta("preview_fit_scale", 1.0))

		model.global_rotation = Vector3.ZERO
		model.rotation.y = total_rotation
		model.position = base_position - (
			Basis(Vector3.UP, total_rotation) * bounds_center
		) * fit_scale

	# WeakRef verhindert, dass ein bereits freigegebener AnimationPlayer vor dem
	# Gültigkeitstest gecastet wird (Fehler: Trying to cast a freed object).
	for i in range(_animated_previews.size() - 1, -1, -1):
		var preview: Dictionary = _animated_previews[i]
		var player_ref := preview.get("player_ref") as WeakRef
		if player_ref == null:
			_animated_previews.remove_at(i)
			continue

		var player_object: Object = player_ref.get_ref()
		if player_object == null or not is_instance_valid(player_object):
			_animated_previews.remove_at(i)
			continue

		var player := player_object as AnimationPlayer
		if player == null:
			_animated_previews.remove_at(i)
			continue
		
		player.advance(
			delta
			* PREVIEW_ANIMATION_SPEED
			* float(preview.get("speed", 1.0))
		)

		var end_position := MOVE_END_FRAME / ANIMATION_FPS
		if player.current_animation_position >= end_position:
			player.seek(MOVE_LOOP_START_FRAME / ANIMATION_FPS, true)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if _held_tool_id != "":
				_cancel_held_tool()
			elif _tool_inventory_slide_open:
				_close_tool_inventory_slide()
			else:
				return
			get_viewport().set_input_as_handled()
			return

	if _held_tool_id != "" and event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_cancel_held_tool()
			get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton) or not event.pressed:
		return
	if event.button_index != MOUSE_BUTTON_WHEEL_UP and event.button_index != MOUSE_BUTTON_WHEEL_DOWN:
		return
	# Modals own their scrolling. Inventory pages are handled first by bag.gd;
	# only wheel events that were not consumed reach this navigation.
	if is_instance_valid(_modal_overlay) or is_instance_valid(_selection_overlay):
		return

	if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		_open_tool_inventory_slide()
	else:
		_on_inventory_back_button_pressed()

	get_viewport().set_input_as_handled()


func _enable_hover_focus_for_scroll_area(scroll_area: Control) -> void:
	if scroll_area == null:
		return

	scroll_area.focus_mode = Control.FOCUS_ALL
	scroll_area.mouse_entered.connect(
		_on_scroll_area_mouse_entered.bind(scroll_area)
	)
	scroll_area.mouse_exited.connect(
		_on_scroll_area_mouse_exited.bind(scroll_area)
	)


func _on_scroll_area_mouse_entered(scroll_area: Control) -> void:
	if is_instance_valid(scroll_area):
		scroll_area.grab_focus()


func _on_scroll_area_mouse_exited(scroll_area: Control) -> void:
	if not is_instance_valid(scroll_area):
		return

	var focus_owner := get_viewport().gui_get_focus_owner()
	if focus_owner == null:
		return

	if focus_owner == scroll_area or scroll_area.is_ancestor_of(focus_owner):
		focus_owner.release_focus()


func _load_accomplices() -> void:
	_available_accomplices.clear()

	for data in CharacterData.load_all():
		if data == null:
			continue
		if not Global.debug_mode:
			if not data.playable or not _has_required_original_character_data(data):
				continue

		# Matt ist der feste Anführer und darf auch dann nicht als Komplize
		# auftauchen, wenn eine zweite CharacterData-Datei dasselbe Modell nutzt.
		if data.resource_path == LEADER_RESOURCE:
			continue
		if _leader != null:
			if data.display_name == _leader.display_name:
				continue
			if data.model == _leader.model:
				continue
			if data.model != null and _leader.model != null:
				if data.model.resource_path == _leader.model.resource_path:
					continue

		if data.model == null or data.skills.size() < 3:
			push_warning("Skipping burglar (model or skills missing): " + data.resource_path)
			continue

		_available_accomplices.append(data)

	_available_accomplices.sort_custom(
		func(a: CharacterData, b: CharacterData) -> bool:
			return a.display_name.naturalnocasecmp_to(b.display_name) < 0
	)


func _has_required_original_character_data(data: CharacterData) -> bool:
	return data != null and data.has_original_body_weight and data.has_original_carry_capacity


func _build_interface() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_tooltip = HoverTooltip.new()
	add_child(_tooltip)

	var background := ColorRect.new()
	background.color = BG
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var outer_frame := Panel.new()
	outer_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outer_frame.offset_left = 10
	outer_frame.offset_top = 10
	outer_frame.offset_right = -10
	outer_frame.offset_bottom = -10
	outer_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer_frame.add_theme_stylebox_override(
		"panel",
		_panel_style(Color(0, 0, 0, 0), GOLD_DARK)
	)
	add_child(outer_frame)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_bottom", 0)
	add_child(margin)

	# Only the planning content moves. The action footer remains anchored below
	# the clipped viewport so Start Heist and Cancel are always available.
	var main_layout := VBoxContainer.new()
	main_layout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_layout.add_theme_constant_override("separation", 9)
	margin.add_child(main_layout)

	_ui_slide_viewport = Control.new()
	_ui_slide_viewport.name = "SlideViewport"
	_ui_slide_viewport.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ui_slide_viewport.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_ui_slide_viewport.clip_contents = true
	main_layout.add_child(_ui_slide_viewport)
	_enable_hover_focus_for_scroll_area(_ui_slide_viewport)

	var layout := VBoxContainer.new()
	layout.name = "SlidingInterface"
	layout.set_anchors_preset(Control.PRESET_TOP_WIDE)
	layout.offset_left = 0.0
	layout.offset_top = 0.0
	layout.offset_right = 0.0
	layout.offset_bottom = 0.0
	layout.add_theme_constant_override("separation", 9)
	_ui_slide_viewport.add_child(layout)
	_ui_slide_layout = layout

	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 7)
	layout.add_child(content)

	_build_header(content)
	_build_target_and_vehicle_row(content)
	_build_crew_row(content)
	_build_assignment_grid(content)
	_build_player_inventory_row(content)
	_build_footer(main_layout)
	_update_ui_slide_layout_size()


func _build_header(parent: VBoxContainer) -> void:
	var header := HBoxContainer.new()
	parent.add_child(header)

	var title := _label("DER CLOU! 2.2", 25, GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.custom_minimum_size.x = 0
	header.add_child(title)

	var subtitle := _label("HEIST PLANNING", 15, TEXT)
	subtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	subtitle.custom_minimum_size.x = 0
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	subtitle.clip_text = true
	header.add_child(subtitle)

	_music_mute_button = _make_button(
		"MUSIC: OFF" if Global.music_muted else "MUSIC: ON",
		30,
		PANEL_ALT,
		GOLD_DARK
	)
	_music_mute_button.custom_minimum_size.x = 112
	_music_mute_button.pressed.connect(_toggle_music_mute)
	header.add_child(_music_mute_button)

	parent.add_child(_divider(2))



func _build_target_and_vehicle_row(parent: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)

	_target_button = _make_button("", 145, PANEL_ALT, GOLD_DARK)
	_target_button.custom_minimum_size.y = 145
	_target_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_target_button.pressed.connect(_open_target_grid)
	_target_button.mouse_entered.connect(_on_target_button_mouse_entered)
	_target_button.mouse_exited.connect(_on_target_button_mouse_exited)
	row.add_child(_target_button)

	_vehicle_panel = _make_panel(PANEL_ALT)
	_vehicle_panel.custom_minimum_size = Vector2(0, 145)
	_vehicle_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_vehicle_panel)

	var vehicle_layout := HBoxContainer.new()
	vehicle_layout.add_theme_constant_override("separation", 10)
	_vehicle_panel.add_child(vehicle_layout)

	_vehicle_preview_holder = Control.new()
	_vehicle_preview_holder.custom_minimum_size = Vector2(260, 125)
	_vehicle_preview_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vehicle_preview_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_vehicle_preview_holder.mouse_filter = Control.MOUSE_FILTER_PASS
	vehicle_layout.add_child(_vehicle_preview_holder)

	var vehicle_info_layout := VBoxContainer.new()
	vehicle_info_layout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vehicle_info_layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vehicle_layout.add_child(vehicle_info_layout)

	var vehicle_title := _label("GETAWAY VEHICLE", 13, GOLD)
	vehicle_info_layout.add_child(vehicle_title)

	_vehicle_info_label = _label("Loading vehicle ...", 12, TEXT)
	_vehicle_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_vehicle_info_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vehicle_info_layout.add_child(_vehicle_info_label)

	_vehicle_load_label = _label("LOAD 0 / 0 kg", 11, TEXT)
	_vehicle_load_label.clip_text = true
	vehicle_info_layout.add_child(_vehicle_load_label)

	_vehicle_load_bar = ProgressBar.new()
	_vehicle_load_bar.custom_minimum_size = Vector2(0, 10)
	_vehicle_load_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vehicle_load_bar.show_percentage = false
	var load_background := StyleBoxFlat.new()
	load_background.bg_color = PANEL
	load_background.border_color = GOLD_DARK
	load_background.set_border_width_all(1)
	var load_fill := StyleBoxFlat.new()
	load_fill.bg_color = GREEN
	_vehicle_load_bar.add_theme_stylebox_override("background", load_background)
	_vehicle_load_bar.add_theme_stylebox_override("fill", load_fill)
	vehicle_info_layout.add_child(_vehicle_load_bar)

	var choose_vehicle_button := _make_button("SELECT VEHICLE", 30, PANEL, GOLD_DARK)
	choose_vehicle_button.pressed.connect(_open_vehicle_inventory)
	vehicle_info_layout.add_child(choose_vehicle_button)


func _build_crew_row(parent: VBoxContainer) -> void:
	var heading := HBoxContainer.new()
	parent.add_child(heading)

	var title := _label("BURGLARS", 16, GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)

	var instruction := _label(
		"Select burglars directly on their 3D model. Use + to fill an empty slot.",
		11,
		MUTED
	)
	instruction.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	instruction.custom_minimum_size.x = 0
	instruction.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	instruction.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	instruction.clip_text = true
	heading.add_child(instruction)

	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size_flags_vertical = Control.SIZE_FILL
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)

	# Keep the crew section compact enough that the Assign Tools header remains
	# visible across different window aspect ratios.
	var viewport_height := get_viewport_rect().size.y
	var crew_card_height := clampf(viewport_height * 0.24, 220.0, 300.0)

	for crew_index in range(CREW_SIZE):
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(0, crew_card_height)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.mouse_filter = Control.MOUSE_FILTER_PASS
		card.add_theme_stylebox_override(
			"panel",
			_panel_style(PANEL, GOLD_DARK)
		)

		var content := VBoxContainer.new()
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content.offset_left = 7
		content.offset_top = 5
		content.offset_right = -7
		content.offset_bottom = -5
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_theme_constant_override("separation", 4)
		card.add_child(content)

		var preview_holder := Control.new()
		preview_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		preview_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
		preview_holder.mouse_filter = Control.MOUSE_FILTER_PASS
		content.add_child(preview_holder)

		if _crew_slots[crew_index] == null and crew_index > 0:
			var choose_button := _make_button("＋ SELECT BURGLAR", 42, PANEL_ALT, GOLD_DARK)
			choose_button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			choose_button.pressed.connect(_open_character_inventory.bind(crew_index))
			preview_holder.add_child(choose_button)

		var name_row := HBoxContainer.new()
		name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(name_row)

		var name_label := _label("", 15, GOLD)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.clip_text = true
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_row.add_child(name_label)

		var remove_button := _make_button("X", 27, RED, GOLD_DARK)
		remove_button.custom_minimum_size = Vector2(31, 27)
		remove_button.size_flags_horizontal = Control.SIZE_SHRINK_END
		remove_button.add_theme_font_size_override("font_size", 11)
		remove_button.mouse_filter = Control.MOUSE_FILTER_STOP
		remove_button.visible = false
		remove_button.pressed.connect(_remove_accomplice.bind(crew_index))
		name_row.add_child(remove_button)

		var stats_label := _label("", 10, MUTED)
		stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stats_label.clip_text = true
		stats_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(stats_label)

		row.add_child(card)

		_crew_card_panels.append(card)
		_crew_preview_holders.append(preview_holder)
		_crew_preview_data.append(null)
		_crew_name_labels.append(name_label)
		_crew_stats_labels.append(stats_label)
		_crew_remove_buttons.append(remove_button)


func _build_assignment_grid(parent: VBoxContainer) -> void:
	var panel := _make_panel(PANEL)
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 6)
	panel.add_child(layout)

	var heading := HBoxContainer.new()
	layout.add_child(heading)

	var title := _label("ASSIGN TOOLS", 16, GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)

	_tool_inventory_open_button = _make_button("TOOLS v", 28, PANEL_ALT, GOLD_DARK)
	_tool_inventory_open_button.custom_minimum_size.x = 120
	_tool_inventory_open_button.pressed.connect(_toggle_tool_inventory_slide)
	heading.add_child(_tool_inventory_open_button)

	var subtitle := _label("3 tools per burglar · 12 slots total", 10, MUTED)
	subtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	subtitle.custom_minimum_size.x = 0
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	subtitle.clip_text = true
	heading.add_child(subtitle)

	var columns := GridContainer.new()
	columns.columns = CREW_SIZE
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("h_separation", 10)
	columns.add_theme_constant_override("v_separation", 4)
	layout.add_child(columns)

	for crew_index in range(CREW_SIZE):
		var crew_panel := _make_panel(PANEL_ALT)
		crew_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		columns.add_child(crew_panel)

		var crew_layout := VBoxContainer.new()
		crew_layout.add_theme_constant_override("separation", 5)
		crew_panel.add_child(crew_layout)

		var crew_header := _label("", 14, GOLD)
		crew_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		crew_layout.add_child(crew_header)
		_crew_tool_headers.append(crew_header)

		var slot_row := HBoxContainer.new()
		slot_row.add_theme_constant_override("separation", 5)
		crew_layout.add_child(slot_row)

		var slots_for_crew: Array[ToolDropSlot] = []
		for tool_index in range(MAX_TOOLS_PER_PERSON):
			var slot := ToolDropSlot.new()
			slot.controller = self
			slot.crew_index = crew_index
			slot.tool_index = tool_index
			slot.custom_minimum_size = Vector2(0, 142)
			slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			slot.add_theme_stylebox_override("panel", _panel_style(PANEL, GOLD_DARK))
			slot.mouse_filter = Control.MOUSE_FILTER_STOP

			var slot_layout := VBoxContainer.new()
			slot_layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slot_layout.add_theme_constant_override("separation", 2)
			slot.add_child(slot_layout)

			var preview_holder := Control.new()
			preview_holder.custom_minimum_size = Vector2(0, 76)
			preview_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			preview_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
			preview_holder.mouse_filter = Control.MOUSE_FILTER_PASS
			preview_holder.mouse_entered.connect(_on_assigned_tool_preview_mouse_entered.bind(preview_holder))
			preview_holder.mouse_exited.connect(_on_assigned_tool_preview_mouse_exited)
			slot_layout.add_child(preview_holder)
			slot.preview_holder = preview_holder

			var caption := _label("EMPTY", 10, MUTED)
			caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slot_layout.add_child(caption)

			var remove_button := _make_button("X", 20, RED, GOLD_DARK)
			remove_button.custom_minimum_size = Vector2(25, 20)
			remove_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			remove_button.add_theme_font_size_override("font_size", 9)
			remove_button.mouse_filter = Control.MOUSE_FILTER_STOP
			remove_button.visible = false
			remove_button.pressed.connect(
				_remove_assigned_tool.bind(crew_index, tool_index)
			)
			slot_layout.add_child(remove_button)

			slot.caption = caption
			slot.remove_button = remove_button

			slot_row.add_child(slot)
			slots_for_crew.append(slot)

		_tool_drop_slots.append(slots_for_crew)

func _build_player_inventory_row(parent: VBoxContainer) -> void:
	var panel := _make_panel(Color(0.105, 0.092, 0.055, 1.0))
	_inventory_panel = panel
	_inventory_panel_parent = parent
	_inventory_panel_index = parent.get_child_count()
	panel.custom_minimum_size.y = 250
	_inventory_panel_original_minimum_size = panel.custom_minimum_size
	_inventory_panel_original_horizontal_flags = panel.size_flags_horizontal
	_inventory_panel_original_vertical_flags = panel.size_flags_vertical
	parent.add_child(panel)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 5)
	panel.add_child(layout)

	_inventory_header = _label("PLAYER INVENTORY", 15, GOLD)
	layout.add_child(_inventory_header)

	_inventory_hint = _label("", 11, MUTED)
	layout.add_child(_inventory_hint)

	_create_shared_inventory_view(layout)

func _build_footer(parent: VBoxContainer) -> void:
	parent.add_child(_divider(1))

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	parent.add_child(footer)

	_status = _label("Select your crew and assign the available tools.", 12, MUTED)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(_status)

	var load_plan_button := _make_button("LOAD PLAN", 42, PANEL_ALT, GOLD_DARK)
	load_plan_button.custom_minimum_size.x = 112
	load_plan_button.pressed.connect(_open_plan_load_dialog)
	footer.add_child(load_plan_button)

	var save_plan_button := _make_button("SAVE PLAN", 42, PANEL_ALT, GOLD_DARK)
	save_plan_button.custom_minimum_size.x = 112
	save_plan_button.pressed.connect(_open_plan_save_dialog)
	footer.add_child(save_plan_button)

	var cancel_button := _make_button("✕  CANCEL", 42, RED, GOLD_DARK)
	cancel_button.custom_minimum_size.x = 130
	cancel_button.pressed.connect(_abort_plan)
	footer.add_child(cancel_button)

	_casing_button = _make_button("CASE TARGET", 42, PANEL_ALT, GOLD_DARK)
	_casing_button.custom_minimum_size.x = 155
	_casing_button.pressed.connect(_start_mission.bind(true))
	footer.add_child(_casing_button)

	var level_editor_button := _make_button("LEVEL EDITOR", 42, PANEL_ALT, GOLD_DARK)
	level_editor_button.custom_minimum_size.x = 145
	level_editor_button.pressed.connect(_open_level_editor)
	footer.add_child(level_editor_button)

	_start_button = _make_button("✓  START HEIST", 42, GREEN, GOLD)
	_start_button.custom_minimum_size.x = 165
	_start_button.pressed.connect(_start_mission)
	footer.add_child(_start_button)


func _update_ui_slide_layout_size() -> void:
	if not is_instance_valid(_ui_slide_viewport) or not is_instance_valid(_ui_slide_layout):
		return

	var viewport_size := _ui_slide_viewport.size
	if viewport_size.x <= 1.0 or viewport_size.y <= 1.0:
		return

	var required_height := _ui_slide_layout.get_combined_minimum_size().y
	var target_height := maxf(viewport_size.y, required_height)
	if not is_equal_approx(_ui_slide_layout.size.x, viewport_size.x) or not is_equal_approx(_ui_slide_layout.size.y, target_height):
		_ui_slide_layout.size = Vector2(viewport_size.x, target_height)


func _toggle_tool_inventory_slide() -> void:
	if _tool_inventory_slide_open:
		_close_tool_inventory_slide()
	else:
		_open_tool_inventory_slide()


func _open_tool_inventory_slide() -> void:
	if _tool_inventory_slide_open:
		return

	if is_instance_valid(_selection_overlay):
		_close_selection_overlay()

	_set_inventory_context("tools", -1, true)
	_tool_inventory_slide_open = true
	if is_instance_valid(_tool_inventory_open_button):
		_tool_inventory_open_button.text = "TOOLS ^"
	_refresh_inventory_header()
	_update_ui_slide_layout_size()
	call_deferred("_animate_tool_inventory_slide", true)


func _close_tool_inventory_slide(animate: bool = true) -> void:
	if not _tool_inventory_slide_open:
		return

	_tool_inventory_slide_open = false
	if is_instance_valid(_tool_inventory_open_button):
		_tool_inventory_open_button.text = "TOOLS v"
	_refresh_inventory_header()

	if is_instance_valid(_tool_inventory_slide_tween):
		_tool_inventory_slide_tween.kill()

	if not is_instance_valid(_ui_slide_layout):
		return

	if not animate:
		_ui_slide_layout.position.y = 0.0
		return

	_tool_inventory_slide_tween = create_tween()
	_tool_inventory_slide_tween.set_trans(Tween.TRANS_SINE)
	_tool_inventory_slide_tween.set_ease(Tween.EASE_IN_OUT)
	_tool_inventory_slide_tween.tween_property(
		_ui_slide_layout,
		"position:y",
		0.0,
		0.42
	)


func _animate_tool_inventory_slide(open: bool) -> void:
	if not is_instance_valid(_ui_slide_layout) or not is_instance_valid(_ui_slide_viewport):
		return

	_update_ui_slide_layout_size()
	if is_instance_valid(_tool_inventory_slide_tween):
		_tool_inventory_slide_tween.kill()

	var target_y := 0.0
	if open and is_instance_valid(_inventory_panel):
		var panel_top := (
			_inventory_panel.global_position.y
			- _ui_slide_viewport.global_position.y
			- _ui_slide_layout.position.y
		)
		# The page navigation is already a child of the inventory panel and
		# therefore included in its measured height.
		var panel_height := _inventory_panel.size.y
		var viewport_height := _ui_slide_viewport.size.y
		var desired_top := maxf((viewport_height - panel_height) * 0.5, 18.0)
		# Keep the Tools button visible while revealing the lower inventory.
		# The footer is outside this viewport and therefore never moves.
		var button_top := (
			_tool_inventory_open_button.global_position.y
			- _ui_slide_viewport.global_position.y
			- _ui_slide_layout.position.y
		)
		var lower_limit := maxf(-550.0, 18.0 - button_top)
		target_y = maxf(minf(desired_top - panel_top, 0.0), lower_limit)

	_tool_inventory_slide_tween = create_tween()
	_tool_inventory_slide_tween.set_trans(Tween.TRANS_SINE)
	_tool_inventory_slide_tween.set_ease(Tween.EASE_IN_OUT)
	_tool_inventory_slide_tween.tween_property(
		_ui_slide_layout,
		"position:y",
		target_y,
		0.48
	)


func _on_inventory_back_button_pressed() -> void:
	if is_instance_valid(_selection_overlay):
		_close_selection_overlay()
		_set_inventory_context("tools", -1, true)
		_set_status("Select tools for your crew.")
		return

	if _inventory_context != "tools":
		_set_inventory_context("tools", -1, true)
		_set_status("Select tools for your crew.")
		return

	_close_tool_inventory_slide()


func _refresh_all() -> void:
	_refresh_target_and_vehicle()
	_refresh_crew_cards()
	_refresh_tool_slots()
	_refresh_tool_inventory()
	_refresh_start_button()



func _get_target_loot_summary(target_index: int) -> Dictionary:
	if target_index < 0 or target_index >= TARGETS.size():
		return {"goal": 0, "value": 0, "weight": 0.0, "count": 0}

	var scene_path := String(TARGETS[target_index].get("scene_path", ""))
	if scene_path.is_empty():
		return {"goal": 0, "value": 0, "weight": 0.0, "count": 0}

	if _target_loot_cache.has(scene_path):
		var cached_summary: Variant = _target_loot_cache[scene_path]
		if cached_summary is Dictionary:
			return cached_summary.duplicate(true)

	var packed := load(scene_path) as PackedScene
	if packed == null:
		push_warning("Could not load mission target for loot summary: " + scene_path)
		return {"goal": 0, "value": 0, "weight": 0.0, "count": 0}

	var target_root := packed.instantiate()
	if target_root == null:
		push_warning("Could not instantiate mission target for loot summary: " + scene_path)
		return {"goal": 0, "value": 0, "weight": 0.0, "count": 0}

	var totals := {
		"goal": int(target_root.get("min_loot")) if target_root.get("min_loot") != null else 0,
		"value": 0,
		"weight": 0.0,
		"count": 0
	}
	_collect_target_loot(target_root, totals)
	target_root.free()

	_target_loot_cache[scene_path] = totals.duplicate(true)
	return totals


func _collect_target_loot(node: Node, totals: Dictionary) -> void:
	var node_script := node.get_script() as Script
	if (
		node_script != null
		and node_script.resource_path == "res://assets/Scenes/Items/Loot/loot.gd"
		and int(node.get("object_type")) == 4
	):
		totals["value"] = int(totals.get("value", 0)) + int(node.get("value"))
		totals["weight"] = float(totals.get("weight", 0.0)) + float(node.get("weight"))
		totals["count"] = int(totals.get("count", 0)) + 1

	for child in node.get_children():
		_collect_target_loot(child, totals)


func _refresh_target_and_vehicle() -> void:
	if is_instance_valid(_target_button):
		var loot_summary := _get_target_loot_summary(_selected_target)
		var objective_text := (
			"TARGET: $%d" % int(loot_summary["goal"])
			if int(loot_summary["goal"]) > 0
			else "TARGET: collect valuables"
		)
		var available_text := "AVAILABLE: $%d / %.1f kg" % [
			int(loot_summary["value"]),
			float(loot_summary["weight"])
		]
		_target_button.text = "HEIST TARGET\n%s\n%s\n%s · %d items" % [
			TARGETS[_selected_target]["name"],
			objective_text,
			available_text,
			int(loot_summary["count"])
		]

	if not is_instance_valid(_vehicle_info_label):
		return

	if _available_vehicles.is_empty():
		_vehicle_info_label.text = "No vehicle loaded."
		if is_instance_valid(_vehicle_load_label):
			_vehicle_load_label.text = "LOAD unavailable"
		if is_instance_valid(_vehicle_load_bar):
			_vehicle_load_bar.visible = false
		_refresh_selected_vehicle_preview(null)
		_refresh_start_button()
		return

	var data: VehicleData = _available_vehicles[_selected_vehicle_index]
	if data.has_original_wld_data:
		_vehicle_info_label.text = "%s\nCargo capacity %.0f kg · WLD space %.2f\nMax speed %.2f · Accel %.2f" % [
			data.display_name,
			data.max_capacity,
			data.original_transport_space_raw,
			data.original_max_speed,
			data.original_acceleration
		]
	else:
		_vehicle_info_label.text = "%s\nCargo capacity %.0f kg · Speed %.0f" % [
			data.display_name,
			data.max_capacity,
			data.speed
		]

	_refresh_vehicle_load_display(data)
	_refresh_selected_vehicle_preview(data)
	_refresh_start_button()


func _refresh_vehicle_load_display(data: VehicleData) -> void:
	if not is_instance_valid(_vehicle_load_label) or not is_instance_valid(_vehicle_load_bar):
		return

	if data == null:
		_vehicle_load_label.text = "LOAD unavailable"
		_vehicle_load_bar.visible = false
		return

	var crew_weight := _get_selected_crew_weight()
	var tools_weight := _get_assigned_tools_weight()
	var capacity := maxf(data.max_capacity, 0.0)
	var weights_are_known := is_finite(crew_weight) and is_finite(tools_weight)

	if not weights_are_known:
		_vehicle_load_label.text = "LOAD unknown · original WLD weight missing"
		_vehicle_load_label.tooltip_text = "At least one selected character or tool has no original WLD weight."
		_vehicle_load_label.add_theme_color_override("font_color", RED)
		_vehicle_load_bar.visible = capacity > 0.0
		_vehicle_load_bar.max_value = maxf(capacity, 1.0)
		_vehicle_load_bar.value = capacity
		_vehicle_load_bar.tooltip_text = _vehicle_load_label.tooltip_text
		var unknown_fill := StyleBoxFlat.new()
		unknown_fill.bg_color = RED
		_vehicle_load_bar.add_theme_stylebox_override("fill", unknown_fill)
		return

	var total_weight := crew_weight + tools_weight
	var percentage := total_weight / capacity * 100.0 if capacity > 0.0 else 0.0
	var over_capacity := total_weight > capacity + 0.001

	_vehicle_load_label.text = "LOAD %.1f / %.1f kg (%.0f%%)" % [
		total_weight,
		capacity,
		percentage
	]
	_vehicle_load_label.tooltip_text = "Crew: %.1f kg\nTools: %.1f kg" % [
		crew_weight,
		tools_weight
	]
	_vehicle_load_label.add_theme_color_override(
		"font_color",
		RED if over_capacity else TEXT
	)

	_vehicle_load_bar.visible = capacity > 0.0
	_vehicle_load_bar.max_value = maxf(capacity, 1.0)
	_vehicle_load_bar.value = clampf(total_weight, 0.0, capacity)
	_vehicle_load_bar.tooltip_text = _vehicle_load_label.tooltip_text

	var fill_style := StyleBoxFlat.new()
	fill_style.bg_color = RED if over_capacity else GREEN
	_vehicle_load_bar.add_theme_stylebox_override("fill", fill_style)

func _refresh_selected_vehicle_preview(data: VehicleData) -> void:
	if not is_instance_valid(_vehicle_preview_holder):
		return
	if _vehicle_preview_data == data and not _vehicle_preview_holder.get_children().is_empty():
		return

	for child in _vehicle_preview_holder.get_children():
		_vehicle_preview_holder.remove_child(child)
		child.queue_free()
	_vehicle_preview_data = data

	if data == null or data.model == null:
		return

	var model_instance := data.model.instantiate()
	if model_instance == null or not model_instance is Node3D:
		if model_instance != null:
			model_instance.free()
		push_warning("Could not display vehicle model: " + data.display_name)
		return

	var model := model_instance as Node3D
	var preview_root := Node3D.new()
	preview_root.add_child(model)

	var base_rotation := deg_to_rad(25.0)
	var bounds := _get_preview_model_bounds(preview_root)
	_set_preview_visual_layers(preview_root, SELECTED_VEHICLE_PREVIEW_LAYER)
	_fit_shared_preview_model(preview_root, base_rotation, 1.3, 2.2)
	_attach_preview_interaction(
		preview_root,
		bounds,
		"selected_vehicle",
		{"kind": "vehicle", "data": data}
	)

	var container := SubViewportContainer.new()
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_STOP
	_vehicle_preview_holder.add_child(container)

	var viewport := SubViewport.new()
	viewport.size = Vector2i(512, 256)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.handle_input_locally = false
	viewport.physics_object_picking = true
	container.add_child(viewport)

	var stage := Node3D.new()
	viewport.add_child(stage)

	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.035, 0.04, 0.035, 1.0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.78, 0.74, 0.60, 1.0)
	environment.ambient_light_energy = 0.9
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	stage.add_child(world_environment)

	var camera := Camera3D.new()
	camera.cull_mask = SELECTED_VEHICLE_PREVIEW_LAYER
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	camera.size = 1.45
	camera.position = Vector3(0.0, 0.75, 5.5)
	stage.add_child(camera)
	camera.look_at_from_position(camera.position, Vector3.ZERO, Vector3.UP)

	var light := DirectionalLight3D.new()
	light.layers = SELECTED_VEHICLE_PREVIEW_LAYER
	light.light_cull_mask = SELECTED_VEHICLE_PREVIEW_LAYER
	light.rotation_degrees = Vector3(-32.0, -25.0, 0.0)
	light.light_energy = 1.8
	stage.add_child(light)

	stage.add_child(preview_root)
	_register_inventory_preview_rotation(preview_root, base_rotation)


func _refresh_assigned_tool_preview(slot: ToolDropSlot, tool_id: String) -> void:
	if slot.preview_tool_id == tool_id:
		return

	for child in slot.preview_holder.get_children():
		slot.preview_holder.remove_child(child)
		child.queue_free()
	slot.preview_tool_id = tool_id
	slot.preview_holder.set_meta("tool_id", tool_id)

	if tool_id == "":
		return

	var container := SubViewportContainer.new()
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.preview_holder.add_child(container)

	var viewport := SubViewport.new()
	viewport.size = Vector2i(320, 160)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.handle_input_locally = false
	viewport.physics_object_picking = false
	container.add_child(viewport)

	var stage := Node3D.new()
	viewport.add_child(stage)

	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.0, 0.0, 0.0, 0.0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.78, 0.74, 0.60, 1.0)
	environment.ambient_light_energy = 0.9
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	stage.add_child(world_environment)

	var camera := Camera3D.new()
	camera.cull_mask = TOOL_SLOT_PREVIEW_LAYER
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	camera.size = 1.1
	camera.position = Vector3(0.0, 0.0, 3.2)
	stage.add_child(camera)
	camera.look_at_from_position(camera.position, Vector3.ZERO, Vector3.UP)

	var light := DirectionalLight3D.new()
	light.layers = TOOL_SLOT_PREVIEW_LAYER
	light.light_cull_mask = TOOL_SLOT_PREVIEW_LAYER
	light.rotation_degrees = Vector3(-32.0, -25.0, 0.0)
	light.light_energy = 1.8
	stage.add_child(light)

	var model := _create_tool_inventory_preview(tool_id, false)
	if model == null:
		return
	_set_preview_visual_layers(model, TOOL_SLOT_PREVIEW_LAYER)
	_fit_shared_preview_model(model, 0.0, 0.82, 0.72)
	stage.add_child(model)
	_register_inventory_preview_rotation(model, 0.0)

func _refresh_crew_cards() -> void:
	for crew_index in range(CREW_SIZE):
		var data: CharacterData = _crew_slots[crew_index]
		var card: PanelContainer = _crew_card_panels[crew_index]
		var preview_holder: Control = _crew_preview_holders[crew_index]

		card.add_theme_stylebox_override(
			"panel",
			_panel_style(
				Color(0.16, 0.14, 0.075, 1.0) if crew_index == _active_crew_index else PANEL,
				GOLD if crew_index == _active_crew_index else GOLD_DARK
			)
		)

		if data != _crew_preview_data[crew_index]:
			for child in preview_holder.get_children():
				preview_holder.remove_child(child)
				child.queue_free()

			if data != null:
				_create_character_preview(
					preview_holder,
					data,
					Vector2.ZERO,
					crew_index
				)
			elif crew_index > 0:
				var choose_button := _make_button("＋ SELECT BURGLAR", 42, PANEL_ALT, GOLD_DARK)
				choose_button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				choose_button.pressed.connect(_open_character_inventory.bind(crew_index))
				preview_holder.add_child(choose_button)
			else:
				var empty_label := _label("＋", 42, MUTED)
				preview_holder.add_child(empty_label)

			_crew_preview_data[crew_index] = data

		if data != null:
			var body_weight_text := (
				"%.0f kg" % data.body_weight
				if data.has_original_body_weight
				else "unknown WLD weight"
			)
			_crew_name_labels[crew_index].text = data.display_name
			_crew_stats_labels[crew_index].text = "Tempo %.1f  ·  Traglast %.0f  ·  Gewicht %s" % [
				data.speed,
				data.max_capacity,
				body_weight_text
			]
		elif crew_index == 0:
			_crew_name_labels[crew_index].text = "Matt Tucker missing"
			_crew_stats_labels[crew_index].text = "Leader could not be loaded"
		else:
			_crew_name_labels[crew_index].text = "SELECT BURGLAR %d" % crew_index
			_crew_stats_labels[crew_index].text = "Empty crew slot"

		_crew_remove_buttons[crew_index].visible = crew_index > 0 and data != null

func _refresh_tool_slots() -> void:
	for crew_index in range(CREW_SIZE):
		var data: CharacterData = _crew_slots[crew_index]
		if data != null:
			_crew_tool_headers[crew_index].text = data.display_name
			_crew_tool_headers[crew_index].add_theme_color_override(
				"font_color",
				GOLD if crew_index == _active_crew_index else TEXT
			)
		else:
			_crew_tool_headers[crew_index].text = "KOMPLIZE %d (EMPTY)" % crew_index
			_crew_tool_headers[crew_index].add_theme_color_override("font_color", MUTED)

		for tool_index in range(MAX_TOOLS_PER_PERSON):
			var slot: ToolDropSlot = _tool_drop_slots[crew_index][tool_index]
			var tool_id := String(_crew_tool_slots[crew_index][tool_index])

			slot.caption.text = _tool_display_name(tool_id) if tool_id != "" else (
				"Select burglar" if data == null else "EMPTY"
			)
			slot.caption.add_theme_color_override(
				"font_color",
				TEXT if tool_id != "" else MUTED
			)
			slot.remove_button.visible = tool_id != ""
			slot.mouse_filter = (
				Control.MOUSE_FILTER_STOP if data != null else Control.MOUSE_FILTER_IGNORE
			)
			_refresh_assigned_tool_preview(slot, tool_id)

func _refresh_tool_inventory() -> void:
	# Im Werkzeugmodus zeigt der gemeinsame Bag nur noch nicht zugeteilte
	# Exemplare. Wird ein Werkzeug zugeteilt oder entfernt, wird dieselbe
	# Inventaransicht aktualisiert statt eine neue Leiste aufzubauen.
	if _inventory_context == "tools":
		_set_inventory_context("tools", -1, false)
	else:
		_refresh_inventory_header()

func _refresh_start_button() -> void:
	if _start_button == null:
		return

	var has_vehicle := not _available_vehicles.is_empty()
	var within_capacity := true
	if has_vehicle:
		within_capacity = _has_selected_vehicle_capacity(_get_current_vehicle_load())

	_start_button.disabled = (
		_leader == null
		or _crew_slots[0] == null
		or not has_vehicle
		or not within_capacity
	)
	if is_instance_valid(_casing_button):
		_casing_button.disabled = _start_button.disabled

func _on_crew_card_pressed(crew_index: int) -> void:
	if crew_index < 0 or crew_index >= CREW_SIZE:
		return

	if _crew_slots[crew_index] == null:
		if crew_index > 0:
			_open_character_inventory(crew_index)
		return

	_active_crew_index = crew_index
	_refresh_crew_cards()
	_refresh_tool_slots()
	_set_inventory_context("tools", -1, true)
	_set_status("Tools for %s selected. Click a tool, then click the desired crew slot." % (
		_crew_slots[crew_index].display_name
	))


func _remove_accomplice(crew_index: int) -> void:
	if crew_index <= 0 or crew_index >= CREW_SIZE:
		return

	_crew_slots[crew_index] = null
	_crew_tool_slots[crew_index] = ["", "", ""]

	if _active_crew_index == crew_index:
		_active_crew_index = 0

	_set_inventory_context("tools", -1, true)
	_refresh_all()
	_set_status("Burglar removed. Assigned tools are available again.")


func _on_target_selection_mouse_entered(entry: Dictionary) -> void:
	if is_instance_valid(_tooltip):
		_tooltip.call("show_tooltip", String(entry.get("name", "")), "Click to select this heist.")

func _open_target_grid() -> void:
	_close_modal()
	_show_selection_overlay("SELECT HEIST TARGET")

	var layout := _selection_panel.get_child(0) as VBoxContainer
	if layout == null:
		return

	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	layout.add_child(grid)

	for index in range(TARGETS.size()):
		var entry: Dictionary = TARGETS[index]
		var button := _make_button(
			"",
			360,
			PANEL_ALT,
			GOLD_DARK if index != _selected_target else GOLD
		)
		button.custom_minimum_size = Vector2(0, 360)
		button.size_flags_vertical = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_select_target.bind(index))
		button.mouse_entered.connect(_on_target_selection_mouse_entered.bind(entry))
		button.mouse_exited.connect(_on_target_button_mouse_exited)

		var card_layout := VBoxContainer.new()
		card_layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		card_layout.offset_left = 18
		card_layout.offset_top = 18
		card_layout.offset_right = -18
		card_layout.offset_bottom = -18
		card_layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_layout.add_theme_constant_override("separation", 10)
		button.add_child(card_layout)

		var name_label := _label(String(entry["name"]), 19, GOLD)
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_layout.add_child(name_label)

		var subtitle_label := _label(String(entry["subtitle"]), 12, MUTED)
		subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		subtitle_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_layout.add_child(subtitle_label)

		var card_divider := _divider(1)
		card_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_layout.add_child(card_divider)

		var description_label := _label(String(entry["description"]), 14, TEXT)
		description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		description_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
		description_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		description_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_layout.add_child(description_label)

		grid.add_child(button)

func _select_target(index: int) -> void:
	if index < 0 or index >= TARGETS.size():
		return

	_selected_target = index
	_close_selection_overlay()
	_set_inventory_context("tools", -1, true)
	_refresh_target_and_vehicle()
	_set_status("Heist target: " + TARGETS[index]["name"])


func _open_vehicle_inventory() -> void:
	if _available_vehicles.is_empty():
		_set_status("No vehicle data was loaded.")
		return

	_open_inventory_selection("SELECT GETAWAY VEHICLE", "vehicles")
	_set_status("Select a getaway vehicle.")

func _select_vehicle(data: VehicleData) -> void:
	if data == null:
		return

	var index := _available_vehicles.find(data)
	if index < 0:
		return

	_selected_vehicle_index = index
	_close_selection_overlay()
	_set_inventory_context("tools", -1, true)
	_refresh_target_and_vehicle()
	_set_status("Getaway vehicle: " + data.display_name)


func _open_character_inventory(crew_index: int) -> void:
	if crew_index <= 0 or crew_index >= CREW_SIZE:
		return

	_editing_crew_slot = crew_index
	_open_inventory_selection("SELECT BURGLAR FOR SLOT %d" % crew_index, "characters", crew_index)
	_set_status("Select a burglar for crew slot %d." % crew_index)

func _is_character_in_other_slot(data: CharacterData, ignored_slot: int) -> bool:
	for i in range(1, CREW_SIZE):
		if i == ignored_slot:
			continue
		if _crew_slots[i] == data:
			return true
	return false


func _choose_accomplice(data: CharacterData) -> void:
	if _editing_crew_slot <= 0 or _editing_crew_slot >= CREW_SIZE:
		return
	if data == null or _is_character_in_other_slot(data, _editing_crew_slot):
		return

	if not Global.debug_mode:
		var projected_load := _get_load_after_character_change(_editing_crew_slot, data)
		if not is_finite(projected_load):
			var missing_weight_message := "Cannot calculate the load: an assigned character or tool has no original WLD weight."
			_set_status(missing_weight_message)
			if is_instance_valid(_inventory_hint):
				_inventory_hint.text = missing_weight_message
			return

		if not _has_selected_vehicle_capacity(projected_load):
			var capacity_message := (
				"%s would exceed the vehicle capacity (%.1f / %.1f kg)."
				% [data.display_name, projected_load, _get_selected_vehicle_capacity()]
			)
			_set_status(capacity_message)
			if is_instance_valid(_inventory_hint):
				_inventory_hint.text = capacity_message
			return

	_crew_slots[_editing_crew_slot] = data
	_crew_tool_slots[_editing_crew_slot] = ["", "", ""]
	_active_crew_index = _editing_crew_slot
	_editing_crew_slot = -1

	_close_selection_overlay()
	_set_inventory_context("tools", -1, true)
	_refresh_all()
	_set_status("%s joined the crew." % data.display_name)

func _select_default_vehicle() -> void:
	_selected_vehicle_index = 0
	for index in range(_available_vehicles.size()):
		if _available_vehicles[index].source_path.ends_with("LKW_CL~1_new [Copy 1]_2826.glb"):
			_selected_vehicle_index = index
			return



func _create_shared_inventory_view(parent: VBoxContainer) -> void:
	# Gleiche Bag-Struktur und 3D-Objekte wie im normalen Burglar-Inventar.
	_shared_inventory_wrapper = Control.new()
	_shared_inventory_wrapper.custom_minimum_size = Vector2(0, 190)
	_shared_inventory_wrapper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shared_inventory_wrapper.clip_contents = true
	parent.add_child(_shared_inventory_wrapper)

	var bag_view := SubViewportContainer.new()
	bag_view.name = "SharedInventoryBag"
	bag_view.set_script(BagScript)
	bag_view.position = Vector2.ZERO
	bag_view.size = Vector2(2560, 512)
	bag_view.scale = Vector2.ONE
	bag_view.stretch = true
	bag_view.mouse_filter = Control.MOUSE_FILTER_STOP
	bag_view.set("light_mask", 2)
	bag_view.set("visibility_layer", 4)
	bag_view.set("items_per_page", INVENTORY_ITEMS_PER_PAGE)
	bag_view.set("grid_columns", INVENTORY_COLUMNS)
	bag_view.set("item_start_x", -1.85)
	bag_view.set("item_start_y", 1.1)
	bag_view.set("item_start_z", -2.5)
	bag_view.set("horizontal_spacing", 0.74)
	bag_view.set("vertical_spacing", 1.0)

	var viewport := SubViewport.new()
	viewport.name = "SubViewport"
	viewport.size = Vector2i(2560, 1440)
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.handle_input_locally = false
	viewport.physics_object_picking = true
	viewport.set("canvas_item_default_texture_filter", 4)
	viewport.set("canvas_cull_mask", 4293918724)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	bag_view.add_child(viewport)
	_shared_inventory_viewport = viewport

	var camera := Camera3D.new()
	camera.name = "Camera"
	camera.cull_mask = INVENTORY_PREVIEW_LAYER
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	camera.size = 2.6
	camera.position.y = 0.6

	var background := MeshInstance3D.new()
	background.name = "Background"
	background.layers = INVENTORY_PREVIEW_LAYER
	background.visible = false
	background.mesh = QuadMesh.new()
	background.transform = Transform3D(
		Basis.from_scale(Vector3(133.35136, 91.54081, 17.294746)),
		Vector3.ZERO
	)

	var background_material := StandardMaterial3D.new()
	background_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	background_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	background_material.albedo_color = Color(0.36, 0.36, 0.36, 0.18039216)
	background_material.disable_receive_shadows = true
	background.set_surface_override_material(0, background_material)
	camera.add_child(background)
	viewport.add_child(camera)

	var light := DirectionalLight3D.new()
	light.layers = INVENTORY_PREVIEW_LAYER
	light.light_cull_mask = INVENTORY_PREVIEW_LAYER
	light.light_energy = 0.25
	viewport.add_child(light)

	_shared_inventory_wrapper.add_child(bag_view)
	# BagScript._ready() setzt mouse_filter auf IGNORE. Für Area3D-Picking
	# muss der Container nach seinem _ready() wieder Ereignisse weiterleiten.
	bag_view.mouse_filter = Control.MOUSE_FILTER_STOP
	_shared_inventory_bag = bag_view

	_inventory_previous_button = _make_button("<", 32, PANEL_ALT, GOLD_DARK)
	_inventory_previous_button.custom_minimum_size = Vector2(58, 32)
	_inventory_previous_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_inventory_previous_button.pressed.connect(_previous_inventory_page)
	var navigation := HBoxContainer.new()
	_inventory_navigation = navigation
	_inventory_back_button = _make_button("BACK", 32, PANEL_ALT, GOLD_DARK)
	_inventory_back_button.custom_minimum_size = Vector2(130, 32)
	_inventory_back_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_inventory_back_button.pressed.connect(_on_inventory_back_button_pressed)
	navigation.add_child(_inventory_back_button)
	navigation.add_child(_inventory_previous_button)

	_inventory_page_label = _label("1 / 1", 11, MUTED)
	_inventory_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_inventory_page_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	navigation.add_child(_inventory_page_label)

	_inventory_next_button = _make_button(">", 32, PANEL_ALT, GOLD_DARK)
	_inventory_next_button.custom_minimum_size = Vector2(58, 32)
	_inventory_next_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	_inventory_next_button.pressed.connect(_next_inventory_page)
	navigation.add_child(_inventory_next_button)
	parent.add_child(navigation)

	bag_view.connect("page_changed", Callable(self, "_on_shared_inventory_page_changed"))

func _create_held_tool_cursor() -> void:
	_held_tool_cursor = SubViewportContainer.new()
	_held_tool_cursor.name = "HeldToolCursor"
	_held_tool_cursor.custom_minimum_size = Vector2(184, 184)
	_held_tool_cursor.size = Vector2(184, 184)
	_held_tool_cursor.stretch = true
	_held_tool_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_held_tool_cursor.z_index = 1000
	_held_tool_cursor.visible = false
	add_child(_held_tool_cursor)

	var viewport := SubViewport.new()
	viewport.size = Vector2i(256, 256)
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.handle_input_locally = false
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_held_tool_cursor.add_child(viewport)

	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.0, 0.0, 0.0, 0.0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.78, 0.74, 0.60, 1.0)
	environment.ambient_light_energy = 0.8
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	viewport.add_child(world_environment)

	var camera := Camera3D.new()
	camera.cull_mask = HELD_TOOL_PREVIEW_LAYER
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	camera.size = 1.7
	viewport.add_child(camera)
	_held_tool_camera = camera

	var light := DirectionalLight3D.new()
	light.layers = HELD_TOOL_PREVIEW_LAYER
	light.light_cull_mask = HELD_TOOL_PREVIEW_LAYER
	light.light_energy = 0.8
	light.rotation_degrees = Vector3(-35.0, -25.0, 0.0)
	viewport.add_child(light)


func _update_held_tool_cursor() -> void:
	if not is_instance_valid(_held_tool_cursor):
		return

	if _held_tool_id == "":
		_held_tool_cursor.visible = false
		return

	var cursor_size := _held_tool_cursor.size
	var mouse_position := get_viewport().get_mouse_position()
	var viewport_size := get_viewport_rect().size
	var cursor_position := mouse_position - (cursor_size * 0.5)
	cursor_position.x = clampf(cursor_position.x, 0.0, maxf(viewport_size.x - cursor_size.x, 0.0))
	cursor_position.y = clampf(cursor_position.y, 0.0, maxf(viewport_size.y - cursor_size.y, 0.0))

	_held_tool_cursor.position = cursor_position
	_held_tool_cursor.visible = true

	if is_instance_valid(_held_tool_preview_model):
		_held_tool_preview_model.rotation.y = _preview_rotation



func _show_held_tool_cursor(tool_id: String) -> void:
	if not is_instance_valid(_held_tool_cursor) or not is_instance_valid(_held_tool_camera):
		return

	if is_instance_valid(_held_tool_preview_model):
		_held_tool_preview_model.queue_free()
		_held_tool_preview_model = null

	var preview := _create_tool_inventory_preview(tool_id, false)
	if preview == null:
		_set_status("The tool preview could not be created.")
		return

	_set_preview_visual_layers(preview, HELD_TOOL_PREVIEW_LAYER)
	_fit_shared_preview_model(preview, 0.0, 1.15, 1.15)
	preview.position = Vector3(0.0, 0.0, -2.5)
	preview.rotation.y = _preview_rotation
	_held_tool_camera.add_child(preview)
	_held_tool_preview_model = preview

func _clear_held_tool_cursor() -> void:
	if is_instance_valid(_held_tool_preview_model):
		_held_tool_preview_model.queue_free()
	_held_tool_preview_model = null

	if is_instance_valid(_held_tool_cursor):
		_held_tool_cursor.visible = false


func _cancel_held_tool() -> void:
	if _held_tool_id == "":
		return

	_held_tool_id = ""
	_clear_held_tool_cursor()
	_set_inventory_context("tools", -1, false)
	_set_status("Tool returned to inventory.")


func _on_target_button_mouse_entered() -> void:
	if not is_instance_valid(_tooltip):
		return
	var target: Dictionary = TARGETS[_selected_target]
	_tooltip.call("show_tooltip", target["name"], "Heist target\\n%s\\n\\n%s" % [
		target["subtitle"],
		target["description"]
	])


func _on_target_button_mouse_exited() -> void:
	if is_instance_valid(_tooltip):
		_tooltip.call("hide_tooltip")


func _on_assigned_tool_preview_mouse_entered(preview_holder: Control) -> void:
	if not is_instance_valid(_tooltip):
		return
	var tool_id := String(preview_holder.get_meta("tool_id", ""))
	if tool_id == "":
		return
	var tool_entry := _get_tool_entry(tool_id)
	var packed := load(tool_entry.get("scene", "")) as PackedScene
	if packed == null:
		return
	var tool := packed.instantiate() as Node
	if tool == null:
		return
	_tooltip.call("show_node_tooltip", tool)
	tool.free()


func _on_assigned_tool_preview_mouse_exited() -> void:
	if is_instance_valid(_tooltip):
		_tooltip.call("hide_tooltip")


func _on_inventory_tool_pressed(entry: Dictionary) -> void:
	if _inventory_context != "tools":
		return

	var tool_id := String(entry.get("tool_id", ""))
	if _get_tool_entry(tool_id).is_empty() or not _has_available_tool(tool_id):
		_set_status("This tool is no longer available.")
		return
	if _held_tool_id != "":
		_set_status("A tool is already held. Place it first or press Escape to cancel.")
		return

	var can_fit_in_any_slot := false
	for crew_index in range(CREW_SIZE):
		if _crew_slots[crew_index] == null:
			continue
		for tool_index in range(MAX_TOOLS_PER_PERSON):
			if _get_tool_assignment_error(crew_index, tool_index, tool_id) == "":
				can_fit_in_any_slot = true
				break
		if can_fit_in_any_slot:
			break

	if not can_fit_in_any_slot:
		_set_status("No crew tool slot can accept this tool with the current vehicle load.")
		return

	_held_tool_id = tool_id
	_show_held_tool_cursor(tool_id)
	if not is_instance_valid(_held_tool_preview_model):
		_held_tool_id = ""
		_set_inventory_context("tools", -1, false)
		return

	_set_inventory_context("tools", -1, false)
	_set_status("%s picked up. Click the desired crew slot." % _tool_display_name(tool_id))

func _drop_held_tool(crew_index: int, tool_index: int) -> void:
	if _held_tool_id == "":
		return

	var tool_id := _held_tool_id
	var assignment_error := _get_tool_assignment_error(crew_index, tool_index, tool_id)
	if assignment_error != "":
		_set_status(assignment_error)
		return

	# Erst nach erfolgreicher Prüfung aus dem Mauszeiger lösen. _assign_tool()
	# aktualisiert danach den gemeinsamen Bag-Inhalt und die freien Bestände.
	_held_tool_id = ""
	_clear_held_tool_cursor()
	_assign_tool(crew_index, tool_index, tool_id)
	_set_status("%s wurde %s zugeteilt." % [
		_tool_display_name(tool_id),
		_crew_slots[crew_index].display_name
	])

func _update_shared_inventory_layout() -> void:
	if not is_instance_valid(_shared_inventory_wrapper):
		return
	if not is_instance_valid(_shared_inventory_bag):
		return

	var available_width := _shared_inventory_wrapper.size.x
	if available_width <= 1.0:
		return

	var target_scale := clampf(available_width / 2560.0, 0.35, 1.0)
	var inventory_is_in_selection := false
	if is_instance_valid(_selection_panel) and is_instance_valid(_inventory_panel):
		var selection_layout := _selection_panel.get_child(0) as VBoxContainer
		inventory_is_in_selection = (
			selection_layout != null
			and _inventory_panel.get_parent() == selection_layout
		)

	var render_height := 512.0
	if inventory_is_in_selection:
		var available_height := _shared_inventory_wrapper.size.y
		if available_height <= 1.0:
			return

		# In der Vollbildauswahl soll der 3D-Bag die gesamte freie Höhe nutzen.
		# Die Viewport-Auflösung wächst proportional mit, damit das Bild nicht
		# nur gestreckt oder an den Seiten abgeschnitten wird.
		render_height = maxf(512.0, available_height / target_scale)
		_shared_inventory_wrapper.custom_minimum_size.y = 0.0

	var render_size := Vector2(2560.0, render_height)
	var visible_size := render_size * target_scale
	var bag_position := Vector2(
		maxf((available_width - visible_size.x) * 0.5, 0.0),
		0.0
	)

	if not is_equal_approx(_shared_inventory_scale, target_scale):
		_shared_inventory_scale = target_scale
		_shared_inventory_bag.scale = Vector2.ONE * target_scale
		if not inventory_is_in_selection:
			_shared_inventory_wrapper.custom_minimum_size.y = visible_size.y
	else:
		_shared_inventory_bag.scale = Vector2.ONE * target_scale

	if _shared_inventory_bag.size != render_size:
		_shared_inventory_bag.size = render_size

	if is_instance_valid(_shared_inventory_viewport):
		var desired_viewport_size := Vector2i(2560, roundi(render_height))
		if _shared_inventory_viewport.size != desired_viewport_size:
			_shared_inventory_viewport.size = desired_viewport_size

	_shared_inventory_bag.position = bag_position

func _set_inventory_context(context: String, crew_slot: int = -1, reset_page: bool = true) -> void:
	if context != "tools" and _held_tool_id != "":
		_held_tool_id = ""
		_clear_held_tool_cursor()

	_inventory_context = context
	_inventory_context_crew_slot = crew_slot
	_editing_crew_slot = crew_slot if context == "characters" else -1
	_shared_inventory_entries.clear()

	match _inventory_context:
		"tools":
			var assigned_counts := _get_assigned_tool_counts()
			for tool_entry in TOOLS:
				var tool_id: String = tool_entry["id"]
				var owned_count := PlayerInventory.get_tool_count(tool_id)
				var held_count := 1 if _held_tool_id == tool_id else 0
				var free_count := maxi(
					owned_count - int(assigned_counts.get(tool_id, 0)) - held_count,
					0
				)

				for copy_index in range(free_count):
					_shared_inventory_entries.append({
						"kind": "tool",
						"tool_id": tool_id,
						"display_name": tool_entry["name"],
						"copy_index": copy_index
					})

		"characters":
			for character_data in _available_accomplices:
				if character_data == null or _is_character_in_other_slot(character_data, crew_slot):
					continue

				_shared_inventory_entries.append({
					"kind": "character",
					"data": character_data,
					"display_name": character_data.display_name
				})

		"vehicles":
			for vehicle_data in _available_vehicles:
				if vehicle_data == null:
					continue

				_shared_inventory_entries.append({
					"kind": "vehicle",
					"data": vehicle_data,
					"display_name": vehicle_data.display_name
				})

	if is_instance_valid(_shared_inventory_bag):
		_shared_inventory_bag.call(
			"set_preview_entries",
			_shared_inventory_entries,
			Callable(self, "_create_inventory_preview"),
			reset_page
		)
		_shared_inventory_bag.call("set_preview_rotation", _preview_rotation)
		_on_shared_inventory_page_changed(
			int(_shared_inventory_bag.call("get_page_number")),
			int(_shared_inventory_bag.call("get_page_count"))
		)

	_refresh_inventory_header()



func _create_inventory_preview(entry: Dictionary) -> Node3D:
	var kind := String(entry.get("kind", ""))

	match kind:
		"tool":
			return _create_tool_inventory_preview(String(entry.get("tool_id", "")), true, entry)

		"character":
			var character_data := entry.get("data") as CharacterData
			if character_data == null or character_data.model == null:
				return null

			var model_instance := character_data.model.instantiate()
			if model_instance == null or not model_instance is Node3D:
				if model_instance != null:
					model_instance.free()
				return null

			var model := model_instance as Node3D
			var wrapper := Node3D.new()
			wrapper.add_child(model)
			wrapper.add_to_group("Item")
			var preview_bounds := _get_preview_model_bounds(wrapper)
			_set_preview_visual_layers(wrapper)
			_fit_shared_preview_model(wrapper, deg_to_rad(90.0), 0.96, 0.74)
			_attach_preview_interaction(
				wrapper,
				preview_bounds,
				"character",
				entry
			)
			call_deferred(
				"_register_character_animation_when_ready",
				model,
				character_data.speed
			)
			return wrapper

		"vehicle":
			var vehicle_data := entry.get("data") as VehicleData
			if vehicle_data == null or vehicle_data.model == null:
				return null

			var vehicle_instance := vehicle_data.model.instantiate()
			if vehicle_instance == null or not vehicle_instance is Node3D:
				if vehicle_instance != null:
					vehicle_instance.free()
				return null

			var vehicle_model := vehicle_instance as Node3D
			var vehicle_wrapper := Node3D.new()
			vehicle_wrapper.add_child(vehicle_model)
			vehicle_wrapper.add_to_group("Item")
			var preview_bounds := _get_preview_model_bounds(vehicle_wrapper)
			_set_preview_visual_layers(vehicle_wrapper)
			_fit_shared_preview_model(vehicle_wrapper, deg_to_rad(35.0), 0.96, 0.74)
			_attach_preview_interaction(
				vehicle_wrapper,
				preview_bounds,
				"vehicle",
				entry
			)
			return vehicle_wrapper

	return null


func _create_tool_inventory_preview(
	tool_id: String,
	interactive: bool = true,
	inventory_entry: Dictionary = {}
) -> Node3D:
	var entry := _get_tool_entry(tool_id)
	if entry.is_empty():
		return null

	var packed := load(entry["scene"]) as PackedScene
	if packed == null:
		push_warning("Could not load tool preview: " + tool_id)
		return null

	var item_root := packed.instantiate() as Node3D
	if item_root == null:
		return null

	# Die originale Item-Szene und ihre Area3D-/CollisionShape-Geometrie bleiben
	# erhalten. Nur das Gameplay-Skript wird entfernt, da das Pre-Heist-Menü
	# keinen Missions-Root /root/Control besitzt.
	item_root.set_script(null)
	item_root.add_to_group("Item")
	var preview_bounds := _get_preview_model_bounds(item_root)
	_set_preview_visual_layers(item_root, INVENTORY_PREVIEW_LAYER)
	_fit_shared_preview_model(item_root, 0.0, 0.96, 0.74)

	if interactive:
		var selection_entry := inventory_entry
		if selection_entry.is_empty():
			selection_entry = {
				"kind": "tool",
				"tool_id": tool_id,
				"display_name": entry["name"]
			}
		_attach_preview_interaction(
				item_root,
				preview_bounds,
				"tool",
				selection_entry
			)

	return item_root

func _fit_shared_preview_model(
	model: Node3D,
	base_rotation: float,
	target_height: float,
	target_width: float
) -> void:
	var bounds := _get_preview_model_bounds(model)
	if bounds.size.length_squared() <= 0.000001:
		model.set_meta("inventory_base_rotation", base_rotation)
		model.set_meta("inventory_bounds_center", Vector3.ZERO)
		model.set_meta("inventory_fit_scale", 1.0)
		return

	var rotation_basis := Basis(Vector3.UP, base_rotation)
	var rotated_bounds := Transform3D(rotation_basis, Vector3.ZERO) * bounds
	var model_height := maxf(rotated_bounds.size.y, 0.05)
	var model_width := maxf(rotated_bounds.size.x, rotated_bounds.size.z)
	var fit_scale := minf(
		target_height / model_height,
		target_width / maxf(model_width, 0.05)
	)
	fit_scale = clampf(fit_scale, 0.001, 100.0)

	model.scale = Vector3.ONE * fit_scale
	model.set_meta("inventory_base_rotation", base_rotation)
	model.set_meta("inventory_bounds_center", bounds.get_center())
	model.set_meta("inventory_fit_scale", fit_scale)


func _set_preview_visual_layers(
	node: Node,
	visual_layer: int = INVENTORY_PREVIEW_LAYER
) -> void:
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers = visual_layer

	for child in node.get_children():
		_set_preview_visual_layers(child, visual_layer)



func _get_preview_mesh_instances(node: Node) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	for child in node.get_children():
		if child is MeshInstance3D:
			result.append(child as MeshInstance3D)
		result.append_array(_get_preview_mesh_instances(child))
	return result


func _find_preview_area(node: Node) -> Area3D:
	for child in node.get_children():
		if child is Area3D:
			return child as Area3D
		var nested := _find_preview_area(child)
		if nested != null:
			return nested
	return null


func _attach_preview_interaction(
	preview: Node3D,
	bounds: AABB,
	preview_kind: String,
	entry: Dictionary = {}
) -> void:
	if preview == null:
		return

	preview.add_to_group("Item")
	preview.set_meta("preview_kind", preview_kind)
	preview.set_meta("preview_entry", entry)
	preview.set_meta("preview_base_scale", preview.scale)
	_cache_preview_hover_materials(preview)

	var area := _find_preview_area(preview)
	if area == null:
		area = Area3D.new()
		area.name = "PreviewPickArea"
		preview.add_child(area)

	var has_collision_shape := false
	for child in area.get_children():
		if child is CollisionShape3D or child is CollisionPolygon3D:
			has_collision_shape = true
			break

	# Importierte Figuren-/Fahrzeugmodelle haben normalerweise keine Area3D.
	# Falls ein vorhandenes Item zwar eine Area, aber keine Form besitzt,
	# ergänzen wir nur die fehlende Form an dieser Area.
	if not has_collision_shape:
		var safe_size := bounds.size
		if safe_size.length_squared() <= 0.000001:
			safe_size = Vector3(0.5, 0.8, 0.5)
		safe_size.x = maxf(safe_size.x * 1.12, 0.12)
		safe_size.y = maxf(safe_size.y * 1.12, 0.18)
		safe_size.z = maxf(safe_size.z * 1.12, 0.12)

		var collision_shape := CollisionShape3D.new()
		var box_shape := BoxShape3D.new()
		box_shape.size = safe_size
		collision_shape.shape = box_shape
		collision_shape.position = area.transform.affine_inverse() * bounds.get_center()
		area.add_child(collision_shape)

	# Nur diese Area3D darf die Maus abfangen. Eventuelle weitere Bodies oder
	# Areas in importierten Modellen bleiben reine visuelle Bestandteile.
	for collision_object in _get_preview_collision_objects(preview):
		if collision_object != area:
			collision_object.input_ray_pickable = false

	area.input_ray_pickable = true
	area.monitoring = true
	area.monitorable = true
	area.collision_layer = 1
	area.collision_mask = 1
	area.mouse_entered.connect(_on_inventory_preview_mouse_entered.bind(preview))
	area.mouse_exited.connect(_on_inventory_preview_mouse_exited.bind(preview))
	area.input_event.connect(_on_inventory_preview_input_event.bind(preview))


func _get_preview_collision_objects(node: Node) -> Array[CollisionObject3D]:
	var result: Array[CollisionObject3D] = []
	for child in node.get_children():
		if child is CollisionObject3D:
			result.append(child as CollisionObject3D)
		result.append_array(_get_preview_collision_objects(child))
	return result


func _cache_preview_hover_materials(preview: Node3D) -> void:
	var mesh_entries: Array[Dictionary] = []
	for mesh_instance in _get_preview_mesh_instances(preview):
		var surface_entries: Array[Dictionary] = []
		if mesh_instance.mesh != null:
			for surface_index in range(mesh_instance.mesh.get_surface_count()):
				var source_material := mesh_instance.get_active_material(surface_index)
				if source_material is BaseMaterial3D:
					var preview_material := (source_material as BaseMaterial3D).duplicate() as BaseMaterial3D
					mesh_instance.set_surface_override_material(surface_index, preview_material)
					surface_entries.append({
						"material": preview_material,
						"color": preview_material.albedo_color
					})
				else:
					surface_entries.append({})
		mesh_entries.append({
			"mesh": mesh_instance,
			"surfaces": surface_entries
		})
	preview.set_meta("preview_hover_materials", mesh_entries)


func _on_inventory_preview_mouse_entered(preview: Node3D) -> void:
	if not is_instance_valid(preview):
		return

	if is_instance_valid(_hovered_inventory_preview) and _hovered_inventory_preview != preview:
		_on_inventory_preview_mouse_exited(_hovered_inventory_preview)

	_hovered_inventory_preview = preview
	_show_pre_heist_tooltip_for_entry(preview.get_meta("preview_entry", {}))
	var base_scale: Vector3 = preview.get_meta("preview_base_scale", preview.scale)
	preview.scale = base_scale * 1.2

	for mesh_entry in preview.get_meta("preview_hover_materials", []):
		for surface_entry in mesh_entry.get("surfaces", []):
			if not surface_entry.has("material") or not surface_entry.has("color"):
				continue
			var material := surface_entry["material"] as BaseMaterial3D
			if material == null:
				continue
			var base_color: Color = surface_entry["color"]
			material.albedo_color = Color.from_hsv(
				base_color.h,
				base_color.s,
				minf(base_color.v + 0.5, 2.0),
				base_color.a
			)


func _on_inventory_preview_mouse_exited(preview: Node3D) -> void:
	if not is_instance_valid(preview):
		return
	if is_instance_valid(_tooltip):
		_tooltip.call("hide_tooltip")

	for mesh_entry in preview.get_meta("preview_hover_materials", []):
		for surface_entry in mesh_entry.get("surfaces", []):
			if not surface_entry.has("material") or not surface_entry.has("color"):
				continue
			var material := surface_entry["material"] as BaseMaterial3D
			if material != null:
				material.albedo_color = surface_entry["color"]

	preview.scale = preview.get_meta("preview_base_scale", preview.scale)
	if _hovered_inventory_preview == preview:
		_hovered_inventory_preview = null


func _on_inventory_preview_input_event(
	_camera: Camera3D,
	event: InputEvent,
	_event_position: Vector3,
	_normal: Vector3,
	_shape_index: int,
	preview: Node3D
) -> void:
	if not (event is InputEventMouseButton):
		return
	if not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if not is_instance_valid(preview):
		return

	match String(preview.get_meta("preview_kind", "")):
		"tool":
			_on_inventory_tool_pressed(preview.get_meta("preview_entry", {}))
		"character":
			var entry: Dictionary = preview.get_meta("preview_entry", {})
			_choose_accomplice(entry.get("data") as CharacterData)
		"vehicle":
			var entry: Dictionary = preview.get_meta("preview_entry", {})
			_select_vehicle(entry.get("data") as VehicleData)
		"crew_card":
			_on_crew_card_pressed(int(preview.get_meta("crew_index", -1)))
		"selected_vehicle":
			_open_vehicle_inventory()

	get_viewport().set_input_as_handled()


func _register_inventory_preview_rotation(model: Node3D, base_rotation: float) -> void:
	# _fit_shared_preview_model speichert den Mittelpunkt in den Koordinaten
	# vor der Skalierung. Den hier erneut aus dem bereits skalierten Modell zu
	# berechnen und nochmals mit fit_scale zu multiplizieren, verschiebt es beim
	# Drehen sichtbar von seiner Mitte weg.
	var bounds_center: Vector3 = model.get_meta(
		"inventory_bounds_center",
		_get_preview_model_bounds(model).get_center()
	)
	var fit_scale := float(model.get_meta("inventory_fit_scale", 1.0))
	model.set_meta("preview_base_position", model.position)
	model.set_meta("preview_bounds_center", bounds_center)
	model.set_meta("preview_fit_scale", fit_scale)
	_register_preview_model(model, base_rotation)



func _on_shared_inventory_page_changed(current_page: int, page_count: int) -> void:
	if is_instance_valid(_inventory_page_label):
		_inventory_page_label.text = "%d / %d" % [current_page, page_count]
	if is_instance_valid(_inventory_previous_button):
		_inventory_previous_button.disabled = current_page <= 1
	if is_instance_valid(_inventory_next_button):
		_inventory_next_button.disabled = page_count == 0 or current_page >= page_count

func _return_to_tool_inventory() -> void:
	_on_inventory_back_button_pressed()


func _previous_inventory_page() -> void:
	if is_instance_valid(_shared_inventory_bag):
		_shared_inventory_bag.call("previous_page")


func _next_inventory_page() -> void:
	if is_instance_valid(_shared_inventory_bag):
		_shared_inventory_bag.call("next_page")


func _refresh_inventory_header() -> void:
	if not is_instance_valid(_inventory_header):
		return

	if is_instance_valid(_inventory_back_button):
		_inventory_back_button.visible = _inventory_context != "tools" or _tool_inventory_slide_open
		_inventory_back_button.text = "BACK"

	match _inventory_context:
		"tools":
			var active_person: CharacterData = _crew_slots[_active_crew_index]
			var active_name := active_person.display_name if active_person != null else "no burglar selected"
			var owned_total := 0
			var free_total := 0
			var assigned_counts := _get_assigned_tool_counts()

			for entry in TOOLS:
				var tool_id: String = entry["id"]
				var owned_count := PlayerInventory.get_tool_count(tool_id)
				var held_count := 1 if _held_tool_id == tool_id else 0
				owned_total += owned_count
				free_total += maxi(
					owned_count - int(assigned_counts.get(tool_id, 0)) - held_count,
					0
				)

			_inventory_header.text = "PLAYER INVENTORY · TOOLS · %s · %d FREE / %d" % [
				active_name.to_upper(),
				free_total,
				owned_total
			]
			_inventory_hint.text = "Click a tool to pick it up. Click a crew slot to assign it. Escape or right-click cancels."

		"characters":
			_inventory_header.text = "PLAYER INVENTORY · BURGLARS FOR SLOT %d" % _inventory_context_crew_slot
			_inventory_hint.text = "Click a burglar. Burglars already assigned are not shown."

		"vehicles":
			_inventory_header.text = "PLAYER INVENTORY · GETAWAY VEHICLES"
			_inventory_hint.text = "Click a vehicle to select it as your getaway vehicle."


func _register_preview_model(model: Node3D, base_rotation: float) -> void:
	model.set_meta("preview_base_rotation", base_rotation)
	if not model.has_meta("preview_base_position"):
		model.set_meta("preview_base_position", model.position)
	if not model.has_meta("preview_bounds_center"):
		model.set_meta("preview_bounds_center", Vector3.ZERO)
	if not model.has_meta("preview_fit_scale"):
		model.set_meta("preview_fit_scale", 1.0)

	var total_rotation := base_rotation + _preview_rotation
	var base_position: Vector3 = model.get_meta("preview_base_position")
	var bounds_center: Vector3 = model.get_meta("preview_bounds_center")
	var fit_scale := float(model.get_meta("preview_fit_scale"))
	model.rotation.y = total_rotation
	model.position = base_position - (
		Basis(Vector3.UP, total_rotation) * bounds_center
	) * fit_scale
	_rotating_preview_models.append(weakref(model))


func _register_character_animation_when_ready(
	model: Node3D,
	character_speed: float
) -> void:
	if is_instance_valid(model) and model.is_inside_tree():
		_register_character_animation(model, character_speed)


func _register_character_animation(
	model: Node3D,
	character_speed: float
) -> void:
	if not is_instance_valid(model) or not model.is_inside_tree():
		return

	var animation_player := _find_character_animation_player(model)
	if animation_player == null or not animation_player.has_animation("Take 001"):
		return

	animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	animation_player.play("Take 001")
	animation_player.seek(MOVE_START_FRAME / ANIMATION_FPS, true)

	_animated_previews.append({
		"player_ref": weakref(animation_player),
		"speed": character_speed
	})

func _get_preview_model_bounds(model: Node3D) -> AABB:
	var state := {
		"found": false,
		"bounds": AABB()
	}
	_collect_preview_bounds(model, Transform3D.IDENTITY, state)
	return state["bounds"] if bool(state["found"]) else AABB()


func _collect_preview_bounds(
	node: Node,
	parent_transform: Transform3D,
	state: Dictionary
) -> void:
	var current_transform := parent_transform
	if node is Node3D:
		current_transform = parent_transform * (node as Node3D).transform

	var mesh_name := String(node.name).to_lower()
	if node is MeshInstance3D and not mesh_name.begins_with("plane"):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh != null:
			var mesh_bounds := current_transform * mesh_instance.mesh.get_aabb()
			if not bool(state["found"]):
				state["bounds"] = mesh_bounds
				state["found"] = true
			else:
				var current_bounds: AABB = state["bounds"]
				state["bounds"] = current_bounds.merge(mesh_bounds)

	for child in node.get_children():
		_collect_preview_bounds(child, current_transform, state)


func _create_character_preview(
	parent: Control,
	data: CharacterData,
	preview_size: Vector2,
	crew_index: int
) -> void:
	if data == null or data.model == null:
		return

	var container := SubViewportContainer.new()
	container.custom_minimum_size = preview_size
	container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_STOP
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(container)

	var viewport := SubViewport.new()
	viewport.size = Vector2i(1024, 512)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.handle_input_locally = false
	viewport.physics_object_picking = true
	container.add_child(viewport)

	var stage := Node3D.new()
	viewport.add_child(stage)

	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.025, 0.035, 0.03, 1.0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.78, 0.74, 0.60, 1.0)
	environment.ambient_light_energy = 0.9

	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	stage.add_child(world_environment)

	var preview_layer := CREW_PREVIEW_LAYER_BASE << crew_index

	var camera := Camera3D.new()
	camera.cull_mask = preview_layer
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	camera.size = 1.8
	camera.position = Vector3(0.0, 0.0, 5.2)
	stage.add_child(camera)
	camera.look_at_from_position(camera.position, Vector3.ZERO, Vector3.UP)

	var light := DirectionalLight3D.new()
	light.layers = preview_layer
	light.light_cull_mask = preview_layer
	light.rotation_degrees = Vector3(-32.0, -25.0, 0.0)
	light.light_energy = 2.0
	stage.add_child(light)

	var model_instance := data.model.instantiate()
	if model_instance == null or not model_instance is Node3D:
		if model_instance != null:
			model_instance.free()
		push_warning("Could not display burglar model: " + data.display_name)
		return

	var model := model_instance as Node3D
	var preview_root := Node3D.new()
	stage.add_child(preview_root)
	preview_root.add_child(model)

	var base_rotation := deg_to_rad(90.0)
	var bounds := _get_preview_model_bounds(preview_root)

	if bounds.size.length_squared() > 0.000001:
		var rotation_basis := Basis(Vector3.UP, base_rotation)
		var rotated_bounds := Transform3D(rotation_basis, Vector3.ZERO) * bounds
		var model_height := maxf(rotated_bounds.size.y, 0.05)
		var model_width := maxf(rotated_bounds.size.x, rotated_bounds.size.z)
		var fit_scale := minf(
			1.7 / model_height,
			1.15 / maxf(model_width, 0.05)
		)
		fit_scale = clampf(fit_scale, 0.001, 100.0)
		preview_root.scale = Vector3.ONE * fit_scale
		preview_root.set_meta("preview_base_position", Vector3.ZERO)
		preview_root.set_meta("preview_bounds_center", bounds.get_center())
		preview_root.set_meta("preview_fit_scale", fit_scale)
		preview_root.position = -(rotation_basis * bounds.get_center()) * fit_scale

	preview_root.set_meta("crew_index", crew_index)
	_set_preview_visual_layers(preview_root, preview_layer)
	_attach_preview_interaction(
		preview_root,
		bounds,
		"crew_card",
		{"kind": "character", "data": data, "crew_index": crew_index}
	)
	_register_preview_model(preview_root, base_rotation)
	_register_character_animation(model, data.speed)

func _find_character_animation_player(model: Node3D) -> AnimationPlayer:
	if model.get_child_count() > 1 and model.get_child(1) is AnimationPlayer:
		return model.get_child(1) as AnimationPlayer

	return model.find_child("AnimationPlayer", true, false) as AnimationPlayer




func _get_tool_entry(tool_id: String) -> Dictionary:
	for entry in TOOLS:
		if entry["id"] == tool_id:
			return entry
	return {}


func _tool_display_name(tool_id: String) -> String:
	var entry := _get_tool_entry(tool_id)
	return String(entry.get("name", ""))


func _get_character_skills(data: CharacterData) -> Array[int]:
	var result: Array[int] = [0, 0, 0]
	if data == null:
		return result

	for i in range(mini(data.skills.size(), 3)):
		result[i] = data.skills[i]
	return result


func _get_assigned_tool_counts(
	exclude_crew_index: int = -1,
	exclude_tool_index: int = -1
) -> Dictionary:
	var counts: Dictionary = {}

	for crew_index in range(CREW_SIZE):
		for tool_index in range(MAX_TOOLS_PER_PERSON):
			if crew_index == exclude_crew_index and tool_index == exclude_tool_index:
				continue

			var tool_id := String(_crew_tool_slots[crew_index][tool_index])
			if tool_id == "":
				continue

			counts[tool_id] = int(counts.get(tool_id, 0)) + 1

	return counts


func _get_available_tool_count(
	tool_id: String,
	exclude_crew_index: int = -1,
	exclude_tool_index: int = -1
) -> int:
	var owned_count := PlayerInventory.get_tool_count(tool_id)
	var assigned_counts := _get_assigned_tool_counts(
		exclude_crew_index,
		exclude_tool_index
	)

	return maxi(owned_count - int(assigned_counts.get(tool_id, 0)), 0)



func _has_available_tool(tool_id: String) -> bool:
	return _get_available_tool_count(tool_id) > 0


func _get_tool_weight(tool_id: String) -> float:
	if _tool_weight_cache.has(tool_id):
		return float(_tool_weight_cache[tool_id])

	var entry := _get_tool_entry(tool_id)
	if entry.is_empty():
		return INF

	var packed := load(String(entry.get("scene", ""))) as PackedScene
	if packed == null:
		push_warning("Could not load tool scene to read its original WLD weight: " + tool_id)
		_tool_weight_cache[tool_id] = INF
		return INF

	var instance := packed.instantiate() as Node
	if instance == null:
		push_warning("Could not instantiate tool scene to read its original WLD weight: " + tool_id)
		_tool_weight_cache[tool_id] = INF
		return INF

	if not instance.has_method("apply_tool_data"):
		instance.free()
		push_warning("Tool has no ToolData loader: " + tool_id)
		_tool_weight_cache[tool_id] = INF
		return INF

	instance.call("apply_tool_data")
	var has_original: Variant = instance.get("has_original_wld_data")
	var weight_value: Variant = instance.get("weight")
	instance.free()

	if has_original == null or not bool(has_original) or weight_value == null:
		push_warning("No original WLD weight found for tool: " + tool_id)
		_tool_weight_cache[tool_id] = INF
		return INF

	var weight := maxf(float(weight_value), 0.0)
	_tool_weight_cache[tool_id] = weight
	return weight

func _get_selected_crew_weight(exclude_crew_index: int = -1) -> float:
	var total := 0.0
	for crew_index in range(CREW_SIZE):
		if crew_index == exclude_crew_index:
			continue

		var data: CharacterData = _crew_slots[crew_index]
		if data == null:
			continue
		if not data.has_original_body_weight:
			return INF

		total += maxf(data.body_weight, 0.0)
	return total

func _get_assigned_tools_weight(
	exclude_crew_index: int = -1,
	exclude_tool_index: int = -1
) -> float:
	var total := 0.0
	for crew_index in range(CREW_SIZE):
		for tool_index in range(MAX_TOOLS_PER_PERSON):
			if crew_index == exclude_crew_index and (
				exclude_tool_index == -1 or tool_index == exclude_tool_index
			):
				continue

			var tool_id := String(_crew_tool_slots[crew_index][tool_index])
			if tool_id != "":
				total += _get_tool_weight(tool_id)
	return total


func _get_current_vehicle_load() -> float:
	return _get_selected_crew_weight() + _get_assigned_tools_weight()


func _get_load_after_character_change(
	crew_index: int,
	new_character: CharacterData
) -> float:
	if new_character == null or not new_character.has_original_body_weight:
		return INF

	var remaining_crew_weight := _get_selected_crew_weight(crew_index)
	var remaining_tools_weight := _get_assigned_tools_weight(crew_index)
	if not is_finite(remaining_crew_weight) or not is_finite(remaining_tools_weight):
		return INF

	# Selecting another burglar clears all tools in this crew slot.
	return (
		remaining_crew_weight
		+ remaining_tools_weight
		+ maxf(new_character.body_weight, 0.0)
	)

func _get_load_after_tool_change(
	crew_index: int,
	tool_index: int,
	new_tool_id: String
) -> float:
	var projected_load := _get_current_vehicle_load()
	if not is_finite(projected_load):
		return INF

	var current_tool_id := String(_crew_tool_slots[crew_index][tool_index])
	if current_tool_id != "":
		var current_tool_weight := _get_tool_weight(current_tool_id)
		if not is_finite(current_tool_weight):
			return INF
		projected_load -= current_tool_weight

	var new_tool_weight := _get_tool_weight(new_tool_id)
	if not is_finite(new_tool_weight):
		return INF

	return projected_load + new_tool_weight

func _get_selected_vehicle_capacity() -> float:
	if _available_vehicles.is_empty():
		return 0.0
	var index := clampi(_selected_vehicle_index, 0, _available_vehicles.size() - 1)
	return maxf(_available_vehicles[index].max_capacity, 0.0)


func _has_selected_vehicle_capacity(projected_load: float) -> bool:
	if _available_vehicles.is_empty() or not is_finite(projected_load):
		return false
	return projected_load <= _get_selected_vehicle_capacity() + 0.001

func _get_tool_assignment_error(
	crew_index: int,
	tool_index: int,
	tool_id: String
) -> String:
	if crew_index < 0 or crew_index >= CREW_SIZE:
		return "This tool slot cannot accept the tool."
	if tool_index < 0 or tool_index >= MAX_TOOLS_PER_PERSON:
		return "This tool slot cannot accept the tool."
	if _crew_slots[crew_index] == null:
		return "No burglar is assigned to this slot."
	if _get_tool_entry(tool_id).is_empty():
		return "This tool is not available."

	if _get_available_tool_count(
		tool_id,
		crew_index,
		tool_index
	) <= 0:
		return "This tool is fully assigned or is not in the player inventory."

	var projected_load := _get_load_after_tool_change(crew_index, tool_index, tool_id)
	if not _has_selected_vehicle_capacity(projected_load):
		return "Not enough vehicle capacity (%.1f / %.1f kg)." % [
			projected_load,
			_get_selected_vehicle_capacity()
		]

	return ""


func _can_assign_tool(
	crew_index: int,
	tool_index: int,
	tool_id: String
) -> bool:
	return _get_tool_assignment_error(crew_index, tool_index, tool_id) == ""

func _assign_tool(crew_index: int, tool_index: int, tool_id: String) -> void:
	var assignment_error := _get_tool_assignment_error(crew_index, tool_index, tool_id)
	if assignment_error != "":
		_set_status(assignment_error)
		return

	_crew_tool_slots[crew_index][tool_index] = tool_id
	_refresh_tool_slots()
	_refresh_tool_inventory()
	_refresh_target_and_vehicle()

func _remove_assigned_tool(crew_index: int, tool_index: int) -> void:
	if crew_index < 0 or crew_index >= CREW_SIZE:
		return
	if tool_index < 0 or tool_index >= MAX_TOOLS_PER_PERSON:
		return

	_crew_tool_slots[crew_index][tool_index] = ""
	_refresh_tool_slots()
	_refresh_tool_inventory()
	_refresh_target_and_vehicle()

func _on_player_inventory_changed() -> void:
	# Wenn ein anderes System den Bestand reduziert, bleiben nie mehr
	# Werkzeuge zugeteilt, als tatsächlich vorhanden sind.
	for entry in TOOLS:
		var tool_id: String = entry["id"]
		var allowed_count := PlayerInventory.get_tool_count(tool_id)
		var assigned_count := 0

		for crew_index in range(CREW_SIZE):
			for tool_index in range(MAX_TOOLS_PER_PERSON):
				if _crew_tool_slots[crew_index][tool_index] == tool_id:
					assigned_count += 1

		while assigned_count > allowed_count:
			var removed := false
			for crew_index in range(CREW_SIZE - 1, -1, -1):
				for tool_index in range(MAX_TOOLS_PER_PERSON - 1, -1, -1):
					if _crew_tool_slots[crew_index][tool_index] == tool_id:
						_crew_tool_slots[crew_index][tool_index] = ""
						assigned_count -= 1
						removed = true
						break
				if removed:
					break

			if not removed:
				break

	if _held_tool_id != "" and _get_available_tool_count(_held_tool_id) <= 0:
		_cancel_held_tool()

	_refresh_tool_slots()
	_refresh_tool_inventory()


func _show_selection_overlay(title_text: String) -> void:
	_close_selection_overlay()

	_selection_overlay = ColorRect.new()
	_selection_overlay.color = Color(0.0, 0.0, 0.0, 0.92)
	_selection_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_selection_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_selection_overlay.z_index = 500
	add_child(_selection_overlay)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_bottom", 20)
	_selection_overlay.add_child(margin)

	_selection_panel = _make_panel(PANEL)
	_selection_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_selection_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(_selection_panel)

	var layout := VBoxContainer.new()
	layout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_theme_constant_override("separation", 8)
	_selection_panel.add_child(layout)

	var header := HBoxContainer.new()
	layout.add_child(header)

	var title := _label(title_text, 20, GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var close_button := _make_button("BACK", 38, RED, GOLD_DARK)
	close_button.custom_minimum_size.x = 130
	close_button.pressed.connect(_on_inventory_back_button_pressed)
	header.add_child(close_button)

	layout.add_child(_divider(2))


func _move_inventory_panel_to_selection() -> void:
	if not is_instance_valid(_inventory_panel) or not is_instance_valid(_selection_panel):
		return

	var layout := _selection_panel.get_child(0) as VBoxContainer
	if layout == null:
		return

	if _inventory_panel.get_parent() != layout:
		_inventory_panel_parent = _inventory_panel.get_parent()
		_inventory_panel_index = _inventory_panel.get_index()
		_inventory_panel.get_parent().remove_child(_inventory_panel)
		layout.add_child(_inventory_panel)

	if is_instance_valid(_inventory_navigation) and _inventory_navigation.get_parent() != layout:
		_inventory_navigation_parent = _inventory_navigation.get_parent()
		_inventory_navigation_index = _inventory_navigation.get_index()
		_inventory_navigation.get_parent().remove_child(_inventory_navigation)
		layout.add_child(_inventory_navigation)

	_inventory_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inventory_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_inventory_panel.custom_minimum_size.y = 0

	if is_instance_valid(_shared_inventory_wrapper):
		_shared_inventory_wrapper_saved_minimum_size = _shared_inventory_wrapper.custom_minimum_size
		_shared_inventory_wrapper_saved_vertical_flags = _shared_inventory_wrapper.size_flags_vertical
		_shared_inventory_wrapper.custom_minimum_size.y = 0.0
		_shared_inventory_wrapper.size_flags_vertical = Control.SIZE_EXPAND_FILL


func _close_selection_overlay() -> void:
	if not is_instance_valid(_selection_overlay):
		return

	var layout: VBoxContainer = null
	if is_instance_valid(_selection_panel):
		layout = _selection_panel.get_child(0) as VBoxContainer

	var inventory_panel_was_moved := false
	if is_instance_valid(_inventory_panel) and _inventory_panel.get_parent() == layout:
		inventory_panel_was_moved = true
		layout.remove_child(_inventory_panel)
		if is_instance_valid(_inventory_panel_parent):
			_inventory_panel_parent.add_child(_inventory_panel)
			if _inventory_panel_index >= 0 and _inventory_panel_index < _inventory_panel_parent.get_child_count():
				_inventory_panel_parent.move_child(_inventory_panel, _inventory_panel_index)
			_inventory_panel.custom_minimum_size = _inventory_panel_original_minimum_size
			_inventory_panel.size_flags_horizontal = _inventory_panel_original_horizontal_flags
			_inventory_panel.size_flags_vertical = _inventory_panel_original_vertical_flags

	if is_instance_valid(_inventory_navigation) and _inventory_navigation.get_parent() == layout:
		layout.remove_child(_inventory_navigation)
		if is_instance_valid(_inventory_navigation_parent):
			_inventory_navigation_parent.add_child(_inventory_navigation)
			if _inventory_navigation_index >= 0 and _inventory_navigation_index < _inventory_navigation_parent.get_child_count():
				_inventory_navigation_parent.move_child(_inventory_navigation, _inventory_navigation_index)

	if inventory_panel_was_moved and is_instance_valid(_shared_inventory_wrapper):
		_shared_inventory_wrapper.custom_minimum_size = _shared_inventory_wrapper_saved_minimum_size
		_shared_inventory_wrapper.size_flags_vertical = _shared_inventory_wrapper_saved_vertical_flags

	_selection_overlay.queue_free()
	_selection_overlay = null
	_selection_panel = null
	_refresh_inventory_header()


func _open_inventory_selection(title_text: String, context: String, crew_slot: int = -1) -> void:
	_close_tool_inventory_slide(false)
	_close_modal()
	_show_selection_overlay(title_text)
	_move_inventory_panel_to_selection()
	_set_inventory_context(context, crew_slot, true)


func _show_pre_heist_tooltip_for_entry(entry: Dictionary) -> void:
	if not is_instance_valid(_tooltip):
		return

	var kind := String(entry.get("kind", ""))
	match kind:
		"tool":
			var tool_id := String(entry.get("tool_id", ""))
			var tool_entry := _get_tool_entry(tool_id)
			var packed := load(tool_entry.get("scene", "")) as PackedScene
			if packed == null:
				return
			var tool := packed.instantiate() as Node
			if tool == null:
				return
			# This preview instance is not added to the SceneTree, so _ready() will not run.
			# Load its ToolData explicitly before reading its properties in the tooltip.
			if tool.has_method("apply_tool_data"):
				tool.call("apply_tool_data")
			else:
				push_warning("Tool has no ToolData loader: " + tool_id)
			_tooltip.call("show_node_tooltip", tool)
			tool.free()
		"character":
			var data := entry.get("data") as CharacterData
			if data != null:
				_tooltip.call("show_tooltip", data.display_name, _character_tooltip_text(data))
		"vehicle":
			var data := entry.get("data") as VehicleData
			if data != null:
				_tooltip.call("show_tooltip", data.display_name, _vehicle_tooltip_text(data))


func _character_tooltip_text(data: CharacterData) -> String:
	return data.get_info_text()

func _vehicle_tooltip_text(data: VehicleData) -> String:
	if data.has_original_wld_data:
		return "Getaway vehicle\nOriginal transport capacity: %s\nMaximum speed: %s\nAcceleration: %s\nValue: $%s\nHandling: %s" % [
			String.num(data.original_transport_space, 2),
			String.num(data.original_max_speed, 2),
			String.num(data.original_acceleration, 2),
			String.num(data.original_value, 0),
			String.num(data.original_handling, 2)
		]

	return "Getaway vehicle\nSpeed: %s\nCargo capacity: %s kg" % [
		String.num(data.speed, 1),
		String.num(data.max_capacity, 1)
	]


func _show_modal(title_text: String, minimum_size: Vector2) -> void:
	_close_modal()

	_modal_overlay = ColorRect.new()
	_modal_overlay.color = Color(0.0, 0.0, 0.0, 0.86)
	_modal_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_modal_overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal_overlay.add_child(center)

	var panel := _make_panel(PANEL)
	var available_size := get_viewport_rect().size - Vector2(48.0, 48.0)
	panel.custom_minimum_size = Vector2(
		minf(minimum_size.x, maxf(available_size.x, 320.0)),
		minf(minimum_size.y, maxf(available_size.y, 240.0))
	)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_bottom", 12)
	panel.add_child(margin)

	var layout := VBoxContainer.new()
	layout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_theme_constant_override("separation", 9)
	margin.add_child(layout)

	var header := HBoxContainer.new()
	layout.add_child(header)

	var title := _label(title_text, 19, GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var close_button := _make_button("X", 34, RED, GOLD_DARK)
	close_button.custom_minimum_size.x = 42
	close_button.pressed.connect(_close_modal)
	header.add_child(close_button)

	layout.add_child(_divider(2))

	var body_scroll := ScrollContainer.new()
	body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	layout.add_child(body_scroll)
	_enable_hover_focus_for_scroll_area(body_scroll)

	_modal_body = VBoxContainer.new()
	_modal_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_modal_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_modal_body.add_theme_constant_override("separation", 8)
	body_scroll.add_child(_modal_body)

	layout.add_child(_divider(1))

	_modal_footer = HBoxContainer.new()
	_modal_footer.add_theme_constant_override("separation", 8)
	layout.add_child(_modal_footer)


func _add_modal_close_button() -> void:
	var close_button := _make_button("BACK", 38, RED, GOLD_DARK)
	close_button.custom_minimum_size.x = 130
	close_button.pressed.connect(_close_modal)
	_modal_footer.add_child(close_button)


func _close_modal() -> void:
	if is_instance_valid(_modal_overlay):
		_modal_overlay.queue_free()

	_modal_overlay = null
	_modal_body = null
	_modal_footer = null


func _validate_character_data(data: CharacterData) -> String:
	if data == null:
		return "Charakterdaten fehlen."
	if data.model == null:
		return "No 3D model is assigned to %s." % data.display_name
	if data.skills.size() < 3:
		return "Skill values are missing for %s." % data.display_name
	if not Global.debug_mode and not _has_required_original_character_data(data):
		return "Original WLD body weight or carry capacity is missing for %s." % data.display_name

	var model_instance := data.model.instantiate()
	if model_instance == null:
		return "Could not instantiate the model for %s." % data.display_name

	if not model_instance is Node3D:
		model_instance.free()
		return "The model for %s is not a 3D scene." % data.display_name

	model_instance.free()
	return ""


func _start_mission(casing_mode: bool = false) -> void:
	if _held_tool_id != "":
		_set_status("Place the selected tool first or press Escape to cancel.")
		return

	if _leader == null:
		_set_status("Die Leader could not be loaded.")
		return

	if _available_vehicles.is_empty():
		_set_status("No getaway vehicle is available.")
		return

	if not Global.debug_mode:
		var selected_capacity := _get_selected_vehicle_capacity()
		var planned_load := _get_current_vehicle_load()
		if not is_finite(planned_load):
			_set_status("Mission cannot start: a selected character or tool has no original WLD weight.")
			return
		if planned_load > selected_capacity + 0.001:
			_set_status(
				"The selected crew and tools exceed vehicle capacity (%.1f / %.1f kg)."
				% [planned_load, selected_capacity]
			)
			return

	for crew_index in range(CREW_SIZE):
		var data: CharacterData = _crew_slots[crew_index]
		if data == null:
			continue

		var validation_error := _validate_character_data(data)
		if validation_error != "":
			_set_status(validation_error)
			return

	# Vor dem Laden prüfen, ob der Bestand noch zur Zuteilung passt.
	for entry in TOOLS:
		var tool_id: String = entry["id"]
		var assigned_count := int(_get_assigned_tool_counts().get(tool_id, 0))
		if assigned_count > PlayerInventory.get_tool_count(tool_id):
			_set_status("The available quantity of %s is no longer sufficient for this assignment." % entry["name"])
			return

	var packed := load(MISSION_SCENE) as PackedScene
	if packed == null:
		_set_status("Could not load the mission scene: " + MISSION_SCENE)
		return

	var mission := packed.instantiate() as Node3D
	if mission == null:
		_set_status("The mission scene does not have a Node3D root.")
		return

	# Viele vorhandene Skripte suchen den Missions-Root explizit unter /root/Control.
	mission.name = "Control"

	var selected_target_entry: Dictionary = TARGETS[_selected_target]
	var target_path: String = String(selected_target_entry["path"])
	var custom_scene_path := String(selected_target_entry.get("custom_scene_path", ""))
	var custom_node_name := String(selected_target_entry.get("custom_node_name", ""))

	if not custom_scene_path.is_empty():
		var custom_packed := load(custom_scene_path) as PackedScene
		if custom_packed == null:
			mission.free()
			_set_status("Could not load custom mission: " + custom_scene_path)
			return

		var custom_root := custom_packed.instantiate() as Node3D
		var navigation_parent := mission.get_node_or_null("NavigationRegion3D") as Node3D
		if custom_root == null or navigation_parent == null:
			if is_instance_valid(custom_root):
				custom_root.free()
			mission.free()
			_set_status("The custom mission or NavigationRegion3D is invalid.")
			return

		custom_root.name = custom_node_name
		navigation_parent.add_child(custom_root)

	var target := mission.get_node_or_null(target_path) as Node3D
	var vehicle_data: VehicleData = _available_vehicles[_selected_vehicle_index] if not _available_vehicles.is_empty() else null

	# Keep the entire planning configuration for Restart and scene reload actions.
	Global.mission_target_path = target_path
	Global.selected_vehicle_data_path = vehicle_data.resource_path if vehicle_data != null else ""
	Global.custom_mission_scene_path = custom_scene_path
	Global.custom_mission_node_name = custom_node_name
	Global.pre_heist_crew_slots = _crew_slots.duplicate()
	Global.pre_heist_crew_tool_slots = _crew_tool_slots.duplicate(true)

	if target == null or vehicle_data == null:
		mission.free()
		_set_status("The selected mission has no valid getaway vehicle.")
		return

	if not vehicle_data.has_original_wld_data or not vehicle_data.is_valid_for_getaway():
		mission.free()
		_set_status("The selected vehicle has no valid original WLD transport capacity.")
		return

	if target.get_node_or_null("MissionStart/GetawayVehicleSpawn") == null:
		mission.free()
		_set_status("The selected mission has no getaway-vehicle spawn point.")
		return

	var burglar_spawns := target.get_node_or_null("MissionStart/BurglarSpawns") as Node3D
	if burglar_spawns == null:
		mission.free()
		_set_status("The selected mission has no MissionStart/BurglarSpawns node.")
		return

	for slot in range(CREW_SIZE):
		if burglar_spawns.get_node_or_null("Burglar%dSpawn" % (slot + 1)) == null:
			mission.free()
			_set_status("The selected mission is missing burglar spawn point %d." % (slot + 1))
			return

	if target.get("music_track") == null:
		mission.free()
		_set_status("The selected target has no music track.")
		return

	mission.set("burglary_target", NodePath(target_path))
	# Control.gd creates the selected vehicle at the mission's spawn marker.
	mission.set("selected_car", null)
	mission.set("debug_mode", Global.debug_mode)

	# Keep the original four crew slots, including empty positions, so reloads
	# cannot shift a burglar (or their tools) into a different slot.
	Global.crew.clear()
	Global.crew.append_array(_crew_slots)
	Global.crew_tools = _crew_tool_slots.duplicate(true)

	Global.casing_mode = casing_mode
	Global.execute_plan = false
	Global.load_replay = false
	if(casing_mode):
		if is_instance_valid(_pre_heist_music_player):
			Global.pre_heist_music_player = _pre_heist_music_player

	for slot in range(CREW_SIZE):
		var burglar := mission.get_node_or_null("Burglar%d" % (slot + 1))
		if burglar == null:
			mission.free()
			_set_status("The mission scene is missing Burglar%d." % (slot + 1))
			return

		burglar.set("slot", slot)

	_start_button.disabled = true
	_set_status("Mission wird vorbereitet ...")

	var tree := get_tree()
	var previous_scene := tree.current_scene

	Global.control = mission
	tree.root.add_child(mission)
	tree.current_scene = mission

	if previous_scene != null and previous_scene != mission:
		previous_scene.queue_free()

func _open_level_editor() -> void:
	if _held_tool_id != "":
		_set_status("Place the selected tool first or press Escape to cancel.")
		return

	Global.pre_heist_crew_slots = _crew_slots.duplicate()
	Global.pre_heist_crew_tool_slots = _crew_tool_slots.duplicate(true)
	Global.mission_target_path = String(TARGETS[_selected_target].get("path", ""))
	if _selected_vehicle_index >= 0 and _selected_vehicle_index < _available_vehicles.size():
		var selected_vehicle := _available_vehicles[_selected_vehicle_index]
		Global.selected_vehicle_data_path = selected_vehicle.resource_path

	Global.return_to_pre_heist = true
	get_tree().change_scene_to_file(LEVEL_EDITOR_SCENE)


func _create_plan_dialogs() -> void:
	PlanStorageScript.ensure_plan_directory()

	_plan_load_dialog = FileDialog.new()
	_plan_load_dialog.title = "Load Clou! Plan"
	_plan_load_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_plan_load_dialog.access = FileDialog.ACCESS_USERDATA
	_plan_load_dialog.current_dir = PlanStorageScript.PLAN_DIRECTORY
	_plan_load_dialog.add_filter("*.json ; Clou! plan")
	_plan_load_dialog.file_selected.connect(_on_plan_load_path_selected)
	add_child(_plan_load_dialog)

	_plan_save_dialog = FileDialog.new()
	_plan_save_dialog.title = "Save Clou! Plan"
	_plan_save_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_plan_save_dialog.access = FileDialog.ACCESS_USERDATA
	_plan_save_dialog.current_dir = PlanStorageScript.PLAN_DIRECTORY
	_plan_save_dialog.add_filter("*.json ; Clou! plan")
	_plan_save_dialog.file_selected.connect(_on_plan_save_path_selected)
	add_child(_plan_save_dialog)


func _open_plan_load_dialog() -> void:
	PlanStorageScript.ensure_plan_directory()
	_plan_load_dialog.current_dir = PlanStorageScript.PLAN_DIRECTORY
	_plan_load_dialog.popup_centered_ratio(0.72)


func _open_plan_save_dialog() -> void:
	if _held_tool_id != "":
		_set_status("Place the selected tool first or press Escape to cancel.")
		return

	PlanStorageScript.ensure_plan_directory()
	_plan_save_dialog.current_dir = PlanStorageScript.PLAN_DIRECTORY
	_plan_save_dialog.current_file = "My Heist.json"
	_plan_save_dialog.popup_centered_ratio(0.72)


func _build_plan_snapshot(plan_name: String) -> Dictionary:
	var crew_resource_paths: Array[String] = []
	for character_data in _crew_slots:
		if character_data == null:
			crew_resource_paths.append("")
		else:
			crew_resource_paths.append(character_data.resource_path)

	var target_entry: Dictionary = TARGETS[_selected_target]
	var vehicle_data: VehicleData = (
		_available_vehicles[_selected_vehicle_index]
		if _selected_vehicle_index >= 0 and _selected_vehicle_index < _available_vehicles.size()
		else null
	)

	return {
		"format_version": PlanStorageScript.PLAN_FORMAT_VERSION,
		"plan_name": plan_name,
		"mission_target_path": String(target_entry.get("path", "")),
		"custom_mission_scene_path": String(target_entry.get("custom_scene_path", "")),
		"custom_mission_node_name": String(target_entry.get("custom_node_name", "")),
		"vehicle_data_path": vehicle_data.resource_path if vehicle_data != null else "",
		"crew_resource_paths": crew_resource_paths,
		"crew_tool_slots": _crew_tool_slots.duplicate(true)
	}


func _on_plan_save_path_selected(path: String) -> void:
	var save_path := path
	if not save_path.to_lower().ends_with(".json"):
		save_path += ".json"

	var plan_name := save_path.get_file().get_basename()
	var plan_data := _build_plan_snapshot(plan_name)
	var save_error := PlanStorageScript.save_plan_file(save_path, plan_data)
	if save_error != OK:
		_set_status("Could not save plan: " + error_string(save_error))
		return

	Global.current_plan_id = PlanStorageScript.get_plan_id_from_path(save_path)
	Global.mission_target_path = String(plan_data.get("mission_target_path", ""))
	Global.custom_mission_scene_path = String(plan_data.get("custom_mission_scene_path", ""))
	Global.custom_mission_node_name = String(plan_data.get("custom_mission_node_name", ""))
	Global.selected_vehicle_data_path = String(plan_data.get("vehicle_data_path", ""))
	Global.pre_heist_crew_slots = _crew_slots.duplicate()
	Global.pre_heist_crew_tool_slots = _crew_tool_slots.duplicate(true)

	_set_status("Saved plan '%s' with crew, tools and getaway vehicle." % plan_name)


func _on_plan_load_path_selected(path: String) -> void:
	var plan_data := PlanStorageScript.load_plan_file(path)
	if plan_data.is_empty():
		_set_status("Could not read the selected plan.")
		return

	var saved_target_path := String(plan_data.get("mission_target_path", ""))
	var saved_custom_scene_path := String(plan_data.get("custom_mission_scene_path", ""))
	var target_index := -1

	for i in range(TARGETS.size()):
		var target_entry: Dictionary = TARGETS[i]
		if String(target_entry.get("path", "")) == saved_target_path:
			target_index = i
			break
		if (
			not saved_custom_scene_path.is_empty()
			and String(target_entry.get("custom_scene_path", "")) == saved_custom_scene_path
		):
			target_index = i
			break

	if target_index < 0:
		_set_status("The plan's mission is no longer available. Restore that mission before loading its plan.")
		return

	var vehicle_path := String(plan_data.get("vehicle_data_path", ""))
	var vehicle_index := -1
	for i in range(_available_vehicles.size()):
		if _available_vehicles[i].resource_path == vehicle_path:
			vehicle_index = i
			break

	if vehicle_index < 0:
		_set_status("The plan's getaway vehicle is missing or unavailable.")
		return

	var saved_crew_value: Variant = plan_data.get("crew_resource_paths", [])
	if not saved_crew_value is Array or saved_crew_value.size() != CREW_SIZE:
		_set_status("The plan does not contain all four crew slots.")
		return

	var restored_crew: Array[CharacterData] = []
	for crew_index in range(CREW_SIZE):
		var character_path := String(saved_crew_value[crew_index])
		if character_path.is_empty():
			restored_crew.append(null)
			continue

		var character_data := load(character_path) as CharacterData
		if character_data == null:
			_set_status("Could not load crew resource: " + character_path)
			return

		character_data.apply_original_wld_data()
		var validation_error := _validate_character_data(character_data)
		if validation_error != "":
			_set_status(validation_error)
			return

		if crew_index == 0:
			if character_data.resource_path != _leader.resource_path:
				_set_status("This plan uses a different crew leader, which is not supported.")
				return
		else:
			if not _available_accomplices.any(
				func(candidate: CharacterData) -> bool:
					return candidate.resource_path == character_data.resource_path
			):
				_set_status("This accomplice is not available: " + character_data.display_name)
				return

			for previous_index in range(1, restored_crew.size()):
				if restored_crew[previous_index] == character_data:
					_set_status("The same accomplice is assigned to more than one slot.")
					return

		restored_crew.append(character_data)

	if restored_crew[0] == null:
		_set_status("The plan has no crew leader.")
		return

	var saved_tools_value: Variant = plan_data.get("crew_tool_slots", [])
	if not saved_tools_value is Array or saved_tools_value.size() != CREW_SIZE:
		_set_status("The plan does not contain four tool loadout slots.")
		return

	var restored_tools: Array = []
	var required_tool_counts: Dictionary = {}
	for crew_index in range(CREW_SIZE):
		var source_slots: Variant = saved_tools_value[crew_index]
		if not source_slots is Array:
			_set_status("Invalid tool list for crew slot %d." % crew_index)
			return

		var restored_slots: Array[String] = ["", "", ""]
		for tool_index in range(mini(MAX_TOOLS_PER_PERSON, source_slots.size())):
			var tool_id := String(source_slots[tool_index])
			if tool_id.is_empty():
				continue
			if _get_tool_entry(tool_id).is_empty():
				_set_status("Unknown tool in plan: " + tool_id)
				return
			if restored_crew[crew_index] == null:
				_set_status("The plan assigns a tool to an empty crew slot.")
				return

			restored_slots[tool_index] = tool_id
			required_tool_counts[tool_id] = int(required_tool_counts.get(tool_id, 0)) + 1

		restored_tools.append(restored_slots)

	for tool_id in required_tool_counts:
		var required_count := int(required_tool_counts[tool_id])
		if PlayerInventory.get_tool_count(String(tool_id)) < required_count:
			_set_status(
				"Not enough %s in the player inventory to restore this plan." % _tool_display_name(String(tool_id))
			)
			return

	var previous_crew := _crew_slots.duplicate()
	var previous_tools := _crew_tool_slots.duplicate(true)
	var previous_vehicle_index := _selected_vehicle_index

	_crew_slots = restored_crew
	_crew_tool_slots = restored_tools
	_selected_vehicle_index = vehicle_index

	if not Global.debug_mode:
		var projected_load := _get_current_vehicle_load()
		if not is_finite(projected_load) or not _has_selected_vehicle_capacity(projected_load):
			_crew_slots = previous_crew
			_crew_tool_slots = previous_tools
			_selected_vehicle_index = previous_vehicle_index
			_set_status("The saved crew and tools exceed the selected vehicle's capacity.")
			return

	_selected_target = target_index
	_active_crew_index = 0
	_editing_crew_slot = -1
	_close_selection_overlay()

	Global.current_plan_id = String(plan_data.get("_plan_id", PlanStorageScript.get_plan_id_from_path(path)))
	Global.mission_target_path = String(TARGETS[_selected_target].get("path", ""))
	Global.custom_mission_scene_path = String(TARGETS[_selected_target].get("custom_scene_path", ""))
	Global.custom_mission_node_name = String(TARGETS[_selected_target].get("custom_node_name", ""))
	Global.selected_vehicle_data_path = vehicle_path
	Global.pre_heist_crew_slots = _crew_slots.duplicate()
	Global.pre_heist_crew_tool_slots = _crew_tool_slots.duplicate(true)
	Global.crew = _crew_slots.duplicate()
	Global.crew_tools = _crew_tool_slots.duplicate(true)

	_refresh_all()
	_set_status("Loaded '%s': crew, tools, mission and getaway vehicle restored." % String(plan_data.get("plan_name", path.get_file().get_basename())))


func _abort_plan() -> void:
	get_tree().quit()


func _set_status(message: String) -> void:
	if is_instance_valid(_status):
		_status.text = message


func _make_panel(background: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style(background, GOLD_DARK))
	return panel

func _label(value: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


func _make_button(
	value: String,
	min_height: float,
	background: Color,
	border: Color
) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size = Vector2(0, min_height)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 14)
	button.add_theme_color_override("font_color", TEXT)
	button.add_theme_color_override("font_hover_color", GOLD)
	button.add_theme_color_override("font_pressed_color", GOLD)
	button.add_theme_stylebox_override("normal", _button_style(background, border))
	button.add_theme_stylebox_override("hover", _button_style(Color(0.16, 0.14, 0.085, 1.0), GOLD))
	button.add_theme_stylebox_override("pressed", _button_style(Color(0.20, 0.17, 0.09, 1.0), GOLD))
	button.add_theme_stylebox_override("focus", _button_style(background, GOLD))
	return button


func _panel_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(0)
	style.content_margin_left = 8
	style.content_margin_top = 7
	style.content_margin_right = 8
	style.content_margin_bottom = 7
	return style


func _button_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(0)
	style.content_margin_left = 6
	style.content_margin_top = 4
	style.content_margin_right = 6
	style.content_margin_bottom = 4
	return style


func _divider(height: float) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = GOLD_DARK
	rect.custom_minimum_size = Vector2(0, height)
	return rect
