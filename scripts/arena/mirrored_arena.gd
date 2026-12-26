extends Node3D
class_name MirroredArena

# Multi-map procedural arena builder for Project 1v1:
# - "mirrored_arena" (46m x 32m): 180-degree rotationally symmetrical 3-lane duel arena
#   with open spawn sightlines onto the center bridge.
# - "yard" (64m x 48m): Scaled modular arena built for 4-12 player TDM, FFA, Gun Game & KOTH.
# Includes tagged SpawnPoint scoring (distance + line-of-sight avoidance) and
# rotating Overtime / King of the Hill capture cylinder.

const WALL_HEIGHT: float = 7.0
const OT_ZONE_RADIUS: float = 3.2
const KOTH_ZONE_RADIUS: float = 4.2

const COL_TEAM_A := Color(0.20, 0.66, 0.92)
const COL_TEAM_B := Color(0.92, 0.54, 0.14)
const COL_NEUTRAL_ZONE := Color(0.96, 0.62, 0.04)

var current_map_id: String = "mirrored_arena"
var arena_length: float = 46.0
var arena_width: float = 32.0

var geometry_root: Node3D
var trusses_root: Node3D
var is_menu_camera_mode: bool = true
var spawn_points: Array[Dictionary] = [] # { "transform": Transform3D, "tag": "team_a"|"team_b"|"ffa" }
var hill_positions: Array[Vector3] = []
var active_zone_pos: Vector3 = Vector3(0, 2.45, 0)
var active_zone_radius: float = OT_ZONE_RADIUS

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
	geometry_root = Node3D.new()
	add_child(geometry_root)
	_build_overtime_zone()
	load_map("mirrored_arena")

func load_map(map_id: String) -> void:
	current_map_id = map_id if map_id in ["mirrored_arena", "yard"] else "mirrored_arena"
	if geometry_root:
		for c in geometry_root.get_children():
			c.queue_free()
	trusses_root = Node3D.new()
	trusses_root.visible = not is_menu_camera_mode
	geometry_root.add_child(trusses_root)
	spawn_points.clear()
	hill_positions.clear()

	if current_map_id == "yard":
		arena_length = 64.0
		arena_width = 48.0
		_build_arena_shell()
		_build_architectural_trusses()
		_build_yard_geometry()
		_build_yard_markings()
		_setup_yard_spawns()
		hill_positions = [
			Vector3(0.0, 2.45, 0.0),
			Vector3(-14.5, 0.08, 0.0),
			Vector3(14.5, 0.08, 0.0),
			Vector3(0.0, 0.08, 16.0),
			Vector3(0.0, 0.08, -16.0)
		]
	else:
		arena_length = 46.0
		arena_width = 32.0
		_build_arena_shell()
		_build_architectural_trusses()
		_build_mirrored_geometry()
		_build_floor_markings()
		_setup_mirrored_spawns()
		hill_positions = [
			Vector3(0.0, 2.45, 0.0),
			Vector3(-11.5, 0.08, 0.0),
			Vector3(11.5, 0.08, 0.0)
		]

	set_overtime_active(false)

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
	mat_floor = _make_pbr_mat(Color(0.32, 0.34, 0.38), Color(0.22, 0.24, 0.28), 0.025, 0.78, 0.04, 14.0)
	mat_wall = _make_pbr_mat(Color(0.46, 0.49, 0.54), Color(0.32, 0.35, 0.40), 0.018, 0.68, 0.10, 6.0)
	mat_trim = _make_solid_mat(Color(0.16, 0.19, 0.24), 0.42, 0.55)
	mat_cover = _make_pbr_mat(Color(0.28, 0.32, 0.38), Color(0.18, 0.21, 0.26), 0.02, 0.52, 0.25, 2.0)
	mat_bridge = _make_pbr_mat(Color(0.25, 0.30, 0.37), Color(0.16, 0.20, 0.26), 0.02, 0.42, 0.45, 3.0)
	mat_steel = _make_solid_mat(Color(0.20, 0.23, 0.28), 0.45, 0.65)
	mat_spawn_a = _make_solid_mat(COL_TEAM_A, 0.55, 0.0, 0.25)
	mat_spawn_b = _make_solid_mat(COL_TEAM_B, 0.55, 0.0, 0.25)
	mat_lane_mark = _make_solid_mat(Color(0.84, 0.87, 0.90), 0.65, 0.0)

