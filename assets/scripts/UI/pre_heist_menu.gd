extends Control
## Einsatzplanung im Inventarprinzip:
## Vier feste Crew-Plätze, ein Komplizen-Grid und eine gemeinsame Werkzeugleiste.

const MISSION_SCENE := "res://assets/Scenes/Missions/Test Scene.tscn"
const LEADER_RESOURCE := "res://data/characters/Hero_2777.tres"
const PagedGrid = preload("res://assets/scripts/UI/paged_grid.gd")

const CREW_SIZE := 4
const MAX_TOOLS_PER_PERSON := 3
const CHARACTERS_PER_PAGE := 12
const CHARACTER_GRID_COLUMNS := 6

# Die Charakteranimationen verwenden dieselbe Take-001-Zeitachse wie character.gd.
const ANIMATION_FPS := 24.0
const MOVE_START_FRAME := 6.0
const MOVE_LOOP_START_FRAME := 4.0
const MOVE_END_FRAME := 19.0
const PREVIEW_ANIMATION_SPEED := 0.8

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

const VEHICLES := [
	{
		"name": "Car Schlachters",
		"subtitle": "Verfügbares Fluchtfahrzeug",
		"path": "NavigationRegion3D/Clou2CustomMission/Outside/Car Schlachters",
		"description": "Das derzeit einzige aktive Fluchtfahrzeug in der Test-Mission."
	}
]

const TOOLS := [
	{
		"id": "Crowbar",
		"name": "Brecheisen",
		"scene": "res://assets/Scenes/Items/Tools/Inventory Item/Crowbar.tscn"
	},
	{
		"id": "SolderingIron",
		"name": "Lötkolben",
		"scene": "res://assets/Scenes/Items/Tools/Inventory Item/soldering_iron.tscn"
	},
	{
		"id": "Axe",
		"name": "Axt",
		"scene": "res://assets/Scenes/Items/Tools/Inventory Item/Axe.tscn"
	},
	{
		"id": "Drill",
		"name": "Bohrmaschine",
		"scene": "res://assets/Scenes/Items/Tools/Inventory Item/drill.tscn"
	},
	{
		"id": "Lockpick",
		"name": "Dietrich",
		"scene": "res://assets/Scenes/Items/Tools/Inventory Item/lockpick.tscn"
	},
	{
		"id": "HandDrill",
		"name": "Handbohrer",
		"scene": "res://assets/Scenes/Items/Tools/Inventory Item/hand_drill.tscn"
	}
]

const BG := Color(0.018, 0.025, 0.027, 1.0)
const PANEL := Color(0.035, 0.043, 0.037, 0.98)
const PANEL_ALT := Color(0.075, 0.073, 0.052, 1.0)
const GOLD := Color(0.91, 0.75, 0.31, 1.0)
const GOLD_DARK := Color(0.49, 0.37, 0.14, 1.0)
const TEXT := Color(0.94, 0.89, 0.71, 1.0)
const MUTED := Color(0.68, 0.64, 0.48, 1.0)
const GREEN := Color(0.15, 0.39, 0.19, 1.0)
const RED := Color(0.43, 0.13, 0.10, 1.0)


class ToolInventoryButton extends Button:
	var controller: Node
	var tool_id := ""
	var count_label: Label

	func _get_drag_data(_at_position: Vector2) -> Variant:
		if not is_instance_valid(controller):
			return null
		if not bool(controller.call("_has_available_tool", tool_id)):
			return null

		var preview := Label.new()
		preview.text = String(controller.call("_tool_display_name", tool_id))
		preview.add_theme_color_override("font_color", Color(0.91, 0.75, 0.31, 1.0))
		preview.add_theme_font_size_override("font_size", 16)
		set_drag_preview(preview)

		return {
			"kind": "player_inventory_tool",
			"tool_id": tool_id
		}


class ToolDropSlot extends PanelContainer:
	var controller: Node
	var crew_index := 0
	var tool_index := 0
	var icon: TextureRect
	var caption: Label
	var remove_button: Button

	func _can_drop_data(_at_position: Vector2, payload: Variant) -> bool:
		if not is_instance_valid(controller):
			return false
		return bool(controller.call("_can_drop_tool", crew_index, tool_index, payload))

	func _drop_data(_at_position: Vector2, payload: Variant) -> void:
		if not is_instance_valid(controller) or typeof(payload) != TYPE_DICTIONARY:
			return

		var drag_data: Dictionary = payload
		controller.call(
			"_assign_tool",
			crew_index,
			tool_index,
			String(drag_data.get("tool_id", ""))
		)


