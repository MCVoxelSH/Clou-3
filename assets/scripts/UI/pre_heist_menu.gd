extends Control
## Vorbereitung vor dem Einbruch: Ziel, Fluchtfahrzeug, Komplizen und Werkzeuge.
## Die Auswahl wird vor dem Start der Missionsszene in Global gespeichert.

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

# Aktuell ist in der Test-Mission nur ein aktives Fahrzeug eingebunden.
const VEHICLES := [
	{
		"name": "Car Schlachters",
		"subtitle": "Verfügbares Fluchtfahrzeug",
		"path": "NavigationRegion3D/Clou2CustomMission/Outside/Car Schlachters",
		"description": "Das derzeit einzige aktive Fluchtfahrzeug in der Test-Mission."
	}
]

# IDs sind die tatsächlichen Node-Namen in burglar.tscn.
const TOOLS := [
	{"id": "Crowbar", "name": "Brecheisen", "description": "Für gewaltsames Öffnen und geeignete Schlösser."},
	{"id": "SolderingIron", "name": "Lötkolben", "description": "Für elektrische Anlagen und passende Materialien."},
	{"id": "Axe", "name": "Axt", "description": "Ein kräftiges Werkzeug für grobe Arbeiten."},
	{"id": "Drill", "name": "Bohrmaschine", "description": "Zum Bohren und für geeignete Materialien."},
	{"id": "Lockpick", "name": "Dietrich", "description": "Für Schlösser, bei denen Fingerspitzengefühl gefragt ist."},
	{"id": "HandDrill", "name": "Handbohrer", "description": "Ein handlicher Bohrer für passende Arbeiten."}
]

const BG := Color(0.025, 0.035, 0.055, 1.0)
const PANEL := Color(0.055, 0.075, 0.105, 0.98)
const PANEL_LIGHT := Color(0.085, 0.11, 0.15, 1.0)
const GOLD := Color(0.91, 0.72, 0.28, 1.0)
const GOLD_DARK := Color(0.50, 0.36, 0.13, 1.0)
const TEXT := Color(0.91, 0.91, 0.87, 1.0)
const MUTED := Color(0.62, 0.67, 0.72, 1.0)

var _leader: CharacterData
var _available_accomplices: Array[CharacterData] = []
var _selected_accomplices: Array[CharacterData] = []
var _character_grid = PagedGrid.new()
var _tool_selection: Dictionary = {}

var _selected_target := 0
var _selected_vehicle := 0
var _selected_tool_person := 0
var _tool_people: Array[CharacterData] = []

var _target_option: OptionButton
var _vehicle_option: OptionButton
var _target_description: Label
var _vehicle_description: Label
var _crew_grid: GridContainer
var _crew_page_label: Label
var _crew_count_label: Label
var _tool_person_option: OptionButton
var _tool_count_label: Label
var _tool_checks: Dictionary = {}
var _summary_target: Label
var _summary_vehicle: Label
var _summary_crew: Label
var _summary_tools: Label
var _status: Label
var _start_button: Button

var _preview_stage: Node3D
var _preview_model: Node3D
var _preview_name: Label
var _preview_stats: Label


func _ready() -> void:
	_leader = load(LEADER_RESOURCE) as CharacterData
	if _leader == null:
		push_error("Die Hauptfigur konnte nicht geladen werden: " + LEADER_RESOURCE)

	_load_accomplices()
	_character_grid.items_per_page = CHARACTERS_PER_PAGE
	_character_grid.set_items(_available_accomplices)

	if _leader != null:
		_tool_selection[_leader] = ["Crowbar"]

	_build_interface()
	_refresh_all()
	if _leader != null:
		_load_character_preview(_leader)


