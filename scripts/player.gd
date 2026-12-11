extends CharacterBody2D
var dmg = 1
@onready var gun = $gun
@onready var ammo: Label = $CanvasLayer/Control/ammo
@onready var healthLabel = $CanvasLayer/Control/healthLabel
@onready var enemiesleft = $"CanvasLayer/Control/Enemies alive"
var health: int = 100
const SPEED = 500.0
const JUMP_VELOCITY = -400.0
@onready var shopui = $"CanvasLayer/shop UI"
var bullets = 12
var reserve = 120
var maxbullets = 12
func _ready() -> void:
	shopui.hide()

func _physics_process(delta: float) -> void:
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
	if health <= 0:
		death()
	
	move_and_slide()
	
	ammo.text = "AMMO: " + str(bullets) + "/" + str(reserve)
	healthLabel.text = "HEALTH: " + str(health)
	enemiesleft.text = "ENEMIES ALIVE: " + str(Globals.to_kill)


func shop():
	shopui.show()
func shopexit():
	shopui.hide()

func _on_shop_ui_ammoup() -> void:
	reserve += 24
	maxbullets += 2

func _on_shop_ui_healthup() -> void:
	health += 25

func death() -> void:
	get_tree().change_scene_to_file("res://scenes/death.tscn")

func _input(event):
	if event is InputEventKey:
		if event.pressed:
			if event.keycode == KEY_S and event.ctrl_pressed:
				Save.save_game()
			
			if event.keycode == KEY_L and event.ctrl_pressed:
				Save.load_game()
