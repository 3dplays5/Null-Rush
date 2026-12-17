
extends CharacterBody2D

var dmg = 1
var health: int = 100

const SPEED = 500.0

@onready var gun = $gun
@onready var ammo: Label = $CanvasLayer/Control/ammo
@onready var healthLabel = $CanvasLayer/Control/healthLabel
@onready var enemiesleft = $"CanvasLayer/Control/Enemies alive"
@onready var shopui = $"CanvasLayer/shop UI"

var bullets = 12
var reserve = 120
var maxbullets = 12

var is_dead: bool = false


func _ready() -> void:
	print("PLAYER SCRIPT READY")
	print("PLAYER PROCESS MODE: ", process_mode)
	print("PLAYER IS INSIDE TREE: ", is_inside_tree())
	print("PLAYER PROCESSING: ", is_processing())
	print("PLAYER PHYSICS PROCESSING: ", is_physics_processing())
	print("TREE PAUSED: ", get_tree().paused)
	print("PLAYER PARENT: ", get_parent().name)
	print("PARENT PROCESS MODE: ", get_parent().process_mode)
	print("PARENT PROCESSING: ", get_parent().is_processing())
	print("PARENT PHYSICS PROCESSING: ", get_parent().is_physics_processing())
	var is_owner = is_multiplayer_authority()

	print("PLAYER: ", name)
	print("Authority ID: ", get_multiplayer_authority())
	print("My peer ID: ", multiplayer.get_unique_id())
	print("Is owner: ", is_owner)

	$Camera2D.enabled = is_owner
	$CanvasLayer.visible = is_owner

	shopui.hide()

func _process(delta: float) -> void:
	pass
	#print("PROCESS CALLBACK")

func _physics_process(delta: float) -> void:
	#print("Physics running")
	#print("PHYSICS CALLBACK")

	# Only control your own player.
	if not is_multiplayer_authority():
		return

	if is_dead:
		return

	if health <= 0:
		death()
		return

	if Input.is_action_pressed("W"):
		velocity.y = -SPEED
	elif Input.is_action_pressed("S"):
		velocity.y = SPEED
	else:
		velocity.y = 0

	if Input.is_action_pressed("A"):
		velocity.x = -SPEED
	elif Input.is_action_pressed("D"):
		velocity.x = SPEED
	else:
		velocity.x = 0

	move_and_slide()

	# Synchronize position with other players.
	sync_position.rpc(global_position)

	# Update local UI.
	ammo.text = "AMMO: " + str(bullets) + "/" + str(reserve)
	healthLabel.text = "HEALTH: " + str(health)
	enemiesleft.text = "ENEMIES ALIVE: " + str(Globals.to_kill)


@rpc("authority", "call_remote", "unreliable")
func sync_position(pos: Vector2) -> void:
	if not is_multiplayer_authority():
		global_position = pos


func shop() -> void:
	if is_multiplayer_authority():
		shopui.show()


func shopexit() -> void:
	shopui.hide()


func _on_shop_ui_ammoup() -> void:
	reserve += 24
	maxbullets += 2


func _on_shop_ui_healthup() -> void:
	health += 25


func death() -> void:
	if is_dead:
		return

	is_dead = true
	MultiplayerManager.request_player_death()


func _input(event):
	if not is_multiplayer_authority():
		return

	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_S and event.ctrl_pressed:
			Save.save_game()

		if event.keycode == KEY_L and event.ctrl_pressed:
			Save.load_game()
