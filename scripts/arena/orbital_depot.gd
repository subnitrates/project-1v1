extends Node3D
class_name OrbitalDepot

# Scene-authored controller for Orbital Depot (scenes/orbital_depot.tscn).
# All 7 zones, Kenney .glb models, physics toys, slice barriers, spawns, and hills live directly
# inside scenes/orbital_depot.tscn so you can freely move, scale, add, or delete anything in
# the Godot 4.8 Editor. This script discovers those scene nodes at runtime and manages:
#   - Active slice barrier toggling (laser blast doors & forcefields)
#   - Dynamic spawn scoring from SpawnMarker nodes
#   - KOTH / Overtime zone rotation from HillMarker nodes
#   - Toy reset between rounds & online toy sync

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
var active_spawn_set: int = 0
var is_menu_camera_mode: bool = true

var sun_light: DirectionalLight3D
var barrier_groups: Dictionary = {} # slice_id -> Node3D

var all_spawn_points: Array[Dictionary] = [] # { transform, tag, slices }
var spawn_points: Array[Dictionary] = [] # filtered for active slice
var all_hill_positions: Array[Dictionary] = [] # { pos, slices }
var hill_positions: Array[Vector3] = []

var active_zone_pos: Vector3 = Vector3(0.0, 0.72, 0.0)
var active_zone_radius: float = OT_ZONE_RADIUS
var overtime_zone_mesh: MeshInstance3D
var overtime_zone_material: StandardMaterial3D

var destructibles_by_id: Dictionary = {}
var physics_crates_by_id: Dictionary = {}
var carts_by_id: Dictionary = {}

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
	_discover_scene_nodes()
	_build_overtime_zone()
	apply_slice("full_depot")

func _discover_scene_nodes() -> void:
	sun_light = get_node_or_null("Environment/SunLight") as DirectionalLight3D

	# Discover slice barrier groups
	barrier_groups.clear()
	var barriers_node := get_node_or_null("SliceBarriers")
	if barriers_node:
		var map_names := {
			"Barrier_FoundryCatwalks": "foundry_catwalks",
			"Barrier_PlazaTower": "plaza_tower",
			"Barrier_PlazaDuel": "plaza_duel",
			"Barrier_TowerDuel": "tower_duel"
		}
		for n_name in map_names.keys():
			var grp := barriers_node.get_node_or_null(n_name)
			if grp:
				barrier_groups[map_names[n_name]] = grp

	# Discover editable SpawnMarker nodes
	all_spawn_points.clear()
	var spawns_node := get_node_or_null("Spawns")
	if spawns_node:
		for child in spawns_node.get_children():
			if child is Marker3D:
				var tag := str(child.get("team_tag")) if child.get("team_tag") != null else "ffa"
				var sl = child.get("slices")
				var sl_arr: Array[String] = []
				if sl is PackedStringArray or sl is Array:
					for s in sl:
						sl_arr.append(str(s))
				if sl_arr.is_empty():
					sl_arr.assign(["full_depot"])
				var s_set: int = int(child.get("spawn_set")) if child.get("spawn_set") != null else 0
				all_spawn_points.append({
					"transform": child.global_transform,
					"tag": tag,
					"spawn_set": s_set,
					"slices": sl_arr
				})

	# Discover editable HillMarker nodes
	all_hill_positions.clear()
	var hills_node := get_node_or_null("Hills")
	if hills_node:
		for child in hills_node.get_children():
			if child is Marker3D:
				var sl = child.get("slices")
				var sl_arr: Array[String] = []
				if sl is PackedStringArray or sl is Array:
					for s in sl:
						sl_arr.append(str(s))
				if sl_arr.is_empty():
					sl_arr.assign(["full_depot"])
				all_hill_positions.append({
					"pos": child.global_position,
					"slices": sl_arr
				})

	# Discover all interactive toys recursively under Toys/
	destructibles_by_id.clear()
	physics_crates_by_id.clear()
	carts_by_id.clear()
	var toys_node := get_node_or_null("Toys")
	if toys_node:
		_scan_toys_recursive(toys_node)

func _scan_toys_recursive(node: Node) -> void:
	for child in node.get_children():
		if child.has_method("apply_prop_damage") and child.get("prop_id") != null:
			var pid := str(child.get("prop_id"))
			if not pid.is_empty():
				destructibles_by_id[pid] = child
		elif child.has_method("apply_shot_impulse") and child.get("prop_id") != null:
			var pid := str(child.get("prop_id"))
			if not pid.is_empty():
				physics_crates_by_id[pid] = child
		elif child.has_method("enter_cart") and child.get("cart_id") != null:
			var cid := str(child.get("cart_id"))
			if not cid.is_empty():
				carts_by_id[cid] = child
		if child.get_child_count() > 0:
			_scan_toys_recursive(child)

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

func set_spawn_set(idx: int) -> void:
	active_spawn_set = idx % 3
	_refresh_active_spawns()

func apply_slice(slice_id: String) -> void:
	active_slice_id = slice_id if slice_id in SLICE_IDS and slice_id != "auto" else "full_depot"

	for sid in barrier_groups.keys():
		var grp: Node3D = barrier_groups[sid]
		var active: bool = (sid == active_slice_id)
		grp.visible = active
		_set_collisions_enabled(grp, active)

	_refresh_active_spawns()

	hill_positions.clear()
	for hp in all_hill_positions:
		var slices: Array = hp["slices"]
		if active_slice_id in slices:
			hill_positions.append(hp["pos"])

	set_overtime_active(false)

func _refresh_active_spawns() -> void:
	var set_matches: Array[Dictionary] = []
	var all_matches: Array[Dictionary] = []
	for sp in all_spawn_points:
		var slices: Array = sp["slices"]
		if active_slice_id in slices:
			all_matches.append(sp)
			if int(sp.get("spawn_set", 0)) == active_spawn_set:
				set_matches.append(sp)
	spawn_points = set_matches if set_matches.size() >= 2 else all_matches

func _set_collisions_enabled(node: Node, enabled: bool) -> void:
	if node is CollisionShape3D:
		node.disabled = not enabled
	for c in node.get_children():
		_set_collisions_enabled(c, enabled)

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
