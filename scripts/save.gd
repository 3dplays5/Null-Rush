extends Node

const SAVE_PATH: String = "user://data.json"
var chunks: Dictionary = {}

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_select") or (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_U):
		save_game()
	elif event.is_action_pressed("ui_load") or (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_I):
		load_game()

func save_game() -> void:
	var root = get_tree().current_scene
	var player = root.find_child("player", true, false)

	var save_data = {
		"chunks": chunks,
		"player": {
			"x": player.global_position.x if player else 0.0,
			"y": player.global_position.y if player else 0.0,
			"health": player.get("health") if player and "health" in player else 100,
			"ammo": player.get("bullets") if player and "bullets" in player else 12,
			"reserve": player.get("reserve") if player and "reserve" in player else 120,
			"maxbullets": player.get("maxbullets") if player and "maxbullets" in player else player.get("ammo"),
		},
		"enemies": {
			"tospawn": Globals.to_spawn,
			"tokill": Globals.to_kill,
			"alive": Globals.enemies_alive
		},
		"ammo_boxes": []
	}

	# Save active AmmoBoxes
	var ammo_container = root.find_child("AmmoBox", true, false)
	if ammo_container:
		for box in ammo_container.get_children():
			if is_instance_valid(box) and box.is_visible_in_tree():
				save_data["ammo_boxes"].append({
					"name": box.name,
					"x": box.global_position.x,
					"y": box.global_position.y
				})

	var file = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(save_data, "\t"))
		file.close()
		print("[Save] Game saved successfully to: ", SAVE_PATH)

func load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		print("[Save] No save file found.")
		return

	var file = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not file:
		return

	var json = JSON.new()
	var error = json.parse(file.get_as_text())
	file.close()

	if error != OK:
		print("[Save] Corrupt save file.")
		return

	var save_data = json.data
	chunks = save_data.get("chunks", {})

	var root = get_tree().current_scene
	if root.has_method("rebuild_all_chunks"):
		root.rebuild_all_chunks(chunks)

	# Restore Player
	var player = root.find_child("player", true, false)
	if player and save_data.has("player"):
		player.global_position = Vector2(save_data["player"]["x"], save_data["player"]["y"])
		if "health" in save_data["player"] and "health" in player:
			player.health = save_data["player"]["health"]
		if "ammo" in save_data["player"] and "ammo" in player:
			player.bullets = save_data["player"]["ammo"]
		if "reserve" in save_data["player"] and "reserve" in player:
			player.reserve = save_data["player"]["reserve"]
		if "maxbullets" in save_data["player"] and "maxbullets" in player:
			player.maxbullets = save_data["player"]["maxbullets"]
		Globals.enemies_alive = save_data["enemies"]["alive"]
		Globals.to_kill = save_data["enemies"]["tokill"]
		Globals.to_spawn = save_data["enemies"]["tospawn"]

	print("[Save] Game loaded successfully!")
