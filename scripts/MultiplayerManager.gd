
extends Node

const PORT = 25565
const PLAYER = preload("res://scenes/player.tscn")
const ENEMY = preload("res://scenes/enemy.tscn")

var peer = ENetMultiplayerPeer.new()


func host_game() -> Error:
	peer = ENetMultiplayerPeer.new()

	var error = peer.create_server(PORT, 6)

	if error != OK:
		print("Failed to create server: ", error)
		return error

	multiplayer.multiplayer_peer = peer

	if not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)

	if not multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)

	print("Server started!")
	return OK


func join_game(ip: String) -> Error:
	peer = ENetMultiplayerPeer.new()

	var error = peer.create_client(ip, PORT)

	if error != OK:
		print("Failed to connect: ", error)
		return error

	multiplayer.multiplayer_peer = peer
	return OK


func _on_peer_connected(pid: int) -> void:
	print("Peer joined: ", pid)


func _on_peer_disconnected(pid: int) -> void:
	print("Peer disconnected: ", pid)
	remove_player.rpc(pid)


func enter_game() -> void:
	print("TREE PAUSED BEFORE SCENE CHANGE: ", get_tree().paused)
	get_tree().change_scene_to_file("res://scenes/testlevel.tscn")
	await get_tree().scene_changed

	if multiplayer.is_server():
		spawn_player.rpc(1)
	else:
		request_spawn.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func request_spawn() -> void:
	if not multiplayer.is_server():
		return

	var new_pid = multiplayer.get_remote_sender_id()
	print("Spawning players for peer: ", new_pid)

	var all_players = [1]

	for pid in multiplayer.get_peers():
		all_players.append(pid)

	for pid in all_players:
		spawn_player.rpc(pid)


@rpc("authority", "call_local", "reliable")
func spawn_player(pid: int) -> void:
	var current_scene = get_tree().current_scene

	if current_scene == null:
		return

	var players = current_scene.get_node_or_null("Players")

	if players == null:
		push_error("Players node not found in testlevel!")
		return

	if players.has_node(str(pid)):
		return

	var player = PLAYER.instantiate()
	print("PLAYER SCENE: ", player.scene_file_path)
	print("PLAYER SCRIPT: ", player.get_script())
	print("PLAYER PROCESS MODE: ", player.process_mode)
	player.name = str(pid)
	player.set_multiplayer_authority(pid)

	players.add_child(player)

	print("Spawned player: ", pid)


@rpc("authority", "call_local", "reliable")
func remove_player(pid: int) -> void:
	var current_scene = get_tree().current_scene

	if current_scene == null:
		return

	var players = current_scene.get_node_or_null("Players")

	if players == null:
		return

	var player = players.get_node_or_null(str(pid))

	if player:
		player.queue_free()


func request_player_death() -> void:
	if multiplayer.is_server():
		remove_player.rpc(multiplayer.get_unique_id())
	else:
		request_death.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func request_death() -> void:
	if not multiplayer.is_server():
		return

	var pid = multiplayer.get_remote_sender_id()
	remove_player.rpc(pid)


var next_enemy_id: int = 0


func spawn_enemy(position: Vector2) -> void:
	if not multiplayer.is_server():
		return

	next_enemy_id += 1
	var enemy_id = next_enemy_id

	create_enemy.rpc(enemy_id, position)


@rpc("authority", "call_local", "reliable")
func create_enemy(enemy_id: int, position: Vector2) -> void:
	var current_scene = get_tree().current_scene

	if current_scene == null:
		return

	var enemy_container = current_scene.get_node_or_null("Node")

	if enemy_container == null:
		push_error("Enemy container Node not found!")
		return

	var enemy_name = "Enemy_" + str(enemy_id)

	if enemy_container.has_node(enemy_name):
		return

	var new_enemy = ENEMY.instantiate()
	new_enemy.name = enemy_name
	new_enemy.set_multiplayer_authority(1)

	enemy_container.add_child(new_enemy)
	new_enemy.global_position = position


func despawn_enemy(enemy_name: String) -> void:
	if not multiplayer.is_server():
		return

	remove_enemy.rpc(enemy_name)


@rpc("authority", "call_local", "reliable")
func remove_enemy(enemy_name: String) -> void:
	var current_scene = get_tree().current_scene

	if current_scene == null:
		return

	var enemy_container = current_scene.get_node_or_null("Node")

	if enemy_container == null:
		return

	var enemy = enemy_container.get_node_or_null(enemy_name)

	if enemy:
		Globals.enemies_alive -= 1
		enemy.queue_free()
		