func _build_lighting() -> void:
	sun_light = DirectionalLight3D.new()
	sun_light.rotation_degrees = Vector3(-48.0, 34.0, 0.0)
	sun_light.light_energy = 1.25
	sun_light.light_color = Color(1.0, 0.96, 0.90)
	sun_light.shadow_enabled = true
	sun_light.shadow_opacity = 0.52
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(sun_light)

	var hemi_fill := DirectionalLight3D.new()
	hemi_fill.rotation_degrees = Vector3(-32.0, -146.0, 0.0)
	hemi_fill.light_energy = 0.42
	hemi_fill.light_color = Color(0.72, 0.84, 1.0)
	hemi_fill.shadow_enabled = false
	add_child(hemi_fill)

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
	e.fog_mode = Environment.FOG_MODE_DEPTH
	e.fog_light_color = Color(0.58, 0.68, 0.78)
	e.fog_depth_begin = 28.0
	e.fog_depth_end = 96.0
	e.fog_sky_affect = 0.45
	env.environment = e
	add_child(env)

func set_shadows_enabled(enabled: bool) -> void:
	if sun_light:
		sun_light.shadow_enabled = enabled

func set_menu_mode(is_menu: bool) -> void:
	is_menu_camera_mode = is_menu
	if trusses_root:
		trusses_root.visible = not is_menu

func _add_box(pos: Vector3, size: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, with_collision: bool = true, target_parent: Node3D = null) -> Node3D:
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

	var p := target_parent if target_parent != null else geometry_root
	p.add_child(root)
	return root

func _add_mirrored_box(pos: Vector3, size: Vector3, mat_a: Material, mat_b: Material = null, rot_deg: Vector3 = Vector3.ZERO, with_collision: bool = true) -> void:
	_add_box(pos, size, mat_a, rot_deg, with_collision)
	var m_b := mat_b if mat_b != null else mat_a
	_add_box(Vector3(-pos.x, pos.y, -pos.z), size, m_b, Vector3(rot_deg.x, rot_deg.y + 180.0, rot_deg.z), with_collision)

func _build_arena_shell() -> void:
	# Main floor
	_add_box(Vector3(0, -0.5, 0), Vector3(arena_width, 1.0, arena_length), mat_floor)

	# Perimeter walls
	_add_box(Vector3(0, WALL_HEIGHT * 0.5, -arena_length * 0.5 - 0.5), Vector3(arena_width + 2.0, WALL_HEIGHT, 1.0), mat_wall)
	_add_box(Vector3(0, WALL_HEIGHT * 0.5, arena_length * 0.5 + 0.5), Vector3(arena_width + 2.0, WALL_HEIGHT, 1.0), mat_wall)
	_add_box(Vector3(-arena_width * 0.5 - 0.5, WALL_HEIGHT * 0.5, 0), Vector3(1.0, WALL_HEIGHT, arena_length), mat_wall)
	_add_box(Vector3(arena_width * 0.5 + 0.5, WALL_HEIGHT * 0.5, 0), Vector3(1.0, WALL_HEIGHT, arena_length), mat_wall)

	# Architectural baseboards & top wall coping trim
	_add_box(Vector3(0, 0.25, -arena_length * 0.5 + 0.08), Vector3(arena_width, 0.5, 0.16), mat_trim, Vector3.ZERO, false)
	_add_box(Vector3(0, 0.25, arena_length * 0.5 - 0.08), Vector3(arena_width, 0.5, 0.16), mat_trim, Vector3.ZERO, false)
	_add_box(Vector3(-arena_width * 0.5 + 0.08, 0.25, 0), Vector3(0.16, 0.5, arena_length), mat_trim, Vector3.ZERO, false)
	_add_box(Vector3(arena_width * 0.5 - 0.08, 0.25, 0), Vector3(0.16, 0.5, arena_length), mat_trim, Vector3.ZERO, false)

	_add_box(Vector3(0, WALL_HEIGHT + 0.15, -arena_length * 0.5 - 0.3), Vector3(arena_width + 2.4, 0.35, 1.4), mat_trim, Vector3.ZERO, false)
	_add_box(Vector3(0, WALL_HEIGHT + 0.15, arena_length * 0.5 + 0.3), Vector3(arena_width + 2.4, 0.35, 1.4), mat_trim, Vector3.ZERO, false)
	_add_box(Vector3(-arena_width * 0.5 - 0.3, WALL_HEIGHT + 0.15, 0), Vector3(1.4, 0.35, arena_length + 1.0), mat_trim, Vector3.ZERO, false)
	_add_box(Vector3(arena_width * 0.5 + 0.3, WALL_HEIGHT + 0.15, 0), Vector3(1.4, 0.35, arena_length + 1.0), mat_trim, Vector3.ZERO, false)

	# Wall support buttresses along both side walls
	var half_l := arena_length * 0.5 - 6.0
	var z_off := -half_l
	while z_off <= half_l + 0.1:
		_add_box(Vector3(-arena_width * 0.5 + 0.35, WALL_HEIGHT * 0.5, z_off), Vector3(0.7, WALL_HEIGHT, 0.9), mat_trim, Vector3.ZERO, false)
		_add_box(Vector3(arena_width * 0.5 - 0.35, WALL_HEIGHT * 0.5, z_off), Vector3(0.7, WALL_HEIGHT, 0.9), mat_trim, Vector3.ZERO, false)
		z_off += 8.0