func _load_accomplices() -> void:
	_available_accomplices.clear()
	for data in CharacterData.load_playable():
		if data == null or data.resource_path == LEADER_RESOURCE:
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

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_bottom", 22)
	add_child(margin)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 13)
	margin.add_child(layout)

	var heading := VBoxContainer.new()
	heading.add_theme_constant_override("separation", 2)
	layout.add_child(heading)

	var title := _label("EINBRUCH PLANEN", 34, GOLD)
	heading.add_child(title)
	var subtitle := _label("Ziel festlegen  •  Fluchtfahrzeug wählen  •  Komplizen zusammenstellen  •  Werkzeuge verteilen", 15, MUTED)
	heading.add_child(subtitle)
	layout.add_child(_divider(2))

	var content := HBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 16)
	layout.add_child(content)

	var tabs := TabContainer.new()
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_theme_stylebox_override("panel", _panel_style(PANEL, GOLD_DARK))
	tabs.add_theme_color_override("font_color", TEXT)
	tabs.add_theme_color_override("font_selected_color", GOLD)
	tabs.add_theme_font_size_override("font_size", 17)
	content.add_child(tabs)

	tabs.add_child(_build_target_page())
	tabs.add_child(_build_vehicle_page())
	tabs.add_child(_build_crew_page())
	tabs.add_child(_build_tools_page())

	var summary_panel := PanelContainer.new()
	summary_panel.custom_minimum_size = Vector2(310, 0)
	summary_panel.add_theme_stylebox_override("panel", _panel_style(PANEL, GOLD_DARK))
	content.add_child(summary_panel)

	var summary := VBoxContainer.new()
	summary.add_theme_constant_override("separation", 10)
	summary_panel.add_child(summary)

	summary.add_child(_label("EINSATZÜBERSICHT", 21, GOLD))
	summary.add_child(_divider(1))
	summary.add_child(_label("EINBRUCHSZIEL", 12, GOLD))
	_summary_target = _label("", 16, TEXT)
	summary.add_child(_summary_target)
	summary.add_child(_label("FLUCHTFAHRZEUG", 12, GOLD))
	_summary_vehicle = _label("", 16, TEXT)
	summary.add_child(_summary_vehicle)
	summary.add_child(_label("KOMPLIZEN", 12, GOLD))
	_summary_crew = _label("", 15, TEXT)
	_summary_crew.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.add_child(_summary_crew)
	summary.add_child(_label("WERKZEUGE", 12, GOLD))
	_summary_tools = _label("", 15, TEXT)
	summary.add_child(_summary_tools)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	summary.add_child(spacer)

	var note := _label("Bis zu drei Werkzeuge pro Person.", 13, MUTED)
	summary.add_child(note)

	_start_button = _button("EINBRUCH VORBEREITEN", 52)
	_start_button.add_theme_font_size_override("font_size", 18)
	_start_button.pressed.connect(_start_mission)
	summary.add_child(_start_button)

	layout.add_child(_divider(1))
	var footer := HBoxContainer.new()
	layout.add_child(footer)
	_status = _label("Stelle deine Crew zusammen und verteile die Ausrüstung.", 13, MUTED)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(_status)

	var exit_button := _button("BEENDEN", 38)
	exit_button.custom_minimum_size.x = 130
	exit_button.pressed.connect(func() -> void:
		get_tree().quit()
	)
	footer.add_child(exit_button)


