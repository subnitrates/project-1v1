extends CharacterBody3D
class_name PlayerController

# Arena-Tactical Hybrid FPS Controller:
# - Sprint, Slide (crouch while sprinting), Jump-peek
# - ADS FOV zoom, predictable recoil, 5-weapon shared loadout
# - Halo-style 50 HP + 100 Recharging Shield (4.0s delay)
# - Supports Local Player, Remote Networked Player, and AI Practice Bot

signal died(victim_slot: int, killer_slot: int, was_headshot: bool)
signal hit_confirmed(was_headshot: bool, shield_broken: bool)
signal stats_changed(shield: float, health: float, ammo: int, max_ammo: int, reloading: bool, weapon_name: String, is_scoped_ads: bool)

const WALK_SPEED: float = 7.2
const SPRINT_SPEED: float = 9.6
const SLIDE_SPEED: float = 13.5
const SLIDE_DURATION: float = 0.65
const JUMP_VELOCITY: float = 5.6
const GRAVITY: float = 15.5

const MAX_SHIELD: float = 100.0
const MAX_HEALTH: float = 50.0
const SHIELD_REGEN_DELAY: float = 4.0
const SHIELD_REGEN_RATE: float = 35.0

const STAND_CAM_Y: float = 1.55
const SLIDE_CAM_Y: float = 0.88
const DEFAULT_FOV: float = 82.0

var slot: int = 0
var is_local: bool = true
var is_bot: bool = false
var frozen: bool = false
var alive: bool = true
var mouse_sensitivity: float = 0.0022

# Health & Shield
var shield: float = MAX_SHIELD
var health: float = MAX_HEALTH
var time_since_damage: float = 99.0

# Movement state
var slide_timer: float = 0.0
var slide_dir: Vector3 = Vector3.ZERO
var is_ads: bool = false

# Weapon state
var weapon_id: String = "assault_rifle"
var weapon_def: Dictionary = {}
var ammo: int = 30
var is_reloading: bool = false
var reload_timer: float = 0.0
var fire_cooldown: float = 0.0
var burst_remaining: int = 0
var burst_timer: float = 0.0
var recoil_offset_pitch: float = 0.0

# Bot AI state
var bot_target: PlayerController = null
var bot_strafe_dir: float = 1.0
var bot_decision_timer: float = 0.0
var bot_fire_delay: float = 0.0

# Scene components (built procedurally so no external mesh dependencies are required)
var head: Node3D
var camera: Camera3D
var viewmodel: MeshInstance3D
var body_mesh: MeshInstance3D
var head_mesh: MeshInstance3D
var shield_aura_mesh: MeshInstance3D
var body_collision: CollisionShape3D

func _ready() -> void:
	_build_character_nodes()
	equip_weapon(weapon_id)
	_emit_stats()

func _build_character_nodes() -> void:
	# Capsule collision
	body_collision = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.38
	cap.height = 1.75
	body_collision.shape = cap
	body_collision.position = Vector3(0, 0.875, 0)
	add_child(body_collision)

	# Visual body (hidden for local player camera, visible for opponent/bot)
	body_mesh = MeshInstance3D.new()
	var torso := CapsuleMesh.new()
	torso.radius = 0.35
	torso.height = 1.35
	body_mesh.mesh = torso
	body_mesh.position = Vector3(0, 0.72, 0)
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.92, 0.25, 0.28) if slot == 1 else Color(0.22, 0.74, 0.97)
	body_mesh.material_override = bmat
	body_mesh.visible = not is_local
	add_child(body_mesh)

	# Visual head sphere
	head_mesh = MeshInstance3D.new()
	var h_sphere := SphereMesh.new()
	h_sphere.radius = 0.22
	h_sphere.height = 0.44
	head_mesh.mesh = h_sphere
	head_mesh.position = Vector3(0, 1.58, 0)
	var hmat := StandardMaterial3D.new()
	hmat.albedo_color = Color(0.95, 0.88, 0.78)
	head_mesh.material_override = hmat
	head_mesh.visible = not is_local
	add_child(head_mesh)

	# First-person head pivot & camera
	head = Node3D.new()
	head.position = Vector3(0, STAND_CAM_Y, 0)
	add_child(head)

	camera = Camera3D.new()
	camera.fov = DEFAULT_FOV
	camera.current = is_local
	head.add_child(camera)

	# Simple 3D weapon viewmodel
	viewmodel = MeshInstance3D.new()
	viewmodel.position = Vector3(0.26, -0.22, -0.45)
	viewmodel.visible = is_local
	camera.add_child(viewmodel)

