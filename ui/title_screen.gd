extends Control


func _ready() -> void:
	%Start.pressed.connect(_start_game)
	%Start.grab_focus()


func _start_game() -> void:
	get_tree().change_scene_to_file("res://game.tscn")