func _build_target_page() -> Control:
	var page := VBoxContainer.new()
	page.name = "Einbruchsziel"
	page.add_theme_constant_override("separation", 16)
	page.add_child(_page_heading("ZIELGEBÄUDE AUSWÄHLEN", "Wo soll der Einbruch stattfinden?"))

	_target_option = OptionButton.new()
	_target_option.custom_minimum_size.y = 46
	_target_option.add_theme_font_size_override("font_size", 18)
	for entry in TARGETS:
		_target_option.add_item(entry["name"] + "  —  " + entry["subtitle"])
	_target_option.item_selected.connect(_on_target_selected)
	page.add_child(_target_option)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style(PANEL_LIGHT, GOLD_DARK))
	page.add_child(panel)
	_target_description = _label("", 17, TEXT)
	_target_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(_target_description)

	var hint := _label("Das ausgewählte Ziel wird als burglary_target an die Mission übergeben.", 14, MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(hint)
	return page


func _build_vehicle_page() -> Control:
	var page := VBoxContainer.new()
	page.name = "Fluchtfahrzeug"
	page.add_theme_constant_override("separation", 16)
	page.add_child(_page_heading("FLUCHTFAHRZEUG AUSWÄHLEN", "Womit kommt die Crew zum Einbruch und womit verschwindet sie wieder?"))

	_vehicle_option = OptionButton.new()
	_vehicle_option.custom_minimum_size.y = 46
	_vehicle_option.add_theme_font_size_override("font_size", 18)
	for entry in VEHICLES:
		_vehicle_option.add_item(entry["name"] + "  —  " + entry["subtitle"])
	_vehicle_option.item_selected.connect(_on_vehicle_selected)
	page.add_child(_vehicle_option)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style(PANEL_LIGHT, GOLD_DARK))
	page.add_child(panel)
	_vehicle_description = _label("", 17, TEXT)
	_vehicle_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(_vehicle_description)

	var hint := _label("In der aktuellen Test-Mission ist ein aktives Fluchtfahrzeug eingebunden. Weitere Fahrzeuge können später hier ergänzt werden.", 14, MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(hint)
	return page


func _build_crew_page() -> Control:
	var page := HBoxContainer.new()
	page.name = "Komplizen"
	page.add_theme_constant_override("separation", 14)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 10)
	page.add_child(left)

	left.add_child(_page_heading("KOMPLIZEN AUSWÄHLEN", "Matt Tucker ist fest gesetzt. Du kannst bis zu drei weitere Personen mitnehmen."))
	_crew_count_label = _label("", 15, GOLD)
	left.add_child(_crew_count_label)

	_crew_grid = GridContainer.new()
	_crew_grid.columns = 3
	_crew_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_crew_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_crew_grid.add_theme_constant_override("h_separation", 8)
	_crew_grid.add_theme_constant_override("v_separation", 8)
	left.add_child(_crew_grid)

	var page_controls := HBoxContainer.new()
	page_controls.add_theme_constant_override("separation", 8)
	left.add_child(page_controls)

	var previous := _button("VORHERIGE", 38)
	previous.custom_minimum_size.x = 120
	previous.pressed.connect(_previous_character_page)
	page_controls.add_child(previous)

	_crew_page_label = _label("", 14, MUTED)
	_crew_page_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_crew_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page_controls.add_child(_crew_page_label)

	var next := _button("NÄCHSTE", 38)
	next.custom_minimum_size.x = 120
	next.pressed.connect(_next_character_page)
	page_controls.add_child(next)

	var preview_panel := PanelContainer.new()
	preview_panel.custom_minimum_size = Vector2(290, 0)
	preview_panel.add_theme_stylebox_override("panel", _panel_style(PANEL_LIGHT, GOLD_DARK))
	page.add_child(preview_panel)

	var preview_layout := VBoxContainer.new()
	preview_layout.add_theme_constant_override("separation", 8)
	preview_panel.add_child(preview_layout)

	_preview_name = _label("Matt Tucker", 19, GOLD)
	preview_layout.add_child(_preview_name)
	_create_preview(preview_layout)
	_preview_stats = _label("", 13, MUTED)
	_preview_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview_layout.add_child(_preview_stats)
	preview_layout.add_child(_label("Matt ist immer Teil der Crew.", 13, MUTED))

	return page


