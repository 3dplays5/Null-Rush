
extends CharacterBody2D

var speed = randf_range(150, 200)
var is_dead: bool = false


func _ready() -> void:
	Globals.enemies_alive += 1


func _physics_process(delta: float) -> void:

	if not multiplayer.is_server():
		return

	var player = get_closest_player()

	if player == null:
		return

	var direction = (player.global_position - global_position).normalized()

	velocity = direction * speed
	move_and_slide()

	sync_position.rpc(global_position)


@rpc("authority", "call_remote", "unreliable")
func sync_position(pos: Vector2) -> void:
	if not multiplayer.is_server():
		global_position = pos


func get_closest_player():
	var players = get_tree().current_scene.get_node_or_null("Players")

	if players == null:
		return null

	var closest_player = null
	var closest_distance = INF

	for player in players.get_children():

		if not is_instance_valid(player) or player.is_queued_for_deletion():
			continue

		var distance = global_position.distance_to(player.global_position)

		if distance < closest_distance:
			closest_distance = distance
			closest_player = player

	return closest_player


func kill_enemy() -> void:

	if not multiplayer.is_server() or is_dead:
		return

	is_dead = true
	Globals.to_kill -= 1

	MultiplayerManager.despawn_enemy(name)


func _on_area_2d_area_entered(area: Area2D) -> void:

	if not multiplayer.is_server():
		return

	if area.is_in_group("bullet"):
		kill_enemy()


func _on_area_2d_body_entered(body: Node2D) -> void:

	if not multiplayer.is_server():
		return

	if body.is_in_group("bullet"):
		body.queue_free()
		kill_enemy()

	elif body.is_in_group("player"):
		body.health -= 25
		print("Player health: ", body.health)
