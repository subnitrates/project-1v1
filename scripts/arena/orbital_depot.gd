extends Node3D
class_name OrbitalDepot

# Orbital Depot (v0.10.0 Mega-Map, ~110m x 90m):
# One massive 7-zone Industrial / Sci-Fi Spaceport built with curated Kenney CC0 3D kits,
# selectively sliced with physical glowing laser blast doors for 2 / 4 / 6 / 8 players.
#
# Zones:
#   1. Central Combat Plaza (landing pad, holo terminals, bounce pads, physics crates)
#   2. Elevated Catwalk Network (Factory Kit catwalks, destructible glass railings, ziplines)
#   3. Control Interiors & Corridors (West wing CQB rooms, computers, wall-run panels)
#   4. Long-Sightline Freight Lane (East wing shipping containers, tanks, automated cargo tram, utility carts)
#   5. Vertical Crane Tower (North 3-tier crane, launch fans, rotating crane bridge, drop-down chutes)
#   6. Slide-Only Vents & Flank Tunnels (low 1.35m crouch/slide under-plaza ducts)
#   7. Risky Skybridge Shortcut (high-altitude bridge with destructible glass floor panels)

const JumpPadScript := preload("res://scripts/arena/toys/jump_pad.gd")
const DestructiblePropScript := preload("res://scripts/arena/toys/destructible_prop.gd")
const MovingPlatformScript := preload("res://scripts/arena/toys/moving_platform.gd")
const PhysicsCrateScript := preload("res://scripts/arena/toys/physics_crate.gd")
const ZiplineScript := preload("res://scripts/arena/toys/zipline.gd")
const UtilityCartScript := preload("res://scripts/arena/toys/utility_cart.gd")

const OT_ZONE_RADIUS: float = 3.8
const KOTH_ZONE_RADIUS: float = 4.6

const COL_TEAM_A := Color(0.20, 0.66, 0.92)
const COL_TEAM_B := Color(0.92, 0.54, 0.14)
const COL_NEUTRAL_ZONE := Color(0.96, 0.62, 0.04)

const SLICE_IDS: Array[String] = [
	"auto",
	"full_depot",
	"foundry_catwalks",
	"plaza_tower",
	"plaza_duel",
	"tower_duel"
]

var current_map_id: String = "full_depot"
var active_slice_id: String = "full_depot"
var is_menu_camera_mode: bool = true

var world_root: Node3D
var barrier_root: Node3D
var toys_root: Node3D
var sun_light: DirectionalLight3D

var all_spawn_points: Array[Dictionary] = [] # { transform, tag, slices: Array[String] }
var spawn_points: Array[Dictionary] = [] # filtered for active slice
var all_hill_positions: Array[Dictionary] = [] # { pos, slices }
var hill_positions: Array[Vector3] = []

var active_zone_pos: Vector3 = Vector3(0.0, 0.72, 0.0)
var active_zone_radius: float = OT_ZONE_RADIUS
var overtime_zone_mesh: MeshInstance3D
var overtime_zone_material: StandardMaterial3D

# Toy registries for round reset & network sync
var destructibles_by_id: Dictionary = {}
var physics_crates_by_id: Dictionary = {}
var carts_by_id: Dictionary = {}

# Shared materials with strong visual contrast
var mat_deck: StandardMaterial3D
var mat_dark_steel: StandardMaterial3D
var mat_safety_yellow: StandardMaterial3D
var mat_concrete_wall: StandardMaterial3D
var mat_interior_floor: StandardMaterial3D
var mat_catwalk_deck: StandardMaterial3D
var mat_wallrun_panel: StandardMaterial3D
var mat_vent_trim: StandardMaterial3D
var mat_accent_blue: StandardMaterial3D
var mat_accent_orange: StandardMaterial3D
var mat_barrier_field: StandardMaterial3D

static func get_slice_label(slice_id: String) -> String:
	match slice_id:
		"auto": return "Auto (By Players)"
		"full_depot": return "Full Depot (8p)"
		"foundry_catwalks": return "Foundry & Catwalks (6p)"
		"plaza_tower": return "Plaza & Tower (4p)"
		"plaza_duel": return "Plaza Duel (2p)"
		"tower_duel": return "Tower Duel (2p)"
		_: return "Full Depot (8p)"

static func resolve_slice_id(requested_id: String, player_count: int) -> String:
	if requested_id != "auto" and requested_id in SLICE_IDS:
		return requested_id
	if player_count <= 2:
		return "plaza_duel"
	elif player_count <= 4:
		return "plaza_tower"
	elif player_count <= 6:
		return "foundry_catwalks"
	return "full_depot"

func _ready() -> void:
	_init_materials()
	_build_lighting()
	world_root = Node3D.new()
	add_child(world_root)
	barrier_root = Node3D.new()
	add_child(barrier_root)
	toys_root = Node3D.new()
	add_child(toys_root)
	_build_overtime_zone()
	_build_mega_map()
	apply_slice("full_depot")

func load_map(map_id: String, player_count: int = 8) -> void:
	current_map_id = map_id
	var resolved := resolve_slice_id(map_id, player_count)
	apply_slice(resolved)

func set_shadows_enabled(enabled: bool) -> void:
	if sun_light:
		sun_light.shadow_enabled = enabled

func set_menu_mode(is_menu: bool) -> void:
	is_menu_camera_mode = is_menu

func get_menu_camera_focus() -> Dictionary:
	match active_slice_id:
		"tower_duel":
			return {"center": Vector3(0.0, 5.5, -31.0), "radius": 26.0, "height": 17.0}
		"plaza_duel":
			return {"center": Vector3(0.0, 2.5, 0.0), "radius": 25.0, "height": 13.5}
		"plaza_tower":
			return {"center": Vector3(0.0, 3.5, -10.0), "radius": 36.0, "height": 18.0}
		_:
			return {"center": Vector3(0.0, 4.0, -4.0), "radius": 48.0, "height": 23.0}

# --- Materials & Lighting ---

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

