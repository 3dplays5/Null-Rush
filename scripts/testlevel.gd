extends Node2D

@onready var tile_map: TileMapLayer = $TileMapLayer
@onready var players: Node2D = $Players
@onready var http_request: HTTPRequest = $HTTPRequest

const CHUNK_SIZE: int = 20
const TILE_PIXEL_SIZE: Vector2i = Vector2i(16, 16)
const MAP_SCALE: float = 5.0
const TRIGGER_DISTANCE: int = 5 # Cells from boundary to trigger neighbor generation

var generated_chunks: Dictionary = {} # Vector2i -> Array (20x20 matrix)
var pending_chunks: Array[Vector2i] = []
var is_requesting: bool = false
var current_request_chunk: Vector2i

# Texture paths
const TILE_TEXTURES = {
	0: "res://path1.png",
	1: "res://building1.png",
	2: "res://building2.png",
	3: "res://building3.png",
	4: "res://building4.png",
	5: "res://building5.png",
	6: "res://building6.png",
	7: "res://building7.png",
	8: "res://building8.png",
	9: "res://building9.png"
}

func _ready() -> void:
	Globals.to_kill = 30
	Globals.to_spawn = Globals.to_kill
	# 1. Scale the TileMapLayer 5x larger than player
	tile_map.scale = Vector2(MAP_SCALE, MAP_SCALE)

	# 2. Setup TileSet with collision layers and textures
	setup_tileset()

	# 3. Connect HTTP request
	http_request.request_completed.connect(_on_http_request_completed)

	# 4. Generate starting chunk at (0, 0)
	request_chunk(Vector2i(0, 0))
	Globals.playing = true

func _process(_delta: float) -> void:
	#print("LEVEL PROCESS CALLBACK")
	var player = players.get_node_or_null("1")
	if player:
		print("PLAYER STILL EXISTS: ", player.is_inside_tree())
	check_player_chunk_proximity()
	process_chunk_queue()

# --- Proximity & Infinite Generation ---

func check_player_chunk_proximity() -> void:

	for player in players.get_children():

		if not is_instance_valid(player):
			continue

		if player.is_queued_for_deletion():
			continue

		# Convert player world position to tile coordinates
		var effective_tile_size: Vector2 = Vector2(TILE_PIXEL_SIZE) * MAP_SCALE

		var player_tile: Vector2i = Vector2i(
			int(floor(player.global_position.x / effective_tile_size.x)),
			int(floor(player.global_position.y / effective_tile_size.y))
		)

		# Calculate current chunk coordinates
		var current_chunk: Vector2i = Vector2i(
			int(floor(float(player_tile.x) / CHUNK_SIZE)),
			int(floor(float(player_tile.y) / CHUNK_SIZE))
		)

		var local_x: int = posmod(player_tile.x, CHUNK_SIZE)
		var local_y: int = posmod(player_tile.y, CHUNK_SIZE)

		var check_offsets: Array[Vector2i] = []

		if local_x <= TRIGGER_DISTANCE:
			check_offsets.append(Vector2i(-1, 0))
		elif local_x >= CHUNK_SIZE - 1 - TRIGGER_DISTANCE:
			check_offsets.append(Vector2i(1, 0))

		if local_y <= TRIGGER_DISTANCE:
			check_offsets.append(Vector2i(0, -1))
		elif local_y >= CHUNK_SIZE - 1 - TRIGGER_DISTANCE:
			check_offsets.append(Vector2i(0, 1))

		if local_x <= TRIGGER_DISTANCE and local_y <= TRIGGER_DISTANCE:
			check_offsets.append(Vector2i(-1, -1))
		elif local_x >= CHUNK_SIZE - 1 - TRIGGER_DISTANCE and local_y <= TRIGGER_DISTANCE:
			check_offsets.append(Vector2i(1, -1))
		elif local_x <= TRIGGER_DISTANCE and local_y >= CHUNK_SIZE - 1 - TRIGGER_DISTANCE:
			check_offsets.append(Vector2i(-1, 1))
		elif local_x >= CHUNK_SIZE - 1 - TRIGGER_DISTANCE and local_y >= CHUNK_SIZE - 1 - TRIGGER_DISTANCE:
			check_offsets.append(Vector2i(1, 1))

		for offset in check_offsets:
			request_chunk(current_chunk + offset)


func request_chunk(chunk_coord: Vector2i) -> void:
	if generated_chunks.has(chunk_coord) or pending_chunks.has(chunk_coord):
		return
	if is_requesting and current_request_chunk == chunk_coord:
		return
	pending_chunks.append(chunk_coord)

