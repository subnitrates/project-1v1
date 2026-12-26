extends Node3D
class_name MirroredArena

# Architectural 180-degree rotationally symmetrical 3-lane arena (46m x 32m).
# Features procedural concrete/panel textures with normal maps & roughness variation,
# soft sky + hemisphere lighting (no pitch-black shadows), subtle atmospheric fog,
# overhead steel ceiling trusses, wall trim/buttresses, and painted lane markings.

const ARENA_LENGTH: float = 46.0
const ARENA_WIDTH: float = 32.0
const WALL_HEIGHT: float = 7.0
const OT_ZONE_RADIUS: float = 3.2

var spawn_transforms: Array[Transform3D] = []
var overtime_zone_mesh: MeshInstance3D
var overtime_zone_material: StandardMaterial3D
var sun_light: DirectionalLight3D

var mat_floor: StandardMaterial3D
var mat_wall: StandardMaterial3D
var mat_trim: StandardMaterial3D
var mat_cover: StandardMaterial3D
var mat_bridge: StandardMaterial3D
var mat_steel: StandardMaterial3D
var mat_spawn_a: StandardMaterial3D
var mat_spawn_b: StandardMaterial3D
var mat_lane_mark: StandardMaterial3D

func _ready() -> void:
	_init_materials()
	_build_lighting()
	_build_arena_shell()
	_build_architectural_trusses()
	_build_mirrored_geometry()
	_build_floor_markings()
	_build_overtime_zone()
	_setup_spawns()

func _make_panel_textures(base_col: Color, seam_col: Color, grain_amp: float, size: int = 256) -> Array:
	var albedo_img := Image.create(size, size, true, Image.FORMAT_RGBA8)
	var height_img := Image.create(size, size, false, Image.FORMAT_L8)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(base_col.r * 1000.0 + base_col.g * 500.0 + base_col.b * 250.0)

	for y in range(size):
		for x in range(size):
			var seam := (x < 3 or y < 3 or (x == size / 2 and y % 4 != 0) or (y == size / 2 and x % 4 != 0))
			var bevel := (x == 3 or y == 3 or x == size - 1 or y == size - 1)
			var noise := rng.randf_range(-grain_amp, grain_amp)
			var col: Color
			var h: float
			if seam:
				col = seam_col
				h = 0.25
			elif bevel:
				col = base_col.lightened(0.08)
				h = 0.88
			else:
				col = Color(
					clampf(base_col.r + noise, 0.0, 1.0),
					clampf(base_col.g + noise, 0.0, 1.0),
					clampf(base_col.b + noise, 0.0, 1.0),
					1.0
				)
				h = clampf(0.65 + noise * 1.4, 0.0, 1.0)
			albedo_img.set_pixel(x, y, col)
			height_img.set_pixel(x, y, Color(h, h, h, 1.0))

	albedo_img.generate_mipmaps()
	height_img.bump_map_to_normal_map(2.2)
	height_img.generate_mipmaps()
	return [
		ImageTexture.create_from_image(albedo_img),
		ImageTexture.create_from_image(height_img)
	]

func _make_pbr_mat(base_c: Color, seam_c: Color, grain: float, roughness: float, metallic: float, uv_scale: float) -> StandardMaterial3D:
	var maps := _make_panel_textures(base_c, seam_c, grain, 256)
	var m := StandardMaterial3D.new()
	m.albedo_texture = maps[0]
	m.normal_enabled = true
	m.normal_texture = maps[1]
	m.normal_scale = 0.65
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
	m.roughness = roughness
	m.metallic = metallic
	return m

