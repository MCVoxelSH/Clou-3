extends Node

@export var number_of_floors = 0
@export var min_loot = 0
@export var music_track:AudioStreamOggVorbis
@export var max_distance_squared_from_mission = 50.0
@export var mission_display_name := ""
@export_multiline var mission_description := ""
## Optional custom model used by VehicleFactory instead of the selected VehicleData model.
@export var custom_getaway_vehicle_model: PackedScene
@export var custom_getaway_vehicle_name := ""
@export_range(0.01, 10.0, 0.01) var custom_getaway_vehicle_scale := 1.0
## 0 keeps the value from the selected VehicleData.
@export_range(0.0, 1000.0, 0.1) var custom_getaway_vehicle_speed := 0.0
@export_range(0.0, 100000.0, 1.0) var custom_getaway_vehicle_capacity := 0.0
@onready var mission_center = $MissionCenter
var current_visible_floor = 0 
