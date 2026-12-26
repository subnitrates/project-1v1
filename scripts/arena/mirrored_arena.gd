extends Node3D
class_name MirroredArena

# 180-degree rotationally symmetrical 3-lane greybox arena (44m x 30m).
# Every structure placed at (x, y, z) is automatically mirrored to (-x, y, -z)
# so neither player has any map or spawn advantage.

const ARENA_LENGTH: float = 44.0 # Z axis: -22 to +22
const ARENA_WIDTH: float = 30.0  # X axis: -15 to +15
const WALL_HEIGHT: float = 6.0
const OT_ZONE_RADIUS: float = 3.2

var spawn_transforms: Array[Transform3D] = []
var overtime_zone_mesh: MeshInstance3D
var overtime_zone_material: StandardMaterial3D

var mat_floor: StandardMaterial3D
var mat_wall: StandardMaterial3D
var mat_cover: StandardMaterial3D
var mat_accent_a: StandardMaterial3D
var mat_accent_b: StandardMaterial3D
var mat_bridge: StandardMaterial3D

func _ready() -> void:
	_init_materials()
	_build_lighting()
	_build_arena_shell()
	_build_mirrored_geometry()
	_build_overtime_zone()
	_setup_spawns()

func _init_materials() -> void:
	mat_floor = _make_mat(Color(0.11, 0.13, 0.17), 0.85)
	mat_wall = _make_mat(Color(0.18, 0.21, 0.27), 0.75)
	mat_cover = _make_mat(Color(0.28, 0.33, 0.41), 0.65)
	mat_bridge = _make_mat(Color(0.22, 0.27, 0.35), 0.6)
	mat_accent_a = _make_mat(Color(0.22, 0.74, 0.97), 0.4, Color(0.1, 0.35, 0.5))
	mat_accent_b = _make_mat(Color(0.96, 0.62, 0.04), 0.4, Color(0.45, 0.25, 0.02))

func _make_mat(albedo: Color, roughness: float, emission: Color = Color.BLACK) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.roughness = roughness
	if emission != Color.BLACK:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = 0.8
	return m

func _build_lighting() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 35.0, 0.0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	add_child(sun)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.06, 0.08, 0.12)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.35, 0.42, 0.55)
	e.ambient_light_energy = 0.75
	env.environment = e
	add_child(env)

func _add_box(pos: Vector3, size: Vector3, mat: Material, rot_y_deg: float = 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation_degrees.y = rot_y_deg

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

func _add_mirrored_box(pos: Vector3, size: Vector3, mat_a: Material, mat_b: Material = null, rot_y_deg: float = 0.0) -> void:
	_add_box(pos, size, mat_a, rot_y_deg)
	var m_b := mat_b if mat_b != null else mat_a
	_add_box(Vector3(-pos.x, pos.y, -pos.z), size, m_b, rot_y_deg + 180.0)

func _build_arena_shell() -> void:
	# Main floor
	_add_box(Vector3(0, -0.5, 0), Vector3(ARENA_WIDTH, 1.0, ARENA_LENGTH), mat_floor)
	# Perimeter walls
	_add_box(Vector3(0, WALL_HEIGHT * 0.5, -ARENA_LENGTH * 0.5 - 0.5), Vector3(ARENA_WIDTH + 2.0, WALL_HEIGHT, 1.0), mat_wall)
	_add_box(Vector3(0, WALL_HEIGHT * 0.5, ARENA_LENGTH * 0.5 + 0.5), Vector3(ARENA_WIDTH + 2.0, WALL_HEIGHT, 1.0), mat_wall)
	_add_box(Vector3(-ARENA_WIDTH * 0.5 - 0.5, WALL_HEIGHT * 0.5, 0), Vector3(1.0, WALL_HEIGHT, ARENA_LENGTH), mat_wall)
	_add_box(Vector3(ARENA_WIDTH * 0.5 + 0.5, WALL_HEIGHT * 0.5, 0), Vector3(1.0, WALL_HEIGHT, ARENA_LENGTH), mat_wall)

func _build_mirrored_geometry() -> void:
	# Center elevated bridge platform (shared center, inherently symmetrical)
	_add_box(Vector3(0, 2.2, 0), Vector3(6.5, 0.4, 7.5), mat_bridge)
	# Bridge support pillars
	_add_mirrored_box(Vector3(2.9, 1.1, 3.3), Vector3(0.7, 2.2, 0.7), mat_cover)
	_add_mirrored_box(Vector3(-2.9, 1.1, 3.3), Vector3(0.7, 2.2, 0.7), mat_cover)

	# Dual ramps leading up to the center bridge from each side
	_add_mirrored_box(Vector3(0, 1.05, 7.2), Vector3(4.0, 0.35, 7.8), mat_bridge, mat_bridge, 0.0)
	# Tilt ramps smoothly with stepped ramp geometry (walkable without stair snag)
	for i in range(6):
		var t := float(i + 1) / 6.0
		var z_pos := 10.5 - t * 6.5
		var y_h := t * 2.2
		_add_mirrored_box(Vector3(0, y_h * 0.5, z_pos), Vector3(4.2, y_h, 1.25), mat_bridge)

	# Spawn protection wall (prevents instant spawn-to-spawn line of sight)
	_add_mirrored_box(Vector3(0, 1.4, 15.5), Vector3(5.6, 2.8, 1.0), mat_cover)
	# Glowing spawn accent strip
	_add_mirrored_box(Vector3(0, 0.05, 19.0), Vector3(6.0, 0.1, 0.6), mat_accent_a, mat_accent_b)

	# Left & right lane divider walls (3-lane structure)
	_add_mirrored_box(Vector3(7.2, 2.0, 7.5), Vector3(1.0, 4.0, 8.5), mat_wall)
	_add_mirrored_box(Vector3(-7.2, 2.0, 7.5), Vector3(1.0, 4.0, 8.5), mat_wall)

	# Flank head-glitch crates and mid-lane cover boxes
	_add_mirrored_box(Vector3(11.2, 0.75, 4.5), Vector3(2.4, 1.5, 2.0), mat_cover)
	_add_mirrored_box(Vector3(-11.2, 0.75, 10.5), Vector3(2.4, 1.5, 2.0), mat_cover)
	_add_mirrored_box(Vector3(4.2, 0.65, 11.8), Vector3(1.8, 1.3, 1.8), mat_cover)
	_add_mirrored_box(Vector3(-4.2, 0.65, 11.8), Vector3(1.8, 1.3, 1.8), mat_cover)

	# Bridge side waist-high cover rails
	_add_mirrored_box(Vector3(2.9, 2.95, 0.0), Vector3(0.4, 1.1, 4.0), mat_cover)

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
	overtime_zone_material.albedo_color = Color(0.96, 0.62, 0.04, 0.35)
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
	var s0 := Transform3D(Basis.IDENTITY, Vector3(0.0, 1.1, 18.5))
	var s1 := Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 1.1, -18.5))
	spawn_transforms = [s0, s1]

func get_spawn_transform(slot: int) -> Transform3D:
	return spawn_transforms[slot % spawn_transforms.size()]
