extends Node3D
class_name MirroredArena

# Polished 180-degree rotationally symmetrical 3-lane arena (46m x 32m).
# Features procedural tactical grid textures, smooth angled ramps to mid bridge,
# sky/rim lighting, glowing side trim strips, tactical cover & head-glitch crates,
# and a pulsing Center Overtime Capture Zone.

const ARENA_LENGTH: float = 46.0 # Z axis: -23 to +23
const ARENA_WIDTH: float = 32.0  # X axis: -16 to +16
const WALL_HEIGHT: float = 6.5
const OT_ZONE_RADIUS: float = 3.2

var spawn_transforms: Array[Transform3D] = []
var overtime_zone_mesh: MeshInstance3D
var overtime_zone_material: StandardMaterial3D
var ot_pulse_time: float = 0.0

var mat_floor: StandardMaterial3D
var mat_wall: StandardMaterial3D
var mat_cover: StandardMaterial3D
var mat_bridge: StandardMaterial3D
var mat_accent_a: StandardMaterial3D
var mat_accent_b: StandardMaterial3D
var mat_neon_white: StandardMaterial3D

func _ready() -> void:
	_init_materials()
	_build_lighting()
	_build_arena_shell()
	_build_mirrored_geometry()
	_build_overtime_zone()
	_setup_spawns()

func _process(delta: float) -> void:
	if overtime_zone_mesh and overtime_zone_mesh.visible and overtime_zone_material:
		ot_pulse_time += delta * 4.0
		overtime_zone_material.emission_energy_multiplier = 1.4 + sin(ot_pulse_time) * 0.55

func _make_grid_texture(base_col: Color, line_col: Color, sub_line_col: Color, size: int = 128) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(base_col)
	for x in range(size):
		for y in range(size):
			if x < 3 or y < 3:
				img.set_pixel(x, y, line_col)
			elif x == size / 2 or y == size / 2:
				img.set_pixel(x, y, sub_line_col)
	return ImageTexture.create_from_image(img)

func _init_materials() -> void:
	mat_floor = _make_textured_mat(
		Color(0.11, 0.13, 0.17),
		Color(0.19, 0.23, 0.30),
		Color(0.14, 0.17, 0.22),
		0.72,
		0.45
	)
	mat_wall = _make_textured_mat(
		Color(0.16, 0.19, 0.25),
		Color(0.24, 0.28, 0.36),
		Color(0.19, 0.22, 0.29),
		0.78,
		0.35
	)
	mat_cover = _make_textured_mat(
		Color(0.25, 0.30, 0.38),
		Color(0.36, 0.42, 0.52),
		Color(0.29, 0.34, 0.43),
		0.55,
		0.65
	)
	mat_bridge = _make_textured_mat(
		Color(0.19, 0.24, 0.32),
		Color(0.30, 0.38, 0.49),
		Color(0.22, 0.28, 0.37),
		0.48,
		0.5
	)
	mat_accent_a = _make_emissive_mat(Color(0.22, 0.74, 0.97), 1.8)
	mat_accent_b = _make_emissive_mat(Color(0.96, 0.62, 0.04), 1.8)
	mat_neon_white = _make_emissive_mat(Color(0.88, 0.94, 1.0), 1.4)

var sun_light: DirectionalLight3D

