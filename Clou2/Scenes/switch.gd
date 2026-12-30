extends "res://assets/scripts/Interactable/interactable.gd"

@export var ticks_to_reset := 250

var ticks_to_reset_at: Array[int] = []
var related_object_states_at: Array = []
var related_object_states_complete_at: Array[bool] = []
var activation_ids_at: Array[String] = []

var initial_related_object_states: Array = []
var initial_related_object_states_complete := false


func _ready() -> void:
	super._ready()
	# Wait until sibling cameras have initialized their @onready references.
	call_deferred("_capture_initial_related_object_states")


func _capture_initial_related_object_states() -> void:
	initial_related_object_states = _capture_related_object_states()
	var expected_state_count: int = _get_timed_state_target_count()
	initial_related_object_states_complete = (
		expected_state_count > 0
		and initial_related_object_states.size() == expected_state_count
	)


func update_interactable(delta):
	super(delta)

	# Non-timed switches keep their target state until the replay is rewound.
	# Restoring the initial snapshot every tick would immediately undo their toggle.
	if ticks_to_reset == 0:
		return

	var control = get_node("/root/Control")
	if ticks_to_reset_at.is_empty():
		if initial_related_object_states_complete:
			_apply_related_object_states(initial_related_object_states, false)
		return

	var current_tick: int = int(control.ticks)
	var active_timer_index: int = _get_active_timer_index(current_tick)
	var active_states_are_complete: bool = (
		active_timer_index >= 0
		and active_timer_index < related_object_states_complete_at.size()
		and related_object_states_complete_at[active_timer_index]
	)

	if active_states_are_complete:
		# The most recent activation is still active: keep all targets switched off.
		_apply_related_object_states(
			related_object_states_at[active_timer_index],
			true
		)
	elif initial_related_object_states_complete:
		# No timer is active. Restore the actual scene-start state, including
		# when playback skipped past a reset tick or returned to an earlier branch.
		_apply_related_object_states(initial_related_object_states, false)
	else:
		# Keep legacy behavior for timed switches with unsupported targets.
		var latest_timer_index: int = ticks_to_reset_at.size() - 1
		var reset_tick: int = ticks_to_reset_at[latest_timer_index] + ticks_to_reset
		if current_tick == reset_tick:
			for related_object in related_objects:
				if not is_instance_valid(related_object):
					continue
				var object_type_value: Variant = related_object.get("object_type")
				if object_type_value == null:
					continue
				var object_type: int = int(object_type_value)
				if object_type == 7 and related_object.has_method("toggle_power_state"):
					related_object.call("toggle_power_state")
				elif object_type == 8 or object_type == 9:
					related_object.set("is_off", false)

	var latest_timer_index: int = ticks_to_reset_at.size() - 1
	var latest_reset_tick: int = (
		ticks_to_reset_at[latest_timer_index] + ticks_to_reset
	)
	if not control.backwards:
		if current_tick == latest_reset_tick:
			play_animation(animation_name, true, true)
	else:
		if current_tick == latest_reset_tick + opening_time:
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


func _get_timed_state_target_count() -> int:
	var count: int = 0

	for related_object in related_objects:
		if not is_instance_valid(related_object):
			continue

		var object_type_value: Variant = related_object.get("object_type")
		if object_type_value == null:
			continue

		var object_type: int = int(object_type_value)
		if object_type == 7 or object_type == 8 or object_type == 9:
			count += 1

	return count


func _get_active_timer_index(current_tick: int) -> int:
	var active_timer_index: int = -1
	var latest_start_tick: int = -1

	for timer_index in range(ticks_to_reset_at.size()):
		var start_tick: int = ticks_to_reset_at[timer_index]
		var reset_tick: int = start_tick + ticks_to_reset
		if (
			current_tick >= start_tick
			and current_tick < reset_tick
			and start_tick >= latest_start_tick
		):
			active_timer_index = timer_index
			latest_start_tick = start_tick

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