func _make_solid_mat(col: Color, roughness: float, metallic: float = 0.0, emission_energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = roughness
	m.metallic = metallic
	if emission_energy > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emission_energy
	return m

func _init_materials() -> void:
	# Light warm concrete floor so silhouettes pop cleanly
	mat_floor = _make_pbr_mat(Color(0.32, 0.34, 0.38), Color(0.22, 0.24, 0.28), 0.025, 0.78, 0.04, 14.0)
	# Clean architectural panel walls
	mat_wall = _make_pbr_mat(Color(0.46, 0.49, 0.54), Color(0.32, 0.35, 0.40), 0.018, 0.68, 0.10, 6.0)
	# Dark brushed steel trim & baseboards
	mat_trim = _make_solid_mat(Color(0.16, 0.19, 0.24), 0.42, 0.55)
	# Tactical cover blocks with panel seams
	mat_cover = _make_pbr_mat(Color(0.28, 0.32, 0.38), Color(0.18, 0.21, 0.26), 0.02, 0.52, 0.25, 2.0)
	# Brushed metallic bridge deck
	mat_bridge = _make_pbr_mat(Color(0.25, 0.30, 0.37), Color(0.16, 0.20, 0.26), 0.02, 0.42, 0.45, 3.0)
	# Overhead steel trusses
	mat_steel = _make_solid_mat(Color(0.20, 0.23, 0.28), 0.45, 0.65)
	# Team-side floor paint markings
	mat_spawn_a = _make_solid_mat(Color(0.20, 0.66, 0.92), 0.55, 0.0, 0.25)
	mat_spawn_b = _make_solid_mat(Color(0.92, 0.54, 0.14), 0.55, 0.0, 0.25)
	mat_lane_mark = _make_solid_mat(Color(0.84, 0.87, 0.90), 0.65, 0.0)

func _build_lighting() -> void:
	# Soft angled warm sunlight with reduced shadow opacity (never pitch black!)
	sun_light = DirectionalLight3D.new()
	sun_light.rotation_degrees = Vector3(-48.0, 34.0, 0.0)
	sun_light.light_energy = 1.25
	sun_light.light_color = Color(1.0, 0.96, 0.90)
	sun_light.shadow_enabled = true
	sun_light.shadow_opacity = 0.52
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(sun_light)

	# Cool sky hemisphere fill light from opposite angle for soft readable shadows
	var hemi_fill := DirectionalLight3D.new()
	hemi_fill.rotation_degrees = Vector3(-32.0, -146.0, 0.0)
	hemi_fill.light_energy = 0.42
	hemi_fill.light_color = Color(0.72, 0.84, 1.0)
	hemi_fill.shadow_enabled = false
	add_child(hemi_fill)

	# Bright athletic daylight sky + subtle atmospheric depth fog + ACES tonemapping
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.20, 0.34, 0.54)
	sky_mat.sky_horizon_color = Color(0.62, 0.72, 0.82)
	sky_mat.ground_bottom_color = Color(0.18, 0.20, 0.24)
	sky_mat.ground_horizon_color = Color(0.45, 0.50, 0.58)
	sky.sky_material = sky_mat
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_sky_contribution = 0.88
	e.ambient_light_energy = 0.92
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.fog_enabled = true
	e.fog_light_color = Color(0.55, 0.64, 0.74)
	e.fog_density = 0.0055
	e.fog_sky_affect = 0.2
	env.environment = e
	add_child(env)

func set_shadows_enabled(enabled: bool) -> void:
	if sun_light:
		sun_light.shadow_enabled = enabled

func _add_box(pos: Vector3, size: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, with_collision: bool = true) -> Node3D:
	var root: Node3D
	if with_collision:
		root = StaticBody3D.new()
	else:
		root = Node3D.new()
	root.position = pos
	root.rotation_degrees = rot_deg

	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh_inst.mesh = box
	mesh_inst.material_override = mat
	root.add_child(mesh_inst)

	if with_collision:
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		root.add_child(col)

	add_child(root)
	return root

func _add_mirrored_box(pos: Vector3, size: Vector3, mat_a: Material, mat_b: Material = null, rot_deg: Vector3 = Vector3.ZERO, with_collision: bool = true) -> void:
	_add_box(pos, size, mat_a, rot_deg, with_collision)
	var m_b := mat_b if mat_b != null else mat_a
	_add_box(Vector3(-pos.x, pos.y, -pos.z), size, m_b, Vector3(rot_deg.x, rot_deg.y + 180.0, rot_deg.z), with_collision)

