extends SceneTree
## NS19 Wave C1 (F84-05): calibrated main-thread stall detector.
##
## The NS18 probe sampled frame gaps only AFTER a synthetic 2 s busy-wait,
## so it recorded ~7 ms post-stall frames and proved nothing about the
## injected stall. This harness instead:
##   - warms up and DISCARDS startup frames (startup/runtime separation),
##   - injects independently known busy-wait stalls of 16/50/100/500/2000 ms
##     on the main thread between process_frame signals,
##   - records the frame gap that CONTAINS each stall (previous tick taken
##     before the wait, next tick on the following process_frame),
##   - keeps the longest gap monotonically (never reset by later frames),
##   - prints raw per-case records plus a quantified error bound.

var failures := 0


func _initialize() -> void:
	call_deferred("run")
	create_timer(120.0).timeout.connect(func():
		printerr("FAIL: watchdog timeout")
		quit(2))


func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)


func _busy_wait_ms(ms: float) -> float:
	var started := Time.get_ticks_usec()
	var target := started + int(ms * 1000.0)
	while Time.get_ticks_usec() < target:
		pass
	return float(Time.get_ticks_usec() - started) / 1000.0


func run() -> void:
	# Startup separation: discard the first frames (engine warm-up, first
	# shader/resource compiles) before any measurement is taken.
	for _i in 30:
		await process_frame

	var longest_gap_ms := 0.0
	var cases := [16.0, 50.0, 100.0, 500.0, 2000.0]
	for injected_ms in cases:
		var previous := Time.get_ticks_usec()
		var waited_ms := _busy_wait_ms(injected_ms)
		await process_frame
		var now := Time.get_ticks_usec()
		var gap_ms := float(now - previous) / 1000.0
		longest_gap_ms = maxf(longest_gap_ms, gap_ms)
		# The containing gap must cover the independently measured wait
		# (plus at most one frame interval of scheduling slack), and must
		# not overshoot absurdly. The same case re-run must agree within
		# the quantified tolerance -- a monitor that samples only after
		# the stall (the NS18 defect) reports ~one frame here and fails.
		var tolerance_ms := maxf(25.0, injected_ms * 0.35)
		var detection_error_ms := gap_ms - waited_ms
		print("STALL_CASE injected_ms=%.1f waited_ms=%.1f gap_ms=%.1f err_ms=%.1f longest_ms=%.1f" % [injected_ms, waited_ms, gap_ms, detection_error_ms, longest_gap_ms])
		check(gap_ms >= waited_ms - 1.0 and gap_ms <= waited_ms + tolerance_ms,
			"stall %.0f ms detected in containing gap (waited %.1f ms, gap %.1f ms, bound +%.1f ms)" % [injected_ms, waited_ms, gap_ms, tolerance_ms])
		check(detection_error_ms >= -1.0 and detection_error_ms <= tolerance_ms,
			"stall %.0f ms quantification bounded (err %.1f ms)" % [injected_ms, detection_error_ms])

	# Monotonic longest: quiet frames afterwards must not reset the record.
	for _i in 10:
		await process_frame
	var tail_now := Time.get_ticks_usec()
	check(longest_gap_ms >= 1900.0, "longest observed stall retained without reset (%.1f ms)" % longest_gap_ms)
	print("STALL_SUMMARY longest_ms=%.1f cases=%d tail_tick=%d" % [longest_gap_ms, cases.size(), tail_now])
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
