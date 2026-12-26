extends Control
## Klassisches Planungsmenü im Stil von Der Clou! 2.
## Ziel, Fahrzeug, Komplizen und Werkzeuge werden in getrennten Fenstern gewählt.

const MISSION_SCENE := "res://assets/Scenes/Missions/Test Scene.tscn"
const LEADER_RESOURCE := "res://data/characters/Hero_2777.tres"
const PagedGrid = preload("res://assets/scripts/UI/paged_grid.gd")

const MAX_ACCOMPLICES := 3
const MAX_TOOLS_PER_PERSON := 3
const CHARACTERS_PER_PAGE := 8

const TARGETS := [
	{
		"name": "The Last Show",
		"subtitle": "Freizeitpark",
		"path": "NavigationRegion3D/TheLastShow",
		"description": "Das Gelände von The Last Show."
	},
	{
		"name": "Clothing Store",
		"subtitle": "Bekleidungsgeschäft",
		"path": "NavigationRegion3D/ClothingStore",
		"description": "Das Bekleidungsgeschäft mit seinen eigenen Räumen und Sicherheitsvorkehrungen."
	},
	{
		"name": "Hafenlager",
		"subtitle": "Clou 2 Custom Mission",
		"path": "NavigationRegion3D/Clou2CustomMission",
		"description": "Das Hafengelände mit dem Lager."
	}
]

# Aktuell ist in der Test-Mission nur dieses Fahrzeug aktiv.
const VEHICLES := [
	{
		"name": "Car Schlachters",
		"subtitle": "Verfügbares Fluchtfahrzeug",
		"path": "NavigationRegion3D/Clou2CustomMission/Outside/Car Schlachters",
		"description": "Das derzeit einzige aktive Fluchtfahrzeug in der Test-Mission."
	}
]

const TOOLS := [
	{"id": "Crowbar", "name": "Brecheisen", "description": "Für gewaltsames Öffnen und geeignete Schlösser."},
	{"id": "SolderingIron", "name": "Lötkolben", "description": "Für elektrische Anlagen und passende Materialien."},
	{"id": "Axe", "name": "Axt", "description": "Ein kräftiges Werkzeug für grobe Arbeiten."},
	{"id": "Drill", "name": "Bohrmaschine", "description": "Zum Bohren und für geeignete Materialien."},
	{"id": "Lockpick", "name": "Dietrich", "description": "Für Schlösser, bei denen Fingerspitzengefühl gefragt ist."},
	{"id": "HandDrill", "name": "Handbohrer", "description": "Ein handlicher Bohrer für passende Arbeiten."}
]

const BG := Color(0.018, 0.025, 0.027, 1.0)
const PANEL := Color(0.035, 0.043, 0.037, 0.97)
const PANEL_ALT := Color(0.075, 0.073, 0.052, 1.0)
const GOLD := Color(0.91, 0.75, 0.31, 1.0)
const GOLD_DARK := Color(0.49, 0.37, 0.14, 1.0)
const TEXT := Color(0.94, 0.89, 0.71, 1.0)
const MUTED := Color(0.68, 0.64, 0.48, 1.0)
const GREEN := Color(0.15, 0.39, 0.19, 1.0)
const RED := Color(0.43, 0.13, 0.10, 1.0)


class ToolDragButton extends Button:
	var tool_id := ""

	func _get_drag_data(_at_position: Vector2) -> Variant:
		var preview := Label.new()
		preview.text = text
		preview.add_theme_color_override("font_color", Color(0.91, 0.75, 0.31, 1.0))
		preview.add_theme_font_size_override("font_size", 17)
		set_drag_preview(preview)
		return {"kind": "clou_tool", "id": tool_id}


class ToolDropSlot extends PanelContainer:
	var controller: Node
	var person: CharacterData
	var tools_label: Label

	func _can_drop_data(_at_position: Vector2, payload: Variant) -> bool:
		if not is_instance_valid(controller):
			return false
		return bool(controller.call("_can_assign_tool", person, payload))

	func _drop_data(_at_position: Vector2, payload: Variant) -> void:
		if is_instance_valid(controller) and typeof(payload) == TYPE_DICTIONARY:
			var drag_data: Dictionary = payload
			controller.call("_assign_tool", person, String(drag_data.get("id", "")))


