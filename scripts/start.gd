
extends Control

@onready var multiplayer_ui = $UI/Multiplayer

func _on_button_pressed() -> void:
	# For now, use the Host button for multiplayer.
	print("Use Host or Join to enter a multiplayer game.")

func _on_quit_button_pressed() -> void:
	get_tree().quit()


func _on_host_pressed() -> void:
	var error = MultiplayerManager.host_game()

	if error != OK:
		print("Could not host game: ", error)
		return

	multiplayer_ui.hide()
	MultiplayerManager.enter_game()


func _on_join_pressed() -> void:
	if not multiplayer.connected_to_server.is_connected(_on_connected):
		multiplayer.connected_to_server.connect(_on_connected)

	if not multiplayer.server_disconnected.is_connected(_on_disconnected):
		multiplayer.server_disconnected.connect(_on_disconnected)

	var error = MultiplayerManager.join_game("localhost")

	if error != OK:
		print("Could not join game: ", error)
		return

	multiplayer_ui.hide()


func _on_connected() -> void:
	print("Successfully connected!")
	MultiplayerManager.enter_game()


func _on_disconnected() -> void:
	print("Disconnected from server!")
