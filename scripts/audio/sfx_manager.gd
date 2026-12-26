extends Node

# Procedural tactile FPS sound engine (zero external audio asset dependencies).
# Synthesizes crisp gunshots, hitmarkers, headshot dinks, shield breaks,
# shield recharge hums, footsteps, slides, reloads, and round stingers at startup.

const MIX_RATE: int = 22050
var streams: Dictionary = {}
var pool: Array[AudioStreamPlayer] = []
var pool_idx: int = 0

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	for _i in range(12):
		var p := AudioStreamPlayer.new()
		p.volume_db = -6.0
		add_child(p)
		pool.append(p)
	_generate_all_sounds()

var master_volume_linear: float = 0.85

func set_master_volume(linear_val: float) -> void:
	master_volume_linear = clampf(linear_val, 0.0, 1.0)

func play(sound_name: String, volume_db: float = -6.0, pitch_scale: float = 1.0) -> void:
	if pool.is_empty() or not streams.has(sound_name) or master_volume_linear <= 0.01:
		return
	var p: AudioStreamPlayer = pool[pool_idx]
	pool_idx = (pool_idx + 1) % pool.size()
	p.stream = streams[sound_name]
	p.volume_db = volume_db + linear_to_db(master_volume_linear)
	p.pitch_scale = pitch_scale
	p.play()

func _generate_all_sounds() -> void:
	streams["shoot_assault_rifle"] = _make_gunshot(0.14, 150.0, 0.72, 18.0)
	streams["shoot_battle_rifle"] = _make_gunshot(0.10, 240.0, 0.58, 24.0)
	streams["shoot_sniper"] = _make_gunshot(0.38, 72.0, 0.92, 7.5)
	streams["shoot_hand_cannon"] = _make_gunshot(0.22, 110.0, 0.85, 12.0)
	streams["shoot_smg"] = _make_gunshot(0.08, 310.0, 0.52, 32.0)

	streams["hit_body"] = _make_tone_sweep(0.045, 900.0, 420.0, 0.45, true)
	streams["hit_head"] = _make_dink(0.13)
	streams["shield_break"] = _make_shield_break(0.28)
	streams["shield_recharge"] = _make_tone_sweep(0.24, 320.0, 760.0, 0.22, false)
	streams["damage_taken"] = _make_tone_sweep(0.11, 140.0, 65.0, 0.5, true)

	streams["reload"] = _make_reload_click(0.16)
	streams["slide"] = _make_noise_burst(0.32, 0.28, 4.5)
	streams["jump"] = _make_tone_sweep(0.09, 180.0, 320.0, 0.22, false)
	streams["footstep"] = _make_noise_burst(0.045, 0.16, 28.0)
	streams["countdown"] = _make_tone_sweep(0.09, 680.0, 680.0, 0.25, false)
	streams["round_go"] = _make_tone_sweep(0.22, 920.0, 1180.0, 0.3, false)
	streams["round_win"] = _make_chord([523.25, 659.25, 783.99], 0.45, 0.28)
	streams["round_loss"] = _make_chord([293.66, 261.63, 220.0], 0.45, 0.28)

func _to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		bytes.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = bytes
	return wav

func _make_gunshot(duration: float, bass_freq: float, noise_mix: float, decay: float) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var data := PackedFloat32Array()
	data.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(bass_freq * 100.0)
	for i in range(count):
		var t := float(i) / float(MIX_RATE)
		var env := exp(-t * decay)
		var punch := sin(TAU * (bass_freq * exp(-t * 10.0)) * t) * exp(-t * decay * 1.4)
		var crack := rng.randf_range(-1.0, 1.0) * env
		data[i] = (punch * (1.0 - noise_mix) + crack * noise_mix) * 0.85
	return _to_wav(data)

func _make_tone_sweep(duration: float, f0: float, f1: float, amp: float, add_click: bool) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var data := PackedFloat32Array()
	data.resize(count)
	var phase := 0.0
	for i in range(count):
		var u := float(i) / float(max(1, count - 1))
		var freq := lerpf(f0, f1, u)
		phase += TAU * freq / float(MIX_RATE)
		var env := (1.0 - u) * minf(1.0, u * 18.0)
		var s := sin(phase) * env * amp
		if add_click and i < 60:
			s += (1.0 - float(i) / 60.0) * 0.35
		data[i] = s
	return _to_wav(data)

func _make_dink(duration: float) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var data := PackedFloat32Array()
	data.resize(count)
	for i in range(count):
		var t := float(i) / float(MIX_RATE)
		var env := exp(-t * 22.0)
		var s := (sin(TAU * 1850.0 * t) * 0.55 + sin(TAU * 2780.0 * t) * 0.45) * env
		data[i] = s * 0.75
	return _to_wav(data)

func _make_shield_break(duration: float) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var data := PackedFloat32Array()
	data.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001
	for i in range(count):
		var t := float(i) / float(MIX_RATE)
		var env := exp(-t * 9.0)
		var glass := rng.randf_range(-1.0, 1.0) * 0.45 * exp(-t * 14.0)
		var drop := sin(TAU * lerpf(1400.0, 180.0, t / duration) * t) * 0.55 * env
		data[i] = (glass + drop) * 0.85
	return _to_wav(data)

func _make_reload_click(duration: float) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var data := PackedFloat32Array()
	data.resize(count)
	for i in range(count):
		var t := float(i) / float(MIX_RATE)
		var click1 := sin(TAU * 1100.0 * t) * exp(-t * 45.0)
		var t2 := maxf(0.0, t - 0.08)
		var click2 := (sin(TAU * 1600.0 * t2) * exp(-t2 * 45.0)) if t >= 0.08 else 0.0
		data[i] = (click1 + click2) * 0.5
	return _to_wav(data)

func _make_noise_burst(duration: float, amp: float, decay: float) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var data := PackedFloat32Array()
	data.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var prev := 0.0
	for i in range(count):
		var t := float(i) / float(MIX_RATE)
		var raw := rng.randf_range(-1.0, 1.0)
		prev = lerpf(prev, raw, 0.35)
		data[i] = prev * exp(-t * decay) * amp
	return _to_wav(data)

func _make_chord(freqs: Array, duration: float, amp: float) -> AudioStreamWAV:
	var count := int(duration * MIX_RATE)
	var data := PackedFloat32Array()
	data.resize(count)
	for i in range(count):
		var t := float(i) / float(MIX_RATE)
		var env := exp(-t * 4.2) * minf(1.0, t * 40.0)
		var s := 0.0
		for f in freqs:
			s += sin(TAU * float(f) * t)
		data[i] = (s / float(freqs.size())) * env * amp
	return _to_wav(data)
