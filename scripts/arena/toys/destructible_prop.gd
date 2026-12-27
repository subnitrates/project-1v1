@tool
extends StaticBody3D
class_name DestructibleProp

# Destructible Glass Panel or Breakable Cover Crate.
# Takes weapon shots or cart rams, shatters with particles/SFX, syncs break over NetworkManager,
# and resets cleanly between rounds.

signal broken(prop_id: String)

@export var prop_id: String = ""
@export var is_glass: bool = false
@export var max_hp: float = 65.0
@export var box_size: Vector3 = Vector3(2.2, 2.2, 0.2)
@export var model_path: String = ""
@export var model_scale: Vector3 = Vector3.ONE

var current_hp: float = 65.0
var is_broken: bool = false
var visual_root: Node3D
var col_shape: CollisionShape3D

func _ready() -> void:
	current_hp = max_hp
	_build_prop()

func _build_prop() -> void:
	col_shape = CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = box_size
	col_shape.shape = sh
	add_child(col_shape)

	visual_root = Node3D.new()
	add_child(visual_root)

	if not is_glass and not model_path.is_empty() and ResourceLoader.exists(model_path):
		var sc: PackedScene = load(model_path)
		if sc:
			var inst := sc.instantiate()
			inst.scale = model_scale
			inst.position = Vector3(0.0, -box_size.y * 0.5, 0.0)
			visual_root.add_child(inst)
			return

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = box_size
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	if is_glass:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.55, 0.88, 0.98, 0.34)
		mat.roughness = 0.08
		mat.metallic = 0.15
		mat.emission_enabled = true
		mat.emission = Color(0.22, 0.72, 0.92)
		mat.emission_energy_multiplier = 0.35
	else:
		mat.albedo_color = Color(0.62, 0.44, 0.24)
		mat.roughness = 0.78
	mi.material_override = mat
	visual_root.add_child(mi)

func apply_prop_damage(dmg: float, from_network: bool = false) -> void:
	if is_broken:
		return
	current_hp -= dmg
	if current_hp <= 0.0:
		_shatter(from_network)
	elif not from_network:
		var sfx := get_node_or_null("/root/SfxManager")
		if sfx: sfx.play("hit_body", -10.0, 1.35 if is_glass else 0.75)

func force_break_from_network() -> void:
	if not is_broken:
		_shatter(true)

func _shatter(from_network: bool) -> void:
	is_broken = true
	if visual_root:
		visual_root.visible = false
	if col_shape:
		col_shape.set_deferred("disabled", true)
	var sfx := get_node_or_null("/root/SfxManager")
	if sfx: sfx.play("shield_break" if is_glass else "damage_taken", -5.0, 1.25 if is_glass else 0.75)
	_spawn_debris()
	var net := get_node_or_null("/root/NetworkManager")
	if not from_network and net and net.is_online_match and not prop_id.is_empty():
		net.send_toy_break(prop_id)
	broken.emit(prop_id)

func _spawn_debris() -> void:
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return
	var col := Color(0.55, 0.90, 1.0) if is_glass else Color(0.65, 0.46, 0.25)
	for _i in range(6):
		var shard := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.24, 0.24, 0.12)
		shard.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = col
		mat.emission_enabled = is_glass
		mat.emission = col
		mat.emission_energy_multiplier = 1.4
		shard.material_override = mat
		tree.current_scene.add_child(shard)
		shard.global_position = global_position + Vector3(randf_range(-0.6, 0.6), randf_range(-0.5, 0.5), randf_range(-0.4, 0.4))
		shard.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		tree.create_timer(0.35).timeout.connect(shard.queue_free)

func reset_prop() -> void:
	is_broken = false
	current_hp = max_hp
	if visual_root:
		visual_root.visible = true
	if col_shape:
		col_shape.disabled = false
