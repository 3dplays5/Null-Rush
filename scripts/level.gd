extends Node2D
var matrix = null
# In Godot 4.3+, use TileMapLayer. In 4.0-4.2, use TileMap
@onready var tile_map_layer: TileMapLayer = $"."
# Define what each number in your JSON means.
# Assuming you use a single TileSet source (Source ID 0):
# Map the integer from JSON to the (X, Y) coordinate in your TileSet Atlas.
const TILE_DICTIONARY = {
	0: Vector2i(-1, -1), # Air (don't draw / clear cell)
	1: Vector2i(0, 0)     # Solid Tile (Row 0, Col 0 in your TileSet)
}

const SOURCE_ID = 0 # The ID of your TileSet Atlas (default is usually 0)

func _ready() -> void:
	Globals.to_spawn = 30
	Globals.to_kill = Globals.to_spawn
	load_and_build_map("res://saving/level_40x40.json")
	await get_tree().create_timer(10).timeout
	Globals.playing = true
	#load.hide()

func _physics_process(delta: float) -> void:
	pass

func load_and_build_map(file_path: String) -> void:
	# 1. Read the file
	if not FileAccess.file_exists(file_path):
		printerr("File does not exist: ", file_path)
		return

	var file = FileAccess.open(file_path, FileAccess.READ)
	var json_text = file.get_as_text()
	file.close()

	# 2. Parse JSON
	matrix = JSON.parse_string(json_text)

	if matrix == null or not matrix is Array:
		printerr("Failed to parse JSON or data is not a 2D Array")
		return

	# 3. Iterate through rows (Y) and columns (X)
	for y in range(matrix.size()):
		for x in range(matrix[y].size()):
			var tile_value = matrix[y][x]
			
			# Check if our value is in the dictionary
			if TILE_DICTIONARY.has(tile_value):
				var atlas_coords = TILE_DICTIONARY[tile_value]
				
				# Place the tile: set_cell(map_coordinate, source_id, atlas_coordinate)
				# If atlas_coords is (-1, -1), it clears/leaves the cell empty.
				tile_map_layer.set_cell(Vector2i(x, y), SOURCE_ID, atlas_coords)
