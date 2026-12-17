extends CharacterBody3D

signal score_changed(score: int)

@export var speed: float = 6.5
@export var sprint_speed: float = 9.5
@export var jump_velocity: float = 4.8
@export var mouse_sensitivity: float = 0.0025

@onready var head: Node3D = $Head
@onready var weapon_manager = $Head/Camera3D/WeaponHolder
@onready var health_component = $HealthComponent

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var score: int = 0

func _ready() -> void:
	add_to_group("player")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_setup_actions()
	health_component.died.connect(_on_died)

func _setup_actions() -> void:
	var keys := {
		"move_forward": KEY_W,
		"move_back": KEY_S,
		"move_left": KEY_A,
		"move_right": KEY_D,
		"jump": KEY_SPACE
	}
	for action in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			var ev := InputEventKey.new()
			ev.physical_keycode = keys[action]
			InputMap.action_add_event(action, ev)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var scoped: bool = weapon_manager.is_scoped if weapon_manager else false
		var sens: float = mouse_sensitivity * (0.35 if scoped else 1.0)
		rotate_y(-event.relative.x * sens)
		head.rotate_x(-event.relative.y * sens)
		head.rotation.x = clamp(head.rotation.x, deg_to_rad(-85.0), deg_to_rad(85.0))
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta

	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = jump_velocity

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
	var current_speed := sprint_speed if Input.is_key_pressed(KEY_SHIFT) else speed
	if weapon_manager and weapon_manager.is_scoped:
		current_speed *= 0.5

	if direction:
		velocity.x = direction.x * current_speed
		velocity.z = direction.z * current_speed
	else:
		velocity.x = move_toward(velocity.x, 0.0, current_speed)
		velocity.z = move_toward(velocity.z, 0.0, current_speed)

	move_and_slide()

func add_score(amount: int) -> void:
	if amount == 0:
		return
	score += amount
	score_changed.emit(score)

func _on_died() -> void:
	call_deferred("_restart_scene")

func _restart_scene() -> void:
	get_tree().reload_current_scene()