func _make_grid_mat(base_col: Color, line_col: Color, roughness: float, metallic: float, uv_scale: float) -> StandardMaterial3D:
	var size := 256
	var img := Image.create(size, size, true, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(base_col.r * 999.0 + base_col.g * 511.0 + base_col.b * 213.0)
	for y in range(size):
		for x in range(size):
			var seam := (x < 3 or y < 3 or (x == 128 and y % 4 != 0) or (y == 128 and x % 4 != 0))
			var n := rng.randf_range(-0.018, 0.018)
			var c := line_col if seam else Color(
				clampf(base_col.r + n, 0.0, 1.0),
				clampf(base_col.g + n, 0.0, 1.0),
				clampf(base_col.b + n, 0.0, 1.0),
				1.0
			)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
	m.roughness = roughness
	m.metallic = metallic
	return m

func _init_materials() -> void:
	mat_deck = _make_grid_mat(Color(0.28, 0.31, 0.36), Color(0.18, 0.21, 0.26), 0.78, 0.08, 22.0)
	mat_dark_steel = _make_solid_mat(Color(0.12, 0.15, 0.20), 0.40, 0.65)
	mat_safety_yellow = _make_solid_mat(Color(0.92, 0.66, 0.10), 0.45, 0.20)
	mat_concrete_wall = _make_grid_mat(Color(0.42, 0.45, 0.50), Color(0.28, 0.31, 0.36), 0.72, 0.10, 8.0)
	mat_interior_floor = _make_grid_mat(Color(0.22, 0.26, 0.32), Color(0.14, 0.18, 0.24), 0.55, 0.25, 10.0)
	mat_catwalk_deck = _make_grid_mat(Color(0.20, 0.24, 0.30), Color(0.10, 0.12, 0.16), 0.42, 0.55, 6.0)
	mat_wallrun_panel = _make_solid_mat(Color(0.16, 0.78, 0.94), 0.32, 0.25, 0.55)
	mat_vent_trim = _make_solid_mat(Color(0.95, 0.58, 0.12), 0.42, 0.25, 0.35)
	mat_accent_blue = _make_solid_mat(COL_TEAM_A, 0.45, 0.15, 0.35)
	mat_accent_orange = _make_solid_mat(COL_TEAM_B, 0.45, 0.15, 0.35)

	mat_barrier_field = StandardMaterial3D.new()
	mat_barrier_field.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_barrier_field.albedo_color = Color(0.96, 0.26, 0.22, 0.26)
	mat_barrier_field.emission_enabled = true
	mat_barrier_field.emission = Color(0.98, 0.30, 0.22)
	mat_barrier_field.emission_energy_multiplier = 1.6
	mat_barrier_field.cull_mode = BaseMaterial3D.CULL_DISABLED

func _build_lighting() -> void:
	# Golden late-afternoon spaceport sun for dramatic silhouettes & warm/cool contrast
	sun_light = DirectionalLight3D.new()
	sun_light.rotation_degrees = Vector3(-40.0, 38.0, 0.0)
	sun_light.light_energy = 1.38
	sun_light.light_color = Color(1.0, 0.93, 0.84)
	sun_light.shadow_enabled = true
	sun_light.shadow_opacity = 0.56
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(sun_light)

	var sky_fill := DirectionalLight3D.new()
	sky_fill.rotation_degrees = Vector3(-28.0, -142.0, 0.0)
	sky_fill.light_energy = 0.46
	sky_fill.light_color = Color(0.62, 0.80, 1.0)
	sky_fill.shadow_enabled = false
	add_child(sky_fill)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.14, 0.26, 0.48)
	sky_mat.sky_horizon_color = Color(0.68, 0.66, 0.68)
	sky_mat.ground_bottom_color = Color(0.14, 0.16, 0.20)
	sky_mat.ground_horizon_color = Color(0.42, 0.46, 0.54)
	sky.sky_material = sky_mat
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_sky_contribution = 0.85
	e.ambient_light_energy = 0.90
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.fog_enabled = true
	e.fog_mode = Environment.FOG_MODE_DEPTH
	e.fog_light_color = Color(0.62, 0.65, 0.72)
	e.fog_depth_begin = 42.0
	e.fog_depth_end = 148.0
	e.fog_sky_affect = 0.55
	env.environment = e
	add_child(env)

# --- Geometry & Kenney Asset Helpers ---

func _add_box(pos: Vector3, size: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, with_collision: bool = true, parent: Node3D = null, is_wallrun: bool = false) -> Node3D:
	var root: Node3D = StaticBody3D.new() if with_collision else Node3D.new()
	root.position = pos
	root.rotation_degrees = rot_deg
	if is_wallrun:
		root.add_to_group("wallrun_surface")

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	root.add_child(mi)

	if with_collision:
		var col := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		col.shape = sh
		root.add_child(col)

	var target := parent if parent != null else world_root
	target.add_child(root)
	return root

func _add_glb(rel_path: String, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE, collision_box: Vector3 = Vector3.ZERO, collision_offset: Vector3 = Vector3.ZERO, parent: Node3D = null) -> Node3D:
	var full_path := "res://assets/kenney/" + rel_path
	var holder: Node3D = StaticBody3D.new() if collision_box.length_squared() > 0.001 else Node3D.new()
	holder.position = pos
	holder.rotation_degrees = rot_deg

	if ResourceLoader.exists(full_path):
		var sc: PackedScene = load(full_path)
		if sc:
			var inst := sc.instantiate()
			inst.scale = scl
			holder.add_child(inst)

	if collision_box.length_squared() > 0.001:
		var col := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = collision_box
		col.shape = sh
		col.position = collision_offset
		holder.add_child(col)

	var target := parent if parent != null else world_root
	target.add_child(holder)
	return holder

func _add_jump_pad(pos: Vector3, launch_vel: Vector3, col: Color = Color(0.18, 0.86, 0.96), radius: float = 1.45) -> void:
	var pad = JumpPadScript.new()
	pad.position = pos
	pad.launch_velocity = launch_vel
	pad.pad_color = col
	pad.pad_radius = radius
	toys_root.add_child(pad)

func _add_destructible(id: String, pos: Vector3, size: Vector3, is_glass: bool, hp: float = 55.0, rot_deg: Vector3 = Vector3.ZERO, model_path: String = "", model_scale: Vector3 = Vector3.ONE) -> void:
	var dp = DestructiblePropScript.new()
	dp.prop_id = id
	dp.position = pos
	dp.rotation_degrees = rot_deg
	dp.box_size = size
	dp.is_glass = is_glass
	dp.max_hp = hp
	dp.model_path = model_path
	dp.model_scale = model_scale
	toys_root.add_child(dp)
	destructibles_by_id[id] = dp