var _leader: CharacterData
var _available_accomplices: Array[CharacterData] = []
var _selected_accomplices: Array[CharacterData] = []
var _character_grid = PagedGrid.new()
var _tool_selection: Dictionary = {}

var _selected_target := 0
var _selected_vehicle := 0

var _preview_stage: Node3D
var _preview_model: Node3D
var _preview_name: Label
var _preview_stats: Label

var _target_value: Label
var _vehicle_value: Label
var _crew_value: Label
var _tools_value: Label
var _main_crew_grid: GridContainer
var _status: Label
var _start_button: Button

var _modal_overlay: ColorRect
var _modal_body: VBoxContainer
var _modal_footer: HBoxContainer

var _choice_entries: Array = []
var _choice_index := 0
var _choice_callback: Callable
var _choice_name: Label
var _choice_subtitle: Label
var _choice_description: Label

var _crew_modal_grid: GridContainer
var _crew_count_label: Label
var _crew_page_label: Label

var _tool_drop_slots: Array[ToolDropSlot] = []


func _ready() -> void:
	_leader = load(LEADER_RESOURCE) as CharacterData
	if _leader == null:
		push_error("Die Hauptfigur konnte nicht geladen werden: " + LEADER_RESOURCE)
	else:
		_tool_selection[_leader] = ["Crowbar"]

	_load_accomplices()
	_character_grid.items_per_page = CHARACTERS_PER_PAGE
	_character_grid.set_items(_available_accomplices, true)

	_build_interface()
	_refresh_main()
	if _leader != null:
		_load_character_preview(_leader)


func _load_accomplices() -> void:
	_available_accomplices.clear()

	for data in CharacterData.load_playable():
		if data == null or data.resource_path == LEADER_RESOURCE:
			continue
		if data.model == null or data.skills.size() < 3:
			push_warning("Komplize übersprungen (Modell oder Fähigkeiten fehlen): " + data.resource_path)
			continue
		_available_accomplices.append(data)

	_available_accomplices.sort_custom(
		func(a: CharacterData, b: CharacterData) -> bool:
			return a.display_name.naturalnocasecmp_to(b.display_name) < 0
	)


