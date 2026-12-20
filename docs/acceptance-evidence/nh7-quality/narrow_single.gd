extends SceneTree
## Minimal single-defect narrow reproduction: empty materials must not label a height edit as material history.
## Usage: godot --headless --path app --log-file <log> --script res://tests/nh7_narrow_single.gd

const HistoryClassifier := preload("res://core/history_classifier.gd")


func _initialize() -> void:
	var domain: String = HistoryClassifier.domain({"before": {0: 100.0}, "after": {0: 101.0}, "materials": {}})
	print("DOMAIN=" + domain)
	var ok := domain == "terrain_height"
	if ok:
		print("PASS: empty materials height transaction is terrain_height")
	else:
		printerr("FAIL: empty materials height transaction got " + domain)
	quit(0 if ok else 1)