func _build_architectural_trusses() -> void:
	var half_l := arena_length * 0.5 - 6.0
	var z_pos := -half_l
	while z_pos <= half_l + 0.1:
		_add_box(Vector3(0, WALL_HEIGHT + 0.85, z_pos), Vector3(arena_width + 1.0, 0.55, 0.45), mat_steel, Vector3.ZERO, false, trusses_root)
		z_pos += 8.0
	var rail_x := arena_width * 0.22
	_add_box(Vector3(-rail_x, WALL_HEIGHT + 1.1, 0), Vector3(0.35, 0.35, arena_length), mat_steel, Vector3.ZERO, false, trusses_root)
	_add_box(Vector3(rail_x, WALL_HEIGHT + 1.1, 0), Vector3(0.35, 0.35, arena_length), mat_steel, Vector3.ZERO, false, trusses_root)

# --- MAP 1: MIRRORED ARENA (46 x 32m) ---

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

	# Spawn flank cover shields (angled to open clean center sightline on spawn!)
	_add_mirrored_box(Vector3(3.8, 1.15, 16.0), Vector3(2.8, 2.3, 0.85), mat_cover, mat_cover, Vector3(0, -18.0, 0))
	_add_mirrored_box(Vector3(-3.8, 1.15, 16.0), Vector3(2.8, 2.3, 0.85), mat_cover, mat_cover, Vector3(0, 18.0, 0))
	_add_mirrored_box(Vector3(3.8, 2.36, 16.0), Vector3(2.9, 0.14, 0.95), mat_spawn_a, mat_spawn_b, Vector3(0, -18.0, 0), false)
	_add_mirrored_box(Vector3(-3.8, 2.36, 16.0), Vector3(2.9, 0.14, 0.95), mat_spawn_a, mat_spawn_b, Vector3(0, 18.0, 0), false)

	# 3-lane divider walls with architectural caps
	_add_mirrored_box(Vector3(7.6, 2.1, 8.2), Vector3(1.0, 4.2, 7.6), mat_wall)
	_add_mirrored_box(Vector3(7.6, 4.28, 8.2), Vector3(1.16, 0.18, 7.8), mat_trim, mat_trim, Vector3.ZERO, false)
	_add_mirrored_box(Vector3(-7.6, 2.1, 8.2), Vector3(1.0, 4.2, 7.6), mat_wall)
	_add_mirrored_box(Vector3(-7.6, 4.28, 8.2), Vector3(1.16, 0.18, 7.8), mat_trim, mat_trim, Vector3.ZERO, false)

	# Flank & mid cover blocks
	_add_mirrored_box(Vector3(11.8, 1.0, 3.8), Vector3(2.4, 2.0, 1.6), mat_cover, mat_cover, Vector3(0, 18.0, 0))
	_add_mirrored_box(Vector3(-11.8, 0.75, 11.2), Vector3(2.6, 1.5, 1.8), mat_cover, mat_cover, Vector3(0, -15.0, 0))
	_add_mirrored_box(Vector3(4.5, 0.65, 12.2), Vector3(1.9, 1.3, 1.8), mat_cover)
	_add_mirrored_box(Vector3(-4.5, 0.65, 12.2), Vector3(1.9, 1.3, 1.8), mat_cover)
	_add_mirrored_box(Vector3(3.15, 2.95, 0.0), Vector3(0.4, 1.1, 4.4), mat_cover)

