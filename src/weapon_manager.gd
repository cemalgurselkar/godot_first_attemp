extends Node3D

signal weapon_changed(weapon_name: String)
signal ammo_changed(current: int, magazine_size: int)
signal scope_changed(is_scoped: bool)
signal reload_changed(reloading: bool)

@export var mouse_sway_amount: float = 0.002
@export var sway_smooth: float = 10.0
@export var bob_amount: float = 0.015
@export var scope_fov: float = 25.0
@export var default_fov: float = 75.0

var weapons_data: Array[Dictionary] = [
	{"name": "Pistol", "path": "res://assets/weapons/pistol.glb", "rate": 0.25, "damage": 20, "recoil": 0.04, "magazine": 12, "reload_time": 0.9, "has_scope": false},
	{"name": "Assault Rifle", "path": "res://assets/weapons/assault_rifle.glb", "rate": 0.11, "damage": 25, "recoil": 0.06, "magazine": 30, "reload_time": 1.5, "has_scope": false},
	{"name": "Shotgun", "path": "res://assets/weapons/shotgun.glb", "rate": 0.70, "damage": 80, "recoil": 0.14, "magazine": 6, "reload_time": 1.8, "has_scope": false},
	{"name": "Sniper Rifle", "path": "res://assets/weapons/sniper_rifle.glb", "rate": 1.00, "damage": 120, "recoil": 0.18, "magazine": 5, "reload_time": 2.2, "has_scope": true}
]

var current_weapon_idx: int = 1
var weapon_nodes: Array[Node3D] = []
var ammo: Array[int] = []
var is_switching: bool = false
var is_reloading: bool = false
var is_scoped: bool = false
var fire_cooldown: float = 0.0
var reload_timer: float = 0.0
var default_pos: Vector3
var bob_time: float = 0.0
var sway_target: Vector2 = Vector2.ZERO
var switch_tween: Tween
var recoil_tween: Tween
var camera: Camera3D
var raycast: RayCast3D
var head: Node3D
var player_body: CharacterBody3D
var muzzle_flash: Node3D
var muzzle_light: OmniLight3D
var muzzle_mesh: MeshInstance3D
var muzzle_flash_timer: float = 0.0
var spark_mesh: SphereMesh
var spark_material: StandardMaterial3D

func _ready() -> void:
	camera = get_parent() as Camera3D
	if camera:
		raycast = camera.get_node_or_null("RayCast3D") as RayCast3D
		head = camera.get_parent() as Node3D
	var node: Node = get_parent()
	while node and not (node is CharacterBody3D):
		node = node.get_parent()
	player_body = node as CharacterBody3D
	if raycast and player_body:
		raycast.add_exception(player_body)
	default_pos = position
	_load_weapons()
	equip_weapon(1, true)
	_setup_effects()

func _setup_effects() -> void:
	spark_mesh = SphereMesh.new()
	spark_mesh.radius = 0.025
	spark_mesh.height = 0.05
	spark_mesh.radial_segments = 6
	spark_mesh.rings = 3
	spark_material = StandardMaterial3D.new()
	spark_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_material.albedo_color = Color(1.0, 0.8, 0.3)
	spark_material.emission_enabled = true
	spark_material.emission = Color(1.0, 0.55, 0.15)
	spark_material.emission_energy_multiplier = 2.5

	muzzle_flash = Node3D.new()
	muzzle_flash.visible = false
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

func _load_weapons() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	for w in weapons_data:
		var scene := load(w["path"]) as PackedScene
		if scene:
			var inst := scene.instantiate() as Node3D
			inst.visible = false
			add_child(inst)
			weapon_nodes.append(inst)
			ammo.append(int(w["magazine"]))

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		sway_target = event.relative
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		if not is_switching and not is_reloading and _current_weapon_has_scope():
			_set_scope(not is_scoped)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_1: equip_weapon(0)
			KEY_2: equip_weapon(1)
			KEY_3: equip_weapon(2)
			KEY_4: equip_weapon(3)
			KEY_R: reload()