func _build_tools_page() -> Control:
	var page := VBoxContainer.new()
	page.name = "Werkzeuge"
	page.add_theme_constant_override("separation", 12)
	page.add_child(_page_heading("WERKZEUGE VERTEILEN", "Wähle eine Person und weise ihr bis zu drei Werkzeuge zu."))

	var person_row := HBoxContainer.new()
	person_row.add_theme_constant_override("separation", 10)
	page.add_child(person_row)
	person_row.add_child(_label("PERSON", 13, GOLD))

	_tool_person_option = OptionButton.new()
	_tool_person_option.custom_minimum_size = Vector2(260, 42)
	_tool_person_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tool_person_option.add_theme_font_size_override("font_size", 16)
	_tool_person_option.item_selected.connect(_on_tool_person_selected)
	person_row.add_child(_tool_person_option)

	_tool_count_label = _label("", 14, GOLD)
	person_row.add_child(_tool_count_label)

	var panel := PanelContainer.new()
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _panel_style(PANEL_LIGHT, GOLD_DARK))
	page.add_child(panel)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 15)
	panel.add_child(grid)

	_tool_checks.clear()
	for entry in TOOLS:
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 2)

		var check := CheckButton.new()
		check.text = entry["name"]
		check.custom_minimum_size.y = 40
		check.add_theme_color_override("font_color", TEXT)
		check.add_theme_color_override("font_hover_color", GOLD)
		check.add_theme_font_size_override("font_size", 17)
		check.toggled.connect(_on_tool_toggled.bind(entry["id"]))
		column.add_child(check)

		var description := _label(entry["description"], 12, MUTED)
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(description)
		grid.add_child(column)
		_tool_checks[entry["id"]] = check

	var hint := _label("Es werden die vorhandenen 3D-Item-Nodes in der Tasche verwendet. Nicht ausgewählte Werkzeuge werden vor Missionsbeginn entfernt.", 13, MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(hint)
	return page


func _create_preview(parent: VBoxContainer) -> void:
	var container := SubViewportContainer.new()
	container.custom_minimum_size = Vector2(250, 300)
	container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(container)

	var viewport := SubViewport.new()
	viewport.size = Vector2i(500, 600)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.transparent_bg = false
	container.add_child(viewport)

	_preview_stage = Node3D.new()
	viewport.add_child(_preview_stage)

	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.035, 0.05, 0.075, 1.0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.72, 0.75, 0.82, 1.0)
	environment.ambient_light_energy = 0.8

	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	_preview_stage.add_child(world_environment)

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 4.6
	camera.position = Vector3(0.0, 1.2, 5.2)
	camera.look_at(Vector3(0.0, 1.0, 0.0), Vector3.UP)
	_preview_stage.add_child(camera)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-32.0, -25.0, 0.0)
	light.light_energy = 2.0
	_preview_stage.add_child(light)


func _load_character_preview(data: CharacterData) -> void:
	if _preview_name == null:
		return

	_preview_name.text = data.display_name
	_preview_stats.text = "Geschwindigkeit: %.1f\nTragfähigkeit: %.0f\nFähigkeiten: %d / %d / %d" % [
		data.speed,
		data.max_capacity,
		data.skills[0],
		data.skills[1],
		data.skills[2]
	]

	if is_instance_valid(_preview_model):
		_preview_stage.remove_child(_preview_model)
		_preview_model.free()
		_preview_model = null

	if data.model == null:
		return

	var model := data.model.instantiate()
	if model is Node3D:
		_preview_model = model
		_preview_stage.add_child(_preview_model)
		_preview_model.scale = Vector3(10.0, 10.0, 10.0)
		_preview_model.position.y -= 0.3
		_preview_model.rotation.y = deg_to_rad(90.0)


func _refresh_all() -> void:
	_target_option.select(_selected_target)
	_vehicle_option.select(_selected_vehicle)
	_target_description.text = TARGETS[_selected_target]["description"]
	_vehicle_description.text = VEHICLES[_selected_vehicle]["description"]
	_refresh_crew_grid()
	_refresh_tool_people()
	_refresh_tool_choices()
	_refresh_summary()