func _add_physics_crate(id: String, pos: Vector3, model_path: String = "res://assets/kenney/factory/box-large.glb", box_size: Vector3 = Vector3(1.15, 1.15, 1.15), model_scale: Vector3 = Vector3(1.35, 1.35, 1.35)) -> void:
	var cr = PhysicsCrateScript.new()
	cr.prop_id = id
	cr.position = pos
	cr.box_size = box_size
	cr.model_path = model_path
	cr.model_scale = model_scale
	toys_root.add_child(cr)
	physics_crates_by_id[id] = cr

func _add_zipline(a: Vector3, b: Vector3, speed: float = 20.0) -> void:
	var z = ZiplineScript.new()
	z.point_a = a
	z.point_b = b
	z.zip_speed = speed
	toys_root.add_child(z)

func _add_cart(id: String, pos: Vector3, yaw_deg: float) -> void:
	var c = UtilityCartScript.new()
	c.cart_id = id
	c.position = pos
	c.rotation_degrees.y = yaw_deg
	toys_root.add_child(c)
	carts_by_id[id] = c

# --- Build All 7 Zones of Orbital Depot ---

func _build_mega_map() -> void:
	# Base Spaceport Deck (114m x 94m) + Perimeter Bulkheads
	_add_box(Vector3(0, -0.5, 0), Vector3(114.0, 1.0, 94.0), mat_deck)
	_add_box(Vector3(0, 5.5, -47.5), Vector3(116.0, 11.0, 1.2), mat_concrete_wall)
	_add_box(Vector3(0, 5.5, 47.5), Vector3(116.0, 11.0, 1.2), mat_concrete_wall)
	_add_box(Vector3(-57.5, 5.5, 0), Vector3(1.2, 11.0, 95.0), mat_concrete_wall)
	_add_box(Vector3(57.5, 5.5, 0), Vector3(1.2, 11.0, 95.0), mat_concrete_wall)

	# Perimeter industrial silhouette backdrop towers (non-colliding horizon landmarks)
	_add_glb("industrial/chimney-large.glb", Vector3(-54, 0, -42), Vector3.ZERO, Vector3(4.5, 5.5, 4.5))
	_add_glb("industrial/water-tower.glb", Vector3(52, 0, -40), Vector3.ZERO, Vector3(4.2, 4.2, 4.2))
	_add_glb("industrial/solar-panel-landscape-group.glb", Vector3(-48, 0, 42), Vector3(0, 20, 0), Vector3(4.5, 4.5, 4.5))
	_add_glb("industrial/detail-tank-large.glb", Vector3(50, 0, 40), Vector3.ZERO, Vector3(4.2, 4.2, 4.2))

	_build_zone_1_central_plaza()
	_build_zone_2_catwalks()
	_build_zone_3_control_interiors()
	_build_zone_4_freight_lane()
	_build_zone_5_crane_tower()
	_build_zone_6_slide_vents()
	_build_zone_7_skybridge()
	_register_all_spawns_and_hills()

# ZONE 1: Central Combat Plaza (Focal point landing pad, holo terminals, bounce pads, crates)
func _build_zone_1_central_plaza() -> void:
	# Raised Landing Pad Deck (18m x 18m, y=0.6) with 4 broad entry ramps
	_add_box(Vector3(0, 0.3, 0), Vector3(18.0, 0.6, 18.0), mat_dark_steel)
	_add_box(Vector3(0, 0.62, 0), Vector3(14.5, 0.06, 14.5), mat_interior_floor, Vector3.ZERO, false)
	# Painted landing pad H-mark & team accent strips
	_add_box(Vector3(0, 0.66, 9.0), Vector3(10.0, 0.04, 0.35), mat_accent_blue, Vector3.ZERO, false)
	_add_box(Vector3(0, 0.66, -9.0), Vector3(10.0, 0.04, 0.35), mat_accent_orange, Vector3.ZERO, false)
	# 4 broad ramps onto pad
	_add_box(Vector3(0, 0.25, 10.6), Vector3(8.0, 0.2, 3.4), mat_catwalk_deck, Vector3(10.0, 0, 0))
	_add_box(Vector3(0, 0.25, -10.6), Vector3(8.0, 0.2, 3.4), mat_catwalk_deck, Vector3(-10.0, 0, 0))
	_add_box(Vector3(10.6, 0.25, 0), Vector3(3.4, 0.2, 8.0), mat_catwalk_deck, Vector3(0, 0, -10.0))
	_add_box(Vector3(-10.6, 0.25, 0), Vector3(3.4, 0.2, 8.0), mat_catwalk_deck, Vector3(0, 0, 10.0))

	# Center holo-display sculpture & low tactical barriers
	_add_glb("space_station/table-display-planet.glb", Vector3(0, 0.6, 0), Vector3.ZERO, Vector3(2.2, 2.2, 2.2), Vector3(2.4, 1.3, 2.4), Vector3(0, 0.65, 0))
	_add_glb("space_station/structure-barrier.glb", Vector3(5.8, 0.6, 5.8), Vector3(0, -45, 0), Vector3(2.6, 2.2, 2.6), Vector3(2.8, 1.3, 0.8), Vector3(0, 0.65, 0))
	_add_glb("space_station/structure-barrier.glb", Vector3(-5.8, 0.6, 5.8), Vector3(0, 45, 0), Vector3(2.6, 2.2, 2.6), Vector3(2.8, 1.3, 0.8), Vector3(0, 0.65, 0))
	_add_glb("space_station/structure-barrier.glb", Vector3(5.8, 0.6, -5.8), Vector3(0, 45, 0), Vector3(2.6, 2.2, 2.6), Vector3(2.8, 1.3, 0.8), Vector3(0, 0.65, 0))
	_add_glb("space_station/structure-barrier.glb", Vector3(-5.8, 0.6, -5.8), Vector3(0, -45, 0), Vector3(2.6, 2.2, 2.6), Vector3(2.8, 1.3, 0.8), Vector3(0, 0.65, 0))

	# 4 Angled Bounce Pads on Plaza corners launching onto the Elevated Catwalks
	_add_jump_pad(Vector3(12.5, 0.0, 12.5), Vector3(4.5, 13.5, 4.5), Color(0.18, 0.86, 0.96))
	_add_jump_pad(Vector3(-12.5, 0.0, 12.5), Vector3(-4.5, 13.5, 4.5), Color(0.18, 0.86, 0.96))
	_add_jump_pad(Vector3(12.5, 0.0, -12.5), Vector3(4.5, 13.5, -4.5), Color(0.96, 0.62, 0.12))
	_add_jump_pad(Vector3(-12.5, 0.0, -12.5), Vector3(-4.5, 13.5, -4.5), Color(0.96, 0.62, 0.12))

	# Destructible cover crates + stackable pushable PhysicsCrates in Plaza
	_add_destructible("plaza_crate_1", Vector3(0, 1.3, 6.2), Vector3(2.2, 1.4, 1.2), false, 60.0, Vector3.ZERO, "res://assets/kenney/blasters/crate-wide.glb", Vector3(2.4, 2.0, 2.0))
	_add_destructible("plaza_crate_2", Vector3(0, 1.3, -6.2), Vector3(2.2, 1.4, 1.2), false, 60.0, Vector3.ZERO, "res://assets/kenney/blasters/crate-wide.glb", Vector3(2.4, 2.0, 2.0))
	_add_physics_crate("phys_plaza_1", Vector3(4.0, 1.2, 2.0))
	_add_physics_crate("phys_plaza_2", Vector3(-4.0, 1.2, -2.0))
	_add_physics_crate("phys_plaza_3", Vector3(3.2, 2.4, 2.0), "res://assets/kenney/factory/box-small.glb", Vector3(0.9, 0.9, 0.9), Vector3(1.4, 1.4, 1.4))

