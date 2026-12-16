
extends Marker2D


func _on_timer_timeout() -> void:

	if not multiplayer.is_server():
		return

	if Globals.playing and Globals.to_spawn >= 1:

		MultiplayerManager.spawn_enemy(global_position)

		Globals.to_spawn -= 1
