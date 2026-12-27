@tool
extends RigidBody3D
class_name PhysicsCrate

# Pushable, shootable, launchable physics prop (crates & cargo boxes).
# Host simulates and relays position/rotation to remote peers in online rooms.

@export var prop_id: String = ""
@export var box_size: Vector3 = Vector3(1.15, 1.15, 1.15)
@export var model_path: String = "res://assets/kenney/factory/box-large.glb"
@export var model_scale: Vector3 = Vector3(1.4, 1.4, 1.4)

var initial_transform: Transform3D
var sync_accum: float = 0.0
var last_sent_pos: Vector3 = Vector3.ZERO

func _ready() -> void:
	initial_transform = transform
	mass = 22.0
	linear_damp = 0.35
	angular_damp = 0.55
	freeze = Engine.is_editor_hint()
	_build_crate()

func _build_crate() -> void:
	var col := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = box_size
	col.shape = sh
	add_child(col)

	if not model_path.is_empty() and ResourceLoader.exists(model_path):
		var sc: PackedScene = load(model_path)
		if sc:
			var inst := sc.instantiate()
			inst.scale = model_scale
			inst.position = Vector3(0.0, -box_size.y * 0.5, 0.0)
			add_child(inst)
			return

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = box_size
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.82, 0.52, 0.18)
	mat.roughness = 0.65
	mi.material_override = mat
	add_child(mi)

func apply_shot_impulse(hit_pos: Vector3, dir: Vector3, force: float = 160.0) -> void:
	apply_impulse(dir.normalized() * force, hit_pos - global_position)

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var net := get_node_or_null("/root/NetworkManager")
	if net and net.is_online_match and net.is_room_host() and not prop_id.is_empty():
		sync_accum += delta
		if sync_accum >= 0.08:
			sync_accum = 0.0
			if global_position.distance_squared_to(last_sent_pos) > 0.01:
				last_sent_pos = global_position
				net.send_prop_state(prop_id, global_position, rotation)

func apply_remote_prop_state(pos: Vector3, rot: Vector3) -> void:
	var net := get_node_or_null("/root/NetworkManager")
	if net and net.is_room_host():
		return
	global_position = global_position.lerp(pos, 0.45)
	rotation = rot

func reset_prop() -> void:
	transform = initial_transform
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