# ZONE 2: Elevated Catwalk Network (Factory Kit catwalks ringing Plaza + Ziplines + Glass Railings)
func _build_zone_2_catwalks() -> void:
	var cw_y := 4.4
	# West & East catwalk runs overlooking Plaza
	_add_box(Vector3(-18.5, cw_y, 0), Vector3(4.2, 0.36, 36.0), mat_catwalk_deck)
	_add_box(Vector3(18.5, cw_y, 0), Vector3(4.2, 0.36, 36.0), mat_catwalk_deck)
	# North & South catwalk balconies
	_add_box(Vector3(0, cw_y, -18.0), Vector3(34.0, 0.36, 4.0), mat_catwalk_deck)
	_add_box(Vector3(0, cw_y, 18.0), Vector3(34.0, 0.36, 4.0), mat_catwalk_deck)

	# Structural yellow Factory Kit pillars under catwalk corners
	for cx in [-18.5, 18.5]:
		for cz in [-16.0, 0.0, 16.0]:
			_add_glb("factory/structure-yellow-high.glb", Vector3(cx, 0.0, cz), Vector3.ZERO, Vector3(2.2, 4.4, 2.2), Vector3(1.2, 4.4, 1.2), Vector3(0, 2.2, 0))
	# Catwalk decorative railings & hanging screens
	_add_glb("factory/screen-hanging-wide.glb", Vector3(0, 7.2, -16.0), Vector3.ZERO, Vector3(3.2, 3.2, 3.2))
	_add_glb("factory/screen-hanging-wide.glb", Vector3(0, 7.2, 16.0), Vector3(0, 180, 0), Vector3(3.2, 3.2, 3.2))

	# Smooth ramps up to West & East catwalks from Plaza flanks
	_add_box(Vector3(-15.5, 2.15, 10.5), Vector3(2.6, 0.28, 12.2), mat_catwalk_deck, Vector3(21.0, 0, 0))
	_add_box(Vector3(15.5, 2.15, -10.5), Vector3(2.6, 0.28, 12.2), mat_catwalk_deck, Vector3(-21.0, 0, 0))

	# Destructible glass overlooking shields along catwalks
	_add_destructible("cw_glass_w1", Vector3(-16.5, cw_y + 1.2, -4.5), Vector3(0.18, 2.0, 5.4), true, 40.0)
	_add_destructible("cw_glass_w2", Vector3(-16.5, cw_y + 1.2, 4.5), Vector3(0.18, 2.0, 5.4), true, 40.0)
	_add_destructible("cw_glass_e1", Vector3(16.5, cw_y + 1.2, -4.5), Vector3(0.18, 2.0, 5.4), true, 40.0)
	_add_destructible("cw_glass_e2", Vector3(16.5, cw_y + 1.2, 4.5), Vector3(0.18, 2.0, 5.4), true, 40.0)

	# Cross-plaza Ziplines connecting elevated catwalk corners!
	_add_zipline(Vector3(-16.5, cw_y + 2.4, -15.5), Vector3(16.5, cw_y + 2.4, 15.5), 21.0)
	_add_zipline(Vector3(16.5, cw_y + 2.4, -15.5), Vector3(-16.5, cw_y + 2.4, 15.5), 21.0)