func _refresh_crew_grid() -> void:
	for child in _crew_grid.get_children():
		_crew_grid.remove_child(child)
		child.free()

	for data in _character_grid.get_current_page_items():
		var button := _button("%s\nTempo %.1f  •  Traglast %.0f" % [
			data.display_name, data.speed, data.max_capacity
		], 72)
		button.toggle_mode = true
		button.custom_minimum_size.x = 160
		button.add_theme_font_size_override("font_size", 14)
		button.button_pressed = _selected_accomplices.has(data)
		button.pressed.connect(_toggle_accomplice.bind(data))
		_crew_grid.add_child(button)

	if _crew_grid.get_child_count() == 0:
		_crew_grid.add_child(_label("Keine spielbaren Komplizen gefunden.", 14, MUTED))

	_crew_count_label.text = "Ausgewählt: %d / %d Komplizen" % [
		_selected_accomplices.size(), MAX_ACCOMPLICES
	]
	_crew_page_label.text = "Seite %d / %d" % [
		_character_grid.get_current_page_number(),
		maxi(_character_grid.get_page_count(), 1)
	]


func _refresh_tool_people() -> void:
	_tool_people.clear()
	if _leader != null:
		_tool_people.append(_leader)
	_tool_people.append_array(_selected_accomplices)

	_tool_person_option.clear()
	for data in _tool_people:
		_tool_person_option.add_item(data.display_name)

	_selected_tool_person = clampi(_selected_tool_person, 0, maxi(_tool_people.size() - 1, 0))
	if not _tool_people.is_empty():
		_tool_person_option.select(_selected_tool_person)


func _refresh_tool_choices() -> void:
	if _tool_people.is_empty():
		return

	var data: CharacterData = _tool_people[_selected_tool_person]
	var selected := _get_tools(data)

	for entry in TOOLS:
		var check: CheckButton = _tool_checks[entry["id"]]
		check.set_block_signals(true)
		check.button_pressed = selected.has(entry["id"])
		check.set_block_signals(false)

	_tool_count_label.text = "%d / %d ausgewählt" % [selected.size(), MAX_TOOLS_PER_PERSON]


func _refresh_summary() -> void:
	_summary_target.text = TARGETS[_selected_target]["name"]
	_summary_vehicle.text = VEHICLES[_selected_vehicle]["name"]

	var names: Array[String] = []
	for data in _selected_crew():
		names.append(data.display_name)
	_summary_crew.text = ", ".join(names)

	var tool_count := 0
	for data in _selected_crew():
		tool_count += _get_tools(data).size()
	_summary_tools.text = "%d Werkzeuge für %d Personen" % [tool_count, names.size()]
	_start_button.disabled = _leader == null or TARGETS.is_empty() or VEHICLES.is_empty()


func _on_target_selected(index: int) -> void:
	_selected_target = index
	_refresh_summary()


func _on_vehicle_selected(index: int) -> void:
	_selected_vehicle = index
	_refresh_summary()


func _toggle_accomplice(data: CharacterData) -> void:
	if _selected_accomplices.has(data):
		_selected_accomplices.erase(data)
		_tool_selection.erase(data)
	else:
		if _selected_accomplices.size() >= MAX_ACCOMPLICES:
			_set_status("Du kannst höchstens drei Komplizen mitnehmen.")
			_refresh_crew_grid()
			return
		_selected_accomplices.append(data)
		_tool_selection[data] = []

	_selected_tool_person = 0
	_refresh_all()
	if _selected_accomplices.has(data):
		_load_character_preview(data)
	elif _leader != null:
		_load_character_preview(_leader)


func _previous_character_page() -> void:
	if _character_grid.previous_page():
		_refresh_crew_grid()


func _next_character_page() -> void:
	if _character_grid.next_page():
		_refresh_crew_grid()


func _on_tool_person_selected(index: int) -> void:
	_selected_tool_person = index
	_refresh_tool_choices()


func _on_tool_toggled(pressed: bool, tool_id: String) -> void:
	if _tool_people.is_empty():
		return

	var data: CharacterData = _tool_people[_selected_tool_person]
	var selected := _get_tools(data)

	if pressed:
		if selected.size() >= MAX_TOOLS_PER_PERSON:
			var check: CheckButton = _tool_checks[tool_id]
			check.set_block_signals(true)
			check.button_pressed = false
			check.set_block_signals(false)
			_set_status("Pro Person sind maximal drei Werkzeuge erlaubt.")
			return
		if not selected.has(tool_id):
			selected.append(tool_id)
	else:
		selected.erase(tool_id)

	_tool_selection[data] = selected
	_refresh_tool_choices()
	_refresh_summary()