func _build_arena_shell() -> void:
	# Main floor
	_add_box(Vector3(0, -0.5, 0), Vector3(ARENA_WIDTH, 1.0, ARENA_LENGTH), mat_floor)

	# Perimeter walls
	_add_box(Vector3(0, WALL_HEIGHT * 0.5, -ARENA_LENGTH * 0.5 - 0.5), Vector3(ARENA_WIDTH + 2.0, WALL_HEIGHT, 1.0), mat_wall)
	_add_box(Vector3(0, WALL_HEIGHT * 0.5, ARENA_LENGTH * 0.5 + 0.5), Vector3(ARENA_WIDTH + 2.0, WALL_HEIGHT, 1.0), mat_wall)
	_add_box(Vector3(-ARENA_WIDTH * 0.5 - 0.5, WALL_HEIGHT * 0.5, 0), Vector3(1.0, WALL_HEIGHT, ARENA_LENGTH), mat_wall)
	_add_box(Vector3(ARENA_WIDTH * 0.5 + 0.5, WALL_HEIGHT * 0.5, 0), Vector3(1.0, WALL_HEIGHT, ARENA_LENGTH), mat_wall)

	# Architectural baseboards & top wall coping trim (breaks up flat box look)
	_add_box(Vector3(0, 0.25, -ARENA_LENGTH * 0.5 + 0.08), Vector3(ARENA_WIDTH, 0.5, 0.16), mat_trim, Vector3.ZERO, false)
	_add_box(Vector3(0, 0.25, ARENA_LENGTH * 0.5 - 0.08), Vector3(ARENA_WIDTH, 0.5, 0.16), mat_trim, Vector3.ZERO, false)
	_add_box(Vector3(-ARENA_WIDTH * 0.5 + 0.08, 0.25, 0), Vector3(0.16, 0.5, ARENA_LENGTH), mat_trim, Vector3.ZERO, false)
	_add_box(Vector3(ARENA_WIDTH * 0.5 - 0.08, 0.25, 0), Vector3(0.16, 0.5, ARENA_LENGTH), mat_trim, Vector3.ZERO, false)

	_add_box(Vector3(0, WALL_HEIGHT + 0.15, -ARENA_LENGTH * 0.5 - 0.3), Vector3(ARENA_WIDTH + 2.4, 0.35, 1.4), mat_trim, Vector3.ZERO, false)
	_add_box(Vector3(0, WALL_HEIGHT + 0.15, ARENA_LENGTH * 0.5 + 0.3), Vector3(ARENA_WIDTH + 2.4, 0.35, 1.4), mat_trim, Vector3.ZERO, false)
	_add_box(Vector3(-ARENA_WIDTH * 0.5 - 0.3, WALL_HEIGHT + 0.15, 0), Vector3(1.4, 0.35, ARENA_LENGTH + 1.0), mat_trim, Vector3.ZERO, false)
	_add_box(Vector3(ARENA_WIDTH * 0.5 + 0.3, WALL_HEIGHT + 0.15, 0), Vector3(1.4, 0.35, ARENA_LENGTH + 1.0), mat_trim, Vector3.ZERO, false)

	# Wall support buttresses along both side walls
	for z_off in [-16.0, -8.0, 0.0, 8.0, 16.0]:
		_add_box(Vector3(-ARENA_WIDTH * 0.5 + 0.35, WALL_HEIGHT * 0.5, z_off), Vector3(0.7, WALL_HEIGHT, 0.9), mat_trim, Vector3.ZERO, false)
		_add_box(Vector3(ARENA_WIDTH * 0.5 - 0.35, WALL_HEIGHT * 0.5, z_off), Vector3(0.7, WALL_HEIGHT, 0.9), mat_trim, Vector3.ZERO, false)

func _build_architectural_trusses() -> void:
	# Overhead open-air stadium steel beams framing the sky
	for z_pos in [-16.0, -8.0, 0.0, 8.0, 16.0]:
		_add_box(Vector3(0, WALL_HEIGHT + 0.85, z_pos), Vector3(ARENA_WIDTH + 1.0, 0.55, 0.45), mat_steel, Vector3.ZERO, false)
	# Longitudinal skylight rails
	_add_box(Vector3(-6.5, WALL_HEIGHT + 1.1, 0), Vector3(0.35, 0.35, ARENA_LENGTH), mat_steel, Vector3.ZERO, false)
	_add_box(Vector3(6.5, WALL_HEIGHT + 1.1, 0), Vector3(0.35, 0.35, ARENA_LENGTH), mat_steel, Vector3.ZERO, false)

