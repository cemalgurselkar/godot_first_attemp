extends CanvasLayer

@onready var info_label: Label = $InfoLabel
@onready var crosshair: ColorRect = $Crosshair
@onready var scope_overlay: Control = $ScopeOverlay
@onready var damage_flash: TextureRect = $DamageFlash
@onready var score_label: Label = $ScoreLabel

var health_component
var weapon_manager
var current_hp: int = 100
var max_hp: int = 100
var weapon_name: String = "-"
var ammo_current: int = 0
var ammo_max: int = 0
var is_scoped: bool = false
var is_reloading: bool = false
var damage_tween: Tween
var score: int = 0

func _ready() -> void:
	var player := get_parent()
	health_component = player.get_node_or_null("HealthComponent")
	weapon_manager = player.get_node_or_null("Head/Camera3D/WeaponHolder")

	if health_component:
		current_hp = health_component.current_health
		max_hp = health_component.max_health
		health_component.health_changed.connect(_on_health_changed)
	if weapon_manager:
		weapon_manager.weapon_changed.connect(_on_weapon_changed)
		weapon_manager.ammo_changed.connect(_on_ammo_changed)
		weapon_manager.scope_changed.connect(_on_scope_changed)
		weapon_manager.reload_changed.connect(_on_reload_changed)
	if player.has_method("add_score"):
		score = int(player.get("score"))
		score_label.text = "Skor: %d" % score
	if player.has_signal("score_changed"):
		player.connect("score_changed", _on_score_changed)

	call_deferred("_sync_from_manager")
	_update_display()

func _sync_from_manager() -> void:
	if weapon_manager:
		weapon_name = weapon_manager.get_weapon_name()
		ammo_current = weapon_manager.get_current_ammo()
		ammo_max = weapon_manager.get_magazine_size()
		is_scoped = weapon_manager.is_scoped
		is_reloading = weapon_manager.is_reloading
	_update_display()

func _on_score_changed(new_score: int) -> void:
	score = new_score
	score_label.text = "Skor: %d" % score

func _on_health_changed(current: int, maximum: int) -> void:
	var took_damage: bool = current < current_hp
	current_hp = current
	max_hp = maximum
	if took_damage:
		_flash_damage()
	_update_display()

func _flash_damage() -> void:
	if not damage_flash:
		return
	damage_flash.visible = true
	damage_flash.modulate = Color(1.0, 1.0, 1.0, 1.0)
	if damage_tween and damage_tween.is_valid():
		damage_tween.kill()
	damage_tween = create_tween()
	damage_tween.tween_property(damage_flash, "modulate:a", 0.0, 0.15)
	damage_tween.tween_callback(func(): damage_flash.visible = false)

func _on_weapon_changed(new_weapon_name: String) -> void:
	weapon_name = new_weapon_name
	_update_display()

func _on_ammo_changed(current: int, magazine_size: int) -> void:
	ammo_current = current
	ammo_max = magazine_size
	_update_display()

func _on_scope_changed(scoped: bool) -> void:
	is_scoped = scoped
	_update_display()

func _on_reload_changed(reloading: bool) -> void:
	is_reloading = reloading
	_update_display()

func _update_display() -> void:
	var ammo_text := "Reloading..." if is_reloading else "%d/%d" % [ammo_current, ammo_max]
	var scope_text := " | SCOPED" if is_scoped else ""
	info_label.text = "HP: %d/%d | %s | %s%s" % [current_hp, max_hp, weapon_name, ammo_text, scope_text]
	crosshair.visible = not is_scoped
	scope_overlay.visible = is_scoped