var _leader: CharacterData
var _available_accomplices: Array[CharacterData] = []
var _crew_slots: Array[CharacterData] = []
var _crew_tool_slots: Array = []

var _character_grid = PagedGrid.new()
var _editing_crew_slot := -1
var _active_crew_index := 0
var _selected_target := 0
var _selected_vehicle := 0

var _animated_previews: Array[Dictionary] = []
var _tool_preview_textures: Dictionary = {}
var _tool_inventory_buttons: Dictionary = {}

var _crew_card_buttons: Array[Button] = []
var _crew_preview_holders: Array[Control] = []
var _crew_preview_data: Array[CharacterData] = []
var _crew_name_labels: Array[Label] = []
var _crew_stats_labels: Array[Label] = []
var _crew_remove_buttons: Array[Button] = []

var _crew_tool_headers: Array[Label] = []
var _tool_drop_slots: Array = []

var _target_button: Button
var _vehicle_button: Button
var _inventory_header: Label
var _status: Label
var _start_button: Button

var _modal_overlay: ColorRect
var _modal_body: VBoxContainer
var _modal_footer: HBoxContainer
var _character_grid_container: GridContainer
var _character_page_label: Label


func _ready() -> void:
	_leader = load(LEADER_RESOURCE) as CharacterData
	if _leader == null:
		push_error("Die Hauptfigur konnte nicht geladen werden: " + LEADER_RESOURCE)

	_crew_slots.resize(CREW_SIZE)
	_crew_slots[0] = _leader

	for i in range(CREW_SIZE):
		_crew_tool_slots.append(["", "", ""])

	_load_accomplices()
	_character_grid.items_per_page = CHARACTERS_PER_PAGE
	_character_grid.set_items(_available_accomplices, true)

	_build_interface()
	PlayerInventory.inventory_changed.connect(_on_player_inventory_changed)
	_refresh_all()


func _process(delta: float) -> void:
	# Die Figuren laufen in den SubViewports auf derselben Take-001-Zeitachse
	# wie die Charaktere in der Mission. Das Looping entspricht dem move-Clip.
	for i in range(_animated_previews.size() - 1, -1, -1):
		var preview: Dictionary = _animated_previews[i]
		var player := preview.get("player") as AnimationPlayer

		if not is_instance_valid(player):
			_animated_previews.remove_at(i)
			continue

		player.advance(delta * PREVIEW_ANIMATION_SPEED)

		var end_position := MOVE_END_FRAME / ANIMATION_FPS
		if player.current_animation_position >= end_position:
			player.seek(MOVE_LOOP_START_FRAME / ANIMATION_FPS, true)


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
	margin.add_theme_constant_override("margin_top", 17)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_bottom", 17)
	add_child(margin)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 9)
	margin.add_child(layout)

	_build_header(layout)
	_build_target_and_vehicle_row(layout)
	_build_crew_row(layout)
	_build_assignment_grid(layout)
	_build_player_inventory_row(layout)
	_build_footer(layout)