func _get_tools(data: CharacterData) -> Array:
	if not _tool_selection.has(data):
		_tool_selection[data] = []
	return _tool_selection[data]


func _selected_crew() -> Array[CharacterData]:
	var crew: Array[CharacterData] = []
	if _leader != null:
		crew.append(_leader)
	crew.append_array(_selected_accomplices)
	return crew


func _start_mission() -> void:
	if _leader == null:
		_set_status("Die Hauptfigur konnte nicht geladen werden.")
		return

	var packed := load(MISSION_SCENE) as PackedScene
	if packed == null:
		_set_status("Die Missionsszene konnte nicht geladen werden.")
		return

	var mission := packed.instantiate() as Node3D
	if mission == null:
		_set_status("Die Missionsszene hat keinen Node3D-Root.")
		return

	var target_path: String = TARGETS[_selected_target]["path"]
	var vehicle_path: String = VEHICLES[_selected_vehicle]["path"]
	var target := mission.get_node_or_null(target_path)
	var vehicle := mission.get_node_or_null(vehicle_path) as Node3D

	if target == null or vehicle == null:
		mission.free()
		_set_status("Das gewählte Ziel oder Fahrzeug ist in der Missionsszene nicht vorhanden.")
		return

	# Die Auswahl muss vor add_child() gesetzt werden, damit _ready() sie sieht.
	mission.set("burglary_target", NodePath(target_path))
	mission.set("selected_car", vehicle)

	Global.crew.clear()
	Global.crew.append_array(_selected_crew())
	Global.crew_tools.clear()
	for data in Global.crew:
		Global.crew_tools.append(_get_tools(data).duplicate())

	Global.execute_plan = false
	Global.load_replay = false

	# Die Mission hat vier vorbereitete Slots: Hauptfigur plus drei Komplizen.
	for slot in range(4):
		var burglar := mission.get_node_or_null("Burglar%d" % (slot + 1))
		if burglar != null:
			burglar.set("slot", slot)

	_start_button.disabled = true
	_set_status("Mission wird vorbereitet ...")

	var tree := get_tree()
	var previous_scene := tree.current_scene

	# Die Autoloads und die Kind-Skripte der Mission greifen in _ready()
	# auf Global.control zu. Deshalb vor add_child() setzen.
	Global.control = mission

	tree.root.add_child(mission)
	tree.current_scene = mission
	if previous_scene != null:
		previous_scene.queue_free()


func _set_status(message: String) -> void:
	if _status != null:
		_status.text = message


func _page_heading(title_text: String, description_text: String) -> VBoxContainer:
	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 3)
	block.add_child(_label(title_text, 21, GOLD))
	var description := _label(description_text, 14, MUTED)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	block.add_child(description)
	return block


func _label(value: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


func _button(value: String, min_height: float) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size = Vector2(0, min_height)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_color_override("font_color", TEXT)
	button.add_theme_color_override("font_hover_color", GOLD)
	button.add_theme_stylebox_override("normal", _panel_style(PANEL_LIGHT, GOLD_DARK))
	button.add_theme_stylebox_override("hover", _panel_style(Color(0.12, 0.15, 0.19, 1.0), GOLD))
	button.add_theme_stylebox_override("pressed", _panel_style(Color(0.18, 0.15, 0.085, 1.0), GOLD))
	button.add_theme_stylebox_override("focus", _panel_style(PANEL_LIGHT, GOLD))
	return button


func _panel_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(3)
	style.content_margin_left = 12
	style.content_margin_top = 10
	style.content_margin_right = 12
	style.content_margin_bottom = 10
	return style


func _divider(height: float) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = GOLD_DARK
	rect.custom_minimum_size = Vector2(0, height)
	return rect
