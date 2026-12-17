extends CharacterBody3D

@export var move_speed: float = 6.0
@export var patrol_speed: float = 4.0
@export var detection_range: float = 35.0
@export var stop_distance: float = 8.0
@export var attack_interval: float = 1.2
@export var attack_damage: int = 10
@export var walk_frequency: float = 8.5
@export var walk_swing: float = 0.35

@onready var health_component = $HealthComponent
@onready var bot_character = get_node_or_null("bot_character")
@onready var weapon_mount: Node3D = get_node_or_null("WeaponMount") as Node3D
@onready var attack_ray: RayCast3D = get_node_or_null("AttackRay") as RayCast3D
@onready var wall_ray: RayCast3D = get_node_or_null("WallRay") as RayCast3D

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var player: Node3D
var player_health
var attack_timer: float = 0.0
var hit_flash_timer: float = 0.0
var muzzle_flash_timer: float = 0.0
var walk_phase: float = 0.0
var last_health: int = 0
var is_chasing: bool = false
var wander_dir: Vector3 = Vector3.ZERO
var wander_timer: float = 0.0
var character_meshes: Array[MeshInstance3D] = []
var walk_limbs: Array[Node3D] = []
var walk_base_x: Array[float] = []
var walk_factors: Array[float] = []
var saved_overrides: Dictionary = {}
var hit_material: StandardMaterial3D
var muzzle_flash: Node3D
var muzzle_mesh: MeshInstance3D
var muzzle_light: OmniLight3D

func _ready() -> void:
	health_component.died.connect(_on_died)
	health_component.health_changed.connect(_on_health_changed)
	last_health = health_component.current_health
	if attack_ray:
		attack_ray.add_exception(self)
	if wall_ray:
		wall_ray.add_exception(self)
	_setup_hit_flash()
	_setup_walk_limbs()
	_setup_muzzle_flash()
	player = _find_player()
	_bind_player_health()
	_pick_wander_direction()

func _find_player() -> Node3D:
	var grouped := get_tree().get_first_node_in_group("player") as Node3D
	if grouped:
		return grouped
	var scene := get_tree().current_scene
	if scene:
		var node := scene.get_node_or_null("Player")
		if node is Node3D:
			return node as Node3D
	return null

func _bind_player_health() -> void:
	player_health = null
	if player and is_instance_valid(player):
		player_health = player.get_node_or_null("HealthComponent")

func _setup_hit_flash() -> void:
	hit_material = StandardMaterial3D.new()
	hit_material.albedo_color = Color(1.0, 0.1, 0.1)
	hit_material.emission_enabled = true
	hit_material.emission = Color(1.0, 0.05, 0.05)
	hit_material.emission_energy_multiplier = 1.5
	if bot_character:
		_collect_character_meshes(bot_character)

func _collect_character_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		character_meshes.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_character_meshes(child)

func _setup_muzzle_flash() -> void:
	muzzle_flash = Node3D.new()
	muzzle_flash.position = Vector3(0.0, 0.07, -0.5)
	muzzle_flash.visible = false
	if weapon_mount:
		weapon_mount.add_child(muzzle_flash)
	else:
		add_child(muzzle_flash)

	var flash_material := StandardMaterial3D.new()
	flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_material.albedo_color = Color(1.0, 0.8, 0.3)
	flash_material.emission_enabled = true
	flash_material.emission = Color(1.0, 0.55, 0.1)
	flash_material.emission_energy_multiplier = 3.0

	var flash_sphere := SphereMesh.new()
	flash_sphere.radius = 0.045
	flash_sphere.height = 0.09
	flash_sphere.radial_segments = 8
	flash_sphere.rings = 4
	muzzle_mesh = MeshInstance3D.new()
	muzzle_mesh.mesh = flash_sphere
	muzzle_mesh.material_override = flash_material
	muzzle_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	muzzle_flash.add_child(muzzle_mesh)

	muzzle_light = OmniLight3D.new()
	muzzle_light.light_color = Color(1.0, 0.65, 0.25)
	muzzle_light.light_energy = 1.5
	muzzle_light.omni_range = 3.5
	muzzle_light.shadow_enabled = false
	muzzle_flash.add_child(muzzle_light)

func _setup_walk_limbs() -> void:
	if not bot_character:
		return
	var candidates: Array[Node3D] = []
	_collect_node3d(bot_character, candidates)
	var definitions: Array[Dictionary] = [
		{"tokens": ["leg_l", "legl", "leftleg", "left_leg"], "factor": 1.0},
		{"tokens": ["leg_r", "legr", "rightleg", "right_leg"], "factor": -1.0},
		{"tokens": ["arm_l", "arml", "leftarm", "left_arm"], "factor": -0.6},
		{"tokens": ["arm_r", "armr", "rightarm", "right_arm"], "factor": 0.4}
	]
	for definition in definitions:
		var tokens: Array = definition["tokens"]
		var limb := _find_limb(candidates, tokens)
		if limb:
			walk_limbs.append(limb)
			walk_base_x.append(limb.rotation.x)
			walk_factors.append(float(definition["factor"]))

func _collect_node3d(node: Node, out: Array[Node3D]) -> void:
	if node is Node3D:
		out.append(node as Node3D)
	for child in node.get_children():
		_collect_node3d(child, out)

func _find_limb(candidates: Array[Node3D], tokens: Array) -> Node3D:
	for token in tokens:
		var wanted := String(token).to_lower()
		for node in candidates:
			if node == bot_character:
				continue
			if String(node.name).to_lower().contains(wanted):
				return node
	return null