func _build_header(parent: VBoxContainer) -> void:
	var header := HBoxContainer.new()
	parent.add_child(header)

	var title := _label("DER CLOU! 2.2", 25, GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var subtitle := _label("EINBRUCHSVORBEREITUNG", 17, TEXT)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header.add_child(subtitle)

	parent.add_child(_divider(2))


func _build_target_and_vehicle_row(parent: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)

	_target_button = _make_button("", 66, PANEL_ALT, GOLD_DARK)
	_target_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_target_button.pressed.connect(_open_target_grid)
	row.add_child(_target_button)

	_vehicle_button = _make_button("", 66, PANEL_ALT, GOLD_DARK)
	_vehicle_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vehicle_button.pressed.connect(_open_vehicle_grid)
	row.add_child(_vehicle_button)


func _build_crew_row(parent: VBoxContainer) -> void:
	var heading := HBoxContainer.new()
	parent.add_child(heading)

	var title := _label("EINBRECHER", 16, GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)

	var instruction := _label(
		"Freie Plätze öffnen die Komplizenauswahl. Ein Klick auf eine besetzte Karte wählt den Einbrecher.",
		12,
		MUTED
	)
	instruction.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	heading.add_child(instruction)

	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)

	for crew_index in range(CREW_SIZE):
		var card := Button.new()
		card.custom_minimum_size = Vector2(0, 205)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.toggle_mode = true
		card.add_theme_stylebox_override("normal", _button_style(PANEL, GOLD_DARK))
		card.add_theme_stylebox_override("hover", _button_style(PANEL_ALT, GOLD))
		card.add_theme_stylebox_override("pressed", _button_style(Color(0.16, 0.14, 0.075, 1.0), GOLD))
		card.add_theme_stylebox_override("focus", _button_style(PANEL, GOLD))

		var content := VBoxContainer.new()
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content.offset_left = 7
		content.offset_top = 5
		content.offset_right = -7
		content.offset_bottom = -5
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_theme_constant_override("separation", 4)
		card.add_child(content)

		var preview_holder := CenterContainer.new()
		preview_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
		preview_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(preview_holder)

		if _crew_slots[crew_index] == null:
			var placeholder := _label("＋", 42, MUTED)
			placeholder.mouse_filter = Control.MOUSE_FILTER_IGNORE
			preview_holder.add_child(placeholder)

		var name_row := HBoxContainer.new()
		name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(name_row)

		var name_label := _label("", 15, GOLD)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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

		var stats_label := _label("", 11, MUTED)
		stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stats_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(stats_label)

		card.pressed.connect(_on_crew_card_pressed.bind(crew_index))
		row.add_child(card)

		_crew_card_buttons.append(card)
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

	var title := _label("WERKZEUGE ZUTEILEN", 16, GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)

	var subtitle := _label("Drei Plätze pro Einbrecher · Werkzeuge können auf alle vier verteilt werden", 12, MUTED)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	heading.add_child(subtitle)

	var columns := GridContainer.new()
	columns.columns = CREW_SIZE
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
			slot.custom_minimum_size = Vector2(0, 106)
			slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			slot.add_theme_stylebox_override("panel", _panel_style(PANEL, GOLD_DARK))
			slot.mouse_filter = Control.MOUSE_FILTER_STOP

			var slot_layout := VBoxContainer.new()
			slot_layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slot_layout.add_theme_constant_override("separation", 2)
			slot.add_child(slot_layout)

			var icon := TextureRect.new()
			icon.custom_minimum_size = Vector2(62, 45)
			icon.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slot_layout.add_child(icon)

			var caption := _label("FREI", 10, MUTED)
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

			slot.icon = icon
			slot.caption = caption
			slot.remove_button = remove_button

			slot_row.add_child(slot)
			slots_for_crew.append(slot)

		_tool_drop_slots.append(slots_for_crew)


func _build_player_inventory_row(parent: VBoxContainer) -> void:
	var panel := _make_panel(Color(0.105, 0.092, 0.055, 1.0))
	panel.custom_minimum_size.y = 165
	parent.add_child(panel)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 5)
	panel.add_child(layout)

	_inventory_header = _label("SPIELERINVENTAR", 15, GOLD)
	layout.add_child(_inventory_header)

	var hint := _label(
		"Ziehe ein Werkzeug auf einen der zwölf Plätze. Die Zahl zeigt den freien Bestand / Gesamtbestand.",
		11,
		MUTED
	)
	layout.add_child(hint)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_child(scroll)

	var tool_row := HBoxContainer.new()
	tool_row.add_theme_constant_override("separation", 8)
	tool_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(tool_row)

	for entry in TOOLS:
		var button := ToolInventoryButton.new()
		button.controller = self
		button.tool_id = entry["id"]
		button.custom_minimum_size = Vector2(145, 105)
		button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		button.add_theme_stylebox_override("normal", _button_style(PANEL_ALT, GOLD_DARK))
		button.add_theme_stylebox_override("hover", _button_style(Color(0.16, 0.14, 0.075, 1.0), GOLD))
		button.add_theme_stylebox_override("pressed", _button_style(Color(0.19, 0.16, 0.085, 1.0), GOLD))
		button.add_theme_stylebox_override("disabled", _button_style(Color(0.045, 0.05, 0.04, 1.0), Color(0.24, 0.22, 0.15, 1.0)))

		var card_layout := VBoxContainer.new()
		card_layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		card_layout.offset_left = 4
		card_layout.offset_top = 4
		card_layout.offset_right = -4
		card_layout.offset_bottom = -4
		card_layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_layout.add_theme_constant_override("separation", 1)
		button.add_child(card_layout)

		_create_tool_preview(
			card_layout,
			entry["id"],
			Vector2(130, 67)
		)

		var tool_name := _label(entry["name"], 11, TEXT)
		tool_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tool_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_layout.add_child(tool_name)

		var count_label := _label("", 10, GOLD)
		count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		count_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_layout.add_child(count_label)

		button.count_label = count_label
		tool_row.add_child(button)

		_tool_inventory_buttons[entry["id"]] = button


