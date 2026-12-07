extends Marker2D

var enemy = preload("res://scenes/enemy.tscn")

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass


func _on_timer_timeout() -> void:
	if Globals.playing && Globals.to_spawn >= 1:
		var spawn = enemy.instantiate()
		add_child(spawn)
		spawn.transform = self.transform
		Globals.to_spawn -= 1
		print(Globals.to_spawn)
