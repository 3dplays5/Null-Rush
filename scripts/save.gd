extends Node

const SAVE_FILE := "user://data.json"
var pending_data: Dictionary = {}

func save_game() -> void:
	var level := get_tree().current_scene
	var player := level.find_child("player", true, false) as Node2D
	if player == null:
		return

	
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
	player.global_position = Vector2(
		d.get("player", {}).get("x", player.global_position.x),
		d.get("player", {}).get("y", player.global_position.y)
	)
	# 2. Load player stats (falls back to the player's current/default values if missing)
	player.health = d.get("health", player.health)
	player.gun.maxbullets = d.get("maxammo", player.gun.maxbullets)
	player.gun.bullets = int(d.get("ammo", player.gun.bullets))
	player.gun.reserve = int(d.get("reserve", player.gun.reserve))

	# 3. Restore nodes (falls back to an empty Array [] or Dictionary {} depending on what restore() expects)
	restore(level.get_node("AmmoBox"), d.get("ammoBoxs", []))

	# 4. Load enemy spawn counts (falls back to 0 if missing)
	Globals.to_spawn = int(d.get("left", 0))
	Globals.enemies_alive = int(d.get("alive", 0))
	Globals.to_spawn += Globals.enemies_alive# 2. Load player stats (falls back to the player's current/default values if missing)
	player.health = d.get("health", player.health)
	player.gun.maxbullets = d.get("maxammo", player.gun.maxbullets)
	player.gun.bullets = int(d.get("ammo", player.gun.bullets))
	player.gun.reserve = int(d.get("reserve", player.gun.reserve))

	# 3. Restore nodes (falls back to an empty Array [] or Dictionary {} depending on what restore() expects)
	restore(level.get_node("AmmoBox"), d.get("ammoBoxs", []))

	# 4. Load enemy spawn counts (falls back to 0 if missing)
	Globals.to_spawn = int(d.get("left", 0))
	Globals.enemies_alive = int(d.get("alive", 0))
	Globals.to_spawn += Globals.enemies_alive


func restore(parent: Node, saved: Array) -> void:
	var by_name := {}
	for s in saved:
		by_name[s["name"]] = s

	for node in parent.get_children():
		var key := str(node.name)
		if not by_name.has(key):
			node.queue_free()   # was collected / kille0d
			continue
		var s: Dictionary = by_name[key]
		node.global_position = Vector2(s["x"], s["y"])