# ZONE 3: Control Interiors & Corridors (West Wing, CQB rooms, computers, wall-run panels)
func _build_zone_3_control_interiors() -> void:
	# Interior raised floor slab & partial roof for cozy CQB lighting contrast
	_add_box(Vector3(-37.0, 0.12, 0), Vector3(28.0, 0.24, 38.0), mat_interior_floor)
	_add_box(Vector3(-37.0, 6.4, 0), Vector3(28.0, 0.5, 34.0), mat_dark_steel)
	# Partition walls creating 3 interconnected CQB rooms + flanking corridor
	_add_box(Vector3(-32.0, 3.2, -8.5), Vector3(1.0, 6.2, 13.0), mat_concrete_wall)
	_add_box(Vector3(-32.0, 3.2, 8.5), Vector3(1.0, 6.2, 13.0), mat_concrete_wall)
	_add_box(Vector3(-42.0, 3.2, 0.0), Vector3(14.0, 6.2, 1.0), mat_concrete_wall)

	# Kenney Space Station Kit control consoles, displays & containers
	_add_glb("space_station/computer-wide.glb", Vector3(-37.0, 0.24, -12.0), Vector3(0, 90, 0), Vector3(2.8, 2.4, 2.8), Vector3(3.4, 1.4, 1.4), Vector3(0, 0.7, 0))
	_add_glb("space_station/computer-system.glb", Vector3(-37.0, 0.24, 12.0), Vector3(0, -90, 0), Vector3(2.8, 2.4, 2.8), Vector3(3.4, 1.4, 1.4), Vector3(0, 0.7, 0))
	_add_glb("space_station/container-tall.glb", Vector3(-47.0, 0.24, -9.0), Vector3.ZERO, Vector3(2.6, 2.6, 2.6), Vector3(2.6, 2.8, 2.6), Vector3(0, 1.4, 0))
	_add_glb("space_station/container-wide.glb", Vector3(-47.0, 0.24, 9.0), Vector3(0, 25, 0), Vector3(2.6, 2.4, 2.6), Vector3(3.2, 1.8, 2.2), Vector3(0, 0.9, 0))
	_add_glb("space_station/display-wall-wide.glb", Vector3(-31.3, 1.6, 0.0), Vector3(0, 90, 0), Vector3(2.8, 2.8, 2.8))

	# Destructible glass interior windows
	_add_destructible("int_glass_1", Vector3(-23.0, 2.1, -6.0), Vector3(0.2, 2.6, 4.8), true, 45.0)
	_add_destructible("int_glass_2", Vector3(-23.0, 2.1, 6.0), Vector3(0.2, 2.6, 4.8), true, 45.0)

	# Marked glowing cyan Wall-Run panels along West corridor!
	_add_box(Vector3(-23.2, 2.8, -14.5), Vector3(0.25, 3.2, 8.5), mat_wallrun_panel, Vector3.ZERO, true, world_root, true)
	_add_box(Vector3(-23.2, 2.8, 14.5), Vector3(0.25, 3.2, 8.5), mat_wallrun_panel, Vector3.ZERO, true, world_root, true)

	_add_physics_crate("phys_int_1", Vector3(-38.0, 1.1, -3.5))
	_add_physics_crate("phys_int_2", Vector3(-38.0, 1.1, 3.5))

# ZONE 4: Long-Sightline Freight Lane (East Wing shipping containers, tanks, automated cargo tram, utility carts)
func _build_zone_4_freight_lane() -> void:
	# Painted freight highway lane stripe
	_add_box(Vector3(38.0, 0.02, 0.0), Vector3(10.0, 0.04, 72.0), mat_dark_steel, Vector3.ZERO, false)
	_add_box(Vector3(38.0, 0.04, 0.0), Vector3(0.35, 0.02, 68.0), mat_safety_yellow, Vector3.ZERO, false)

	# Kenney City Kit Industrial shipping containers (angled for sightline breaks & sniper perches!)
	_add_glb("industrial/shipping-container-a.glb", Vector3(29.0, 0.0, -18.0), Vector3(0, 12, 0), Vector3(3.4, 3.2, 3.4), Vector3(3.6, 3.2, 8.0), Vector3(0, 1.6, 0))
	_add_glb("industrial/shipping-container-b.glb", Vector3(29.0, 0.0, 16.0), Vector3(0, -14, 0), Vector3(3.4, 3.2, 3.4), Vector3(3.6, 3.2, 8.0), Vector3(0, 1.6, 0))
	_add_glb("industrial/shipping-container-c.glb", Vector3(47.0, 0.0, -6.0), Vector3(0, 0, 0), Vector3(3.4, 3.2, 3.4), Vector3(3.6, 3.2, 8.0), Vector3(0, 1.6, 0))
	_add_glb("industrial/shipping-container-a.glb", Vector3(47.0, 0.0, 14.0), Vector3(0, 8, 0), Vector3(3.4, 3.2, 3.4), Vector3(3.6, 3.2, 8.0), Vector3(0, 1.6, 0))
	_add_glb("industrial/detail-tank-large.glb", Vector3(47.5, 0.0, -24.0), Vector3.ZERO, Vector3(3.5, 3.5, 3.5), Vector3(4.5, 5.5, 4.5), Vector3(0, 2.75, 0))

	# Sniper perch ramp onto North shipping container
	_add_box(Vector3(29.0, 1.6, -10.5), Vector3(2.8, 0.25, 7.6), mat_catwalk_deck, Vector3(24.0, 0, 0))

	# Looping Automated Cargo Tram cruising the Freight Lane!
	var tram = MovingPlatformScript.new()
	tram.motion_mode = "ping_pong"
	tram.speed = 6.5
	tram.deck_size = Vector3(3.2, 0.85, 6.2)
	tram.model_path = "res://assets/kenney/vehicles/truck-flat.glb"
	tram.model_scale = Vector3(1.85, 1.85, 1.85)
	tram.waypoints = PackedVector3Array([
		Vector3(38.0, 0.45, -34.0),
		Vector3(38.0, 0.45, 34.0)
	])
	toys_root.add_child(tram)

	# 2 Drivable Spaceport Utility Carts!
	_add_cart("cart_east", Vector3(33.5, 0.1, 2.0), 0.0)
	_add_cart("cart_south", Vector3(8.0, 0.1, 29.0), 90.0)

	# Stackable physics crates along Freight Lane for cart-ramming chaos!
	_add_physics_crate("phys_freight_1", Vector3(35.0, 1.1, -6.0))
	_add_physics_crate("phys_freight_2", Vector3(36.3, 1.1, -6.0))
	_add_physics_crate("phys_freight_3", Vector3(35.6, 2.3, -6.0))
	_add_physics_crate("phys_freight_4", Vector3(34.5, 1.1, 10.0))