func _build_mirrored_geometry() -> void:
	# Center elevated bridge with trim lip
	_add_box(Vector3(0, 2.2, 0), Vector3(7.0, 0.4, 8.0), mat_bridge)
	_add_box(Vector3(3.52, 2.2, 0), Vector3(0.18, 0.46, 8.1), mat_trim, Vector3.ZERO, false)
	_add_box(Vector3(-3.52, 2.2, 0), Vector3(0.18, 0.46, 8.1), mat_trim, Vector3.ZERO, false)

	# Bridge structural pillars
	_add_mirrored_box(Vector3(3.1, 1.1, 3.5), Vector3(0.75, 2.2, 0.75), mat_trim)
	_add_mirrored_box(Vector3(-3.1, 1.1, 3.5), Vector3(0.75, 2.2, 0.75), mat_trim)

	# Smooth angled ramps to center bridge
	_add_mirrored_box(Vector3(0, 1.08, 7.45), Vector3(4.2, 0.32, 7.6), mat_bridge, mat_bridge, Vector3(18.5, 0.0, 0.0))

	# Spawn protection wall with dark cap & team accent stripe
	_add_mirrored_box(Vector3(0, 1.5, 16.0), Vector3(6.0, 3.0, 1.0), mat_cover)
	_add_mirrored_box(Vector3(0, 3.08, 16.0), Vector3(6.2, 0.18, 1.15), mat_trim, mat_trim, Vector3.ZERO, false)
	_add_mirrored_box(Vector3(0, 2.72, 16.53), Vector3(5.4, 0.16, 0.08), mat_spawn_a, mat_spawn_b, Vector3.ZERO, false)

	# 3-lane divider walls with architectural caps
	_add_mirrored_box(Vector3(7.6, 2.1, 8.2), Vector3(1.0, 4.2, 7.6), mat_wall)
	_add_mirrored_box(Vector3(7.6, 4.28, 8.2), Vector3(1.16, 0.18, 7.8), mat_trim, mat_trim, Vector3.ZERO, false)
	_add_mirrored_box(Vector3(-7.6, 2.1, 8.2), Vector3(1.0, 4.2, 7.6), mat_wall)
	_add_mirrored_box(Vector3(-7.6, 4.28, 8.2), Vector3(1.16, 0.18, 7.8), mat_trim, mat_trim, Vector3.ZERO, false)

	# Flank & mid cover blocks with top bevel caps
	_add_mirrored_box(Vector3(11.8, 1.0, 3.8), Vector3(2.4, 2.0, 1.6), mat_cover, mat_cover, Vector3(0, 18.0, 0))
	_add_mirrored_box(Vector3(-11.8, 0.75, 11.2), Vector3(2.6, 1.5, 1.8), mat_cover, mat_cover, Vector3(0, -15.0, 0))
	_add_mirrored_box(Vector3(4.5, 0.65, 12.2), Vector3(1.9, 1.3, 1.8), mat_cover)
	_add_mirrored_box(Vector3(-4.5, 0.65, 12.2), Vector3(1.9, 1.3, 1.8), mat_cover)
	_add_mirrored_box(Vector3(3.15, 2.95, 0.0), Vector3(0.4, 1.1, 4.4), mat_cover)

func _build_floor_markings() -> void:
	# Center court line
	_add_box(Vector3(0, 0.015, 0), Vector3(ARENA_WIDTH - 2.0, 0.03, 0.24), mat_lane_mark, Vector3.ZERO, false)
	# Lane directional stripes
	_add_mirrored_box(Vector3(11.5, 0.015, 12.0), Vector3(0.22, 0.03, 10.0), mat_lane_mark, mat_lane_mark, Vector3.ZERO, false)
	_add_mirrored_box(Vector3(-11.5, 0.015, 12.0), Vector3(0.22, 0.03, 10.0), mat_lane_mark, mat_lane_mark, Vector3.ZERO, false)
	# Team spawn zone pads
	_add_mirrored_box(Vector3(0, 0.02, 19.5), Vector3(5.2, 0.04, 2.6), mat_spawn_a, mat_spawn_b, Vector3.ZERO, false)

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
	overtime_zone_material.emission_enabled = true
	overtime_zone_material.emission = Color(0.96, 0.62, 0.04)
	overtime_zone_material.emission_energy_multiplier = 1.2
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