func _build_interface() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var background := ColorRect.new()
	background.color = BG
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	# Doppelte Rahmenlinie statt moderner, abgerundeter Karten.
	var outer_frame := Panel.new()
	outer_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outer_frame.offset_left = 10
	outer_frame.offset_top = 10
	outer_frame.offset_right = -10
	outer_frame.offset_bottom = -10
	outer_frame.add_theme_stylebox_override("panel", _panel_style(Color(0, 0, 0, 0), GOLD_DARK))
	outer_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(outer_frame)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_bottom", 20)
	add_child(margin)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 12)
	margin.add_child(layout)

	var heading := HBoxContainer.new()
	layout.add_child(heading)

	var title := _label("DER CLOU! 2.2", 28, GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)

	var section_title := _label("EINBRUCH PLANEN", 20, TEXT)
	section_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	heading.add_child(section_title)

	layout.add_child(_divider(2))

	var content := HBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 18)
	layout.add_child(content)

	# Links bleibt die Hauptfigur als 3D-Figur sichtbar – ähnlich wie im Original.
	var portrait_panel := _make_panel(PANEL)
	portrait_panel.custom_minimum_size.x = 360
	content.add_child(portrait_panel)

	var portrait_layout := VBoxContainer.new()
	portrait_layout.add_theme_constant_override("separation", 7)
	portrait_panel.add_child(portrait_layout)

	_preview_name = _label("MATT TUCKER", 19, GOLD)
	_preview_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	portrait_layout.add_child(_preview_name)

	_create_preview(portrait_layout)

	_preview_stats = _label("", 14, TEXT)
	_preview_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_preview_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	portrait_layout.add_child(_preview_stats)

	portrait_layout.add_child(_divider(1))
	var portrait_note := _label("HAUPTFIGUR", 12, MUTED)
	portrait_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	portrait_layout.add_child(portrait_note)

	# Rechts werden die aktuell gewählten Bestandteile knapp angezeigt.
	var right_column := VBoxContainer.new()
	right_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_column.add_theme_constant_override("separation", 12)
	content.add_child(right_column)

	var selection_row := HBoxContainer.new()
	selection_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	selection_row.add_theme_constant_override("separation", 12)
	right_column.add_child(selection_row)

	var target_panel := _make_info_panel("EINBRUCHSZIEL")
	target_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	selection_row.add_child(target_panel)
	_target_value = target_panel.get_meta("value_label")

	var vehicle_panel := _make_info_panel("FLUCHTFAHRZEUG")
	vehicle_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	selection_row.add_child(vehicle_panel)
	_vehicle_value = vehicle_panel.get_meta("value_label")

	var crew_panel := _make_panel(PANEL)
	crew_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_column.add_child(crew_panel)

	var crew_layout := VBoxContainer.new()
	crew_layout.add_theme_constant_override("separation", 8)
	crew_panel.add_child(crew_layout)

	var crew_header := HBoxContainer.new()
	crew_layout.add_child(crew_header)

	var crew_title := _label("KOMPLIZEN", 17, GOLD)
	crew_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	crew_header.add_child(crew_title)

	_crew_value = _label("", 13, MUTED)
	crew_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	crew_header.add_child(_crew_value)

	_main_crew_grid = GridContainer.new()
	_main_crew_grid.columns = 2
	_main_crew_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_main_crew_grid.add_theme_constant_override("h_separation", 8)
	_main_crew_grid.add_theme_constant_override("v_separation", 8)
	crew_layout.add_child(_main_crew_grid)

	var tools_summary := HBoxContainer.new()
	crew_layout.add_child(tools_summary)

	var tools_title := _label("AUSRÜSTUNG", 12, GOLD)
	tools_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tools_summary.add_child(tools_title)

	_tools_value = _label("", 13, TEXT)
	_tools_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tools_summary.add_child(_tools_value)

	layout.add_child(_divider(1))

	# Die untere Leiste übernimmt die Funktion der alten Symbolleiste.
	var toolbar := _make_panel(Color(0.12, 0.105, 0.065, 1.0))
	toolbar.custom_minimum_size.y = 78
	layout.add_child(toolbar)

	var toolbar_row := HBoxContainer.new()
	toolbar_row.add_theme_constant_override("separation", 8)
	toolbar.add_child(toolbar_row)

	toolbar_row.add_child(_toolbar_button("⌖  ZIEL", _open_target_window))
	toolbar_row.add_child(_toolbar_button("↗  FAHRZEUG", _open_vehicle_window))
	toolbar_row.add_child(_toolbar_button("♟  KOMPLIZEN", _open_crew_window))
	toolbar_row.add_child(_toolbar_button("⚒  WERKZEUGE", _open_tools_window))

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toolbar_row.add_child(spacer)

	var cash_label := _label("$ 0", 18, GOLD)
	cash_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cash_label.custom_minimum_size.x = 110
	cash_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toolbar_row.add_child(cash_label)

	var cancel_button := _make_button("✕  ABBRECHEN", 54, RED, GOLD_DARK)
	cancel_button.custom_minimum_size.x = 165
	cancel_button.pressed.connect(_abort_plan)
	toolbar_row.add_child(cancel_button)

	_start_button = _make_button("✓  EINBRUCH", 54, GREEN, GOLD)
	_start_button.custom_minimum_size.x = 170
	_start_button.pressed.connect(_start_mission)
	toolbar_row.add_child(_start_button)

	_status = _label("Wähle Ziel, Fahrzeug, Crew und Ausrüstung.", 13, MUTED)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(_status)


func _make_info_panel(title_text: String) -> PanelContainer:
	var panel := _make_panel(PANEL)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 8)
	panel.add_child(layout)

	layout.add_child(_label(title_text, 13, GOLD))
	var value := _label("", 22, TEXT)
	value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(value)

	var hint := _label("Mit der Symbolleiste ändern", 12, MUTED)
	layout.add_child(hint)

	panel.set_meta("value_label", value)
	return panel


func _create_preview(parent: VBoxContainer) -> void:
	var container := SubViewportContainer.new()
	container.custom_minimum_size = Vector2(320, 340)
	container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(container)

	var viewport := SubViewport.new()
	viewport.size = Vector2i(640, 680)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.transparent_bg = false
	container.add_child(viewport)

	_preview_stage = Node3D.new()
	viewport.add_child(_preview_stage)

	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.025, 0.035, 0.03, 1.0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.78, 0.74, 0.60, 1.0)
	environment.ambient_light_energy = 0.9

	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	_preview_stage.add_child(world_environment)

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	camera.size = 4.8
	camera.position = Vector3(0.0, 1.2, 5.2)
	camera.look_at(Vector3(0.0, 1.0, 0.0), Vector3.UP)
	_preview_stage.add_child(camera)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-32.0, -25.0, 0.0)
	light.light_energy = 2.0
	_preview_stage.add_child(light)


