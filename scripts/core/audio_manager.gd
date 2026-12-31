extends Node

## Global audio controller managing music crossfades, looping ambience,
## pooled SFX playback, and in-memory procedural 16-bit WAV synthesis.
##
## Single-thread-only (Godot main scene tree thread).
## Usage examples:
##   AudioManager.play_sfx("hit")
##   AudioManager.play_sfx_pitched("combo_up", 1.25, -4.0)
##   AudioManager.play_music("boss")
##   AudioManager.play_ambience("night")

const MUSIC_TRACKS: Dictionary = {
	"menu": "res://assets/audio/music/unveil_theme.ogg",
	"level": "res://assets/audio/music/unveil_theme.ogg",
	"boss": "res://assets/audio/music/boss_theme.ogg",
}

const AMBIENCE_TRACKS: Dictionary = {
	"night": "res://assets/audio/noite.ogg",
}

const SFX_PATHS: Dictionary = {
	"jump": "res://assets/audio/sfx/jump.wav",
	"land": "res://assets/audio/sfx/land.wav",
	"dash": "res://assets/audio/sfx/dash.wav",
	"attack": "res://assets/audio/sfx/attack.wav",
	"hit": "res://assets/audio/sfx/hit.wav",
	"player_hurt": "res://assets/audio/sfx/player_hurt.wav",
	"shield_drain": "res://assets/audio/sfx/shield_drain.wav",
	"shield_break": "res://assets/audio/sfx/shield_break.wav",
	"flashlight_toggle": "res://assets/audio/sfx/flashlight_toggle.wav",
	"coin": "res://assets/audio/sfx/coin.wav",
	"checkpoint": "res://assets/audio/sfx/checkpoint.wav",
	"portal": "res://assets/audio/sfx/portal.wav",
	"boss_summon": "res://assets/audio/sfx/boss_summon.wav",
	"boss_death": "res://assets/audio/sfx/boss_death.wav",
	"ui_click": "res://assets/audio/sfx/ui_click.wav",
}

const SFX_POOL_SIZE: int = 12
const PROCEDURAL_SAMPLE_RATE: int = 22050
const AMBIENCE_ATTENUATION_DB: float = -14.0

var music_volume: float = 0.65:
	set(value):
		music_volume = clampf(value, 0.0, 1.0)
		_apply_music_volume()

var sfx_volume: float = 0.85:
	set(value):
		sfx_volume = clampf(value, 0.0, 1.0)