func append_switch_timer(ticks: int, activation_id: String = "") -> Dictionary:
	if ticks_to_reset == 0:
		# Non-timed switches still need one-shot replay action handling.
		# Their use entry can remain current for multiple simulation steps.
		if activation_id.is_empty():
			return {
				"handled": false,
				"new": true
			}
		if activation_ids_at.has(activation_id):
			return {
				"handled": false,
				"new": false
			}
		activation_ids_at.append(activation_id)
		return {
			"handled": false,
			"new": true
		}

	# A replay action can remain current for multiple simulation steps.
	# Identify it by actor instance and replay index so its side effects run once.
	if not activation_id.is_empty():
		var existing_activation_index: int = activation_ids_at.find(activation_id)
		if existing_activation_index >= 0:
			var existing_start_tick: int = ticks_to_reset_at[existing_activation_index]
			var existing_reset_tick: int = existing_start_tick + ticks_to_reset
			var activation_was_rescheduled := false
			# The same replay entry can be reached again after rewinding or
			# restarting playback. Only reschedule it outside its active interval;
			# dynamic replay entries with tick -1 can be visited on several ticks.
			if ticks < existing_start_tick or ticks >= existing_reset_tick:
				activation_was_rescheduled = true
				ticks_to_reset_at[existing_activation_index] = ticks
				if initial_related_object_states_complete:
					related_object_states_at[existing_activation_index] = (
						initial_related_object_states.duplicate(true)
					)
					related_object_states_complete_at[existing_activation_index] = true
				else:
					var refreshed_states: Array = _capture_related_object_states()
					var expected_state_count: int = _get_timed_state_target_count()
					related_object_states_at[existing_activation_index] = refreshed_states
					related_object_states_complete_at[existing_activation_index] = (
						expected_state_count > 0
						and refreshed_states.size() == expected_state_count
					)

			var existing_state_is_complete: bool = (
				existing_activation_index < related_object_states_at.size()
				and existing_activation_index < related_object_states_complete_at.size()
				and related_object_states_complete_at[existing_activation_index]
			)
			if existing_state_is_complete:
				_apply_related_object_states(
					related_object_states_at[existing_activation_index],
					true
				)

			return {
				"handled": existing_state_is_complete,
				"new": activation_was_rescheduled
			}

	var previous_active_timer_index: int = _get_active_timer_index(ticks)
	var states: Array = []
	var states_are_complete: bool = false

	if initial_related_object_states_complete:
		# Every activation shares the original scene-start state. This prevents
		# an already-off target from becoming the new baseline after a bad rewind.
		states = initial_related_object_states.duplicate(true)
		states_are_complete = true
	elif (
		previous_active_timer_index >= 0
		and previous_active_timer_index < related_object_states_at.size()
		and previous_active_timer_index < related_object_states_complete_at.size()
	):
		states = related_object_states_at[previous_active_timer_index].duplicate(true)
		states_are_complete = related_object_states_complete_at[previous_active_timer_index]
	else:
		states = _capture_related_object_states()
		var expected_state_count: int = _get_timed_state_target_count()
		states_are_complete = expected_state_count > 0 and states.size() == expected_state_count

	ticks_to_reset_at.append(ticks)
	related_object_states_at.append(states)
	related_object_states_complete_at.append(states_are_complete)
	activation_ids_at.append(activation_id)

	if states_are_complete:
		# Explicitly set the switched state. Never toggle on a repeated activation.
		_apply_related_object_states(states, true)

	return {
		"handled": states_are_complete,
		"new": true
	}

func erase_switch_timer(activation_id: String = "") -> bool:
	if ticks_to_reset == 0:
		if not activation_id.is_empty():
			var activation_index: int = activation_ids_at.find(activation_id)
			if activation_index >= 0:
				activation_ids_at.remove_at(activation_index)
		return false

	if ticks_to_reset_at.is_empty():
		return true

	var timer_index: int = ticks_to_reset_at.size() - 1
	if not activation_id.is_empty():
		timer_index = activation_ids_at.find(activation_id)
		if timer_index < 0:
			# This activation is not in the active history anymore.
			# Timed targets are restored from the stable scene-start snapshot below.
			if initial_related_object_states_complete:
				_apply_related_object_states(initial_related_object_states, false)
			return ticks_to_reset > 0

	ticks_to_reset_at.remove_at(timer_index)
	if timer_index < related_object_states_at.size():
		related_object_states_at.remove_at(timer_index)
	if timer_index < related_object_states_complete_at.size():
		related_object_states_complete_at.remove_at(timer_index)
	if timer_index < activation_ids_at.size():
		activation_ids_at.remove_at(timer_index)

	var control = get_node("/root/Control")
	var active_timer_index: int = _get_active_timer_index(int(control.ticks))
	if (
		active_timer_index >= 0
		and active_timer_index < related_object_states_at.size()
		and active_timer_index < related_object_states_complete_at.size()
		and related_object_states_complete_at[active_timer_index]
	):
		# An earlier activation is still active.
		_apply_related_object_states(related_object_states_at[active_timer_index], true)
	elif initial_related_object_states_complete:
		_apply_related_object_states(initial_related_object_states, false)

	# Timed switches manage their own targets and must not fall through to
	# the legacy toggle_power_state() rewind path.
	return ticks_to_reset > 0
