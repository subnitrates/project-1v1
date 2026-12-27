@tool
extends AnimatableBody3D
class_name MovingPlatform

# Deterministic time-synced Moving Platform, Rotating Crane Bridge, or Looping Automated Cargo Tram.
# Driven by wall-clock time so offline & online players stay cleanly in sync.

@export var motion_mode: String = "rotate_y" # "rotate_y", "loop_path", "ping_pong"
@export var speed: float = 0.35 # rad/s for rotate_y, m/s for paths
@export var waypoints: PackedVector3Array = PackedVector3Array()
@export var deck_size: Vector3 = Vector3(14.0, 0.5, 3.2)
@export var deck_color: Color = Color(0.88, 0.64, 0.14)
@export var model_path: String = ""
@export var model_scale: Vector3 = Vector3.ONE

var total_path_len: float = 0.0
var segment_lengths: Array[float] = []

func _ready() -> void:
	sync_to_physics = false
	_build_deck()
	_precompute_path()

func _build_deck() -> void:
	var col := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = deck_size
	col.shape = sh
	add_child(col)

	if not model_path.is_empty() and ResourceLoader.exists(model_path):
		var sc: PackedScene = load(model_path)
		if sc:
			var inst := sc.instantiate()
			inst.scale = model_scale
			add_child(inst)
			return

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = deck_size
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = deck_color
	mat.roughness = 0.42
	mat.metallic = 0.45
	mi.material_override = mat
	add_child(mi)

func _precompute_path() -> void:
	segment_lengths.clear()
	total_path_len = 0.0
	if waypoints.size() < 2:
		return
	var count := waypoints.size() if motion_mode == "loop_path" else waypoints.size() - 1
	for i in range(count):
		var a := waypoints[i]
		var b := waypoints[(i + 1) % waypoints.size()]
		var d := a.distance_to(b)
		segment_lengths.append(d)
		total_path_len += d

func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var t := float(Time.get_ticks_msec()) * 0.001
	if motion_mode == "rotate_y":
		rotation.y = fmod(t * speed, TAU)
	elif waypoints.size() >= 2 and total_path_len > 0.1:
		var dist := 0.0
		if motion_mode == "loop_path":
			dist = fmod(t * speed, total_path_len)
		else:
			var cycle := total_path_len * 2.0
			var cpos := fmod(t * speed, cycle)
			dist = cpos if cpos <= total_path_len else (cycle - cpos)

		var accum := 0.0
		for i in range(segment_lengths.size()):
			var seg_len := segment_lengths[i]
			if dist <= accum + seg_len or i == segment_lengths.size() - 1:
				var frac := clampf((dist - accum) / maxf(0.001, seg_len), 0.0, 1.0)
				var a := waypoints[i]
				var b := waypoints[(i + 1) % waypoints.size()]
				position = a.lerp(b, frac)
				var dir := (b - a)
				dir.y = 0.0
				if dir.length_squared() > 0.01:
					rotation.y = atan2(dir.x, dir.z)
				break
			accum += seg_len
