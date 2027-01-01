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
## The original game does not publish the exact formula. This curve is calibrated
## against observed share values: low-skilled accomplices should already demand
## a noticeable share, while very high skills should not completely dominate.
const MAX_LOOT_SHARE_SKILL := 100.0
const LOOT_SHARE_SKILL_CAP := 70.0
const HERO_LOOT_SHARE_BONUS := 23.0


static func calculate_loot_shares(crew: Array[CharacterData]) -> Array[float]:
	var weights: Array[float] = []
	var total_weight: float = 0.0

	for character in crew:
		if character == null:
			weights.append(0.0)
			continue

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

		# Skill is the main driver. Above 70% the advantage saturates so
		# a 100% specialist does not automatically take almost everything.
		var skill_weight: float = maxf(minf(average_skill, LOOT_SHARE_SKILL_CAP), 1.0)
		var hero_bonus: float = 0.0
		if character.is_hero:
			# Matt gets a protagonist bonus, strongest while he is still a
			# relatively weak burglar and naturally shrinking as he improves.
			var remaining_skill: float = 1.0 - average_skill / MAX_LOOT_SHARE_SKILL
			hero_bonus = HERO_LOOT_SHARE_BONUS * remaining_skill * remaining_skill

		var share_weight: float = skill_weight + hero_bonus
		weights.append(share_weight)
		total_weight += share_weight

	var shares: Array[float] = []
	for share_weight in weights:
		var share_percent: float = 0.0
		if total_weight > 0.0:
			share_percent = share_weight / total_weight * 100.0
		shares.append(share_percent)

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
