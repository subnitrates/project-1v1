@tool
extends Node3D
class_name Zipline

# Interactive Zipline connecting two high vantage points.
# Players near either end see "[E] Zipline" and zip smoothly across at high speed.

@export var point_a: Vector3 = Vector3.ZERO
@export var point_b: Vector3 = Vector3(0.0, 0.0, -24.0)
@export var zip_speed: float = 19.0

func _ready() -> void:
	add_to_group("ziplines")
	_build_cable()

func _build_cable() -> void:
	var dist := point_a.distance_to(point_b)
	if dist < 1.0:
		return

	var cable := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.07, 0.07, dist)
	cable.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.78, 0.18)
	mat.emission_enabled = true
	mat.emission = Color(0.95, 0.72, 0.14)
	mat.emission_energy_multiplier = 1.6
	cable.material_override = mat
	add_child(cable)
	cable.position = point_a.lerp(point_b, 0.5)
	if is_inside_tree():
		cable.look_at(to_global(point_b), Vector3.UP)
	else:
		cable.look_at_from_position(point_a.lerp(point_b, 0.5), point_b, Vector3.UP)

	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = Color(0.20, 0.24, 0.30)
	post_mat.metallic = 0.6
	post_mat.roughness = 0.4

	for pt in [point_a, point_b]:
		var post := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.14
		cm.bottom_radius = 0.18
		cm.height = 2.2
		post.mesh = cm
		post.position = pt - Vector3(0.0, 1.1, 0.0)
		post.material_override = post_mat
		add_child(post)

func get_entry_destination(world_pos: Vector3) -> Dictionary:
	var ga := to_global(point_a)
	var gb := to_global(point_b)
	if world_pos.distance_to(ga) <= 3.2:
		return {"valid": true, "start": ga, "end": gb, "speed": zip_speed}
	if world_pos.distance_to(gb) <= 3.2:
		return {"valid": true, "start": gb, "end": ga, "speed": zip_speed}
	return {"valid": false}