func _build_footer(parent: VBoxContainer) -> void:
	parent.add_child(_divider(1))

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	parent.add_child(footer)

	_status = _label("Wähle die Crew und verteile die vorhandenen Werkzeuge.", 12, MUTED)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(_status)

	var cancel_button := _make_button("✕  ABBRECHEN", 42, RED, GOLD_DARK)
	cancel_button.custom_minimum_size.x = 150
	cancel_button.pressed.connect(_abort_plan)
	footer.add_child(cancel_button)

	_start_button = _make_button("✓  EINBRUCH", 42, GREEN, GOLD)
	_start_button.custom_minimum_size.x = 165
	_start_button.pressed.connect(_start_mission)
	footer.add_child(_start_button)


func _refresh_all() -> void:
	_refresh_target_and_vehicle()
	_refresh_crew_cards()
	_refresh_tool_slots()
	_refresh_tool_inventory()
	_refresh_start_button()


func _refresh_target_and_vehicle() -> void:
	if _target_button != null:
		_target_button.text = "EINBRUCHSZIEL\n" + TARGETS[_selected_target]["name"]
	if _vehicle_button != null:
		_vehicle_button.text = "FLUCHTFAHRZEUG\n" + VEHICLES[_selected_vehicle]["name"]


func _refresh_crew_cards() -> void:
	for crew_index in range(CREW_SIZE):
		var data: CharacterData = _crew_slots[crew_index]
		var card: Button = _crew_card_buttons[crew_index]
		var preview_holder: Control = _crew_preview_holders[crew_index]

		card.button_pressed = crew_index == _active_crew_index

		if data != _crew_preview_data[crew_index]:
			for child in preview_holder.get_children():
				preview_holder.remove_child(child)
				child.queue_free()

			if data != null:
				_create_character_preview(
					preview_holder,
					data,
					Vector2(150, 145)
				)
			else:
				var empty_label := _label("＋", 42, MUTED)
				preview_holder.add_child(empty_label)

			_crew_preview_data[crew_index] = data

		if data != null:
			_crew_name_labels[crew_index].text = data.display_name
			_crew_stats_labels[crew_index].text = "Tempo %.1f  ·  Traglast %.0f" % [
				data.speed,
				data.max_capacity
			]
		elif crew_index == 0:
			_crew_name_labels[crew_index].text = "Matt Tucker fehlt"
			_crew_stats_labels[crew_index].text = "Hauptfigur konnte nicht geladen werden"
		else:
			_crew_name_labels[crew_index].text = "KOMPLIZE %d AUSWÄHLEN" % crew_index
			_crew_stats_labels[crew_index].text = "Freier Crew-Platz"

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
			_crew_tool_headers[crew_index].text = "KOMPLIZE %d (FREI)" % crew_index
			_crew_tool_headers[crew_index].add_theme_color_override("font_color", MUTED)

		for tool_index in range(MAX_TOOLS_PER_PERSON):
			var slot: ToolDropSlot = _tool_drop_slots[crew_index][tool_index]
			var tool_id := String(_crew_tool_slots[crew_index][tool_index])

			slot.icon.texture = _tool_preview_textures.get(tool_id) as Texture2D
			slot.icon.visible = tool_id != ""
			slot.caption.text = _tool_display_name(tool_id) if tool_id != "" else (
				"Komplize wählen" if data == null else "FREI"
			)
			slot.caption.add_theme_color_override(
				"font_color",
				TEXT if tool_id != "" else MUTED
			)
			slot.remove_button.visible = tool_id != ""
			slot.mouse_filter = (
				Control.MOUSE_FILTER_STOP if data != null else Control.MOUSE_FILTER_IGNORE
			)