# ZONE 5: Vertical Crane Tower (North 3-tier tower, launch fans, rotating crane bridge, drop-down chutes)
func _build_zone_5_crane_tower() -> void:
	# Lower Tower Court (Z: -44..-20)
	_add_box(Vector3(0, 0.06, -32.0), Vector3(38.0, 0.12, 24.0), mat_interior_floor, Vector3.ZERO, false)

	# Tier 2 Side Decks (Y = 5.2m)
	_add_box(Vector3(-13.5, 5.2, -32.0), Vector3(9.0, 0.4, 18.0), mat_catwalk_deck)
	_add_box(Vector3(13.5, 5.2, -32.0), Vector3(9.0, 0.4, 18.0), mat_catwalk_deck)
	# Tier 3 High Crane Overlook (Y = 10.4m, North edge)
	_add_box(Vector3(0.0, 10.4, -40.5), Vector3(24.0, 0.45, 7.0), mat_dark_steel)
	_add_box(Vector3(0.0, 10.68, -37.2), Vector3(24.0, 0.12, 0.35), mat_safety_yellow, Vector3.ZERO, false)

	# Iconic Kenney Factory Kit Cranes & Tall Yellow Towers
	_add_glb("factory/crane.glb", Vector3(-11.0, 10.6, -42.0), Vector3(0, 35, 0), Vector3(4.5, 4.5, 4.5))
	_add_glb("factory/crane.glb", Vector3(11.0, 10.6, -42.0), Vector3(0, -35, 0), Vector3(4.5, 4.5, 4.5))
	_add_glb("factory/structure-yellow-tall.glb", Vector3(-16.5, 0.0, -40.5), Vector3.ZERO, Vector3(2.8, 5.2, 2.8), Vector3(1.8, 10.4, 1.8), Vector3(0, 5.2, 0))
	_add_glb("factory/structure-yellow-tall.glb", Vector3(16.5, 0.0, -40.5), Vector3.ZERO, Vector3(2.8, 5.2, 2.8), Vector3(1.8, 10.4, 1.8), Vector3(0, 5.2, 0))

	# Rotating Crane Bridge spinning slowly across the Tower chasm at Y = 5.4m!
	var rot_bridge = MovingPlatformScript.new()
	rot_bridge.motion_mode = "rotate_y"
	rot_bridge.speed = 0.28
	rot_bridge.position = Vector3(0.0, 5.4, -31.0)
	rot_bridge.deck_size = Vector3(17.5, 0.45, 3.2)
	rot_bridge.deck_color = Color(0.92, 0.66, 0.10)
	toys_root.add_child(rot_bridge)

	# Vertical Launch Fans shooting from Ground -> Tier 2 and Tier 2 -> Tier 3!
	_add_jump_pad(Vector3(-13.5, 0.0, -24.5), Vector3(0.0, 15.2, -3.5), Color(0.96, 0.68, 0.14), 1.6)
	_add_jump_pad(Vector3(13.5, 0.0, -24.5), Vector3(0.0, 15.2, -3.5), Color(0.96, 0.68, 0.14), 1.6)
	_add_jump_pad(Vector3(-13.5, 5.4, -37.5), Vector3(3.5, 14.5, -1.5), Color(0.18, 0.86, 0.96), 1.45)
	_add_jump_pad(Vector3(13.5, 5.4, -37.5), Vector3(-3.5, 14.5, -1.5), Color(0.18, 0.86, 0.96), 1.45)

	# Zipline from Tier 3 Crane Overlook straight down to Central Plaza Skybridge!
	_add_zipline(Vector3(0.0, 12.6, -37.0), Vector3(0.0, 10.8, -17.5), 22.0)

	# Breakable cover on Tier 3
	_add_destructible("tower_crate_1", Vector3(-4.5, 11.4, -38.5), Vector3(2.2, 1.4, 1.0), false, 55.0, Vector3.ZERO, "res://assets/kenney/blasters/crate-medium.glb", Vector3(2.2, 2.0, 1.8))
	_add_destructible("tower_crate_2", Vector3(4.5, 11.4, -38.5), Vector3(2.2, 1.4, 1.0), false, 55.0, Vector3.ZERO, "res://assets/kenney/blasters/crate-medium.glb", Vector3(2.2, 2.0, 1.8))

# ZONE 6: Slide-Only Vents & Flank Tunnels (low 1.35m clearance ducts for crouch/slide ambushes)
func _build_zone_6_slide_vents() -> void:
	# Two low-clearance maintenance slide ducts running along South Plaza flank (Z = +21.5)
	# Ceiling at Y = 1.35m forces players to crouch or slide through!
	for sx in [-10.0, 10.0]:
		# Left/right vent walls
		_add_box(Vector3(sx, 0.72, 24.5), Vector3(11.0, 1.45, 0.45), mat_dark_steel)
		_add_box(Vector3(sx, 0.72, 27.5), Vector3(11.0, 1.45, 0.45), mat_dark_steel)
		# Low roof (clearance 1.35m) with glowing orange warning trim
		_add_box(Vector3(sx, 1.55, 26.0), Vector3(11.2, 0.40, 3.4), mat_dark_steel)
		_add_box(Vector3(sx - 5.5, 1.42, 26.0), Vector3(0.18, 0.14, 2.8), mat_vent_trim, Vector3.ZERO, false)
		_add_box(Vector3(sx + 5.5, 1.42, 26.0), Vector3(0.18, 0.14, 2.8), mat_vent_trim, Vector3.ZERO, false)

	# South Courtyard framing + Kenney industrial machinery
	_add_glb("factory/machine-fortified.glb", Vector3(0.0, 0.0, 35.0), Vector3.ZERO, Vector3(3.4, 3.0, 3.4), Vector3(4.5, 3.0, 4.5), Vector3(0, 1.5, 0))
	_add_glb("factory/warning-orange.glb", Vector3(-16.0, 0.0, 26.0), Vector3.ZERO, Vector3(2.4, 2.4, 2.4))
	_add_glb("factory/warning-orange.glb", Vector3(16.0, 0.0, 26.0), Vector3.ZERO, Vector3(2.4, 2.4, 2.4))

# ZONE 7: Risky Skybridge Shortcut (Y = 8.8m spanning across the entire Central Plaza with destructible glass floor!)
func _build_zone_7_skybridge() -> void:
	var sb_y := 8.8
	# North & South steel approach spans
	_add_box(Vector3(0.0, sb_y, -13.5), Vector3(3.8, 0.36, 11.0), mat_dark_steel)
	_add_box(Vector3(0.0, sb_y, 13.5), Vector3(3.8, 0.36, 11.0), mat_dark_steel)
	# Center section: 3 Destructible Glass Floor Panels! Shoot them out to drop enemies into the Plaza!
	_add_destructible("skybridge_glass_1", Vector3(0.0, sb_y, -5.0), Vector3(3.6, 0.24, 5.2), true, 45.0)
	_add_destructible("skybridge_glass_2", Vector3(0.0, sb_y, 0.0), Vector3(3.6, 0.24, 4.6), true, 45.0)
	_add_destructible("skybridge_glass_3", Vector3(0.0, sb_y, 5.0), Vector3(3.6, 0.24, 5.2), true, 45.0)

	# Jump pads from Catwalks up to Skybridge
	_add_jump_pad(Vector3(0.0, 4.6, 18.0), Vector3(0.0, 13.0, -2.5), Color(0.18, 0.86, 0.96), 1.35)
	_add_jump_pad(Vector3(0.0, 4.6, -18.0), Vector3(0.0, 13.0, 2.5), Color(0.96, 0.62, 0.12), 1.35)

	# Wall-run panels flanking the Skybridge pillars
	_add_box(Vector3(-4.2, sb_y + 1.5, 0.0), Vector3(0.24, 2.8, 9.0), mat_wallrun_panel, Vector3.ZERO, true, world_root, true)
	_add_box(Vector3(4.2, sb_y + 1.5, 0.0), Vector3(0.24, 2.8, 9.0), mat_wallrun_panel, Vector3.ZERO, true, world_root, true)

