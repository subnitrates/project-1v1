@tool
extends Area3D
class_name JumpPad

# Deterministic Jump Pad, Launch Fan, or Angled Bounce Bumper.
# Launches PlayerController and RigidBody3D physics props cleanly with identical
# behavior offline and online.

@export var launch_velocity: Vector3 = Vector3(0.0, 15.5, 0.0)
@export var pad_color: Color = Color(0.18, 0.86, 0.96)
@export var pad_radius: float = 1.45
@export var cooldown_s: float = 0.35

var recent_bodies: Dictionary = {} # instance_id -> float

func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	monitoring = not Engine.is_editor_hint()
	monitorable = false
	if not Engine.is_editor_hint():
		body_entered.connect(_on_body_entered)
	_build_visuals()

func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = pad_radius
	shape.height = 0.65
	col.shape = shape
	col.position = Vector3(0.0, 0.32, 0.0)
	add_child(col)

	# Base plate (Kenney Factory Kit button if available, plus glowing energy ring)
	var glb_path := "res://assets/kenney/factory/button-floor-round.glb"
	if ResourceLoader.exists(glb_path):
		var scene: PackedScene = load(glb_path)
		if scene:
			var inst := scene.instantiate()
			inst.scale = Vector3(pad_radius * 2.1, 1.3, pad_radius * 2.1)
			add_child(inst)

	var ring := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = pad_radius * 0.88
	cyl.bottom_radius = pad_radius * 0.95
	cyl.height = 0.10
	ring.mesh = cyl
	ring.position = Vector3(0.0, 0.08, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(pad_color.r, pad_color.g, pad_color.b, 0.78)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = pad_color
	mat.emission_energy_multiplier = 2.0
	ring.material_override = mat
	add_child(ring)

func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	for k in recent_bodies.keys():
		recent_bodies[k] -= delta
		if recent_bodies[k] <= 0.0:
			recent_bodies.erase(k)

func _on_body_entered(body: Node3D) -> void:
	var bid := body.get_instance_id()
	if recent_bodies.has(bid):
		return
	recent_bodies[bid] = cooldown_s

	var sfx := get_node_or_null("/root/SfxManager")
	if body.has_method("apply_launch_impulse"):
		body.apply_launch_impulse(launch_velocity)
		if sfx: sfx.play("jump", -6.0, 1.35)
	elif body is RigidBody3D:
		body.linear_velocity = launch_velocity * 0.85
		if sfx: sfx.play("jump", -10.0, 1.2)