func setup_player(p_slot: int, p_local: bool, p_bot: bool) -> void:
	slot = p_slot
	is_local = p_local
	is_bot = p_bot
	if body_mesh:
		body_mesh.visible = not is_local
		var bmat := body_mesh.material_override as StandardMaterial3D
		if bmat:
			bmat.albedo_color = Color(0.92, 0.25, 0.28) if slot == 1 else Color(0.22, 0.74, 0.97)
	if head_mesh:
		head_mesh.visible = not is_local
	if camera:
		camera.current = is_local
	if viewmodel:
		viewmodel.visible = is_local

func reset_for_round(spawn_xf: Transform3D, new_weapon_id: String) -> void:
	global_transform = spawn_xf
	velocity = Vector3.ZERO
	shield = MAX_SHIELD
	health = MAX_HEALTH
	time_since_damage = 99.0
	alive = true
	slide_timer = 0.0
	is_ads = false
	is_reloading = false
	burst_remaining = 0
	recoil_offset_pitch = 0.0
	if head:
		head.rotation = Vector3.ZERO
		head.position.y = STAND_CAM_Y
	equip_weapon(new_weapon_id)
	_emit_stats()

func equip_weapon(new_weapon_id: String) -> void:
	weapon_id = new_weapon_id
	weapon_def = WeaponCatalog.get_weapon(weapon_id)
	ammo = int(weapon_def["mag_size"])
	is_reloading = false
	fire_cooldown = 0.0
	burst_remaining = 0
	if viewmodel:
		var box := BoxMesh.new()
		box.size = weapon_def["model_size"]
		viewmodel.mesh = box
		var wmat := StandardMaterial3D.new()
		wmat.albedo_color = weapon_def["color"]
		wmat.roughness = 0.35
		viewmodel.material_override = wmat
	_emit_stats()

func _unhandled_input(event: InputEvent) -> void:
	if not is_local or not alive:
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		var sens := mouse_sensitivity * (0.55 if is_ads else 1.0)
		rotate_y(-event.relative.x * sens)
		head.rotation.x = clampf(head.rotation.x - event.relative.y * sens, deg_to_rad(-85.0), deg_to_rad(85.0))

func _physics_process(delta: float) -> void:
	if not alive:
		return

	_update_shield_regen(delta)
	_update_weapon_timers(delta)

	if is_local:
		_process_local_movement(delta)
		_process_local_combat(delta)
		_update_camera_and_viewmodel(delta)
	elif is_bot:
		_process_bot_ai(delta)

func _update_shield_regen(delta: float) -> void:
	time_since_damage += delta
	if time_since_damage >= SHIELD_REGEN_DELAY and shield < MAX_SHIELD:
		shield = minf(MAX_SHIELD, shield + SHIELD_REGEN_RATE * delta)
		if is_local:
			_emit_stats()

func _update_weapon_timers(delta: float) -> void:
	if fire_cooldown > 0.0:
		fire_cooldown = maxf(0.0, fire_cooldown - delta)

	if is_reloading:
		reload_timer -= delta
		if reload_timer <= 0.0:
			is_reloading = false
			ammo = int(weapon_def["mag_size"])
			if is_local:
				_emit_stats()

	if burst_remaining > 0:
		burst_timer -= delta
		if burst_timer <= 0.0:
			burst_remaining -= 1
			burst_timer = float(weapon_def["burst_delay"])
			if ammo > 0:
				_fire_single_shot()

	recoil_offset_pitch = lerpf(recoil_offset_pitch, 0.0, clampf(delta * 10.0, 0.0, 1.0))

