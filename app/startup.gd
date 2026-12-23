extends Node


func _ready() -> void:
	if DisplayServer.get_name() != "headless":
		var icon := load("res://assets/icon.png") as Texture2D
		if icon != null:
			DisplayServer.set_icon(icon.get_image())
	get_tree().change_scene_to_file.call_deferred("res://editor.tscn")
