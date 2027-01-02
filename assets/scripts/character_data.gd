class_name CharacterData
extends Resource
## Alles, was einen Charakter von einem anderen unterscheidet.

const FOLDER := "res://data/characters/"

@export var display_name := ""
@export var model: PackedScene
## Schlösser, Safes, Alarmanlagen
@export var skills: Array[int] = [0, 0, 0]
@export var speed := 0.0
@export var max_capacity := 0.0
## "1" bis "4"; leer = zufällig
@export var idle_anim := ""
## Nur für Wachen: wie gut sie hören (0 = taub)
@export var hearing := 0.5
## Nur spielbare Charaktere erscheinen in der Auswahl.
@export var playable := false
@export var is_hero := false

@export_category("Original WLD")
@export var has_original_wld_data := false
@export var source_model_id := -1
@export var original_wld_source_name := ""
@export var original_wld_character_type := -1
@export var original_wld_occupation := ""
@export var original_wld_speed := 0.0
@export var body_weight := 0.0
@export var has_original_body_weight := false
@export var has_original_carry_capacity := false
@export var original_wld_custom_values: Array[float] = []


## Compatibility with older callers. WLD values are already baked into this resource.
func apply_original_wld_data() -> void:
	pass


## Gemeinsame Charakterinformationen für Vorbereitungsmenü und Burglar Switcher.
func get_info_text() -> String:
	var lockpicking := int(skills[0]) if skills.size() > 0 else 0
	var safecracking := int(skills[1]) if skills.size() > 1 else 0
	var alarm_systems := int(skills[2]) if skills.size() > 2 else 0
	var lines := PackedStringArray([
		"Crew member",
		"Speed: %s" % String.num(speed, 1)
	])

	if not original_wld_occupation.is_empty():
		lines.append("Occupation: " + original_wld_occupation)

	if has_original_body_weight:
		lines.append("Body weight: %s kg" % String.num(body_weight, 1))
	else:
		lines.append("Body weight: no original WLD value")

	lines.append("Carry capacity: %s kg" % String.num(max_capacity, 1))
	lines.append("Skills — Lockpicking: %d%% · Safecracking: %d%% · Alarm systems: %d%%" % [
		lockpicking,
		safecracking,
		alarm_systems
	])
	return "\n".join(lines)


## Loot shares are primarily determined by average skill.
## The exact original formula is not published. This keeps the skill influence
## close to the observed values while giving Matt a small safety floor.
const MAX_LOOT_SHARE_SKILL := 100.0
const HERO_MIN_LOOT_SHARE_PERCENT := 25.0


static func calculate_loot_shares(crew: Array[CharacterData]) -> Array[float]:
	var weights: Array[float] = []
	var total_weight: float = 0.0
	var hero_index := -1

	for character_index in range(crew.size()):
		var character: CharacterData = crew[character_index]
		if character == null:
			weights.append(0.0)
			continue

		if character.is_hero:
			hero_index = character_index

		var skill_total: float = 0.0
		for skill in character.skills:
			skill_total += maxf(float(skill), 0.0)

		var average_skill: float = 0.0
		if not character.skills.is_empty():
			average_skill = clampf(
				skill_total / float(character.skills.size()),
				0.0,
				MAX_LOOT_SHARE_SKILL
			)

		# The average skill is the main driver. A minimum weight of 1 keeps
		# completely unskilled characters from becoming a zero-share case.
		var share_weight: float = maxf(average_skill, 1.0)
		weights.append(share_weight)
		total_weight += share_weight

	var shares: Array[float] = []
	for share_weight in weights:
		var share_percent: float = 0.0
		if total_weight > 0.0:
			share_percent = share_weight / total_weight * 100.0
		shares.append(share_percent)

	# Matt should never be pushed below a modest protagonist share by a
	# specialist such as SlinkySpider. If the floor is needed, take the
	# missing percentage proportionally from the other crew members.
	if hero_index >= 0 and hero_index < shares.size() and shares[hero_index] < HERO_MIN_LOOT_SHARE_PERCENT:
		var hero_deficit: float = HERO_MIN_LOOT_SHARE_PERCENT - shares[hero_index]
		var other_share_total: float = 100.0 - shares[hero_index]
		if other_share_total > 0.0:
			for index in range(shares.size()):
				if index == hero_index:
					continue
				shares[index] -= shares[index] / other_share_total * hero_deficit
			shares[hero_index] = HERO_MIN_LOOT_SHARE_PERCENT

	return shares


static func load_all() -> Array[CharacterData]:
	var result: Array[CharacterData] = []
	for file in ResourceLoader.list_directory(FOLDER):
		if not file.ends_with(".tres"):
			continue

		var data := load(FOLDER + file) as CharacterData
		if data != null:
			result.append(data)
	return result


static func load_playable() -> Array[CharacterData]:
	var result: Array[CharacterData] = []
	for file in ResourceLoader.list_directory(FOLDER):
		if not file.ends_with(".tres"):
			continue

		var data := load(FOLDER + file) as CharacterData
		if data != null and data.playable:
			result.append(data)
	return result
