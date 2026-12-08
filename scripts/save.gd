extends Node

const SAVE_FILE := "user://data.json"
var pending_data: Dictionary = {}

func save_game() -> void:
	var level := get_tree().current_scene
	var player := level.find_child("player", true, false) as Node2D
	if player == null:
		return


	#var enemies: Array = []
	#for enemy in level.get_node("enemy").get_children():
		#if enemy.is_dead or enemy.is_queued_for_deletion():
			#continue
		#enemies.append({
			#"name": str(enemy.name),
			#"x": enemy.global_position.x,
			#"y": enemy.global_position.y,
		#})
	
	var ammoBoxs: Array = []
	for ammoBox in level.get_node("AmmoBox").get_children():
		if ammoBox.is_collected or ammoBox.is_queued_for_deletion():
			continue
		ammoBoxs.append({
			"name": str(ammoBox.name),
			"x": ammoBox.global_position.x,
			"y": ammoBox.global_position.y,
		})
	
	var data := {
		"tospawn": {"left": Globals.to_spawn, "alive": Globals.enemies_alive},
		"ammoBoxs": ammoBoxs,
		"player": {"x": player.global_position.x, "y": player.global_position.y, "health": player.health, "maxammo": player.gun.maxbullets, "reserve": player.gun.reserve, "ammo": player.gun.bullets},
		#"enemies": enemies,  # living only		
	}

	var file := FileAccess.open(SAVE_FILE, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()


func load_game() -> void:
	if not FileAccess.file_exists(SAVE_FILE):
		return
	var file := FileAccess.open(SAVE_FILE, FileAccess.READ)
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed == null:
		return
	pending_data = parsed
	get_tree().reload_current_scene()


# Called from the level's _ready()
func apply_pending() -> void:
	if pending_data.is_empty():
		return
	var d := pending_data
	pending_data = {}

	var level := get_tree().current_scene

	var player := level.find_child("player", true, false) as Node2D
	player.global_position = Vector2(d["player"]["x"], d["player"]["y"])
	player.health = d["player"]["health"]
	player.gun.maxbullets = d["player"]["maxammo"]
	player.gun.bullets = int(d["player"]["ammo"])
	player.gun.reserve = int(d["player"]["reserve"])
	#restore(level.get_node("enemy"), d["enemies"])
	restore(level.get_node("AmmoBox"), d["ammoBoxs"])
	Globals.to_spawn = int(d["tospawn"]["left"])
	Globals.enemies_alive = int(d["tospawn"]["alive"])
	Globals.to_spawn += Globals.enemies_alive
	Globals.enemies_alive = 0


func restore(parent: Node, saved: Array) -> void:
	var by_name := {}
	for s in saved:
		by_name[s["name"]] = s

	for node in parent.get_children():
		var key := str(node.name)
		if not by_name.has(key):
			node.queue_free()   # was collected / killed
			continue
		var s: Dictionary = by_name[key]
		node.global_position = Vector2(s["x"], s["y"])