var _music_player: AudioStreamPlayer
var _ambience_player: AudioStreamPlayer
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_cache: Dictionary = {}
var _music_cache: Dictionary = {}
var _ambience_cache: Dictionary = {}
var _current_track: String = ""
var _current_ambience: String = ""
var _music_tween: Tween = null
var _ambience_tween: Tween = null
var _sfx_next_index: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MusicPlayer"
	add_child(_music_player)
	_music_player.finished.connect(_on_music_finished)

	_ambience_player = AudioStreamPlayer.new()
	_ambience_player.name = "AmbiencePlayer"
	add_child(_ambience_player)
	_ambience_player.finished.connect(_on_ambience_finished)

	for i: int in range(SFX_POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.name = "SFXPlayer_%d" % i
		add_child(player)
		_sfx_players.append(player)

	_preload_sfx()
	_generate_procedural_sfx()
	_apply_music_volume()


## Plays a sound effect with optional random pitch variance around 1.0.
func play_sfx(sfx_name: String, volume_offset_db: float = 0.0, pitch_variance: float = 0.06) -> void:
	if sfx_volume <= 0.001:
		return
	var stream: AudioStream = _sfx_cache.get(sfx_name, null) as AudioStream
	if stream == null:
		return

	var player: AudioStreamPlayer = _get_available_sfx_player()
	player.stream = stream
	player.volume_db = linear_to_db(sfx_volume) + volume_offset_db
	player.pitch_scale = randf_range(1.0 - pitch_variance, 1.0 + pitch_variance) if pitch_variance > 0.0 else 1.0
	player.play()


## Plays a sound effect at an explicit pitch scale (ideal for rising combo chimes).
func play_sfx_pitched(sfx_name: String, pitch: float, volume_offset_db: float = 0.0) -> void:
	if sfx_volume <= 0.001:
		return
	var stream: AudioStream = _sfx_cache.get(sfx_name, null) as AudioStream
	if stream == null:
		return

	var player: AudioStreamPlayer = _get_available_sfx_player()
	player.stream = stream
	player.volume_db = linear_to_db(sfx_volume) + volume_offset_db
	player.pitch_scale = clampf(pitch, 0.25, 3.0)
	player.play()


## Crossfades into a named music track.
func play_music(track_name: String, fade_duration: float = 0.6) -> void:
	if track_name == _current_track and _music_player.playing:
		return
	if not MUSIC_TRACKS.has(track_name):
		return

	var path: String = String(MUSIC_TRACKS[track_name])
	if not ResourceLoader.exists(path):
		return

	var stream: AudioStream = _music_cache.get(track_name, null) as AudioStream
	if stream == null:
		stream = load(path) as AudioStream
		if stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true
		_music_cache[track_name] = stream

	_current_track = track_name
	var target_db: float = _get_target_music_db()

	if _music_tween != null and _music_tween.is_running():
		_music_tween.kill()

	if _music_player.playing and fade_duration > 0.0:
		_music_tween = create_tween()
		_music_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_music_tween.tween_property(_music_player, "volume_db", -40.0, fade_duration * 0.5)
		_music_tween.tween_callback(func() -> void:
			_music_player.stream = stream
			_music_player.play()
		)
		_music_tween.tween_property(_music_player, "volume_db", target_db, fade_duration * 0.5)
	else:
		_music_player.stream = stream
		_music_player.volume_db = -30.0 if fade_duration > 0.0 else target_db
		_music_player.play()
		if fade_duration > 0.0:
			_music_tween = create_tween()
			_music_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			_music_tween.tween_property(_music_player, "volume_db", target_db, fade_duration)


## Fades out and stops the active music track.
func stop_music(fade_duration: float = 0.4) -> void:
	_current_track = ""
	if not _music_player.playing:
		return
	if _music_tween != null and _music_tween.is_running():
		_music_tween.kill()
	if fade_duration > 0.0:
		_music_tween = create_tween()
		_music_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_music_tween.tween_property(_music_player, "volume_db", -40.0, fade_duration)
		_music_tween.tween_callback(_music_player.stop)
	else:
		_music_player.stop()


## Plays a looping ambient soundscape (e.g. "night") linked to music_volume with -14dB attenuation.
func play_ambience(track_name: String = "night", fade_duration: float = 0.8) -> void:
	if track_name == "" or not AMBIENCE_TRACKS.has(track_name):
		return
	if track_name == _current_ambience and _ambience_player.playing:
		return

	var path: String = String(AMBIENCE_TRACKS[track_name])
	if not ResourceLoader.exists(path):
		return

	var stream: AudioStream = _ambience_cache.get(track_name, null) as AudioStream
	if stream == null:
		stream = load(path) as AudioStream
		if stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true
		_ambience_cache[track_name] = stream

	_current_ambience = track_name
	var target_db: float = _get_target_ambience_db()

	if _ambience_tween != null and _ambience_tween.is_running():
		_ambience_tween.kill()

	_ambience_player.stream = stream
	_ambience_player.volume_db = -42.0 if fade_duration > 0.0 else target_db
	_ambience_player.play()

	if fade_duration > 0.0:
		_ambience_tween = create_tween()
		_ambience_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_ambience_tween.tween_property(_ambience_player, "volume_db", target_db, fade_duration)


## Fades out and stops the active ambient layer.
func stop_ambience(fade_duration: float = 0.5) -> void:
	_current_ambience = ""
	if not is_instance_valid(_ambience_player) or not _ambience_player.playing:
		return
	if _ambience_tween != null and _ambience_tween.is_running():
		_ambience_tween.kill()
	if fade_duration > 0.0:
		_ambience_tween = create_tween()
		_ambience_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_ambience_tween.tween_property(_ambience_player, "volume_db", -46.0, fade_duration)
		_ambience_tween.tween_callback(_ambience_player.stop)
	else:
		_ambience_player.stop()


func _preload_sfx() -> void:
	for key: String in SFX_PATHS:
		var path: String = String(SFX_PATHS[key])
		if ResourceLoader.exists(path):
			_sfx_cache[key] = load(path)


func _generate_procedural_sfx() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 472026

	_register_procedural_if_missing("shield_ricochet", _synth_shield_ricochet(rng))
	_register_procedural_if_missing("footstep", _synth_footstep(rng))
	_register_procedural_if_missing("enemy_attack", _synth_enemy_attack(rng))
	_register_procedural_if_missing("enemy_death", _synth_enemy_death(rng))
	_register_procedural_if_missing("platform_fall", _synth_platform_fall(rng))
	_register_procedural_if_missing("platform_light", _synth_platform_light())
	_register_procedural_if_missing("upgrade", _synth_upgrade())
	_register_procedural_if_missing("combo_up", _synth_combo_up())
	_register_procedural_if_missing("overheat", _synth_overheat(rng))
	_register_procedural_if_missing("lore", _synth_lore())
	_register_procedural_if_missing("boss_roar", _synth_boss_roar(rng))
	_register_procedural_if_missing("boss_slam", _synth_boss_slam(rng))


func _register_procedural_if_missing(key: String, stream: AudioStreamWAV) -> void:
	if not _sfx_cache.has(key) and stream != null:
		_sfx_cache[key] = stream


func _build_wav(samples: PackedFloat32Array, sample_rate: int = PROCEDURAL_SAMPLE_RATE) -> AudioStreamWAV:
	var count: int = samples.size()
	var data := PackedByteArray()
	data.resize(count * 2)

	var edge_fade: int = mini(96, int(float(count) / 6.0))
	for i: int in range(count):
		var s: float = samples[i]
		if edge_fade > 0:
			if i < edge_fade:
				s *= float(i) / float(edge_fade)
			elif i >= count - edge_fade:
				s *= float(count - 1 - i) / float(edge_fade)
		# Soft clip via tanh for warm, click-free output.
		s = tanh(s)
		var pcm: int = clampi(int(round(s * 32767.0)), -32768, 32767)
		data.encode_s16(i * 2, pcm)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = false
	wav.data = data
	return wav


func _synth_shield_ricochet(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var duration: float = 0.24
	var count: int = int(duration * PROCEDURAL_SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase_a: float = 0.0
	var phase_b: float = 0.0

	for i: int in range(count):
		var t: float = float(i) / float(PROCEDURAL_SAMPLE_RATE)
		var progress: float = t / duration
		var freq_a: float = lerpf(1520.0, 940.0, pow(progress, 0.55))
		var freq_b: float = freq_a * 2.41
		phase_a += TAU * freq_a / float(PROCEDURAL_SAMPLE_RATE)
		phase_b += TAU * freq_b / float(PROCEDURAL_SAMPLE_RATE)
		var env: float = exp(-progress * 8.5)
		var clink: float = (rng.randf_range(-1.0, 1.0)) * exp(-progress * 38.0) * 0.4
		samples[i] = (sin(phase_a) * 0.55 + sin(phase_b) * 0.30) * env + clink

	return _build_wav(samples)


func _synth_footstep(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var duration: float = 0.075
	var count: int = int(duration * PROCEDURAL_SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var lp: float = 0.0

	for i: int in range(count):
		var t: float = float(i) / float(PROCEDURAL_SAMPLE_RATE)
		var progress: float = t / duration
		var noise: float = rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.22)
		var thump: float = sin(TAU * lerpf(145.0, 62.0, progress) * t) * exp(-progress * 11.0)
		var grit: float = lp * exp(-progress * 14.0) * 0.42
		samples[i] = (thump * 0.45 + grit) * 0.65

	return _build_wav(samples)


func _synth_enemy_attack(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var duration: float = 0.22
	var count: int = int(duration * PROCEDURAL_SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase: float = 0.0
	var lp: float = 0.0

	for i: int in range(count):
		var t: float = float(i) / float(PROCEDURAL_SAMPLE_RATE)
		var progress: float = t / duration
		var freq: float = lerpf(420.0, 130.0, pow(progress, 0.7))
		phase += TAU * freq / float(PROCEDURAL_SAMPLE_RATE)
		var env: float = sin(PI * clampf(progress, 0.0, 1.0)) * exp(-progress * 2.2)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.35)
		var body: float = (sin(phase) + 0.35 * sin(phase * 2.0)) * 0.42
		samples[i] = (body + lp * 0.48) * env * 0.9

	return _build_wav(samples)


func _synth_enemy_death(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var duration: float = 0.36
	var count: int = int(duration * PROCEDURAL_SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase: float = 0.0
	var lp: float = 0.0

	for i: int in range(count):
		var t: float = float(i) / float(PROCEDURAL_SAMPLE_RATE)
		var progress: float = t / duration
		var freq: float = lerpf(310.0, 72.0, progress)
		phase += TAU * freq / float(PROCEDURAL_SAMPLE_RATE)
		var env: float = exp(-progress * 4.8)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.18 + 0.25 * (1.0 - progress))
		var hollow: float = (sin(phase) * 0.5 + sin(phase * 1.52) * 0.25)
		samples[i] = (hollow + lp * 0.55) * env * 0.85

	return _build_wav(samples)


func _synth_platform_fall(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var duration: float = 0.36
	var count: int = int(duration * PROCEDURAL_SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var lp: float = 0.0
	var phase: float = 0.0

	for i: int in range(count):
		var t: float = float(i) / float(PROCEDURAL_SAMPLE_RATE)
		var progress: float = t / duration
		var freq: float = lerpf(115.0, 48.0, progress)
		phase += TAU * freq / float(PROCEDURAL_SAMPLE_RATE)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.16)
		var crack: float = rng.randf_range(-1.0, 1.0) * exp(-progress * 26.0) * 0.45
		var rumble: float = (sin(phase) * 0.5 + lp * 0.6) * exp(-progress * 3.8)
		samples[i] = (rumble + crack) * 0.8

	return _build_wav(samples)


func _synth_platform_light() -> AudioStreamWAV:
	var duration: float = 0.28
	var count: int = int(duration * PROCEDURAL_SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)

	for i: int in range(count):
		var t: float = float(i) / float(PROCEDURAL_SAMPLE_RATE)
		var progress: float = t / duration
		var attack: float = minf(1.0, progress * 14.0)
		var decay: float = exp(-progress * 5.2)
		var env: float = attack * decay
		var s: float = (
			sin(TAU * 587.33 * t) * 0.42
			+ sin(TAU * 880.0 * t) * 0.30
			+ sin(TAU * 1174.66 * t) * 0.18
		)
		samples[i] = s * env * 0.72

	return _build_wav(samples)


func _synth_upgrade() -> AudioStreamWAV:
	var duration: float = 0.64
	var count: int = int(duration * PROCEDURAL_SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var notes: Array[float] = [523.25, 659.25, 783.99, 1046.50]

	for i: int in range(count):
		var t: float = float(i) / float(PROCEDURAL_SAMPLE_RATE)
		var acc: float = 0.0
		for idx: int in range(notes.size()):
			var note_start: float = float(idx) * 0.095
			if t < note_start:
				continue
			var nt: float = t - note_start
			var env: float = minf(1.0, nt * 45.0) * exp(-nt * 4.4)
			var f: float = notes[idx]
			acc += (sin(TAU * f * nt) * 0.55 + sin(TAU * f * 2.0 * nt) * 0.22 + sin(TAU * f * 3.0 * nt) * 0.08) * env
		samples[i] = acc * 0.46

	return _build_wav(samples)


func _synth_combo_up() -> AudioStreamWAV:
	var duration: float = 0.15
	var count: int = int(duration * PROCEDURAL_SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)

	for i: int in range(count):
		var t: float = float(i) / float(PROCEDURAL_SAMPLE_RATE)
		var progress: float = t / duration
		var env: float = minf(1.0, progress * 24.0) * exp(-progress * 7.5)
		var s: float = sin(TAU * 784.0 * t) * 0.52 + sin(TAU * 1176.0 * t) * 0.28 + sin(TAU * 1568.0 * t) * 0.12
		samples[i] = s * env * 0.72

	return _build_wav(samples)


func _synth_overheat(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var duration: float = 0.42
	var count: int = int(duration * PROCEDURAL_SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var prev_noise: float = 0.0
	var phase: float = 0.0

	for i: int in range(count):
		var t: float = float(i) / float(PROCEDURAL_SAMPLE_RATE)
		var progress: float = t / duration
		var raw: float = rng.randf_range(-1.0, 1.0)
		# High-passed steam hiss.
		var hiss: float = raw - prev_noise * 0.75
		prev_noise = raw
		var freq: float = lerpf(360.0, 110.0, progress)
		phase += TAU * freq / float(PROCEDURAL_SAMPLE_RATE)
		var env: float = minf(1.0, progress * 12.0) * exp(-progress * 3.6)
		samples[i] = (hiss * 0.45 + sin(phase) * 0.28) * env * 0.85

	return _build_wav(samples)


func _synth_lore() -> AudioStreamWAV:
	var duration: float = 0.76
	var count: int = int(duration * PROCEDURAL_SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)

	for i: int in range(count):
		var t: float = float(i) / float(PROCEDURAL_SAMPLE_RATE)
		var progress: float = t / duration
		var env: float = minf(1.0, progress * 7.0) * exp(-progress * 3.2)
		var shimmer: float = 1.0 + 0.08 * sin(TAU * 5.5 * t)
		var chord: float = (
			sin(TAU * 392.0 * t) * 0.35
			+ sin(TAU * 587.33 * t) * 0.30
			+ sin(TAU * 783.99 * t) * 0.22
			+ sin(TAU * 1174.66 * t) * 0.12
		)
		samples[i] = chord * shimmer * env * 0.75

	return _build_wav(samples)


func _synth_boss_roar(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var duration: float = 0.86
	var count: int = int(duration * PROCEDURAL_SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase: float = 0.0
	var lp: float = 0.0

	for i: int in range(count):
		var t: float = float(i) / float(PROCEDURAL_SAMPLE_RATE)
		var progress: float = t / duration
		var base_freq: float = lerpf(118.0, 54.0, pow(progress, 0.85))
		var fm: float = sin(TAU * 28.0 * t) * 22.0
		phase += TAU * maxf(30.0, base_freq + fm) / float(PROCEDURAL_SAMPLE_RATE)
		var env: float = minf(1.0, progress * 9.0) * exp(-maxf(0.0, progress - 0.18) * 3.4)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.24)
		var growl: float = sin(phase) * 0.58 + sin(phase * 2.01) * 0.28 + lp * 0.42
		samples[i] = growl * env * 0.92

	return _build_wav(samples)


func _synth_boss_slam(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var duration: float = 0.48
	var count: int = int(duration * PROCEDURAL_SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase: float = 0.0
	var lp: float = 0.0

	for i: int in range(count):
		var t: float = float(i) / float(PROCEDURAL_SAMPLE_RATE)
		var progress: float = t / duration
		var freq: float = lerpf(135.0, 34.0, pow(progress, 0.45))
		phase += TAU * freq / float(PROCEDURAL_SAMPLE_RATE)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.22)
		var sub_hit: float = sin(phase) * exp(-progress * 5.2) * 0.85
		var debris: float = lp * exp(-progress * 4.4) * 0.52
		var transient: float = rng.randf_range(-1.0, 1.0) * exp(-progress * 32.0) * 0.4
		samples[i] = (sub_hit + debris + transient) * 0.92

	return _build_wav(samples)


func _on_music_finished() -> void:
	if _current_track != "" and _music_player.stream != null:
		_music_player.play()


func _on_ambience_finished() -> void:
	if _current_ambience != "" and _ambience_player.stream != null:
		_ambience_player.play()


func _get_available_sfx_player() -> AudioStreamPlayer:
	for i: int in range(_sfx_players.size()):
		var idx: int = (_sfx_next_index + i) % _sfx_players.size()
		var player: AudioStreamPlayer = _sfx_players[idx]
		if not player.playing:
			_sfx_next_index = (idx + 1) % _sfx_players.size()
			return player
	var fallback: AudioStreamPlayer = _sfx_players[_sfx_next_index]
	_sfx_next_index = (_sfx_next_index + 1) % _sfx_players.size()
	return fallback


func _get_target_music_db() -> float:
	if music_volume <= 0.001:
		return -80.0
	return linear_to_db(music_volume) - 6.0


func _get_target_ambience_db() -> float:
	if music_volume <= 0.001:
		return -80.0
	return linear_to_db(music_volume) + AMBIENCE_ATTENUATION_DB


func _apply_music_volume() -> void:
	if is_instance_valid(_music_player):
		_music_player.volume_db = _get_target_music_db()
	if is_instance_valid(_ambience_player):
		_ambience_player.volume_db = _get_target_ambience_db()