func _process_local_movement(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	if frozen or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
		move_and_slide()
		return

	var input_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var wish_dir := (transform.basis * Vector3(input_vec.x, 0.0, input_vec.y)).normalized()

	var sprinting := Input.is_action_pressed("sprint") and input_vec.y < -0.1 and not is_ads
	var move_mult := float(weapon_def.get("move_speed_mult", 1.0))

	# Initiate slide if pressing crouch while sprinting on ground
	if Input.is_action_just_pressed("crouch_slide") and is_on_floor() and sprinting and slide_timer <= 0.0:
		slide_timer = SLIDE_DURATION
		slide_dir = wish_dir if wish_dir.length() > 0.1 else -transform.basis.z

	if slide_timer > 0.0:
		slide_timer -= delta
		var t := slide_timer / SLIDE_DURATION
		var cur_slide_spd := lerpf(WALK_SPEED * 0.85, SLIDE_SPEED * move_mult, t)
		velocity.x = slide_dir.x * cur_slide_spd
		velocity.z = slide_dir.z * cur_slide_spd
	else:
		var target_speed := (SPRINT_SPEED if sprinting else WALK_SPEED) * move_mult
		if is_ads:
			target_speed *= 0.72
		var accel := 16.0 if is_on_floor() else 6.0
		if wish_dir.length() > 0.01:
			velocity.x = move_toward(velocity.x, wish_dir.x * target_speed, accel * delta * 5.0)
			velocity.z = move_toward(velocity.z, wish_dir.z * target_speed, accel * delta * 5.0)
		else:
			velocity.x = move_toward(velocity.x, 0.0, accel * delta * 5.0)
			velocity.z = move_toward(velocity.z, 0.0, accel * delta * 5.0)

	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY
		slide_timer = 0.0

	move_and_slide()

func _process_local_combat(_delta: float) -> void:
	if frozen or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		is_ads = false
		return

	is_ads = Input.is_action_pressed("ads")

	if Input.is_action_just_pressed("reload") and not is_reloading and ammo < int(weapon_def["mag_size"]):
		_start_reload()
		return

	var mode := str(weapon_def["fire_mode"])
	var wants_fire := Input.is_action_pressed("fire") if mode == "auto" else Input.is_action_just_pressed("fire")
	if wants_fire and fire_cooldown <= 0.0 and not is_reloading and burst_remaining == 0:
		if ammo <= 0:
			_start_reload()
			return
		var rpm := float(weapon_def["rpm"])
		fire_cooldown = 60.0 / rpm
		_fire_single_shot()
		var b_count := int(weapon_def["burst_count"])
		if b_count > 1:
			burst_remaining = b_count - 1
			burst_timer = float(weapon_def["burst_delay"])

func _update_camera_and_viewmodel(delta: float) -> void:
	var target_cam_y := SLIDE_CAM_Y if slide_timer > 0.0 else STAND_CAM_Y
	head.position.y = lerpf(head.position.y, target_cam_y, clampf(delta * 14.0, 0.0, 1.0))

	var target_fov := float(weapon_def["ads_fov"]) if is_ads else DEFAULT_FOV
	camera.fov = lerpf(camera.fov, target_fov, clampf(delta * 14.0, 0.0, 1.0))

	var scoped_ads := is_ads and bool(weapon_def["is_scoped"])
	viewmodel.visible = is_local and not scoped_ads
	var target_vm_pos := Vector3(0.0, -0.14, -0.36) if is_ads else Vector3(0.26, -0.22, -0.45)
	viewmodel.position = viewmodel.position.lerp(target_vm_pos, clampf(delta * 16.0, 0.0, 1.0))
	_emit_stats()

func _start_reload() -> void:
	is_reloading = true
	reload_timer = float(weapon_def["reload_time"])
	_emit_stats()

func _fire_single_shot() -> void:
	if ammo <= 0:
		return
	ammo -= 1
	var origin := camera.global_position
	var forward := -camera.global_transform.basis.z
	var end_pos := origin + forward * 120.0

	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, end_pos)
	query.exclude = [get_rid()]
	var hit := space.intersect_ray(query)

	var tracer_end := end_pos
	if not hit.is_empty():
		tracer_end = hit["position"]
		var collider = hit["collider"]
		if collider is PlayerController and collider != self:
			var target_player: PlayerController = collider
			var hit_height := tracer_end.y - target_player.global_position.y
			var is_headshot := hit_height >= 1.38
			var dmg := float(weapon_def["head_damage"] if is_headshot else weapon_def["body_damage"])
			var broke := target_player.apply_damage(dmg, slot, is_headshot)
			if is_local:
				hit_confirmed.emit(is_headshot, broke)

	_spawn_tracer(origin + camera.global_transform.basis.x * 0.14 - camera.global_transform.basis.y * 0.08, tracer_end)

	# Predictable vertical recoil kick
	var pitch_kick := deg_to_rad(float(weapon_def["recoil_pitch"])) * (0.75 if is_ads else 1.0)
	var yaw_kick := deg_to_rad(randf_range(-1.0, 1.0) * float(weapon_def["recoil_yaw"]))
	head.rotation.x = clampf(head.rotation.x + pitch_kick, deg_to_rad(-85.0), deg_to_rad(85.0))
	rotate_y(yaw_kick)
	if is_local:
		_emit_stats()