func _build_floor_markings() -> void:
	_add_box(Vector3(0, 0.015, 0), Vector3(arena_width - 2.0, 0.03, 0.24), mat_lane_mark, Vector3.ZERO, false)
	_add_mirrored_box(Vector3(11.5, 0.015, 12.0), Vector3(0.22, 0.03, 10.0), mat_lane_mark, mat_lane_mark, Vector3.ZERO, false)
	_add_mirrored_box(Vector3(-11.5, 0.015, 12.0), Vector3(0.22, 0.03, 10.0), mat_lane_mark, mat_lane_mark, Vector3.ZERO, false)
	_add_mirrored_box(Vector3(0, 0.02, 19.5), Vector3(5.2, 0.04, 2.6), mat_spawn_a, mat_spawn_b, Vector3.ZERO, false)

func _setup_mirrored_spawns() -> void:
	# Team A spawns (positive Z facing -Z)
	_register_spawn(Vector3(0.0, 1.1, 19.5), 0.0, "team_a")
	_register_spawn(Vector3(-9.5, 1.1, 18.5), -0.25, "team_a")
	_register_spawn(Vector3(9.5, 1.1, 18.5), 0.25, "team_a")
	_register_spawn(Vector3(-12.5, 1.1, 7.5), -0.6, "team_a")
	# Team B spawns (negative Z facing +Z)
	_register_spawn(Vector3(0.0, 1.1, -19.5), PI, "team_b")
	_register_spawn(Vector3(9.5, 1.1, -18.5), PI - 0.25, "team_b")
	_register_spawn(Vector3(-9.5, 1.1, -18.5), PI + 0.25, "team_b")
	_register_spawn(Vector3(12.5, 1.1, -7.5), PI - 0.6, "team_b")
	# Mid-flank FFA spawns
	_register_spawn(Vector3(12.8, 1.1, 0.0), PI * 0.5, "ffa")
	_register_spawn(Vector3(-12.8, 1.1, 0.0), -PI * 0.5, "ffa")

# --- MAP 2: YARD (64 x 48m, built for 4-12 players) ---

func _build_yard_geometry() -> void:
	# Larger central platform with 4-way ramp access
	_add_box(Vector3(0, 2.2, 0), Vector3(10.0, 0.4, 10.0), mat_bridge)
	_add_box(Vector3(5.05, 2.2, 0), Vector3(0.2, 0.48, 10.2), mat_trim, Vector3.ZERO, false)
	_add_box(Vector3(-5.05, 2.2, 0), Vector3(0.2, 0.48, 10.2), mat_trim, Vector3.ZERO, false)
	_add_mirrored_box(Vector3(4.4, 1.1, 4.4), Vector3(0.85, 2.2, 0.85), mat_trim)
	_add_mirrored_box(Vector3(-4.4, 1.1, 4.4), Vector3(0.85, 2.2, 0.85), mat_trim)

	# North/South ramps to center hub
	_add_mirrored_box(Vector3(0, 1.08, 8.6), Vector3(4.6, 0.32, 7.6), mat_bridge, mat_bridge, Vector3(18.5, 0.0, 0.0))
	# East/West ramps to center hub
	_add_mirrored_box(Vector3(8.6, 1.08, 0), Vector3(7.6, 0.32, 4.2), mat_bridge, mat_bridge, Vector3(0.0, 0.0, -18.5))

	# Center low cover half-walls on platform
	_add_mirrored_box(Vector3(3.8, 2.95, 2.4), Vector3(0.4, 1.1, 3.2), mat_cover)
	_add_mirrored_box(Vector3(-3.8, 2.95, 2.4), Vector3(0.4, 1.1, 3.2), mat_cover)

	# Side elevated catwalks (left & right outer lanes)
	_add_mirrored_box(Vector3(19.5, 2.0, 0.0), Vector3(4.6, 0.38, 18.0), mat_bridge)
	_add_mirrored_box(Vector3(19.5, 0.98, 12.2), Vector3(3.8, 0.30, 6.8), mat_bridge, mat_bridge, Vector3(18.0, 0.0, 0.0))
	_add_mirrored_box(Vector3(19.5, 0.98, -12.2), Vector3(3.8, 0.30, 6.8), mat_bridge, mat_bridge, Vector3(-18.0, 0.0, 0.0))
	_add_mirrored_box(Vector3(17.3, 2.7, 0.0), Vector3(0.35, 1.0, 6.5), mat_cover)

	# Mid-lane divider structures
	_add_mirrored_box(Vector3(10.5, 2.1, 13.5), Vector3(1.2, 4.2, 9.0), mat_wall)
	_add_mirrored_box(Vector3(10.5, 4.28, 13.5), Vector3(1.36, 0.18, 9.2), mat_trim, mat_trim, Vector3.ZERO, false)
	_add_mirrored_box(Vector3(-10.5, 2.1, 13.5), Vector3(1.2, 4.2, 9.0), mat_wall)
	_add_mirrored_box(Vector3(-10.5, 4.28, 13.5), Vector3(1.36, 0.18, 9.2), mat_trim, mat_trim, Vector3.ZERO, false)

	# Spawn bay flank shields (angled for clean center sightline)
	_add_mirrored_box(Vector3(5.2, 1.25, 24.0), Vector3(3.4, 2.5, 0.9), mat_cover, mat_cover, Vector3(0, -16.0, 0))
	_add_mirrored_box(Vector3(-5.2, 1.25, 24.0), Vector3(3.4, 2.5, 0.9), mat_cover, mat_cover, Vector3(0, 16.0, 0))
	_add_mirrored_box(Vector3(5.2, 2.56, 24.0), Vector3(3.5, 0.14, 1.0), mat_spawn_a, mat_spawn_b, Vector3(0, -16.0, 0), false)
	_add_mirrored_box(Vector3(-5.2, 2.56, 24.0), Vector3(3.5, 0.14, 1.0), mat_spawn_a, mat_spawn_b, Vector3(0, 16.0, 0), false)

	# Tactical courtyard shipping crates & head-glitch cover
	_add_mirrored_box(Vector3(14.5, 1.1, 6.0), Vector3(2.8, 2.2, 2.0), mat_cover, mat_cover, Vector3(0, 22.0, 0))
	_add_mirrored_box(Vector3(-14.5, 0.85, 18.0), Vector3(3.2, 1.7, 2.2), mat_cover, mat_cover, Vector3(0, -18.0, 0))
	_add_mirrored_box(Vector3(5.5, 0.75, 17.5), Vector3(2.2, 1.5, 2.0), mat_cover)
	_add_mirrored_box(Vector3(-5.5, 0.75, 17.5), Vector3(2.2, 1.5, 2.0), mat_cover)

