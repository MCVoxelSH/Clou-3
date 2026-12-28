extends VBoxContainer

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	if(Input.is_action_just_pressed("ui_cancel")):
		visible = !visible
		if visible and is_instance_valid(owner) and owner.has_method("stop_tool_work_sfx"):
			owner.stop_tool_work_sfx()
		get_tree().paused = visible
		owner.active_burglar.bag.visible = false
		get_node("/root/Control/GUI/CaughtMessage").visible = false
	
