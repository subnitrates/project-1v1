@tool
extends CharacterBody3D
class_name UtilityCart

# Drivable Spaceport Utility Cart (Kenney Car Kit delivery-flat.glb).
# Press E near the cart to drive or exit; rams physics crates, breakable cover, and players.
# Passengers can stand on the rear cargo bed and shoot while riding!

@export var cart_id: String = "cart_1"
@export var max_speed: float = 15.5
@export var accel: float = 14.0
@export var turn_speed: float = 2.4

var driver: Node3D = null
var driver_id: int = -1
var initial_transform: Transform3D
var net_sync_accum: float = 0.0
var remote_pos: Vector3 = Vector3.ZERO
var remote_yaw: float = 0.0
var is_remote_driven: bool = false

func _ready() -> void:
	add_to_group("utility_carts")
	initial_transform = transform
	remote_pos = global_position
	remote_yaw = rotation.y
	_build_cart()

func _build_cart() -> void:
	var col := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(1.9, 1.15, 3.6)
	col.shape = sh
	col.position = Vector3(0.0, 0.65, 0.0)
	add_child(col)

	var glb_path := "res://assets/kenney/vehicles/delivery-flat.glb"
	if ResourceLoader.exists(glb_path):
		var sc: PackedScene = load(glb_path)
		if sc:
			var inst := sc.instantiate()
			inst.scale = Vector3(1.25, 1.25, 1.25)
			inst.rotation_degrees.y = 180.0
			add_child(inst)
			return

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.9, 1.0, 3.6)
	mi.mesh = bm
	mi.position = Vector3(0.0, 0.6, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.92, 0.64, 0.14)
	mi.material_override = mat
	add_child(mi)

func can_enter(player_pos: Vector3) -> bool:
	return driver == null and not is_remote_driven and global_position.distance_to(player_pos) <= 3.6

func enter_cart(p: Node3D, pid: int) -> void:
	driver = p
	driver_id = pid
	is_remote_driven = false

func exit_cart() -> Vector3:
	driver = null
	driver_id = -1
	var net := get_node_or_null("/root/NetworkManager")
	if net and net.is_online_match:
		net.send_cart_state(cart_id, global_position, rotation.y, -1)
	return global_position + transform.basis.x * 2.1 + Vector3(0.0, 0.6, 0.0)

func get_driver_seat_pos() -> Vector3:
	return global_position + Vector3(0.0, 0.9, 0.0) - transform.basis.z * 0.45

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if is_remote_driven:
		global_position = global_position.lerp(remote_pos, clampf(delta * 14.0, 0.0, 1.0))
		rotation.y = lerp_angle(rotation.y, remote_yaw, clampf(delta * 14.0, 0.0, 1.0))
		return

	if not is_on_floor():
		velocity.y -= 18.0 * delta

	if driver != null and is_instance_valid(driver) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var throttle := Input.get_axis("move_back", "move_forward")
		var steer := Input.get_axis("move_right", "move_left")
		var fwd := -transform.basis.z
		var cur_fwd_spd := velocity.dot(fwd)
		if absf(throttle) > 0.05:
			cur_fwd_spd = move_toward(cur_fwd_spd, throttle * max_speed, accel * delta)
		else:
			cur_fwd_spd = move_toward(cur_fwd_spd, 0.0, 10.0 * delta)
		if absf(cur_fwd_spd) > 0.6:
			var steer_sign := 1.0 if cur_fwd_spd >= 0.0 else -1.0
			rotation.y += steer * turn_speed * steer_sign * delta
		velocity.x = fwd.x * cur_fwd_spd
		velocity.z = fwd.z * cur_fwd_spd
	else:
		velocity.x = move_toward(velocity.x, 0.0, 12.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 12.0 * delta)

	move_and_slide()

	# Ram physics crates, breakable cover, and players on high-speed impact
	var flat_spd := Vector2(velocity.x, velocity.z).length()
	if flat_spd > 4.0:
		for i in range(get_slide_collision_count()):
			var col := get_slide_collision(i)
			var obj := col.get_collider()
			if obj and obj.has_method("apply_shot_impulse"):
				obj.apply_shot_impulse(col.get_position(), -col.get_normal() + Vector3(0, 0.45, 0), flat_spd * 32.0)
			elif obj and obj.has_method("apply_prop_damage"):
				obj.apply_prop_damage(flat_spd * 12.0)
			elif obj and obj != driver and obj.has_method("apply_launch_impulse"):
				obj.apply_launch_impulse((-col.get_normal() * flat_spd * 1.1) + Vector3(0, 6.5, 0))

	var net := get_node_or_null("/root/NetworkManager")
	if driver != null and net and net.is_online_match:
		net_sync_accum += delta
		if net_sync_accum >= 0.05:
			net_sync_accum = 0.0
			net.send_cart_state(cart_id, global_position, rotation.y, driver_id)

func apply_remote_cart_state(pos: Vector3, yaw: float, rem_driver_id: int) -> void:
	if driver != null:
		return
	remote_pos = pos
	remote_yaw = yaw
	is_remote_driven = (rem_driver_id >= 0)
	if not is_remote_driven:
		global_position = pos
		rotation.y = yaw

func reset_cart() -> void:
	driver = null
	driver_id = -1
	is_remote_driven = false
	transform = initial_transform
	velocity = Vector3.ZERO
