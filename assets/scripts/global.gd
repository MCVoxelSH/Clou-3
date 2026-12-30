extends Node

var musicProgress = 0.0
## Pre-Heist-Musikplayer, der beim Wechsel in den Casing Mode erhalten bleibt.
var pre_heist_music_player: AudioStreamPlayer
var music_muted := false
var sfx_muted := false
var execute_plan = false
## Startet die Mission im pausierten Casing Mode statt im normalen Einbruch.
var casing_mode := false
var load_replay = false
var floor_disabled = false
var control:Node3D
## Debug-Modus aus der laufenden Mission; steuert auch die Anzeige ungültiger Auswahl-Einträge.
var debug_mode := false
## Vor der Mission gewählte Burglars
var crew: Array[CharacterData] = []
## Werkzeug-IDs pro Crew-Slot; Reihenfolge entspricht Global.crew.
var crew_tools: Array = []

## Persisted Pre-Heist setup used when reloading or restarting a mission.
var mission_target_path := ""
var selected_vehicle_data_path := ""
## Identifier for the named loadout/replay plan under user://plans.
var current_plan_id := ""
## Set when a saved plan was loaded from Pre-Heist and should replay on mission start.
var replay_plan_loaded := false
## Pfad und Node-Name des vom Spieler erstellten Levels für Restart/Reload.
var custom_mission_scene_path := ""
var custom_mission_node_name := ""
var return_to_pre_heist := false
var pre_heist_crew_slots: Array[CharacterData] = []
var pre_heist_crew_tool_slots: Array = []
## Result of the most recently completed heist, shown on matching crew cards.
var last_heist_result: Dictionary = {}
