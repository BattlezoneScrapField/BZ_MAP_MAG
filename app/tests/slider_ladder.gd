extends SceneTree
## Focused MMB Value Ladder suite (SAIHANDOFF-2 W4: R03).
##
## Pins the gesture contract: a slightly diagonal drag changes the value without
## changing the precision rung, a deliberate vertical move selects the next rung, the
## chosen rung stays until another deliberate threshold crossing, the overlay states
## the active precision, one release commits, and Esc/right-click/loss of focus
## restore the initial value with exactly one gesture outcome.

const SliderField := preload("res://themes/slider_field.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + label)


func run() -> void:
	root.size = Vector2i(1120, 690)
	var field := SliderField.new()
	field.min_value = 0.0
	field.max_value = 1000.0
	field.step = 10.0
	field.value = 500.0
	root.add_child(field)
	for _i in 2:
		await process_frame

	var rung_events := [0]
	var commits := []
	var cancels := []
	var endings := []
	field.ladder_rung_changed.connect(func(_index: int, _step: float): rung_events[0] = int(rung_events[0]) + 1)
	field.value_committed.connect(func(before: float, after: float): commits.append([before, after]))
	field.gesture_cancelled.connect(func(restored: float): cancels.append(restored))
	field.gesture_ended.connect(func(committed: bool): endings.append(committed))

	# --- Begin: precision and value are visible, no value change yet -------------
	field.begin_ladder(Vector2(200, 200))
	check(field.is_ladder_active(), "MMB press starts the value ladder")
	var start_index: int = field._ladder_index
	var start_step: float = field.active_ladder_step()
	check(field._ladder_header.text.contains("step ±"),
		"the ladder overlay states the active precision (got '%s')" % field._ladder_header.text)
	check(field._ladder_header.text.begins_with(field._format_value(field.value)),
		"the ladder overlay shows the current value")

	# --- Slightly diagonal drag: value moves, rung stays ------------------------
	var value_before: float = field.value
	field.update_ladder(Vector2(208, 208), 8.0)
	check(field._ladder_index == start_index,
		"an 8 px diagonal drift does not switch the precision rung")
	check(field.value > value_before,
		"the same diagonal drift still changes the value at the active precision")

	# --- Deliberate vertical move selects the next rung -------------------------
	field.update_ladder(Vector2(208, 186), 0.0)
	check(field._ladder_index != start_index, "a deliberate vertical move selects another rung")
	check(int(rung_events[0]) == 1, "the rung change is reported once")
	var second_step: float = field.active_ladder_step()
	check(not is_equal_approx(second_step, start_step),
		"the new rung has a different precision (%.3f -> %.3f)" % [start_step, second_step])

	# --- Sticky rung: no chaotic re-evaluation inside the band ------------------
	field.update_ladder(Vector2(208, 194), 0.0)
	check(field._ladder_index != start_index and int(rung_events[0]) == 1,
		"returning inside the rung's dead band keeps the selected precision")

	# --- A deliberate crossing back restores the previous rung ------------------
	field.update_ladder(Vector2(208, 196), 0.0)
	check(field._ladder_index == start_index, "crossing the dead band back restores the previous rung")

	# --- Large deliberate movement and end clamping ----------------------------
	field.update_ladder(Vector2(208, -60), 0.0)
	check(field._ladder_index != start_index, "a large deliberate move changes the rung")
	field.update_ladder(Vector2(208, -9999), 0.0)
	check(field._ladder_index == 0,
		"the ladder clamps at the coarsest rung instead of overflowing")

	# --- Cancel restores the exact initial value, one outcome -------------------
	var initial: float = field._gesture_initial_value
	field.end_ladder(false)
	check(not field.is_ladder_active() and is_equal_approx(field.value, initial),
		"cancel restores the initial value exactly")
	check(cancels.size() == 1 and endings.size() == 1 and endings[0] == false,
		"cancel reports exactly one cancellation and no commit")
	check(commits.is_empty(), "a cancelled ladder never emits a value commit")

	# --- One release commits once ----------------------------------------------
	field.begin_ladder(Vector2(200, 200))
	field.update_ladder(Vector2(216, 202), 16.0)
	var changed: float = field.value
	check(not is_equal_approx(changed, initial), "the ladder changes the value during the gesture")
	field.end_ladder(true)
	check(commits.size() == 1, "MMB release commits exactly one change (got %d)" % commits.size())
	check(endings.size() == 2 and endings[1] == true, "the release reports one committed gesture")
	check(is_equal_approx(field.value, changed), "the committed value survives the release")

	# --- Shift/Ctrl precision modifiers still apply ----------------------------
	field.begin_ladder(Vector2(200, 200))
	var base_step: float = field.active_ladder_step()
	var value_mod_before: float = field.value
	field.update_ladder(Vector2(208, 200), 8.0, true, false)
	var shift_delta: float = field.value - value_mod_before
	check(absf(shift_delta) <= absf(base_step) + 0.0001,
		"Shift never increases the effective step (%.3f vs %.3f)" % [shift_delta, base_step])
	field.end_ladder(false)

	print("MMB ladder suite complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