func _process(delta: float) -> void:
	if fire_cooldown > 0.0:
		fire_cooldown -= delta

	if is_reloading:
		reload_timer -= delta
		if reload_timer <= 0.0:
			is_reloading = false
			ammo[current_weapon_idx] = int(weapons_data[current_weapon_idx]["magazine"])
			ammo_changed.emit(ammo[current_weapon_idx], int(weapons_data[current_weapon_idx]["magazine"]))
			reload_changed.emit(false)

	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and fire_cooldown <= 0.0 and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		shoot()

	if muzzle_flash_timer > 0.0:
		muzzle_flash_timer -= delta
		if muzzle_flash_timer <= 0.0 and muzzle_flash:
			muzzle_flash.visible = false

	_update_sway(delta)

func equip_weapon(idx: int, instant: bool = false) -> void:
	if idx < 0 or idx >= weapon_nodes.size():
		return
	if idx == current_weapon_idx and not instant:
		return
	if is_switching:
		return

	_set_scope(false)
	if is_reloading:
		is_reloading = false
		reload_changed.emit(false)
	current_weapon_idx = idx
	weapon_changed.emit(weapons_data[idx]["name"])
	ammo_changed.emit(ammo[idx], int(weapons_data[idx]["magazine"]))

	if instant:
		_show_weapon(idx)
		return

	is_switching = true
	if switch_tween and switch_tween.is_valid():
		switch_tween.kill()
	switch_tween = create_tween()
	switch_tween.tween_property(self, "position:y", default_pos.y - 0.35, 0.14).set_trans(Tween.TRANS_SINE)
	switch_tween.tween_callback(func(): _show_weapon(idx))
	switch_tween.tween_property(self, "position:y", default_pos.y, 0.18).set_trans(Tween.TRANS_SINE)
	switch_tween.tween_callback(func(): is_switching = false)

func _show_weapon(idx: int) -> void:
	for i in range(weapon_nodes.size()):
		weapon_nodes[i].visible = (i == idx)

func reload() -> void:
	if is_reloading or is_switching:
		return
	if current_weapon_idx < 0 or current_weapon_idx >= weapon_nodes.size():
		return
	var mag := int(weapons_data[current_weapon_idx]["magazine"])
	if ammo[current_weapon_idx] >= mag:
		return
	is_reloading = true
	reload_timer = float(weapons_data[current_weapon_idx]["reload_time"])
	_set_scope(false)
	reload_changed.emit(true)

func shoot() -> void:
	if is_switching or is_reloading:
		return
	if current_weapon_idx < 0 or current_weapon_idx >= weapons_data.size():
		return
	var w: Dictionary = weapons_data[current_weapon_idx]
	if ammo[current_weapon_idx] <= 0:
		reload()
		return
	ammo[current_weapon_idx] -= 1
	ammo_changed.emit(ammo[current_weapon_idx], int(w["magazine"]))
	fire_cooldown = float(w["rate"])
	_apply_recoil(w)
	_show_muzzle_flash()
	if raycast:
		raycast.force_raycast_update()
	_apply_damage(int(w["damage"]))

func _show_muzzle_flash() -> void:
	if not muzzle_flash:
		return
	muzzle_flash.global_position = _get_muzzle_position()
	muzzle_flash.visible = true
	muzzle_flash_timer = 0.05

func _get_muzzle_position() -> Vector3:
	if camera:
		return camera.global_position + camera.global_transform.basis * Vector3(0.2, -0.16, -0.9)
	if current_weapon_idx >= 0 and current_weapon_idx < weapon_nodes.size():
		var weapon: Node3D = weapon_nodes[current_weapon_idx]
		return weapon.global_position - weapon.global_transform.basis.z * 0.5
	return global_position

func _apply_damage(damage: int) -> void:
	if not raycast:
		return
	raycast.force_raycast_update()
	if not raycast.is_colliding():
		return
	var collider := raycast.get_collider()
	_spawn_impact_spark(raycast.get_collision_point(), raycast.get_collision_normal())
	if collider == null or not (collider is Node):
		return
	var current := collider as Node
	for _depth in range(4):
		if current == null:
			break
		var health := current.get_node_or_null("HealthComponent")
		if health and health.has_method("take_damage"):
			health.call("take_damage", damage)
			_debug_hit(collider as Node, health, damage)
			return
		if current.has_method("take_damage"):
			current.call("take_damage", damage)
			_debug_hit(collider as Node, current, damage)
			return
		current = current.get_parent()

