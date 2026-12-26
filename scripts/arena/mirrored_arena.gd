extends Node3D
class_name MirroredArena

# Clean, razor-sharp 180-degree rotationally symmetrical 3-lane arena (46m x 32m).
# Uses 256x256 mipmapped anisotropic textures so surfaces stay crisp at all angles.

const ARENA_LENGTH: float = 46.0
const ARENA_WIDTH: float = 32.0
const WALL_HEIGHT: float = 6.5
const OT_ZONE_RADIUS: float = 3.2

var spawn_transforms: Array[Transform3D] = []
var overtime_zone_mesh: MeshInstance3D
var overtime_zone_material: StandardMaterial3D
var sun_light: DirectionalLight3D

var mat_floor: StandardMaterial3D
var mat_wall: StandardMaterial3D
var mat_cover: StandardMaterial3D
var mat_bridge: StandardMaterial3D
var mat_spawn_a: StandardMaterial3D
var mat_spawn_b: StandardMaterial3D

func _ready() -> void:
	_init_materials()
	_build_lighting()
	_build_arena_shell()
	_build_mirrored_geometry()
	_build_overtime_zone()
	_setup_spawns()

func _make_crisp_grid_texture(base_col: Color, line_col: Color, size: int = 256) -> ImageTexture:
	var img := Image.create(size, size, true, Image.FORMAT_RGBA8)
	img.fill(base_col)
	for x in range(size):
		for y in range(size):
			if x < 4 or y < 4:
				img.set_pixel(x, y, line_col)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _make_textured_mat(base_c: Color, line_c: Color, roughness: float, uv_scale: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _make_crisp_grid_texture(base_c, line_c, 256)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
	m.roughness = roughness
	return m

func _make_solid_mat(col: Color, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = roughness
	return m

func _init_materials() -> void:
	mat_floor = _make_textured_mat(Color(0.14, 0.16, 0.20), Color(0.22, 0.26, 0.32), 0.80, 12.0)
	mat_wall = _make_textured_mat(Color(0.20, 0.23, 0.29), Color(0.28, 0.32, 0.40), 0.85, 6.0)
	mat_cover = _make_textured_mat(Color(0.30, 0.35, 0.42), Color(0.40, 0.46, 0.54), 0.70, 2.0)
	mat_bridge = _make_textured_mat(Color(0.24, 0.29, 0.36), Color(0.34, 0.40, 0.50), 0.65, 3.0)
	mat_spawn_a = _make_solid_mat(Color(0.22, 0.70, 0.95), 0.5)
	mat_spawn_b = _make_solid_mat(Color(0.92, 0.58, 0.12), 0.5)

func _build_lighting() -> void:
	sun_light = DirectionalLight3D.new()
	sun_light.rotation_degrees = Vector3(-52.0, 32.0, 0.0)
	sun_light.light_energy = 1.3
	sun_light.light_color = Color(1.0, 0.98, 0.95)
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(sun_light)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.10, 0.13, 0.19)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.62, 0.74)
	e.ambient_light_energy = 0.75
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
	_add_box(Vector3(0, -0.5, 0), Vector3(ARENA_WIDTH, 1.0, ARENA_LENGTH), mat_floor)
	_add_box(Vector3(0, WALL_HEIGHT * 0.5, -ARENA_LENGTH * 0.5 - 0.5), Vector3(ARENA_WIDTH + 2.0, WALL_HEIGHT, 1.0), mat_wall)
	_add_box(Vector3(0, WALL_HEIGHT * 0.5, ARENA_LENGTH * 0.5 + 0.5), Vector3(ARENA_WIDTH + 2.0, WALL_HEIGHT, 1.0), mat_wall)
	_add_box(Vector3(-ARENA_WIDTH * 0.5 - 0.5, WALL_HEIGHT * 0.5, 0), Vector3(1.0, WALL_HEIGHT, ARENA_LENGTH), mat_wall)
	_add_box(Vector3(ARENA_WIDTH * 0.5 + 0.5, WALL_HEIGHT * 0.5, 0), Vector3(1.0, WALL_HEIGHT, ARENA_LENGTH), mat_wall)

func _build_mirrored_geometry() -> void:
	# Center elevated bridge
	_add_box(Vector3(0, 2.2, 0), Vector3(7.0, 0.4, 8.0), mat_bridge)
	_add_mirrored_box(Vector3(3.1, 1.1, 3.5), Vector3(0.7, 2.2, 0.7), mat_cover)
	_add_mirrored_box(Vector3(-3.1, 1.1, 3.5), Vector3(0.7, 2.2, 0.7), mat_cover)

	# Smooth angled ramps to center bridge
	_add_mirrored_box(Vector3(0, 1.08, 7.45), Vector3(4.2, 0.32, 7.6), mat_bridge, mat_bridge, Vector3(18.5, 0.0, 0.0))

	# Spawn protection wall & spawn pad
	_add_mirrored_box(Vector3(0, 1.5, 16.0), Vector3(6.0, 3.0, 1.0), mat_cover)
	_add_mirrored_box(Vector3(0, 0.03, 19.5), Vector3(5.0, 0.06, 2.4), mat_spawn_a, mat_spawn_b)

	# 3-lane divider walls
	_add_mirrored_box(Vector3(7.6, 2.1, 8.2), Vector3(1.0, 4.2, 7.6), mat_wall)
	_add_mirrored_box(Vector3(-7.6, 2.1, 8.2), Vector3(1.0, 4.2, 7.6), mat_wall)

	# Flank and mid cover boxes
	_add_mirrored_box(Vector3(11.8, 1.0, 3.8), Vector3(2.4, 2.0, 1.6), mat_cover, mat_cover, Vector3(0, 18.0, 0))
	_add_mirrored_box(Vector3(-11.8, 0.75, 11.2), Vector3(2.6, 1.5, 1.8), mat_cover, mat_cover, Vector3(0, -15.0, 0))
	_add_mirrored_box(Vector3(4.5, 0.65, 12.2), Vector3(1.9, 1.3, 1.8), mat_cover)
	_add_mirrored_box(Vector3(-4.5, 0.65, 12.2), Vector3(1.9, 1.3, 1.8), mat_cover)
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
	overtime_zone_material.albedo_color = Color(0.96, 0.62, 0.04, 0.45)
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
