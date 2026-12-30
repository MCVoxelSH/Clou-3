extends "res://assets/scripts/Interactable/interactable.gd"

@export var ticks_to_reset := 250

var ticks_to_reset_at: Array [int] = []
var related_object_states_at: Array = []
var related_object_states_complete_at: Array[bool] = []

func update_interactable(delta):
	super(delta)

	var control = get_node("/root/Control")
	if ticks_to_reset_at.is_empty():
		return

	var timer_index: int = ticks_to_reset_at.size() - 1
	var reset_tick: int = ticks_to_reset_at[timer_index] + ticks_to_reset

	if control.ticks == reset_tick:
		if (
			timer_index < related_object_states_at.size()
			and timer_index < related_object_states_complete_at.size()
			and related_object_states_complete_at[timer_index]
		):
			_apply_related_object_states(
				related_object_states_at[timer_index],
				control.backwards
			)
		else:
			# Keep legacy behavior for timed switches with unsupported targets.
			for related_object in related_objects:
				related_object.toggle_power_state()

	if not control.backwards:
		if control.ticks == reset_tick:
			play_animation(animation_name, true, true)
	else:
		if control.ticks == reset_tick + opening_time:
			play_animation(animation_name, false, true)


func _capture_related_object_states() -> Array:
	var states: Array = []

	for related_object in related_objects:
		if not is_instance_valid(related_object):
			continue

		var object_type_value: Variant = related_object.get("object_type")
		if object_type_value == null:
			continue

		var object_type: int = int(object_type_value)
		var state: Dictionary = {
			"object": related_object
		}

		if object_type == 7:
			if not related_object.has_method("get_power_state"):
				continue
			state["kind"] = "power"
			state["value"] = bool(related_object.call("get_power_state"))
		elif object_type == 8 or object_type == 9:
			var is_off_value: Variant = related_object.get("is_off")
			if is_off_value == null:
				continue
			state["kind"] = "is_off"
			state["value"] = bool(is_off_value)
		else:
			continue

		states.append(state)

	return states


func _get_active_timer_index(current_tick: int) -> int:
	var active_timer_index: int = -1
	for timer_index in range(ticks_to_reset_at.size()):
		var start_tick: int = ticks_to_reset_at[timer_index]
		var reset_tick: int = start_tick + ticks_to_reset
		if current_tick >= start_tick and current_tick <= reset_tick:
			active_timer_index = timer_index
	return active_timer_index


func _apply_related_object_states(states: Array, use_switched_state: bool) -> void:
	for state_value in states:
		if not state_value is Dictionary:
			continue

		var state: Dictionary = state_value
		var related_object := state.get("object") as Node3D
		if not is_instance_valid(related_object):
			continue

		var state_kind: String = String(state.get("kind"))
		var desired_state: bool = bool(state.get("value", false))
		if use_switched_state:
			# A timed switch disables its devices while the timer is active.
			desired_state = state_kind == "is_off"

		if state_kind == "power":
			if related_object.has_method("set_power_state"):
				related_object.call("set_power_state", desired_state)
		elif state_kind == "is_off":
			related_object.set("is_off", desired_state)


func append_switch_timer(ticks: int) -> bool:
	if ticks_to_reset == 0:
		return false

	if ticks_to_reset_at.is_empty() or ticks_to_reset_at.back() != ticks:
		var previous_active_timer_index: int = _get_active_timer_index(ticks)
		var states: Array = []
		var states_are_complete: bool = false

		if (
			previous_active_timer_index >= 0
			and previous_active_timer_index < related_object_states_at.size()
			and previous_active_timer_index < related_object_states_complete_at.size()
			and related_object_states_complete_at[previous_active_timer_index]
		):
			# Refreshing an active timer must keep the original pre-switch state.
			states = related_object_states_at[previous_active_timer_index].duplicate(true)
			states_are_complete = true
		else:
			states = _capture_related_object_states()
			states_are_complete = states.size() == related_objects.size()

		ticks_to_reset_at.append(ticks)
		related_object_states_at.append(states)
		related_object_states_complete_at.append(states_are_complete)

	var timer_index: int = ticks_to_reset_at.size() - 1
	if (
		timer_index >= related_object_states_at.size()
		or timer_index >= related_object_states_complete_at.size()
		or not related_object_states_complete_at[timer_index]
	):
		return false

	# Explicitly set the switched state; repeated calls at this tick cannot toggle it back.
	_apply_related_object_states(related_object_states_at[timer_index], true)
	return true


func erase_switch_timer() -> bool:
	if ticks_to_reset_at.is_empty():
		return false

	var timer_index: int = ticks_to_reset_at.size() - 1
	var removed_states: Array = (
		related_object_states_at[timer_index]
		if timer_index < related_object_states_at.size()
		else []
	)
	var removed_state_is_complete: bool = (
		timer_index < related_object_states_complete_at.size()
		and related_object_states_complete_at[timer_index]
	)

	ticks_to_reset_at.pop_back()
	if not related_object_states_at.is_empty():
		related_object_states_at.pop_back()
	if not related_object_states_complete_at.is_empty():
		related_object_states_complete_at.pop_back()

	var control = get_node("/root/Control")
	var active_timer_index: int = _get_active_timer_index(int(control.ticks))
	if (
		active_timer_index >= 0
		and active_timer_index < related_object_states_at.size()
		and active_timer_index < related_object_states_complete_at.size()
		and related_object_states_complete_at[active_timer_index]
	):
		# An earlier overlapping timer is still active.
		_apply_related_object_states(related_object_states_at[active_timer_index], true)
		return true

	if removed_state_is_complete:
		_apply_related_object_states(removed_states, false)
		return true

	return false