func _debug_hit(collider: Node, target: Node, damage: int) -> void:
	var remaining := -1
	var health_node: Node = null
	if target.get_node_or_null("HealthComponent"):
		health_node = target.get_node_or_null("HealthComponent")
	elif target.has_method("take_damage") and target.get("current_health") != null:
		health_node = target
	if health_node:
		remaining = int(health_node.get("current_health"))
	print("Hit: %s | damage: %d | remaining health: %d" % [collider.name, damage, remaining])

func _spawn_impact_spark(point: Vector3, normal: Vector3) -> void:
	var spark := MeshInstance3D.new()
	spark.mesh = spark_mesh
	spark.material_override = spark_material
	spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var root := get_tree().current_scene
	if root:
		root.add_child(spark)
	else:
		add_child(spark)
	spark.global_position = point + normal * 0.02
	var timer := get_tree().create_timer(0.25)
	timer.timeout.connect(_free_spark.bind(spark))

func _free_spark(spark: MeshInstance3D) -> void:
	if is_instance_valid(spark):
		spark.queue_free()

func _apply_recoil(w: Dictionary) -> void:
	if recoil_tween and recoil_tween.is_valid():
		recoil_tween.kill()
	position.z = default_pos.z + float(w["recoil"])
	recoil_tween = create_tween()
	recoil_tween.tween_property(self, "position:z", default_pos.z, 0.1)
	if head:
		head.rotation.x += float(w["recoil"]) * 0.15

func _update_sway(delta: float) -> void:
	var mouse_delta := sway_target
	sway_target = sway_target.lerp(Vector2.ZERO, clamp(delta * sway_smooth, 0.0, 1.0))
	var weight: float = clamp(delta * sway_smooth, 0.0, 1.0)

	if is_switching:
		rotation.x = lerp(rotation.x, 0.0, weight)
		rotation.y = lerp(rotation.y, 0.0, weight)
		return

	var target_rot_x: float = clamp(-mouse_delta.y * mouse_sway_amount, -0.08, 0.08)
	var target_rot_y: float = clamp(-mouse_delta.x * mouse_sway_amount, -0.08, 0.08)
	rotation.x = lerp(rotation.x, target_rot_x, weight)
	rotation.y = lerp(rotation.y, target_rot_y, weight)

	if is_reloading:
		return

	var bob_offset := Vector3.ZERO
	if player_body and player_body.is_on_floor():
		var planar_speed := Vector2(player_body.velocity.x, player_body.velocity.z).length()
		if planar_speed > 0.5:
			bob_time += delta * (4.0 + planar_speed)
			bob_offset = Vector3(cos(bob_time * 0.5) * bob_amount, sin(bob_time) * bob_amount, 0.0)
	position.x = lerp(position.x, default_pos.x + bob_offset.x, weight)
	position.y = lerp(position.y, default_pos.y + bob_offset.y, weight)

func _set_scope(active: bool) -> void:
	var scoped := active and _current_weapon_has_scope()
	if scoped == is_scoped:
		return
	is_scoped = scoped
	sway_target = Vector2.ZERO
	if camera:
		var t := create_tween()
		t.tween_property(camera, "fov", scope_fov if is_scoped else default_fov, 0.12)
	if current_weapon_idx < weapon_nodes.size():
		weapon_nodes[current_weapon_idx].visible = not is_scoped
	scope_changed.emit(is_scoped)

func _current_weapon_has_scope() -> bool:
	if current_weapon_idx < 0 or current_weapon_idx >= weapons_data.size():
		return false
	return bool(weapons_data[current_weapon_idx]["has_scope"])

func get_weapon_name() -> String:
	if current_weapon_idx < 0 or current_weapon_idx >= weapons_data.size():
		return "-"
	return weapons_data[current_weapon_idx]["name"]

func get_current_ammo() -> int:
	if current_weapon_idx < 0 or current_weapon_idx >= ammo.size():
		return 0
	return ammo[current_weapon_idx]

func get_magazine_size() -> int:
	if current_weapon_idx < 0 or current_weapon_idx >= weapons_data.size():
		return 0
	return int(weapons_data[current_weapon_idx]["magazine"])