func _spawn_tracer(from_pos: Vector3, to_pos: Vector3) -> void:
	var dist := from_pos.distance_to(to_pos)
	if dist < 0.2:
		return
	var tracer := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.025, 0.025, dist)
	tracer.mesh = mesh

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.92, 0.55)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.85, 0.3)
	mat.emission_energy_multiplier = 2.0
	tracer.material_override = mat

	get_tree().current_scene.add_child(tracer)
	tracer.global_position = from_pos.lerp(to_pos, 0.5)
	tracer.look_at(to_pos, Vector3.UP)
	get_tree().create_timer(0.06).timeout.connect(tracer.queue_free)

func apply_damage(amount: float, attacker_slot: int, was_headshot: bool) -> bool:
	if not alive:
		return false
	time_since_damage = 0.0
	var had_shield := shield > 0.0
	var remaining := amount

	if shield > 0.0:
		var absorbed := minf(shield, remaining)
		shield -= absorbed
		remaining -= absorbed

	var shield_broken := had_shield and shield <= 0.0

	if remaining > 0.0:
		health = maxf(0.0, health - remaining)

	if is_local:
		_emit_stats()

	if health <= 0.0:
		alive = false
		died.emit(slot, attacker_slot, was_headshot)

	return shield_broken

func _process_bot_ai(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	if frozen or bot_target == null or not bot_target.alive:
		velocity.x = move_toward(velocity.x, 0.0, 15.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 15.0 * delta)
		move_and_slide()
		return

	bot_decision_timer -= delta
	if bot_decision_timer <= 0.0:
		bot_decision_timer = randf_range(0.8, 1.8)
		bot_strafe_dir = -1.0 if randf() < 0.5 else 1.0

	var to_target := bot_target.global_position - global_position
	var flat_dir := Vector3(to_target.x, 0.0, to_target.z)
	var dist := flat_dir.length()
	if dist > 0.1:
		var look_yaw := atan2(-flat_dir.x, -flat_dir.z)
		rotation.y = lerp_angle(rotation.y, look_yaw, clampf(delta * 6.0, 0.0, 1.0))

	var move_dir := Vector3.ZERO
	if dist > 14.0:
		move_dir = flat_dir.normalized()
	elif dist < 6.0:
		move_dir = -flat_dir.normalized()
	move_dir += transform.basis.x * bot_strafe_dir * 0.75
	move_dir = move_dir.normalized()

	velocity.x = move_toward(velocity.x, move_dir.x * WALK_SPEED * 0.8, 14.0 * delta)
	velocity.z = move_toward(velocity.z, move_dir.z * WALK_SPEED * 0.8, 14.0 * delta)
	move_and_slide()

	# Check line of sight to shoot at player
	var eye := global_position + Vector3(0, 1.5, 0)
	var target_chest := bot_target.global_position + Vector3(0, 1.2, 0)
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(eye, target_chest)
	query.exclude = [get_rid()]
	var hit := space.intersect_ray(query)

	if not hit.is_empty() and hit["collider"] == bot_target:
		bot_fire_delay -= delta
		if bot_fire_delay <= 0.0 and fire_cooldown <= 0.0:
			var rpm := float(weapon_def["rpm"])
			fire_cooldown = maxf(60.0 / rpm, 0.35)
			bot_fire_delay = randf_range(0.18, 0.45)
			_bot_fire_at(eye, target_chest)
	else:
		bot_fire_delay = 0.25

func _bot_fire_at(eye: Vector3, target_pos: Vector3) -> void:
	# Slight fair spread so the practice bot challenges the player without aimbotting.
	var spread := Vector3(randf_range(-0.45, 0.45), randf_range(-0.35, 0.35), randf_range(-0.45, 0.45))
	var aim_point := target_pos + spread
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(eye, eye + (aim_point - eye).normalized() * 90.0)
	query.exclude = [get_rid()]
	var hit := space.intersect_ray(query)
	var end_pos := aim_point
	if not hit.is_empty():
		end_pos = hit["position"]
		if hit["collider"] == bot_target:
			var is_hs := (end_pos.y - bot_target.global_position.y) >= 1.38
			var dmg := float(weapon_def["head_damage"] if is_hs else weapon_def["body_damage"]) * 0.7
			bot_target.apply_damage(dmg, slot, is_hs)
	_spawn_tracer(eye, end_pos)

func _emit_stats() -> void:
	if not is_local:
		return
	var w_name := str(weapon_def.get("name", weapon_id))
	var max_mag := int(weapon_def.get("mag_size", 30))
	var scoped_ads := is_ads and bool(weapon_def.get("is_scoped", false))
	stats_changed.emit(shield, health, ammo, max_mag, is_reloading, w_name, scoped_ads)