func _load_character_preview(data: CharacterData) -> void:
	if not is_instance_valid(_preview_stage) or data == null:
		return

	_preview_name.text = data.display_name.to_upper()
	var skills := _get_character_skills(data)
	_preview_stats.text = "TEMPO %.1f    TRAGLAST %.0f\nFÄHIGKEITEN  %d / %d / %d" % [
		data.speed,
		data.max_capacity,
		skills[0],
		skills[1],
		skills[2]
	]

	if is_instance_valid(_preview_model):
		_preview_model.queue_free()
		_preview_model = null

	if data.model == null:
		return

	var model_instance := data.model.instantiate()
	if model_instance == null:
		_set_status("Das Modell von %s konnte nicht instanziiert werden." % data.display_name)
		return
	if not model_instance is Node3D:
		model_instance.free()
		_set_status("Das Modell von %s ist keine 3D-Szene." % data.display_name)
		return

	_preview_model = model_instance
	_preview_stage.add_child(_preview_model)
	_preview_model.scale = Vector3(10.0, 10.0, 10.0)
	_preview_model.position.y -= 0.3
	_preview_model.rotation.y = deg_to_rad(90.0)


func _get_character_skills(data: CharacterData) -> Array[int]:
	var result: Array[int] = [0, 0, 0]
	if data == null:
		return result

	for i in range(mini(data.skills.size(), 3)):
		result[i] = data.skills[i]
	return result


func _refresh_main() -> void:
	if _target_value != null:
		_target_value.text = TARGETS[_selected_target]["name"]
	if _vehicle_value != null:
		_vehicle_value.text = VEHICLES[_selected_vehicle]["name"]

	var crew := _selected_crew()
	if _crew_value != null:
		_crew_value.text = "%d / 4 Personen" % crew.size()

	if _tools_value != null:
		var total_tools := 0
		for data in crew:
			total_tools += _get_tools(data).size()
		_tools_value.text = "%d Werkzeuge" % total_tools

	if _main_crew_grid != null:
		for child in _main_crew_grid.get_children():
			_main_crew_grid.remove_child(child)
			child.queue_free()

		for slot in range(4):
			var button_text := ""
			if slot < crew.size():
				var data: CharacterData = crew[slot]
				button_text = "%d  %s\n%d Werkzeuge" % [
					slot + 1,
					data.display_name,
					_get_tools(data).size()
				]
			else:
				button_text = "%d  FREIER PLATZ\nKomplizen auswählen" % (slot + 1)

			var slot_button := _make_button(button_text, 68, PANEL_ALT, GOLD_DARK)
			slot_button.add_theme_font_size_override("font_size", 15)
			slot_button.pressed.connect(_open_crew_window)
			_main_crew_grid.add_child(slot_button)

	if _start_button != null:
		_start_button.disabled = _leader == null


func _selected_crew() -> Array[CharacterData]:
	var crew: Array[CharacterData] = []
	if _leader != null:
		crew.append(_leader)
	crew.append_array(_selected_accomplices)
	return crew


func _get_tools(data: CharacterData) -> Array:
	if not _tool_selection.has(data):
		_tool_selection[data] = []
	return _tool_selection[data]


func _tool_display_name(tool_id: String) -> String:
	for entry in TOOLS:
		if entry["id"] == tool_id:
			return entry["name"]
	return ""


func _open_target_window() -> void:
	_open_choice_window("EINBRUCHSZIEL", TARGETS, _selected_target, _on_target_chosen)


func _open_vehicle_window() -> void:
	_open_choice_window("FLUCHTFAHRZEUG", VEHICLES, _selected_vehicle, _on_vehicle_chosen)