# --- Map Slicing (Physical Laser Blast Doors & Forcefields) ---

func apply_slice(slice_id: String) -> void:
	active_slice_id = slice_id if slice_id in SLICE_IDS and slice_id != "auto" else "full_depot"
	for c in barrier_root.get_children():
		c.queue_free()

	match active_slice_id:
		"full_depot":
			pass # All 7 zones open!
		"foundry_catwalks":
			# Seal East Freight Lane (X = +22.5)
			_add_slice_barrier(Vector3(22.5, 6.0, 0.0), Vector3(0.8, 12.0, 92.0), Vector3(0, 90, 0))
		"plaza_tower":
			# Seal West Interiors, East Freight Lane, and South Tunnels
			_add_slice_barrier(Vector3(-22.5, 6.0, 0.0), Vector3(0.8, 12.0, 92.0), Vector3(0, 90, 0))
			_add_slice_barrier(Vector3(22.5, 6.0, 0.0), Vector3(0.8, 12.0, 92.0), Vector3(0, 90, 0))
			_add_slice_barrier(Vector3(0.0, 6.0, 22.0), Vector3(46.0, 12.0, 0.8), Vector3.ZERO)
		"plaza_duel":
			# Tight 2p Central Plaza + inner Catwalks
			_add_slice_barrier(Vector3(-21.5, 6.0, 0.0), Vector3(0.8, 12.0, 44.0), Vector3(0, 90, 0))
			_add_slice_barrier(Vector3(21.5, 6.0, 0.0), Vector3(0.8, 12.0, 44.0), Vector3(0, 90, 0))
			_add_slice_barrier(Vector3(0.0, 6.0, -21.0), Vector3(44.0, 12.0, 0.8), Vector3.ZERO)
			_add_slice_barrier(Vector3(0.0, 6.0, 21.0), Vector3(44.0, 12.0, 0.8), Vector3.ZERO)
		"tower_duel":
			# Vertical 2p Crane Tower duel
			_add_slice_barrier(Vector3(-22.0, 7.0, -32.0), Vector3(0.8, 14.0, 32.0), Vector3(0, 90, 0))
			_add_slice_barrier(Vector3(22.0, 7.0, -32.0), Vector3(0.8, 14.0, 32.0), Vector3(0, 90, 0))
			_add_slice_barrier(Vector3(0.0, 7.0, -17.5), Vector3(45.0, 14.0, 0.8), Vector3.ZERO)

	# Filter spawns & hills for this slice
	spawn_points.clear()
	for sp in all_spawn_points:
		var slices: Array = sp["slices"]
		if active_slice_id in slices:
			spawn_points.append(sp)

	hill_positions.clear()
	for hp in all_hill_positions:
		var slices: Array = hp["slices"]
		if active_slice_id in slices:
			hill_positions.append(hp["pos"])

	set_overtime_active(false)

func _add_slice_barrier(pos: Vector3, size: Vector3, gate_rot: Vector3) -> void:
	# Translucent glowing energy forcefield with solid collision (players see the mega-map beyond!)
	_add_box(pos, size, mat_barrier_field, Vector3.ZERO, true, barrier_root)
	# Kenney Modular Space Kit laser gate frames along the ground
	var span := maxf(size.x, size.z)
	var step := 12.0
	var count := maxi(1, int(span / step))
	for i in range(count):
		var offset := -span * 0.5 + (float(i) + 0.5) * (span / float(count))
		var gpos := pos
		gpos.y = 0.0
		if size.x >= size.z:
			gpos.x += offset
		else:
			gpos.z += offset
		_add_glb("modular_space/gate-lasers.glb", gpos, gate_rot, Vector3(3.2, 3.2, 3.2), Vector3.ZERO, Vector3.ZERO, barrier_root)

# --- Spawns & Hills ---

func _reg_spawn(pos: Vector3, yaw: float, tag: String, slices: Array[String]) -> void:
	all_spawn_points.append({
		"transform": Transform3D(Basis(Vector3.UP, yaw), pos),
		"tag": tag,
		"slices": slices
	})

func _reg_hill(pos: Vector3, slices: Array[String]) -> void:
	all_hill_positions.append({"pos": pos, "slices": slices})