func _pick_wander_direction() -> void:
	var angle := randf_range(0.0, TAU)
	wander_dir = Vector3(sin(angle), 0.0, cos(angle)).normalized()
	wander_timer = randf_range(2.0, 4.0)
	attack_timer = 0.0

func _update_wander(delta: float) -> void:
	wander_timer -= delta
	attack_timer = 0.0
	if wall_ray:
		wall_ray.force_raycast_update()
		if wall_ray.is_colliding():
			_pick_wander_direction()
	if wander_timer <= 0.0 or wander_dir.length_squared() < 0.01:
		_pick_wander_direction()
	_face_point(global_position + wander_dir)
	velocity.x = wander_dir.x * patrol_speed
	velocity.z = wander_dir.z * patrol_speed

func _face_point(target: Vector3) -> void:
	var flat := Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
	if flat.length_squared() < 0.000001:
		return
	look_at(global_position + flat, Vector3.UP)

func _physics_process(delta: float) -> void:
	_update_hit_flash(delta)
	if muzzle_flash_timer > 0.0:
		muzzle_flash_timer -= delta
		if muzzle_flash_timer <= 0.0 and muzzle_flash:
			muzzle_flash.visible = false

	if not is_on_floor():
		velocity.y -= gravity * delta

	if not player or not is_instance_valid(player):
		player = _find_player()
		_bind_player_health()

	is_chasing = false
	if player and is_instance_valid(player):
		var to_player := player.global_position - global_position
		to_player.y = 0.0
		var dist := to_player.length()

		if dist <= detection_range and dist > 0.001:
			is_chasing = true
			_face_point(player.global_position)
			if dist > stop_distance:
				var dir := to_player / dist
				velocity.x = dir.x * move_speed
				velocity.z = dir.z * move_speed
			else:
				velocity.x = move_toward(velocity.x, 0.0, move_speed)
				velocity.z = move_toward(velocity.z, 0.0, move_speed)
			if dist <= stop_distance or _has_line_of_sight():
				attack_timer -= delta
				if attack_timer <= 0.0:
					attack_timer = attack_interval
					_fire_at_player()
			else:
				attack_timer = 0.0
		else:
			_update_wander(delta)
	else:
		_update_wander(delta)

	move_and_slide()

	if not is_chasing and is_on_wall():
		_pick_wander_direction()

	_update_walk_animation(delta, velocity.length() > 0.2)

func _has_line_of_sight() -> bool:
	if not attack_ray or not player or not is_instance_valid(player):
		return false
	_aim_attack_ray(player.global_position + Vector3(0.0, 1.0, 0.0))
	return _ray_hits_player()

func _aim_attack_ray(target_pos: Vector3) -> void:
	if not attack_ray:
		return
	attack_ray.global_position = global_position + Vector3(0.0, 1.35, 0.0)
	attack_ray.target_position = attack_ray.to_local(target_pos)
	attack_ray.force_raycast_update()

func _ray_hits_player() -> bool:
	if not attack_ray or not attack_ray.is_colliding():
		return false
	return _collider_is_player(attack_ray.get_collider())

func _collider_is_player(collider: Object) -> bool:
	if collider == null:
		return false
	if collider == player:
		return true
	if collider is Node and player:
		var node := collider as Node
		var health := node.get_node_or_null("HealthComponent")
		if health and health == player_health:
			return true
	return false

func _fire_at_player() -> void:
	if muzzle_flash:
		muzzle_flash.visible = true
		muzzle_flash_timer = 0.05
	if not attack_ray or not player or not is_instance_valid(player):
		return
	_aim_attack_ray(player.global_position + Vector3(0.0, 1.0, 0.0))
	if not _ray_hits_player():
		return
	if player_health and is_instance_valid(player_health):
		player_health.take_damage(attack_damage)

func _update_walk_animation(delta: float, walking: bool) -> void:
	if walk_limbs.is_empty():
		return
	if walking:
		walk_phase += delta * walk_frequency
		for i in range(walk_limbs.size()):
			var limb := walk_limbs[i]
			if is_instance_valid(limb):
				limb.rotation.x = walk_base_x[i] + sin(walk_phase) * walk_swing * walk_factors[i]
	else:
		var weight: float = clamp(delta * 10.0, 0.0, 1.0)
		for i in range(walk_limbs.size()):
			var limb := walk_limbs[i]
			if is_instance_valid(limb):
				limb.rotation.x = lerp(limb.rotation.x, walk_base_x[i], weight)

func _on_health_changed(current: int, _maximum: int) -> void:
	if current < last_health:
		_start_hit_flash()
	last_health = current

func _start_hit_flash() -> void:
	if character_meshes.is_empty():
		return
	if hit_flash_timer <= 0.0:
		saved_overrides.clear()
		for mesh in character_meshes:
			if is_instance_valid(mesh):
				saved_overrides[mesh] = mesh.material_override
	for mesh in character_meshes:
		if is_instance_valid(mesh):
			mesh.material_override = hit_material
	hit_flash_timer = 0.1

func _update_hit_flash(delta: float) -> void:
	if hit_flash_timer <= 0.0:
		return
	hit_flash_timer -= delta
	if hit_flash_timer <= 0.0:
		for mesh in character_meshes:
			if is_instance_valid(mesh):
				mesh.material_override = saved_overrides.get(mesh) as Material
		saved_overrides.clear()

func take_damage(amount: int) -> void:
	if health_component:
		health_component.take_damage(amount)

func _on_died() -> void:
	var scorer := player
	if not scorer or not is_instance_valid(scorer):
		scorer = _find_player()
	if scorer and is_instance_valid(scorer) and scorer.has_method("add_score"):
		scorer.call("add_score", 1)
	queue_free()