func _show_window(title_text: String) -> void:
	_close_window()

	_modal_overlay = ColorRect.new()
	_modal_overlay.color = Color(0.0, 0.0, 0.0, 0.84)
	_modal_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_modal_overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal_overlay.add_child(center)

	var panel := _make_panel(PANEL)
	panel.custom_minimum_size = Vector2(760, 500)
	center.add_child(panel)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	panel.add_child(layout)

	var header := HBoxContainer.new()
	layout.add_child(header)

	var title := _label(title_text, 21, GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var close_button := _make_button("✕", 36, RED, GOLD_DARK)
	close_button.custom_minimum_size.x = 48
	close_button.pressed.connect(_close_window)
	header.add_child(close_button)

	layout.add_child(_divider(2))

	_modal_body = VBoxContainer.new()
	_modal_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_modal_body.add_theme_constant_override("separation", 12)
	layout.add_child(_modal_body)

	layout.add_child(_divider(1))

	_modal_footer = HBoxContainer.new()
	_modal_footer.add_theme_constant_override("separation", 8)
	layout.add_child(_modal_footer)


func _close_window() -> void:
	if is_instance_valid(_modal_overlay):
		_modal_overlay.queue_free()

	_modal_overlay = null
	_modal_body = null
	_modal_footer = null
	_choice_entries.clear()
	_choice_callback = Callable()
	_crew_modal_grid = null
	_crew_count_label = null
	_crew_page_label = null
	_tool_drop_slots.clear()


func _open_choice_window(title_text: String, entries: Array, current_index: int, callback: Callable) -> void:
	_show_window(title_text)
	_choice_entries = entries
	_choice_index = clampi(current_index, 0, entries.size() - 1)
	_choice_callback = callback

	var navigation := HBoxContainer.new()
	navigation.size_flags_vertical = Control.SIZE_EXPAND_FILL
	navigation.add_theme_constant_override("separation", 12)
	_modal_body.add_child(navigation)

	var previous := _make_button("◀", 64, PANEL_ALT, GOLD_DARK)
	previous.custom_minimum_size.x = 72
	previous.pressed.connect(_step_choice.bind(-1))
	navigation.add_child(previous)

	var details_panel := _make_panel(PANEL_ALT)
	details_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	navigation.add_child(details_panel)

	var details := VBoxContainer.new()
	details.add_theme_constant_override("separation", 10)
	details_panel.add_child(details)

	_choice_name = _label("", 26, GOLD)
	_choice_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	details.add_child(_choice_name)

	_choice_subtitle = _label("", 16, TEXT)
	_choice_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	details.add_child(_choice_subtitle)

	details.add_child(_divider(1))

	_choice_description = _label("", 15, MUTED)
	_choice_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_choice_description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_choice_description.size_flags_vertical = Control.SIZE_EXPAND_FILL
	details.add_child(_choice_description)

	var next := _make_button("▶", 64, PANEL_ALT, GOLD_DARK)
	next.custom_minimum_size.x = 72
	next.pressed.connect(_step_choice.bind(1))
	navigation.add_child(next)

	_update_choice_window()

	var accept := _make_button("AUSWÄHLEN", 44, GREEN, GOLD)
	accept.custom_minimum_size.x = 180
	accept.pressed.connect(_accept_choice)
	_modal_footer.add_child(accept)

	var cancel := _make_button("ZURÜCK", 44, RED, GOLD_DARK)
	cancel.custom_minimum_size.x = 150
	cancel.pressed.connect(_close_window)
	_modal_footer.add_child(cancel)


func _update_choice_window() -> void:
	if _choice_entries.is_empty() or _choice_name == null:
		return

	var entry: Dictionary = _choice_entries[_choice_index]
	_choice_name.text = entry["name"]
	_choice_subtitle.text = entry["subtitle"]
	_choice_description.text = entry["description"]


func _step_choice(direction: int) -> void:
	if _choice_entries.is_empty():
		return

	_choice_index = wrapi(_choice_index + direction, 0, _choice_entries.size())
	_update_choice_window()


func _accept_choice() -> void:
	if _choice_callback.is_valid():
		_choice_callback.call(_choice_index)
	_close_window()


func _on_target_chosen(index: int) -> void:
	_selected_target = index
	_refresh_main()
	_set_status("Einbruchsziel: " + TARGETS[index]["name"])


func _on_vehicle_chosen(index: int) -> void:
	_selected_vehicle = index
	_refresh_main()
	_set_status("Fluchtfahrzeug: " + VEHICLES[index]["name"])


func _open_crew_window() -> void:
	_show_window("KOMPLIZEN")
	_modal_body.add_child(_label("Wähle bis zu drei Komplizen. Matt Tucker ist bereits fest Teil der Crew.", 14, TEXT))

	_crew_count_label = _label("", 14, GOLD)
	_modal_body.add_child(_crew_count_label)

	_crew_modal_grid = GridContainer.new()
	_crew_modal_grid.columns = 3
	_crew_modal_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_crew_modal_grid.add_theme_constant_override("h_separation", 8)
	_crew_modal_grid.add_theme_constant_override("v_separation", 8)
	_modal_body.add_child(_crew_modal_grid)

	var page_controls := HBoxContainer.new()
	_modal_body.add_child(page_controls)

	var previous := _make_button("◀ VORHERIGE", 38, PANEL_ALT, GOLD_DARK)
	previous.custom_minimum_size.x = 150
	previous.pressed.connect(_previous_character_page)
	page_controls.add_child(previous)

	_crew_page_label = _label("", 14, MUTED)
	_crew_page_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_crew_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page_controls.add_child(_crew_page_label)

	var next := _make_button("NÄCHSTE ▶", 38, PANEL_ALT, GOLD_DARK)
	next.custom_minimum_size.x = 150
	next.pressed.connect(_next_character_page)
	page_controls.add_child(next)

	var close := _make_button("ÜBERNEHMEN", 44, GREEN, GOLD)
	close.custom_minimum_size.x = 180
	close.pressed.connect(_close_window)
	_modal_footer.add_child(close)

	_refresh_crew_window()


func _refresh_crew_window() -> void:
	if not is_instance_valid(_crew_modal_grid):
		return

	for child in _crew_modal_grid.get_children():
		_crew_modal_grid.remove_child(child)
		child.queue_free()

	var page_items: Array = _character_grid.get_current_page_items()
	for data in page_items:
		var skills := _get_character_skills(data)
		var button := _make_button(
			"%s\nTempo %.1f  |  Traglast %.0f\n%d / %d / %d" % [
				data.display_name,
				data.speed,
				data.max_capacity,
				skills[0],
				skills[1],
				skills[2]
			],
			88,
			PANEL_ALT,
			GOLD_DARK
		)
		button.custom_minimum_size.x = 180
		button.add_theme_font_size_override("font_size", 14)
		button.toggle_mode = true
		button.button_pressed = _selected_accomplices.has(data)
		button.pressed.connect(_toggle_accomplice.bind(data))
		_crew_modal_grid.add_child(button)

	if _crew_modal_grid.get_child_count() == 0:
		_crew_modal_grid.add_child(_label("Keine spielbaren Komplizen mit gültigem Modell gefunden.", 14, MUTED))

	_crew_count_label.text = "AUSGEWÄHLT: %d / %d" % [
		_selected_accomplices.size(),
		MAX_ACCOMPLICES
	]
	_crew_page_label.text = "SEITE %d / %d" % [
		_character_grid.get_current_page_number(),
		maxi(_character_grid.get_page_count(), 1)
	]


func _toggle_accomplice(data: CharacterData) -> void:
	if _selected_accomplices.has(data):
		_selected_accomplices.erase(data)
		_tool_selection.erase(data)
		if _leader != null:
			_load_character_preview(_leader)
	else:
		if _selected_accomplices.size() >= MAX_ACCOMPLICES:
			_set_status("Du kannst höchstens drei Komplizen mitnehmen.")
			call_deferred("_refresh_crew_window")
			return

		var validation_error := _validate_character_data(data)
		if validation_error != "":
			_set_status(validation_error)
			call_deferred("_refresh_crew_window")
			return

		_selected_accomplices.append(data)
		_tool_selection[data] = []
		_load_character_preview(data)

	_refresh_main()
	# Nicht die gerade angeklickte Schaltfläche synchron freigeben.
	call_deferred("_refresh_crew_window")


func _previous_character_page() -> void:
	if _character_grid.previous_page():
		_refresh_crew_window()


func _next_character_page() -> void:
	if _character_grid.next_page():
		_refresh_crew_window()


func _open_tools_window() -> void:
	_show_window("WERKZEUGE VERTEILEN")
	_modal_body.add_child(_label("Ziehe ein Werkzeug auf die Person, die es mitnehmen soll. Pro Person sind höchstens drei Werkzeuge erlaubt.", 14, TEXT))

	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 14)
	_modal_body.add_child(columns)

	var available_panel := _make_panel(PANEL_ALT)
	available_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(available_panel)

	var available_layout := VBoxContainer.new()
	available_layout.add_theme_constant_override("separation", 8)
	available_panel.add_child(available_layout)
	available_layout.add_child(_label("VERFÜGBARE WERKZEUGE", 15, GOLD))

	var tool_grid := GridContainer.new()
	tool_grid.columns = 2
	tool_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tool_grid.add_theme_constant_override("h_separation", 7)
	tool_grid.add_theme_constant_override("v_separation", 7)
	available_layout.add_child(tool_grid)

	for entry in TOOLS:
		var drag_button := ToolDragButton.new()
		drag_button.tool_id = entry["id"]
		drag_button.text = entry["name"]
		drag_button.custom_minimum_size = Vector2(140, 62)
		drag_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		drag_button.add_theme_font_size_override("font_size", 15)
		drag_button.add_theme_color_override("font_color", TEXT)
		drag_button.add_theme_stylebox_override("normal", _button_style(PANEL, GOLD_DARK))
		drag_button.add_theme_stylebox_override("hover", _button_style(Color(0.17, 0.15, 0.09, 1.0), GOLD))
		tool_grid.add_child(drag_button)

	var crew_panel := _make_panel(PANEL_ALT)
	crew_panel.custom_minimum_size.x = 300
	columns.add_child(crew_panel)

	var crew_layout := VBoxContainer.new()
	crew_layout.add_theme_constant_override("separation", 8)
	crew_panel.add_child(crew_layout)
	crew_layout.add_child(_label("AUSRÜSTUNG DER CREW", 15, GOLD))

	_tool_drop_slots.clear()
	for data in _selected_crew():
		var slot := ToolDropSlot.new()
		slot.controller = self
		slot.person = data
		slot.custom_minimum_size = Vector2(280, 82)
		slot.add_theme_stylebox_override("panel", _panel_style(PANEL, GOLD_DARK))
		crew_layout.add_child(slot)

		var slot_layout := VBoxContainer.new()
		slot_layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_layout.add_theme_constant_override("separation", 4)
		slot.add_child(slot_layout)

		var person_name := _label(data.display_name, 14, GOLD)
		person_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_layout.add_child(person_name)

		slot.tools_label = _label("", 13, TEXT)
		slot.tools_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		slot.tools_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_layout.add_child(slot.tools_label)

		var remove_button := _make_button("LETZTES WERKZEUG ENTFERNEN", 27, RED, GOLD_DARK)
		remove_button.add_theme_font_size_override("font_size", 11)
		remove_button.pressed.connect(_remove_last_tool.bind(data))
		slot_layout.add_child(remove_button)

		_tool_drop_slots.append(slot)

	_refresh_tool_slots()

	var close := _make_button("FERTIG", 44, GREEN, GOLD)
	close.custom_minimum_size.x = 160
	close.pressed.connect(_close_window)
	_modal_footer.add_child(close)


