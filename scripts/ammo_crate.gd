extends Area2D
var is_collected: bool = false

func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		body.gun.reserve += 120
		if is_collected:
			return
		is_collected = true
		queue_free()
