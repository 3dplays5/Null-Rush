extends Control

func _on_button_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/testlevel.tscn")


func _on_quit_button_pressed() -> void:
	get_tree().quit()


func _on_host_pressed() -> void:
	pass # Replace with function body.


func _on_join_pressed() -> void:
	pass # Replace with function body.