func _refresh_tool_inventory() -> void:
	var assigned_counts := _get_assigned_tool_counts()

	for entry in TOOLS:
		var tool_id: String = entry["id"]
		var button: ToolInventoryButton = _tool_inventory_buttons[tool_id]
		var owned_count := PlayerInventory.get_tool_count(tool_id)
		var available_count := maxi(owned_count - int(assigned_counts.get(tool_id, 0)), 0)

		button.visible = owned_count > 0
		button.disabled = available_count <= 0
		button.count_label.text = "%d frei / %d" % [
			available_count,
			owned_count
		]

	if _inventory_header != null:
		var active_person: CharacterData = _crew_slots[_active_crew_index]
		var active_name := active_person.display_name if active_person != null else "kein Einbrecher ausgewählt"
		_inventory_header.text = "SPIELERINVENTAR  ·  ZUTEILUNG FÜR %s  ·  %d WERKZEUGTYPEN" % [
			active_name.to_upper(),
			PlayerInventory.get_owned_tool_ids().size()
		]


func _refresh_start_button() -> void:
	if _start_button != null:
		_start_button.disabled = _leader == null or _crew_slots[0] == null


func _on_crew_card_pressed(crew_index: int) -> void:
	if crew_index < 0 or crew_index >= CREW_SIZE:
		return

	if _crew_slots[crew_index] == null:
		if crew_index > 0:
			_open_character_grid(crew_index)
		return

	_active_crew_index = crew_index
	_refresh_crew_cards()
	_refresh_tool_slots()
	_refresh_tool_inventory()
	_set_status("Werkzeuge für %s ausgewählt. Du kannst sie unten auf jeden Crew-Platz ziehen." % (
		_crew_slots[crew_index].display_name
	))


func _remove_accomplice(crew_index: int) -> void:
	if crew_index <= 0 or crew_index >= CREW_SIZE:
		return

	_crew_slots[crew_index] = null
	_crew_tool_slots[crew_index] = ["", "", ""]

	if _active_crew_index == crew_index:
		_active_crew_index = 0

	_refresh_all()
	_set_status("Komplize entfernt. Die zugewiesenen Werkzeuge sind wieder verfügbar.")


func _open_target_grid() -> void:
	_show_modal("EINBRUCHSZIEL AUSWÄHLEN", Vector2(1100, 520))

	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_modal_body.add_child(grid)

	for index in range(TARGETS.size()):
		var entry: Dictionary = TARGETS[index]
		var button := _make_button(
			entry["name"] + "\n" + entry["subtitle"] + "\n\n" + entry["description"],
			180,
			PANEL_ALT,
			GOLD_DARK if index != _selected_target else GOLD
		)
		button.custom_minimum_size.x = 300
		button.add_theme_font_size_override("font_size", 15)
		button.pressed.connect(_select_target.bind(index))
		grid.add_child(button)

	_add_modal_close_button()


func _select_target(index: int) -> void:
	if index < 0 or index >= TARGETS.size():
		return

	_selected_target = index
	_close_modal()
	_refresh_target_and_vehicle()
	_set_status("Einbruchsziel: " + TARGETS[index]["name"])


func _open_vehicle_grid() -> void:
	_show_modal("FLUCHTFAHRZEUG AUSWÄHLEN", Vector2(900, 440))

	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	_modal_body.add_child(grid)

	for index in range(VEHICLES.size()):
		var entry: Dictionary = VEHICLES[index]
		var button := _make_button(
			entry["name"] + "\n" + entry["subtitle"] + "\n\n" + entry["description"],
			170,
			PANEL_ALT,
			GOLD_DARK if index != _selected_vehicle else GOLD
		)
		button.custom_minimum_size.x = 300
		button.pressed.connect(_select_vehicle.bind(index))
		grid.add_child(button)

	_add_modal_close_button()


func _select_vehicle(index: int) -> void:
	if index < 0 or index >= VEHICLES.size():
		return

	_selected_vehicle = index
	_close_modal()
	_refresh_target_and_vehicle()
	_set_status("Fluchtfahrzeug: " + VEHICLES[index]["name"])


