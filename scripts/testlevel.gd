class_name Game
extends Node

const PORT = 25565
const SOURCE_ID = 0
const CHUNK_SIZE = 20
const TRIGGER_DISTANCE = 5
const SAVE_FILE_PATH = "user://savegame.json"

# Colors for walls 1 to 9
const WALL_COLORS = {
	1: Color("ff4d4d"), # Neon Red
	2: Color("4d79ff"), # Royal Blue
	3: Color("4dff4d"), # Lime Green
	4: Color("ffff4d"), # Yellow
	5: Color("b84dff"), # Purple
	6: Color("4dffff"), # Cyan
	7: Color("ff944d"), # Orange
	8: Color("ff4da6"), # Pink
	9: Color("d9d9d9")  # Gray / Concrete
}

@onready var http: HTTPRequest = $HTTPRequest
@onready var tile_map_layer: TileMapLayer = $TileMapLayer

var current_map_matrix: Array = []

var proximity_timer: float = 0.0

func _ready() -> void:
	Save.setup(self)

	if Save.tile_map_layer == null or Save.http == null:
		return
	http.request_completed.connect(_on_ai_map_received)
	
	# Scale tiles 5x
	tile_map_layer.scale = Vector2(5.0, 5.0)
	
	# Create tinted alternative tiles
	setup_colored_wall_tiles()
	Save.setup_tile_sources()
	Save.apply_pending()


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
		
	proximity_timer += delta
	if proximity_timer >= 0.25:
		proximity_timer = 0.0
		Save.check_players_proximity()
		
		

func setup_colored_wall_tiles() -> void:
	var tile_set = tile_map_layer.tile_set
	if not tile_set:
		printerr("ERROR: TileMapLayer has no TileSet assigned in the Inspector!")
		return
		
	# 1. Automatically create a Physics Layer if none exists
	if tile_set.get_physics_layers_count() == 0:
		tile_set.add_physics_layer()
		print("Added Physics Layer 0 to TileSet.")

	var source = tile_set.get_source(SOURCE_ID) as TileSetAtlasSource
	if not source:
		printerr("ERROR: Could not find TileSetAtlasSource with ID %d" % SOURCE_ID)
		return

	# 2. Calculate a square collision box matching the tile size (centered at 0, 0)
	var half_size: Vector2 = Vector2(tile_set.tile_size) / 2.0
	var box_polygon = PackedVector2Array([
		Vector2(-half_size.x, -half_size.y),
		Vector2(half_size.x, -half_size.y),
		Vector2(half_size.x, half_size.y),
		Vector2(-half_size.x, half_size.y)
	])

	# 3. Apply color AND collision hitbox to all alternative tiles (1 to 9)
	for wall_id in WALL_COLORS.keys():
		if not source.has_alternative_tile(Vector2i(0, 0), wall_id):
			source.create_alternative_tile(Vector2i(0, 0), wall_id)
		
		var tile_data = source.get_tile_data(Vector2i(0, 0), wall_id)
		if tile_data:
			# Apply color tint
			tile_data.modulate = WALL_COLORS[wall_id]
			
			# Apply solid collision polygon to Physics Layer 0
			tile_data.set_collision_polygons_count(0, 1)
			tile_data.set_collision_polygon_points(0, 0, box_polygon)

	# Also give the base tile (0, 0) collision just in case
	var base_data = source.get_tile_data(Vector2i(0, 0), 0)
	if base_data:
		base_data.set_collision_polygons_count(0, 1)
		base_data.set_collision_polygon_points(0, 0, box_polygon)

	
	request_ai_maze()


func request_ai_maze() -> void:
	var url := "http://127.0.0.1:5000/ask"
	var headers := ["Content-Type: application/json"]
	var data := {
		"message": "Generate a fresh 20x20 colorful city maze with walls 1-9.",
		"reset": true
	}
	var err = http.request(url, headers, HTTPClient.METHOD_POST, JSON.stringify(data))
	if err != OK:
		printerr("HTTP Request failed to send. Error code: ", err)
		load_fallback_map()

func _on_ai_map_received(result: int, response_code: int, headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		printerr("AI Server error (Code: %d). Loading fallback map..." % response_code)
		load_fallback_map()
		return

	var body_text = body.get_string_from_utf8()
	var json_res = JSON.parse_string(body_text)
	
	if typeof(json_res) != TYPE_DICTIONARY or not json_res.has("reply"):
		printerr("Invalid response from Flask. Loading fallback map...")
		load_fallback_map()
		return

	var raw_reply: String = json_res["reply"]
	
	# Extract only the 2D array portion between [ and ]
	var start_idx = raw_reply.find("[")
	var end_idx = raw_reply.rfind("]")
	if start_idx != -1 and end_idx != -1 and end_idx > start_idx:
		raw_reply = raw_reply.substr(start_idx, end_idx - start_idx + 1)

	var matrix = JSON.parse_string(raw_reply)
	if matrix == null or not matrix is Array:
		printerr("Could not parse matrix from AI. Loading fallback map...")
		load_fallback_map()
		return

	# Success: Build AI Map
	current_map_matrix = matrix
	build_map(matrix)

func load_fallback_map() -> void:
	# Generates a quick procedural 20x20 map so the game never freezes if AI fails
	var fallback: Array = []
	for y in range(20):
		var row: Array = []
		for x in range(20):
			if x == 0 or x == 19 or y == 0 or y == 19:
				row.append(randi_range(1, 9))
			elif (x % 3 == 0 and y % 3 == 0):
				row.append(randi_range(1, 9))
			else:
				row.append(0)
		fallback.append(row)
	
	current_map_matrix = fallback
	build_map(fallback)

@rpc("reliable")
func sync_map_to_client(matrix: Array) -> void:
	current_map_matrix = matrix
	build_map(matrix)

func build_map(matrix: Array) -> void:
	tile_map_layer.clear()

	for y in range(matrix.size()):
		for x in range(matrix[y].size()):
			var cell_type = int(matrix[y][x])
			var cell_pos = Vector2i(x, y)
			
			if cell_type >= 1 and cell_type <= 9:
				# Set cell with colored alternative tile ID
				tile_map_layer.set_cell(cell_pos, SOURCE_ID, Vector2i(0, 0), cell_type)
			else:
				# Air / Walkable Corridor
				tile_map_layer.set_cell(cell_pos, SOURCE_ID, Vector2i(-1, -1))
				
				# Add to spawn locations
				var world_pos = tile_map_layer.to_global(tile_map_layer.map_to_local(cell_pos))