func _register_all_spawns_and_hills() -> void:
	all_spawn_points.clear()
	all_hill_positions.clear()

	var plaza_slices: Array[String] = ["full_depot", "foundry_catwalks", "plaza_tower", "plaza_duel"]
	var tower_slices: Array[String] = ["full_depot", "foundry_catwalks", "plaza_tower", "tower_duel"]
	var west_slices: Array[String] = ["full_depot", "foundry_catwalks"]
	var east_slices: Array[String] = ["full_depot"]

	# Central Plaza & Catwalk spawns
	_reg_spawn(Vector3(0.0, 1.1, 14.5), 0.0, "team_a", plaza_slices)
	_reg_spawn(Vector3(-12.5, 1.1, 15.5), -0.35, "team_a", plaza_slices)
	_reg_spawn(Vector3(12.5, 1.1, 15.5), 0.35, "team_a", plaza_slices)
	_reg_spawn(Vector3(-18.5, 5.5, 12.0), -0.6, "team_a", plaza_slices)

	_reg_spawn(Vector3(0.0, 1.1, -14.5), PI, "team_b", plaza_slices)
	_reg_spawn(Vector3(12.5, 1.1, -15.5), PI - 0.35, "team_b", plaza_slices)
	_reg_spawn(Vector3(-12.5, 1.1, -15.5), PI + 0.35, "team_b", plaza_slices)
	_reg_spawn(Vector3(18.5, 5.5, -12.0), PI - 0.6, "team_b", plaza_slices)

	_reg_spawn(Vector3(-18.5, 5.5, 0.0), -PI * 0.5, "ffa", plaza_slices)
	_reg_spawn(Vector3(18.5, 5.5, 0.0), PI * 0.5, "ffa", plaza_slices)

	# Crane Tower spawns
	_reg_spawn(Vector3(-14.0, 1.1, -21.0), -0.3, "team_a", tower_slices)
	_reg_spawn(Vector3(-13.5, 6.2, -32.0), -PI * 0.5, "team_a", tower_slices)
	_reg_spawn(Vector3(14.0, 1.1, -21.0), 0.3, "team_b", tower_slices)
	_reg_spawn(Vector3(13.5, 6.2, -32.0), PI * 0.5, "team_b", tower_slices)
	_reg_spawn(Vector3(0.0, 11.4, -40.5), PI, "ffa", tower_slices)
	_reg_spawn(Vector3(0.0, 1.1, -34.0), 0.0, "ffa", tower_slices)

	# West Control Interiors spawns
	_reg_spawn(Vector3(-37.0, 1.3, 14.0), -0.4, "team_a", west_slices)
	_reg_spawn(Vector3(-48.0, 1.3, 0.0), -PI * 0.5, "ffa", west_slices)
	_reg_spawn(Vector3(-37.0, 1.3, -14.0), PI + 0.4, "team_b", west_slices)

	# East Freight Lane spawns
	_reg_spawn(Vector3(38.0, 1.1, 28.0), 0.0, "team_a", east_slices)
	_reg_spawn(Vector3(47.0, 1.1, 4.0), PI * 0.5, "ffa", east_slices)
	_reg_spawn(Vector3(38.0, 1.1, -28.0), PI, "team_b", east_slices)

	# Rotating Hill / OT Zone positions per slice
	_reg_hill(Vector3(0.0, 0.72, 0.0), plaza_slices)
	_reg_hill(Vector3(0.0, 9.0, 0.0), ["full_depot", "foundry_catwalks", "plaza_tower"])
	_reg_hill(Vector3(0.0, 0.15, -31.0), tower_slices)
	_reg_hill(Vector3(0.0, 10.65, -40.5), ["tower_duel"])
	_reg_hill(Vector3(-37.0, 0.30, 0.0), west_slices)
	_reg_hill(Vector3(38.0, 0.12, 0.0), east_slices)

# --- Dynamic Spawn Scoring ---

func get_spawn_transform(slot: int) -> Transform3D:
	if spawn_points.is_empty():
		return Transform3D(Basis.IDENTITY, Vector3(0, 1.2, 0))
	return spawn_points[slot % spawn_points.size()]["transform"]

func get_best_spawn(team_tag: String, enemy_positions: Array = [], world_space: PhysicsDirectSpaceState3D = null) -> Transform3D:
	var candidates: Array[Dictionary] = []
	for sp in spawn_points:
		if team_tag == "ffa" or sp["tag"] == team_tag:
			candidates.append(sp)
	if candidates.is_empty():
		candidates = spawn_points
	if candidates.is_empty():
		return Transform3D(Basis.IDENTITY, Vector3(0, 1.2, 0))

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
			if world_space != null and not visible_to_enemy and d < 42.0:
				var q := PhysicsRayQueryParameters3D.create(e_pos + Vector3(0, 1.5, 0), pos + Vector3(0, 1.4, 0))
				var hit := world_space.intersect_ray(q)
				if hit.is_empty():
					visible_to_enemy = true

		var score := min_dist + (0.0 if visible_to_enemy else 16.0) + randf_range(-1.5, 1.5)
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
	overtime_zone_mesh.position = active_zone_pos

	overtime_zone_material = StandardMaterial3D.new()
	overtime_zone_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	overtime_zone_material.albedo_color = Color(COL_NEUTRAL_ZONE.r, COL_NEUTRAL_ZONE.g, COL_NEUTRAL_ZONE.b, 0.42)
	overtime_zone_material.emission_enabled = true
	overtime_zone_material.emission = COL_NEUTRAL_ZONE
	overtime_zone_material.emission_energy_multiplier = 1.2
	overtime_zone_mesh.material_override = overtime_zone_material
	overtime_zone_mesh.visible = false
	add_child(overtime_zone_mesh)

func set_overtime_active(active: bool) -> void:
	active_zone_pos = hill_positions[0] if not hill_positions.is_empty() else Vector3(0.0, 0.72, 0.0)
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
		active_zone_pos = Vector3(0.0, 0.72, 0.0)
	active_zone_radius = KOTH_ZONE_RADIUS
	if overtime_zone_mesh:
		var cyl := overtime_zone_mesh.mesh as CylinderMesh
		if cyl:
			cyl.top_radius = KOTH_ZONE_RADIUS
			cyl.bottom_radius = KOTH_ZONE_RADIUS
		overtime_zone_mesh.position = active_zone_pos
		overtime_zone_mesh.visible = active
		var col := COL_NEUTRAL_ZONE
		if owner_team == 0: col = COL_TEAM_A
		elif owner_team == 1: col = COL_TEAM_B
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
	return flat_dist <= active_zone_radius and dy >= -0.9 and dy <= 2.8

# --- Toy Reset & Network Sync Hooks ---

func reset_all_toys() -> void:
	for dp in destructibles_by_id.values():
		if is_instance_valid(dp):
			dp.reset_prop()
	for cr in physics_crates_by_id.values():
		if is_instance_valid(cr):
			cr.reset_prop()
	for ct in carts_by_id.values():
		if is_instance_valid(ct):
			ct.reset_cart()

func apply_remote_toy_break(prop_id: String) -> void:
	var dp = destructibles_by_id.get(prop_id, null)
	if dp and is_instance_valid(dp):
		dp.force_break_from_network()

func apply_remote_prop_state(prop_id: String, pos: Vector3, rot: Vector3) -> void:
	var cr = physics_crates_by_id.get(prop_id, null)
	if cr and is_instance_valid(cr):
		cr.apply_remote_prop_state(pos, rot)

func apply_remote_cart_state(cart_id: String, pos: Vector3, yaw: float, driver_id: int) -> void:
	var ct = carts_by_id.get(cart_id, null)
	if ct and is_instance_valid(ct):
		ct.apply_remote_cart_state(pos, yaw, driver_id)