func _open_character_grid(crew_index: int) -> void:
	if crew_index <= 0 or crew_index >= CREW_SIZE:
		return

	_character_grid.set_items(_available_accomplices, true)

	_show_modal(
		"KOMPLIZEN AUSWÄHLEN · PLATZ %d" % crew_index,
		Vector2(1580, 890)
	)
	# _show_modal() schließt ein eventuell offenes Fenster und setzt dessen Zustand zurück.
	_editing_crew_slot = crew_index

	_modal_body.add_child(_label(
		"Wähle genau einen Komplizen für diesen Platz. Bereits in der Crew befindliche Personen sind nicht erneut verfügbar.",
		13,
		TEXT
	))

	_character_grid_container = GridContainer.new()
	_character_grid_container.columns = CHARACTER_GRID_COLUMNS
	_character_grid_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_character_grid_container.add_theme_constant_override("h_separation", 7)
	_character_grid_container.add_theme_constant_override("v_separation", 7)
	_modal_body.add_child(_character_grid_container)

	var page_controls := HBoxContainer.new()
	page_controls.add_theme_constant_override("separation", 8)
	_modal_body.add_child(page_controls)

	var previous := _make_button("◀  ZURÜCK", 36, PANEL_ALT, GOLD_DARK)
	previous.custom_minimum_size.x = 145
	previous.pressed.connect(_previous_character_page)
	page_controls.add_child(previous)

	_character_page_label = _label("", 13, MUTED)
	_character_page_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_character_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page_controls.add_child(_character_page_label)

	var next := _make_button("WEITER  ▶", 36, PANEL_ALT, GOLD_DARK)
	next.custom_minimum_size.x = 145
	next.pressed.connect(_next_character_page)
	page_controls.add_child(next)

	_add_modal_close_button()
	_refresh_character_grid()


func _refresh_character_grid() -> void:
	if not is_instance_valid(_character_grid_container):
		return

	for child in _character_grid_container.get_children():
		_character_grid_container.remove_child(child)
		child.queue_free()

	for data in _character_grid.get_current_page_items():
		var already_selected := _is_character_in_other_slot(data, _editing_crew_slot)
		var card := Button.new()
		card.custom_minimum_size = Vector2(0, 250)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.disabled = already_selected
		card.add_theme_stylebox_override("normal", _button_style(PANEL_ALT, GOLD_DARK))
		card.add_theme_stylebox_override("hover", _button_style(Color(0.16, 0.14, 0.075, 1.0), GOLD))
		card.add_theme_stylebox_override("disabled", _button_style(Color(0.045, 0.05, 0.04, 1.0), Color(0.24, 0.22, 0.15, 1.0)))

		var content := VBoxContainer.new()
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content.offset_left = 4
		content.offset_top = 4
		content.offset_right = -4
		content.offset_bottom = -4
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_theme_constant_override("separation", 3)
		card.add_child(content)

		_create_character_preview(content, data, Vector2(170, 160))

		var name_label := _label(data.display_name, 13, GOLD)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(name_label)

		var skills := _get_character_skills(data)
		var details := _label(
			"Tempo %.1f  ·  Traglast %.0f\n%d / %d / %d" % [
				data.speed,
				data.max_capacity,
				skills[0],
				skills[1],
				skills[2]
			],
			10,
			MUTED
		)
		details.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		details.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(details)

		if already_selected:
			var selected_label := _label("BEREITS AUSGEWÄHLT", 9, MUTED)
			selected_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			selected_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			content.add_child(selected_label)

		card.pressed.connect(_choose_accomplice.bind(data))
		_character_grid_container.add_child(card)

	if _character_grid_container.get_child_count() == 0:
		_character_grid_container.add_child(
			_label("Keine spielbaren Komplizen gefunden.", 14, MUTED)
		)

	_character_page_label.text = "SEITE %d / %d" % [
		_character_grid.get_current_page_number(),
		maxi(_character_grid.get_page_count(), 1)
	]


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

	_crew_slots[_editing_crew_slot] = data
	_crew_tool_slots[_editing_crew_slot] = ["", "", ""]
	_active_crew_index = _editing_crew_slot

	_close_modal()
	_refresh_all()
	_set_status("%s wurde in die Crew aufgenommen." % data.display_name)


func _previous_character_page() -> void:
	if _character_grid.previous_page():
		_refresh_character_grid()


func _next_character_page() -> void:
	if _character_grid.next_page():
		_refresh_character_grid()