func process_chunk_queue() -> void:
	if is_requesting or pending_chunks.is_empty():
		return

	# Ensure HTTPRequest is idle
	if http_request.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return

	current_request_chunk = pending_chunks.pop_front()
	is_requesting = true

	var body = JSON.stringify({
		"message": "Generate a 20x20 top-down map chunk for coordinates %d,%d." % [current_request_chunk.x, current_request_chunk.y],
		"seed": randi()
	})
	var headers = ["Content-Type: application/json"]
	var error = http_request.request("http://127.0.0.1:5000/ask", headers, HTTPClient.METHOD_POST, body)
	if error != OK:
		print("HTTP Request failed to start: ", error)
		is_requesting = false
		# Fallback: generate local chunk on error
		generate_fallback_chunk(current_request_chunk)

func _on_http_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	is_requesting = false

	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		print("AI generation failed (Code %d). Using procedural fallback." % response_code)
		generate_fallback_chunk(current_request_chunk)
		return

	var json = JSON.new()
	if json.parse(body.get_string_from_utf8()) == OK:
		var response_data = json.data
		var matrix_raw = response_data.get("reply", "")

		# Parse inner matrix string if returned as string
		var matrix_json = JSON.new()
		if typeof(matrix_raw) == TYPE_STRING and matrix_json.parse(matrix_raw) == OK:
			build_chunk(current_request_chunk, matrix_json.data)
		elif typeof(matrix_raw) == TYPE_ARRAY:
			build_chunk(current_request_chunk, matrix_raw)
		else:
			generate_fallback_chunk(current_request_chunk)
	else:
		generate_fallback_chunk(current_request_chunk)

func build_chunk(chunk_coord: Vector2i, matrix: Array) -> void:
	# Keep existing chunk intact
	if generated_chunks.has(chunk_coord):
		return

	generated_chunks[chunk_coord] = matrix
	Save.chunks[str(chunk_coord.x) + "," + str(chunk_coord.y)] = matrix

	var start_tile_x = chunk_coord.x * CHUNK_SIZE
	var start_tile_y = chunk_coord.y * CHUNK_SIZE

	for y in range(CHUNK_SIZE):
		for x in range(CHUNK_SIZE):
			var tile_id: int = 0
			if y < matrix.size() and x < matrix[y].size():
				tile_id = int(matrix[y][x])

			# Guarantee corridors on chunk boundaries (middle columns/rows)
			if x == 9 or x == 10 or y == 9 or y == 10:
				tile_id = 0

			tile_id = clampi(tile_id, 0, 9)
			var world_cell = Vector2i(start_tile_x + x, start_tile_y + y)
			tile_map.set_cell(world_cell, tile_id, Vector2i.ZERO)

func generate_fallback_chunk(chunk_coord: Vector2i) -> void:
	var matrix: Array = []
	for y in range(CHUNK_SIZE):
		var row: Array = []
		for x in range(CHUNK_SIZE):
			if x == 9 or x == 10 or y == 9 or y == 10:
				row.append(0)
			else:
				row.append(randi_range(0, 9) if randf() < 0.25 else 0)
		matrix.append(row)
	build_chunk(chunk_coord, matrix)

# --- TileSet Setup with Collisions & Textures ---
func setup_tileset() -> void:
	var ts = TileSet.new()
	ts.tile_size = TILE_PIXEL_SIZE
	ts.add_physics_layer() # Physics Layer 0 for solid wall hitboxes

	for id in range(10):
		var tex_path = TILE_TEXTURES.get(id, "")
		var texture: Texture2D

		if ResourceLoader.exists(tex_path):
			texture = load(tex_path)
		else:
			# Fallback solid color image so tiles are never missing/white
			var img = Image.create(16, 16, false, Image.FORMAT_RGBA8)
			var color = Color(0.2, 0.2, 0.2) if id == 0 else Color(0.7 - id * 0.05, 0.3, 0.2)
			img.fill(color)
			texture = ImageTexture.create_from_image(img)

		var source = TileSetAtlasSource.new()
		source.texture = texture
		source.texture_region_size = TILE_PIXEL_SIZE
		ts.add_source(source, id)

		source.create_tile(Vector2i.ZERO)

		# Add full-box collision to buildings (1 through 9). 0 is walkable path.
		if id > 0:
			var tile_data = source.get_tile_data(Vector2i.ZERO, 0)
			if tile_data:
				var half_size = Vector2(TILE_PIXEL_SIZE) / 2.0
				var polygon = PackedVector2Array([
					-half_size,
					Vector2(half_size.x, -half_size.y),
					half_size,
					Vector2(-half_size.x, half_size.y)
				])
				tile_data.add_collision_polygon(0)
				tile_data.set_collision_polygon_points(0, 0, polygon)

	tile_map.tile_set = ts

# --- Rebuild From Save ---
func rebuild_all_chunks(saved_chunks: Dictionary) -> void:
	tile_map.clear()
	generated_chunks.clear()
	for key in saved_chunks.keys():
		var parts = key.split(",")
		if parts.size() == 2:
			var coord = Vector2i(int(parts[0]), int(parts[1]))
			build_chunk(coord, saved_chunks[key])