func _can_assign_tool(person: CharacterData, payload: Variant) -> bool:
	if person == null or typeof(payload) != TYPE_DICTIONARY:
		return false
	var drag_data: Dictionary = payload
	if drag_data.get("kind", "") != "clou_tool":
		return false

	var tool_id := String(drag_data.get("id", ""))
	if _tool_display_name(tool_id) == "":
		return false

	var selected := _get_tools(person)
	return not selected.has(tool_id) and selected.size() < MAX_TOOLS_PER_PERSON


func _assign_tool(person: CharacterData, tool_id: String) -> void:
	if person == null or _tool_display_name(tool_id) == "":
		return

	var selected := _get_tools(person)
	if selected.has(tool_id):
		return
	if selected.size() >= MAX_TOOLS_PER_PERSON:
		_set_status("Pro Person sind maximal drei Werkzeuge erlaubt.")
		return

	selected.append(tool_id)
	_tool_selection[person] = selected
	_refresh_tool_slots()
	_refresh_main()


func _remove_last_tool(person: CharacterData) -> void:
	if person == null:
		return

	var selected := _get_tools(person)
	if not selected.is_empty():
		selected.pop_back()
	_tool_selection[person] = selected
	_refresh_tool_slots()
	_refresh_main()


func _refresh_tool_slots() -> void:
	for slot in _tool_drop_slots:
		if not is_instance_valid(slot) or slot.person == null or not is_instance_valid(slot.tools_label):
			continue

		var names: Array[String] = []
		for tool_id in _get_tools(slot.person):
			names.append(_tool_display_name(tool_id))

		if names.is_empty():
			slot.tools_label.text = "Werkzeuge hier ablegen"
		else:
			var joined_names := ""
			for i in range(names.size()):
				if i > 0:
					joined_names += ", "
				joined_names += names[i]
			slot.tools_label.text = joined_names


