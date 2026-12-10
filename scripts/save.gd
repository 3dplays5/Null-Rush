extends Node

const SAVE_FILE := "user://data.json"
const CHUNK_SIZE = 20
const TRIGGER_DISTANCE = 5
var pending_data: Dictionary = {}

# Chunk Storage & Queue
var generated_chunks: Dictionary = {} # Key: Vector2i(cx, cy), Value: Array
var chunk_queue: Array[Vector2i] = []
var is_requesting_chunk: bool = false
var current_requesting_coord: Vector2i = Vector2i.ZERO
var proximity_timer: float = 0.0
var tile_map_layer: TileMapLayer
var http: HTTPRequest
var active_request_type: String = ""

# Map each cell ID to its PNG file
const TILE_TEXTURES = {
	0: "res://assets/path1.png",
	1: "res://assets/building1.png",
	2: "res://assets/building2.png",
	3: "res://assets/building3.png",
	4: "res://assets/building4.png",
	5: "res://assets/building5.png",
	6: "res://assets/building6.png",
	7: "res://assets/building7.png",
	8: "res://assets/building8.png",
	9: "res://assets/building9.png"
}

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
		"chunks": serialize_chunks()
	}
	

	var file := FileAccess.open(SAVE_FILE, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()

func setup(level: Node) -> void:
	tile_map_layer = level.find_child("TileMapLayer", true, false) as TileMapLayer
	http = level.find_child("HTTPRequest", true, false) as HTTPRequest

	if tile_map_layer == null:
		push_error("Save: Could not find TileMapLayer in level!")
		return

	if http == null:
		push_error("Save: Could not find HTTPRequest in level!")
		return

	# Connect HTTP signal

func load_game() -> void:
	if not FileAccess.file_exists(SAVE_FILE):
		return
	var file := FileAccess.open(SAVE_FILE, FileAccess.READ)
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed == null:
		return
	pending_data = parsed
	chunk_queue.clear()
	is_requesting_chunk = false
	tile_map_layer.clear()
	generated_chunks.clear()
	get_tree().reload_current_scene()
	# Reconstruct chunks locally
	var chunks_dict: Dictionary = pending_data.get("chunks", {})
	deserialize_and_build_chunks(chunks_dict)

func serialize_chunks() -> Dictionary:
	var result := {}
	for coord: Vector2i in generated_chunks.keys():
		result["%d,%d" % [coord.x, coord.y]] = generated_chunks[coord]
	return result

func deserialize_and_build_chunks(chunks_dict: Dictionary) -> void:
	for key_str in chunks_dict.keys():
		var parts = key_str.split(",")
		if parts.size() == 2:
			var coord = Vector2i(int(parts[0]), int(parts[1]))
			var matrix = chunks_dict[key_str]
			generated_chunks[coord] = matrix
			build_chunk(coord, matrix)

@rpc("reliable")
func sync_full_world(chunks_dict: Dictionary) -> void:
	tile_map_layer.clear()
	generated_chunks.clear()
	

func setup_tile_sources() -> void:
	if not tile_map_layer.tile_set:
		tile_map_layer.tile_set = TileSet.new()
		
	var tile_set: TileSet = tile_map_layer.tile_set
	
	if tile_set.get_physics_layers_count() == 0:
		tile_set.add_physics_layer()

	for id in TILE_TEXTURES.keys():
		var path: String = TILE_TEXTURES[id]
		
		if not FileAccess.file_exists(path):
			if id == 9 and FileAccess.file_exists(TILE_TEXTURES[8]):
				path = TILE_TEXTURES[8]
			else:
				printerr("Texture file not found: ", path)
				continue

		var texture: Texture2D = load(path)
		var tex_size: Vector2i = texture.get_size()
		
		if id == 0:
			tile_set.tile_size = tex_size

		var source = TileSetAtlasSource.new()
		source.texture = texture
		source.texture_region_size = tex_size
		source.create_tile(Vector2i(0, 0))

		if tile_set.has_source(id):
			tile_set.remove_source(id)
		tile_set.add_source(source, id)

		if id > 0:
			var half_size: Vector2 = Vector2(tex_size) / 2.0
			var box_polygon = PackedVector2Array([
				Vector2(-half_size.x, -half_size.y),
				Vector2(half_size.x, -half_size.y),
				Vector2(half_size.x, half_size.y),
				Vector2(-half_size.x, half_size.y)
			])
			
			var tile_data = source.get_tile_data(Vector2i(0, 0), 0)
			if tile_data:
				tile_data.set_collision_polygons_count(0, 1)
				tile_data.set_collision_polygon_points(0, 0, box_polygon)

# ==========================================
# EDGE & CORNER PROXIMITY DETECTION
# ==========================================

func check_players_proximity() -> void:
	var level := get_tree().current_scene
	var player := level.find_child("player", true, false) as Node2D
	if player == null:
		return
	else:
		var local_tile = tile_map_layer.local_to_map(tile_map_layer.to_local(player.global_position))
		
		var current_chunk = Vector2i(
			floori(float(local_tile.x) / float(CHUNK_SIZE)),
			floori(float(local_tile.y) / float(CHUNK_SIZE))
		)
		
		var rel_x = local_tile.x - (current_chunk.x * CHUNK_SIZE)
		var rel_y = local_tile.y - (current_chunk.y * CHUNK_SIZE)
		
		var near_left = rel_x < TRIGGER_DISTANCE
		var near_right = rel_x >= (CHUNK_SIZE - TRIGGER_DISTANCE)
		var near_top = rel_y < TRIGGER_DISTANCE
		var near_bottom = rel_y >= (CHUNK_SIZE - TRIGGER_DISTANCE)
		
		if near_left:
			queue_chunk(current_chunk + Vector2i(-1, 0))
		if near_right:
			queue_chunk(current_chunk + Vector2i(1, 0))
		if near_top:
			queue_chunk(current_chunk + Vector2i(0, -1))
		if near_bottom:
			queue_chunk(current_chunk + Vector2i(0, 1))
			
		if near_left and near_top:
			queue_chunk(current_chunk + Vector2i(-1, -1))
		if near_right and near_top:
			queue_chunk(current_chunk + Vector2i(1, -1))
		if near_left and near_bottom:
			queue_chunk(current_chunk + Vector2i(-1, 1))
		if near_right and near_bottom:
			queue_chunk(current_chunk + Vector2i(1, 1))

# ==========================================
# CHUNK QUEUE & REQUESTS
# ==========================================

func queue_chunk(coord: Vector2i) -> void:
	if generated_chunks.has(coord) or coord in chunk_queue:
		return

	if is_requesting_chunk and current_requesting_coord == coord:
		return

	chunk_queue.append(coord)
	process_chunk_queue()

func process_chunk_queue() -> void:
	if is_requesting_chunk or chunk_queue.is_empty():
		return
		
	is_requesting_chunk = true
	current_requesting_coord = chunk_queue.pop_front()
	
	print("Requesting AI for chunk at: ", current_requesting_coord)
	await get_tree().create_timer(3).timeout
	request_ai_chunk(current_requesting_coord)

func request_ai_chunk(coord: Vector2i) -> void:
	var url := "http://127.0.0.1:5000/ask"
	var headers := ["Content-Type: application/json"]
	var data := {
		"message": "Generate a valid 20x20 2D array of integers representing a colorful top-down map that is maze shaped, but very very open at coordinates %s." % str(coord),
		"reset": false
	}
	var err = http.request(url, headers, HTTPClient.METHOD_POST, JSON.stringify(data))
	if err != OK:
		printerr("HTTP Request error: ", err)
		build_and_finalize_chunk(current_requesting_coord, get_fallback_chunk())

func _on_ai_chunk_received(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var target_coord = current_requesting_coord
	
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		printerr("AI Error (Code: %d). Using fallback for chunk %s." % [response_code, str(target_coord)])
		build_and_finalize_chunk(target_coord, get_fallback_chunk())
		return
		
	var body_text = body.get_string_from_utf8()
	var json_res = JSON.parse_string(body_text)
	if typeof(json_res) != TYPE_DICTIONARY or not json_res.has("reply"):
		build_and_finalize_chunk(target_coord, get_fallback_chunk())
		return
		
	var raw_reply: String = json_res["reply"]
	var start_idx = raw_reply.find("[")
	var end_idx = raw_reply.rfind("]")
	if start_idx != -1 and end_idx != -1 and end_idx > start_idx:
		raw_reply = raw_reply.substr(start_idx, end_idx - start_idx + 1)
		
	var matrix = JSON.parse_string(raw_reply)
	if matrix == null or not matrix is Array:
		build_and_finalize_chunk(target_coord, get_fallback_chunk())
		return
		
	build_and_finalize_chunk(target_coord, matrix)

func build_and_finalize_chunk(chunk_coord: Vector2i, matrix: Array) -> void:
	generated_chunks[chunk_coord] = matrix
	build_chunk(chunk_coord, matrix)
	sync_chunk_to_client.rpc(chunk_coord, matrix)
	
		
	is_requesting_chunk = false
	process_chunk_queue()

# ==========================================
# CHUNK DRAWING
# ==========================================

@rpc("reliable")
func sync_chunk_to_client(chunk_coord: Vector2i, matrix: Array) -> void:
	if not generated_chunks.has(chunk_coord):
		generated_chunks[chunk_coord] = matrix
		build_chunk(chunk_coord, matrix)

func build_chunk(chunk_coord: Vector2i, matrix: Array) -> void:
	var base_tile_x = chunk_coord.x * CHUNK_SIZE
	var base_tile_y = chunk_coord.y * CHUNK_SIZE
	
	for y in range(matrix.size()):
		for x in range(matrix[y].size()):
			var cell_type = int(matrix[y][x])
			var global_tile_pos = Vector2i(base_tile_x + x, base_tile_y + y)
			
			if (x == 9 or x == 10) and (y == 0 or y == 19):
				cell_type = 0
			if (y == 9 or y == 10) and (x == 0 or x == 19):
				cell_type = 0
				
			cell_type = clampi(cell_type, 0, 9)
			tile_map_layer.set_cell(global_tile_pos, cell_type, Vector2i(0, 0))
				
			if cell_type == 0 and chunk_coord == Vector2i(0, 0):
				var world_pos = tile_map_layer.to_global(tile_map_layer.map_to_local(global_tile_pos))

func get_fallback_chunk() -> Array:
	var file_path := "res://saving/level_40x40.json"
	if not FileAccess.file_exists(file_path):
		push_error("Fallback JSON not found at: " + file_path)
		return []
		
	var file := FileAccess.open(file_path, FileAccess.READ)
	var data = JSON.parse_string(file.get_as_text())
	
	if typeof(data) != TYPE_ARRAY or data.is_empty():
		push_error("Invalid 2D array in fallback JSON")
		return []
		
	var rotations := randi_range(0, 3)
	for i in range(rotations):
		data = _rotate_90_cw(data)
		
	return data

func _rotate_90_cw(grid: Array) -> Array:
	var height := grid.size()
	var width: int = grid[0].size()
	var rotated: Array = []
	
	for x in range(width):
		var new_row: Array = []
		for y in range(height - 1, -1, -1):
			new_row.append(grid[y][x])
		rotated.append(new_row)
		
	return rotated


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
