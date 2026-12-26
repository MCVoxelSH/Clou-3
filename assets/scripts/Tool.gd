extends "res://assets/Scenes/Items/Loot/loot.gd"

## lockpicking, safecracking,alarms efficency in percent (e.g. 50.0%)
@export var tool_efficencies:Array[float] = [0.0,0.0,0.0]

## efficency for wood, metal, glass in percent (e.g. 50.0%)
@export var material_efficencies:Array[float] = [0.0,0.0,0.0]

## loudness for wood, metal and glass in percent (e.g. 50.0%)
@export var loudness:Array[float] = [0.0,0.0,0.0]

@export var damaging = false

## Referenz auf den eindeutigen Clou! 2-WLD-Werkzeugdatensatz.
@export var wld_source_model_id := -1
@export var wld_strength := 0.0

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	
	if(unique_name == ""):
		unique_name = name
	
	super()

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	super(delta)
	