func _create_character_preview(
	parent: Control,
	data: CharacterData,
	preview_size: Vector2
) -> void:
	if data == null or data.model == null:
		return

	var container := SubViewportContainer.new()
	container.custom_minimum_size = preview_size
	container.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	container.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(container)

	var viewport := SubViewport.new()
	viewport.size = Vector2i(
		maxi(int(preview_size.x * 2.0), 64),
		maxi(int(preview_size.y * 2.0), 64)
	)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.transparent_bg = false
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

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	camera.size = 4.8
	camera.position = Vector3(0.0, 1.2, 5.2)
	camera.look_at(Vector3(0.0, 1.0, 0.0), Vector3.UP)
	stage.add_child(camera)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-32.0, -25.0, 0.0)
	light.light_energy = 2.0
	stage.add_child(light)

	var model_instance := data.model.instantiate()
	if model_instance == null or not model_instance is Node3D:
		if model_instance != null:
			model_instance.free()
		push_warning("Charaktermodell konnte nicht angezeigt werden: " + data.display_name)
		return

	var model := model_instance as Node3D
	stage.add_child(model)
	model.scale = Vector3(10.0, 10.0, 10.0)
	model.position.y -= 0.3
	model.rotation.y = deg_to_rad(90.0)

	var animation_player := _find_character_animation_player(model)
	if animation_player != null and animation_player.has_animation("Take 001"):
		animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		animation_player.play("Take 001")
		animation_player.seek(MOVE_START_FRAME / ANIMATION_FPS, true)

		_animated_previews.append({
			"player": animation_player,
			"loop_start": MOVE_LOOP_START_FRAME / ANIMATION_FPS,
			"loop_end": MOVE_END_FRAME / ANIMATION_FPS
		})


func _find_character_animation_player(model: Node3D) -> AnimationPlayer:
	if model.get_child_count() > 1 and model.get_child(1) is AnimationPlayer:
		return model.get_child(1) as AnimationPlayer

	return model.find_child("AnimationPlayer", true, false) as AnimationPlayer


func _create_tool_preview(
	parent: Control,
	tool_id: String,
	preview_size: Vector2
) -> SubViewportContainer:
	var container := SubViewportContainer.new()
	container.custom_minimum_size = preview_size
	container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(container)

	var viewport := SubViewport.new()
	viewport.size = Vector2i(
		maxi(int(preview_size.x * 2.0), 64),
		maxi(int(preview_size.y * 2.0), 64)
	)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.transparent_bg = false
	container.add_child(viewport)

	var stage := Node3D.new()
	viewport.add_child(stage)

	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.025, 0.035, 0.03, 1.0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.85, 0.82, 0.72, 1.0)
	environment.ambient_light_energy = 1.0

	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	stage.add_child(world_environment)

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	camera.size = 1.8
	camera.position = Vector3(0.0, 0.0, 4.0)
	camera.look_at(Vector3.ZERO, Vector3.UP)
	stage.add_child(camera)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35.0, -25.0, 0.0)
	light.light_energy = 2.2
	stage.add_child(light)

	var entry := _get_tool_entry(tool_id)
	if entry.is_empty():
		return container

	var packed := load(entry["scene"]) as PackedScene
	if packed == null:
		push_warning("Werkzeugvorschau konnte nicht geladen werden: " + tool_id)
		return container

	# Nur das eigentliche Modell in die Vorschau übernehmen, nicht das
	# Loot-/Tool-Skript oder die interaktive Area3D des Spielobjekts.
	var item_root := packed.instantiate() as Node3D
	if item_root == null:
		return container

	var visual: Node3D
	for child in item_root.get_children():
		if child is Node3D and not child is CollisionObject3D:
			visual = child as Node3D
			break

	if visual == null:
		item_root.free()
		return container

	item_root.remove_child(visual)
	item_root.free()
	stage.add_child(visual)

	call_deferred("_frame_tool_preview", stage, visual, camera)
	_tool_preview_textures[tool_id] = viewport.get_texture()
	return container


func _frame_tool_preview(stage: Node3D, visual: Node3D, camera: Camera3D) -> void:
	if not is_instance_valid(stage) or not is_instance_valid(visual) or not is_instance_valid(camera):
		return

	var bounds := AABB()
	var found_mesh := false

	for node in stage.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue

		var relative_transform := stage.global_transform.affine_inverse() * mesh_instance.global_transform
		var mesh_bounds := relative_transform * mesh_instance.get_aabb()

		if not found_mesh:
			bounds = mesh_bounds
			found_mesh = true
		else:
			bounds = bounds.merge(mesh_bounds)

	if not found_mesh:
		return

	var center := bounds.get_center()
	visual.position -= center

	var largest_dimension := maxf(
		maxf(bounds.size.x, bounds.size.y),
		bounds.size.z
	)
	largest_dimension = maxf(largest_dimension, 0.15)

	camera.size = largest_dimension * 1.55
	camera.position = Vector3(0.0, 0.0, largest_dimension * 3.0)
	camera.look_at(Vector3.ZERO, Vector3.UP)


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