func _build_yard_markings() -> void:
	_add_box(Vector3(0, 0.015, 0), Vector3(arena_width - 2.0, 0.03, 0.28), mat_lane_mark, Vector3.ZERO, false)
	_add_mirrored_box(Vector3(14.5, 0.015, 16.0), Vector3(0.24, 0.03, 14.0), mat_lane_mark, mat_lane_mark, Vector3.ZERO, false)
	_add_mirrored_box(Vector3(-14.5, 0.015, 16.0), Vector3(0.24, 0.03, 14.0), mat_lane_mark, mat_lane_mark, Vector3.ZERO, false)
	_add_mirrored_box(Vector3(0, 0.02, 28.0), Vector3(7.0, 0.04, 3.0), mat_spawn_a, mat_spawn_b, Vector3.ZERO, false)

func _setup_yard_spawns() -> void:
	# 5 Team A spawns
	_register_spawn(Vector3(0.0, 1.1, 28.0), 0.0, "team_a")
	_register_spawn(Vector3(-11.0, 1.1, 27.5), -0.25, "team_a")
	_register_spawn(Vector3(11.0, 1.1, 27.5), 0.25, "team_a")
	_register_spawn(Vector3(-20.0, 1.1, 21.0), -0.45, "team_a")
	_register_spawn(Vector3(20.0, 1.1, 21.0), 0.45, "team_a")
	# 5 Team B spawns
	_register_spawn(Vector3(0.0, 1.1, -28.0), PI, "team_b")
	_register_spawn(Vector3(11.0, 1.1, -27.5), PI - 0.25, "team_b")
	_register_spawn(Vector3(-11.0, 1.1, -27.5), PI + 0.25, "team_b")
	_register_spawn(Vector3(20.0, 1.1, -21.0), PI - 0.45, "team_b")
	_register_spawn(Vector3(-20.0, 1.1, -21.0), PI + 0.45, "team_b")
	# 2 Mid-flank FFA spawns
	_register_spawn(Vector3(19.5, 3.1, 0.0), PI * 0.5, "ffa")
	_register_spawn(Vector3(-19.5, 3.1, 0.0), -PI * 0.5, "ffa")

func _register_spawn(pos: Vector3, yaw: float, tag: String) -> void:
	spawn_points.append({
		"transform": Transform3D(Basis(Vector3.UP, yaw), pos),
		"tag": tag
	})

# --- Dynamic Spawn Scoring ---