func _validate_character_data(data: CharacterData) -> String:
	if data == null:
		return "Charakterdaten fehlen."
	if data.model == null:
		return "Für %s ist kein 3D-Modell hinterlegt." % data.display_name
	if data.skills.size() < 3:
		return "Für %s fehlen Fähigkeitswerte." % data.display_name

	var model_instance := data.model.instantiate()
	if model_instance == null:
		return "Das Modell von %s konnte nicht instanziiert werden." % data.display_name
	if not model_instance is Node3D:
		model_instance.free()
		return "Das Modell von %s ist keine 3D-Szene." % data.display_name

	model_instance.free()
	return ""


func _start_mission() -> void:
	if _leader == null:
		_set_status("Die Hauptfigur konnte nicht geladen werden.")
		return

	for data in _selected_crew():
		var validation_error := _validate_character_data(data)
		if validation_error != "":
			_set_status(validation_error)
			return

	var packed := load(MISSION_SCENE) as PackedScene
	if packed == null:
		_set_status("Die Missionsszene konnte nicht geladen werden: " + MISSION_SCENE)
		return

	var mission := packed.instantiate() as Node3D
	if mission == null:
		_set_status("Die Missionsszene hat keinen Node3D-Root.")
		return

	# Viele vorhandene Skripte suchen den Missions-Root explizit unter /root/Control.
	mission.name = "Control"

	var target_path: String = TARGETS[_selected_target]["path"]
	var vehicle_path: String = VEHICLES[_selected_vehicle]["path"]
	var target := mission.get_node_or_null(target_path)
	var vehicle := mission.get_node_or_null(vehicle_path) as Node3D

	if target == null or vehicle == null:
		mission.free()
		_set_status("Das gewählte Ziel oder Fahrzeug ist in der Missionsszene nicht vorhanden.")
		return

	if target.get("music_track") == null:
		mission.free()
		_set_status("Für das gewählte Ziel ist kein Musik-Track gesetzt.")
		return

	# Ziel, Fahrzeug und Crew setzen, bevor irgendein _ready() der Mission läuft.
	mission.set("burglary_target", NodePath(target_path))
	mission.set("selected_car", vehicle)

	Global.crew.clear()
	Global.crew.append_array(_selected_crew())
	Global.crew_tools.clear()
	for data in Global.crew:
		Global.crew_tools.append(_get_tools(data).duplicate())

	Global.execute_plan = false
	Global.load_replay = false

	for slot in range(4):
		var burglar := mission.get_node_or_null("Burglar%d" % (slot + 1))
		if burglar == null:
			mission.free()
			_set_status("In der Missionsszene fehlt Burglar%d." % (slot + 1))
			return
		burglar.set("slot", slot)

	_start_button.disabled = true
	_set_status("Mission wird vorbereitet ...")

	var tree := get_tree()
	var previous_scene := tree.current_scene

	# Global.control muss gesetzt sein, bevor die Kind-Skripte _ready() ausführen.
	Global.control = mission
	tree.root.add_child(mission)
	tree.current_scene = mission

	if previous_scene != null and previous_scene != mission:
		previous_scene.queue_free()


func _abort_plan() -> void:
	get_tree().quit()


func _set_status(message: String) -> void:
	if is_instance_valid(_status):
		_status.text = message


func _toolbar_button(button_text: String, callback: Callable) -> Button:
	var button := _make_button(button_text, 54, PANEL_ALT, GOLD_DARK)
	button.custom_minimum_size.x = 150
	button.add_theme_font_size_override("font_size", 15)
	button.pressed.connect(callback)
	return button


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


func _make_button(value: String, min_height: float, background: Color, border: Color) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size = Vector2(0, min_height)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 16)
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
	style.content_margin_left = 12
	style.content_margin_top = 10
	style.content_margin_right = 12
	style.content_margin_bottom = 10
	return style


func _button_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(0)
	style.content_margin_left = 8
	style.content_margin_top = 5
	style.content_margin_right = 8
	style.content_margin_bottom = 5
	return style


func _divider(height: float) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = GOLD_DARK
	rect.custom_minimum_size = Vector2(0, height)
	return rect
