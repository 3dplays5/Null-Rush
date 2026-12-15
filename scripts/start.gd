extends Control

@onready var multiplayer_ui = $UI/Multiplayer

const PLAYER = preload("res://scenes/player.tscn")

var peer = ENetMultiplayerPeer.new()

func _on_button_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/testlevel.tscn")


func _on_quit_button_pressed() -> void:
	get_tree().quit()


func _on_host_pressed() -> void:
	peer.create_server(25565)
	multiplayer.multiplayer_peer = peer
	
	multiplayer.peer_connected.connect(
		func(pid):
			print("Peer " + str(pid) + " has joined the game!")
			add_player(pid)
	)
	
	add_player(multiplayer.get_unique_id())
	multiplayer_ui.hide()
	get_tree().change_scene_to_file("res://scenes/testlevel.tscn")


func _on_join_pressed() -> void:
	peer.create_client("localhost", 25565)
	multiplayer.multiplayer_peer = peer
	multiplayer_ui.hide()

func add_player(pid):
	var player = PLAYER.instantiate()
	player.name = str(pid)
	add_child(player)