func get_spawn_transform(slot: int) -> Transform3D:
	if spawn_points.is_empty():
		return Transform3D(Basis.IDENTITY, Vector3(0, 1.1, 0))
	return spawn_points[slot % spawn_points.size()]["transform"]

func get_best_spawn(team_tag: String, enemy_positions: Array = [], world_space: PhysicsDirectSpaceState3D = null) -> Transform3D:
	var candidates: Array[Dictionary] = []
	for sp in spawn_points:
		if team_tag == "ffa" or sp["tag"] == team_tag:
			candidates.append(sp)
	if candidates.is_empty():
		candidates = spawn_points
	if candidates.is_empty():
		return Transform3D(Basis.IDENTITY, Vector3(0, 1.1, 0))

	if enemy_positions.is_empty():
		return candidates[randi() % candidates.size()]["transform"]

	var best_xf: Transform3D = candidates[0]["transform"]
	var best_score: float = -1e9

	for sp in candidates:
		var xf: Transform3D = sp["transform"]
		var pos: Vector3 = xf.origin
		var min_dist: float = 1e9
		var visible_to_enemy: bool = false

		for e_pos in enemy_positions:
			var d := pos.distance_to(e_pos)
			if d < min_dist:
				min_dist = d
			if world_space != null and not visible_to_enemy and d < 35.0:
				var q := PhysicsRayQueryParameters3D.create(e_pos + Vector3(0, 1.5, 0), pos + Vector3(0, 1.4, 0))
				var hit := world_space.intersect_ray(q)
				if hit.is_empty():
					visible_to_enemy = true

		var score := min_dist + (0.0 if visible_to_enemy else 14.0) + randf_range(-1.5, 1.5)
		if score > best_score:
			best_score = score
			best_xf = xf

	return best_xf

# --- Overtime / King of the Hill Zone ---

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
	overtime_zone_material.albedo_color = Color(COL_NEUTRAL_ZONE.r, COL_NEUTRAL_ZONE.g, COL_NEUTRAL_ZONE.b, 0.45)
	overtime_zone_material.emission_enabled = true
	overtime_zone_material.emission = COL_NEUTRAL_ZONE
	overtime_zone_material.emission_energy_multiplier = 1.2
	overtime_zone_mesh.material_override = overtime_zone_material
	overtime_zone_mesh.visible = false
	add_child(overtime_zone_mesh)

func set_overtime_active(active: bool) -> void:
	active_zone_pos = Vector3(0.0, 2.45, 0.0)
	active_zone_radius = OT_ZONE_RADIUS
	if overtime_zone_mesh:
		var cyl := overtime_zone_mesh.mesh as CylinderMesh
		if cyl:
			cyl.top_radius = OT_ZONE_RADIUS
			cyl.bottom_radius = OT_ZONE_RADIUS
		overtime_zone_mesh.position = active_zone_pos
		overtime_zone_mesh.visible = active
		_set_zone_color(COL_NEUTRAL_ZONE)

func set_hill_active(active: bool, hill_index: int = 0, owner_team: int = -1) -> void:
	if not hill_positions.is_empty():
		active_zone_pos = hill_positions[hill_index % hill_positions.size()]
	else:
		active_zone_pos = Vector3(0.0, 2.45, 0.0)
	active_zone_radius = KOTH_ZONE_RADIUS
	if overtime_zone_mesh:
		var cyl := overtime_zone_mesh.mesh as CylinderMesh
		if cyl:
			cyl.top_radius = KOTH_ZONE_RADIUS
			cyl.bottom_radius = KOTH_ZONE_RADIUS
		overtime_zone_mesh.position = active_zone_pos
		overtime_zone_mesh.visible = active
		var col := COL_NEUTRAL_ZONE
		if owner_team == 0:
			col = COL_TEAM_A
		elif owner_team == 1:
			col = COL_TEAM_B
		_set_zone_color(col)

func _set_zone_color(col: Color) -> void:
	if overtime_zone_material:
		overtime_zone_material.albedo_color = Color(col.r, col.g, col.b, 0.42)
		overtime_zone_material.emission = col

func is_in_overtime_zone(world_pos: Vector3) -> bool:
	return is_in_hill_zone(world_pos)

func is_in_hill_zone(world_pos: Vector3) -> bool:
	var dx := world_pos.x - active_zone_pos.x
	var dz := world_pos.z - active_zone_pos.z
	var flat_dist := sqrt(dx * dx + dz * dz)
	var dy := world_pos.y - active_zone_pos.y
	return flat_dist <= active_zone_radius and dy >= -0.75 and dy <= 2.6