func _can_drop_tool(
	crew_index: int,
	tool_index: int,
	payload: Variant
) -> bool:
	if crew_index < 0 or crew_index >= CREW_SIZE:
		return false
	if tool_index < 0 or tool_index >= MAX_TOOLS_PER_PERSON:
		return false
	if _crew_slots[crew_index] == null:
		return false
	if typeof(payload) != TYPE_DICTIONARY:
		return false

	var drag_data: Dictionary = payload
	if drag_data.get("kind", "") != "player_inventory_tool":
		return false

	var tool_id := String(drag_data.get("tool_id", ""))
	if _get_tool_entry(tool_id).is_empty():
		return false

	return _get_available_tool_count(
		tool_id,
		crew_index,
		tool_index
	) > 0


func _assign_tool(crew_index: int, tool_index: int, tool_id: String) -> void:
	if crew_index < 0 or crew_index >= CREW_SIZE:
		return
	if tool_index < 0 or tool_index >= MAX_TOOLS_PER_PERSON:
		return
	if _crew_slots[crew_index] == null:
		return
	if _get_tool_entry(tool_id).is_empty():
		return

	var payload := {
		"kind": "player_inventory_tool",
		"tool_id": tool_id
	}
	if not _can_drop_tool(crew_index, tool_index, payload):
		_set_status("Dieses Werkzeug ist bereits vollständig verteilt oder nicht im Spielerinventar.")
		return

	_crew_tool_slots[crew_index][tool_index] = tool_id
	_refresh_tool_slots()
	_refresh_tool_inventory()


func _remove_assigned_tool(crew_index: int, tool_index: int) -> void:
	if crew_index < 0 or crew_index >= CREW_SIZE:
		return
	if tool_index < 0 or tool_index >= MAX_TOOLS_PER_PERSON:
		return

	_crew_tool_slots[crew_index][tool_index] = ""
	_refresh_tool_slots()
	_refresh_tool_inventory()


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

	_refresh_tool_slots()
	_refresh_tool_inventory()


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
	panel.custom_minimum_size = minimum_size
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

	_modal_body = VBoxContainer.new()
	_modal_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_modal_body.add_theme_constant_override("separation", 8)
	layout.add_child(_modal_body)

	layout.add_child(_divider(1))

	_modal_footer = HBoxContainer.new()
	_modal_footer.add_theme_constant_override("separation", 8)
	layout.add_child(_modal_footer)


func _add_modal_close_button() -> void:
	var close_button := _make_button("ZURÜCK", 38, RED, GOLD_DARK)
	close_button.custom_minimum_size.x = 130
	close_button.pressed.connect(_close_modal)
	_modal_footer.add_child(close_button)


func _close_modal() -> void:
	if is_instance_valid(_modal_overlay):
		_modal_overlay.queue_free()

	_modal_overlay = null
	_modal_body = null
	_modal_footer = null
	_character_grid_container = null
	_character_page_label = null
	_editing_crew_slot = -1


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

	var selected_crew: Array[CharacterData] = []
	var selected_tools: Array = []

	for crew_index in range(CREW_SIZE):
		var data: CharacterData = _crew_slots[crew_index]
		if data == null:
			continue

		var validation_error := _validate_character_data(data)
		if validation_error != "":
			_set_status(validation_error)
			return

		selected_crew.append(data)

		var tools_for_person: Array[String] = []
		for tool_index in range(MAX_TOOLS_PER_PERSON):
			var tool_id := String(_crew_tool_slots[crew_index][tool_index])
			if tool_id != "":
				tools_for_person.append(tool_id)
		selected_tools.append(tools_for_person)

	# Vor dem Laden prüfen, ob der Bestand noch zur Zuteilung passt.
	for entry in TOOLS:
		var tool_id: String = entry["id"]
		var assigned_count := int(_get_assigned_tool_counts().get(tool_id, 0))
		if assigned_count > PlayerInventory.get_tool_count(tool_id):
			_set_status("Der Bestand von %s reicht für diese Zuteilung nicht mehr aus." % entry["name"])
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

	mission.set("burglary_target", NodePath(target_path))
	mission.set("selected_car", vehicle)

	Global.crew.clear()
	Global.crew.append_array(selected_crew)
	Global.crew_tools.clear()
	Global.crew_tools.append_array(selected_tools)

	Global.execute_plan = false
	Global.load_replay = false

	for slot in range(CREW_SIZE):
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
