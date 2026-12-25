extends Node3D

var weather: WeatherController
# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	weather = get_node("/root/Control/WeatherController")

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _physics_process(_delta: float) -> void:
	if(weather.timeOfDay < weather.dayDuration*0.25 || weather.timeOfDay > weather.dayDuration*0.75):
		$OmniLight3D.visible = true
	else:
		$OmniLight3D.visible = false