func _make_textured_mat(base_c: Color, line_c: Color, sub_c: Color, roughness: float, uv_scale: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _make_grid_texture(base_c, line_c, sub_c, 64)
	m.uv1_scale = Vector3(uv_scale * 2.5, uv_scale * 2.5, uv_scale * 2.5)
	m.roughness = roughness
	m.metallic = 0.05
	return m

func _make_emissive_mat(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.25
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m

func _build_lighting() -> void:
	sun_light = DirectionalLight3D.new()
	sun_light.rotation_degrees = Vector3(-52.0, 32.0, 0.0)
	sun_light.light_energy = 1.35
	sun_light.light_color = Color(1.0, 0.97, 0.92)
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(sun_light)

	# Lightweight flat competitive sky (zero post-processing bloom/glow overhead)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.07, 0.10, 0.16)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.45, 0.54, 0.68)
	e.ambient_light_energy = 0.72
	env.environment = e
	add_child(env)

func set_shadows_enabled(enabled: bool) -> void:
	if sun_light:
		sun_light.shadow_enabled = enabled

func _add_box(pos: Vector3, size: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation_degrees = rot_deg

	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh_inst.mesh = box
	mesh_inst.material_override = mat
	body.add_child(mesh_inst)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)

	add_child(body)
	return body

func _add_mirrored_box(pos: Vector3, size: Vector3, mat_a: Material, mat_b: Material = null, rot_deg: Vector3 = Vector3.ZERO) -> void:
	_add_box(pos, size, mat_a, rot_deg)
	var m_b := mat_b if mat_b != null else mat_a
	_add_box(Vector3(-pos.x, pos.y, -pos.z), size, m_b, Vector3(rot_deg.x, rot_deg.y + 180.0, rot_deg.z))

func _build_arena_shell() -> void:
	# Main floor
	_add_box(Vector3(0, -0.5, 0), Vector3(ARENA_WIDTH, 1.0, ARENA_LENGTH), mat_floor)
	# Perimeter walls
	_add_box(Vector3(0, WALL_HEIGHT * 0.5, -ARENA_LENGTH * 0.5 - 0.5), Vector3(ARENA_WIDTH + 2.0, WALL_HEIGHT, 1.0), mat_wall)
	_add_box(Vector3(0, WALL_HEIGHT * 0.5, ARENA_LENGTH * 0.5 + 0.5), Vector3(ARENA_WIDTH + 2.0, WALL_HEIGHT, 1.0), mat_wall)
	_add_box(Vector3(-ARENA_WIDTH * 0.5 - 0.5, WALL_HEIGHT * 0.5, 0), Vector3(1.0, WALL_HEIGHT, ARENA_LENGTH), mat_wall)
	_add_box(Vector3(ARENA_WIDTH * 0.5 + 0.5, WALL_HEIGHT * 0.5, 0), Vector3(1.0, WALL_HEIGHT, ARENA_LENGTH), mat_wall)

	# Glowing horizon trim strips along side walls for spatial orientation
	_add_mirrored_box(Vector3(ARENA_WIDTH * 0.5 - 0.08, 3.8, 11.5), Vector3(0.16, 0.16, 22.0), mat_accent_a, mat_accent_b)
	_add_mirrored_box(Vector3(-ARENA_WIDTH * 0.5 + 0.08, 3.8, 11.5), Vector3(0.16, 0.16, 22.0), mat_accent_a, mat_accent_b)

	# Centerline subtle divider strip on floor
	_add_box(Vector3(0, 0.02, 0), Vector3(ARENA_WIDTH - 1.0, 0.04, 0.22), mat_neon_white)

func _build_mirrored_geometry() -> void:
	# Center elevated bridge platform (shared center, inherently symmetrical)
	_add_box(Vector3(0, 2.2, 0), Vector3(7.0, 0.4, 8.0), mat_bridge)
	# Glowing edge trim on bridge
	_add_box(Vector3(3.45, 2.42, 0), Vector3(0.12, 0.08, 8.0), mat_neon_white)
	_add_box(Vector3(-3.45, 2.42, 0), Vector3(0.12, 0.08, 8.0), mat_neon_white)

	# Bridge support pillars (walkable underpass beneath mid!)
	_add_mirrored_box(Vector3(3.1, 1.1, 3.5), Vector3(0.7, 2.2, 0.7), mat_cover)
	_add_mirrored_box(Vector3(-3.1, 1.1, 3.5), Vector3(0.7, 2.2, 0.7), mat_cover)

	# Smooth angled ramps up to center bridge (rotated 19 degrees for buttery sprint/slide)
	# Bridge top is y=2.4 at z=4.0; floor is y=0.0 at z=11.0 (length ~7.4m, angle ~19 deg)
	_add_mirrored_box(Vector3(0, 1.08, 7.45), Vector3(4.2, 0.32, 7.6), mat_bridge, mat_bridge, Vector3(18.5, 0.0, 0.0))

	# Spawn protection wall with clean side peek lanes
	_add_mirrored_box(Vector3(0, 1.5, 16.0), Vector3(6.0, 3.0, 1.0), mat_cover)
	_add_mirrored_box(Vector3(0, 2.85, 16.52), Vector3(5.6, 0.16, 0.12), mat_accent_a, mat_accent_b)

	# Glowing spawn pad
	_add_mirrored_box(Vector3(0, 0.03, 19.5), Vector3(5.2, 0.06, 2.6), mat_accent_a, mat_accent_b)

	# 3-lane divider walls with tactical sightline gaps
	_add_mirrored_box(Vector3(7.6, 2.1, 8.2), Vector3(1.0, 4.2, 7.6), mat_wall)
	_add_mirrored_box(Vector3(-7.6, 2.1, 8.2), Vector3(1.0, 4.2, 7.6), mat_wall)

	# Flank high-cover pillars & angled barriers
	_add_mirrored_box(Vector3(11.8, 1.0, 3.8), Vector3(2.4, 2.0, 1.6), mat_cover, mat_cover, Vector3(0, 18.0, 0))
	_add_mirrored_box(Vector3(-11.8, 0.75, 11.2), Vector3(2.6, 1.5, 1.8), mat_cover, mat_cover, Vector3(0, -15.0, 0))

	# Mid-lane head-glitch cover boxes (waist-high + stacked tactical crate)
	_add_mirrored_box(Vector3(4.5, 0.65, 12.2), Vector3(1.9, 1.3, 1.8), mat_cover)
	_add_mirrored_box(Vector3(-4.5, 0.65, 12.2), Vector3(1.9, 1.3, 1.8), mat_cover)
	_add_mirrored_box(Vector3(-5.1, 1.55, 12.6), Vector3(0.9, 0.55, 0.9), mat_cover)

	# Bridge side waist-high cover rails
	_add_mirrored_box(Vector3(3.15, 2.95, 0.0), Vector3(0.4, 1.1, 4.4), mat_cover)

func _build_overtime_zone() -> void:
	overtime_zone_mesh = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = OT_ZONE_RADIUS
	cyl.bottom_radius = OT_ZONE_RADIUS
	cyl.height = 0.08
	overtime_zone_mesh.mesh = cyl
	overtime_zone_mesh.position = Vector3(0, 2.45, 0)

	overtime_zone_material = StandardMaterial3D.new()
	overtime_zone_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	overtime_zone_material.albedo_color = Color(0.96, 0.62, 0.04, 0.42)
	overtime_zone_material.emission_enabled = true
	overtime_zone_material.emission = Color(0.96, 0.62, 0.04)
	overtime_zone_material.emission_energy_multiplier = 1.6
	overtime_zone_mesh.material_override = overtime_zone_material
	overtime_zone_mesh.visible = false
	add_child(overtime_zone_mesh)

func set_overtime_active(active: bool) -> void:
	if overtime_zone_mesh:
		overtime_zone_mesh.visible = active

func is_in_overtime_zone(world_pos: Vector3) -> bool:
	var flat_dist := Vector2(world_pos.x, world_pos.z).length()
	return flat_dist <= OT_ZONE_RADIUS and world_pos.y >= 1.8

func _setup_spawns() -> void:
	var s0 := Transform3D(Basis.IDENTITY, Vector3(0.0, 1.1, 19.5))
	var s1 := Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 1.1, -19.5))
	spawn_transforms = [s0, s1]

func get_spawn_transform(slot: int) -> Transform3D:
	return spawn_transforms[slot % spawn_transforms.size()]
