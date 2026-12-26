extends Node

var musicProgress = 0.0
var execute_plan = false
var load_replay = false
var floor_disabled = false
var control:Node3D
## Vor der Mission gewählte Burglars
var crew: Array[CharacterData] = []
## Werkzeug-IDs pro Crew-Slot; Reihenfolge entspricht Global.crew.
var crew_tools: Array = []
