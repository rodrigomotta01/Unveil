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
const BEAM_HUM_ATTENUATION_DB: float = -18.0

var music_volume: float = 0.65:
	set(value):
		music_volume = clampf(value, 0.0, 1.0)
		_apply_music_volume()

var sfx_volume: float = 0.85:
	set(value):
		sfx_volume = clampf(value, 0.0, 1.0)
		_apply_beam_hum_volume()

var _music_player: AudioStreamPlayer
var _music_player_b: AudioStreamPlayer
var _active_music_player: AudioStreamPlayer
var _inactive_music_player: AudioStreamPlayer
var _ambience_player: AudioStreamPlayer
var _beam_hum_player: AudioStreamPlayer
var _beam_hum_stream: AudioStreamWAV = null
var _beam_hum_active: bool = false
var _beam_hum_battery_ratio: float = 1.0
var _beam_hum_tween: Tween = null
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_cache: Dictionary = {}
var _music_cache: Dictionary = {}
var _ambience_cache: Dictionary = {}
var _current_track: String = ""
var _current_track_path: String = ""
var _music_pitch: float = 1.0
var _current_ambience: String = ""
var _music_tween: Tween = null
var _ambience_tween: Tween = null
var _sfx_next_index: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MusicPlayer"
	add_child(_music_player)
	_music_player.finished.connect(_on_music_finished.bind(_music_player))

	_music_player_b = AudioStreamPlayer.new()
	_music_player_b.name = "MusicPlayerB"
	add_child(_music_player_b)
	_music_player_b.finished.connect(_on_music_finished.bind(_music_player_b))

	_active_music_player = _music_player
	_inactive_music_player = _music_player_b

	_ambience_player = AudioStreamPlayer.new()
	_ambience_player.name = "AmbiencePlayer"
	add_child(_ambience_player)
	_ambience_player.finished.connect(_on_ambience_finished)

	_beam_hum_player = AudioStreamPlayer.new()
	_beam_hum_player.name = "BeamHumPlayer"
	add_child(_beam_hum_player)

	for i: int in range(SFX_POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.name = "SFXPlayer_%d" % i
		add_child(player)
		_sfx_players.append(player)

	_preload_sfx()
	_generate_procedural_sfx()
	_beam_hum_stream = _synth_beam_hum()
	_apply_music_volume()


func _exit_tree() -> void:
	if _music_tween != null and _music_tween.is_running():
		_music_tween.kill()
	if _ambience_tween != null and _ambience_tween.is_running():
		_ambience_tween.kill()
	if _beam_hum_tween != null and _beam_hum_tween.is_running():
		_beam_hum_tween.kill()

	for player: AudioStreamPlayer in [_music_player, _music_player_b, _ambience_player, _beam_hum_player]:
		if is_instance_valid(player):
			player.stop()
			player.stream = null
	for sfx_player: AudioStreamPlayer in _sfx_players:
		if is_instance_valid(sfx_player):
			sfx_player.stop()
			sfx_player.stream = null

	_sfx_cache.clear()
	_music_cache.clear()
	_ambience_cache.clear()
	_beam_hum_stream = null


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


## Smoothly crossfades into a named music track using dual music players.
## Tracks sharing the same resolved audio path (e.g. "menu" -> "level") continue seamlessly.
func play_music(track_name: String, fade_duration: float = 0.6) -> void:
	if not MUSIC_TRACKS.has(track_name):
		return

	var path: String = String(MUSIC_TRACKS[track_name])
	if path == _current_track_path and is_instance_valid(_active_music_player) and _active_music_player.playing:
		_current_track = track_name
		return
	if not ResourceLoader.exists(path):
		return

	var stream: AudioStream = _music_cache.get(path, null) as AudioStream
	if stream == null:
		stream = load(path) as AudioStream
		if stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true
		_music_cache[path] = stream

	_current_track = track_name
	_current_track_path = path
	_music_pitch = 1.0
	var target_db: float = _get_target_music_db()

	if _music_tween != null and _music_tween.is_running():
		_music_tween.kill()

	if is_instance_valid(_active_music_player) and _active_music_player.playing and fade_duration > 0.0:
		var outgoing: AudioStreamPlayer = _active_music_player
		var incoming: AudioStreamPlayer = _inactive_music_player
		_active_music_player = incoming
		_inactive_music_player = outgoing

		incoming.stream = stream
		incoming.pitch_scale = 1.0
		incoming.volume_db = -40.0
		incoming.play()

		_music_tween = create_tween()
		_music_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_music_tween.set_parallel(true)
		_music_tween.tween_property(outgoing, "volume_db", -40.0, fade_duration)
		_music_tween.tween_property(incoming, "volume_db", target_db, fade_duration)
		_music_tween.chain().tween_callback(func() -> void:
			if is_instance_valid(outgoing) and outgoing != _active_music_player:
				outgoing.stop()
				outgoing.pitch_scale = 1.0
		)
	else:
		if is_instance_valid(_inactive_music_player) and _inactive_music_player.playing:
			_inactive_music_player.stop()
		_active_music_player.stream = stream
		_active_music_player.pitch_scale = 1.0
		_active_music_player.volume_db = -30.0 if fade_duration > 0.0 else target_db
		_active_music_player.play()
		if fade_duration > 0.0:
			_music_tween = create_tween()
			_music_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			_music_tween.tween_property(_active_music_player, "volume_db", target_db, fade_duration)


## Adjusts the active music track pitch scale (e.g. Boss Phase II tension). Reset to 1.0 on track change.
func set_music_pitch(pitch: float) -> void:
	_music_pitch = clampf(pitch, 0.5, 2.0)
	if is_instance_valid(_active_music_player):
		_active_music_player.pitch_scale = _music_pitch


## Fades out and stops the active music track.
func stop_music(fade_duration: float = 0.4) -> void:
	_current_track = ""
	_current_track_path = ""
	_music_pitch = 1.0
	if _music_tween != null and _music_tween.is_running():
		_music_tween.kill()

	var players_to_stop: Array[AudioStreamPlayer] = []
	if is_instance_valid(_music_player) and _music_player.playing:
		players_to_stop.append(_music_player)
	if is_instance_valid(_music_player_b) and _music_player_b.playing:
		players_to_stop.append(_music_player_b)

	if players_to_stop.is_empty():
		return

	if fade_duration > 0.0:
		_music_tween = create_tween()
		_music_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_music_tween.set_parallel(true)
		for player: AudioStreamPlayer in players_to_stop:
			_music_tween.tween_property(player, "volume_db", -40.0, fade_duration)
		_music_tween.chain().tween_callback(func() -> void:
			for player: AudioStreamPlayer in players_to_stop:
				if is_instance_valid(player):
					player.stop()
					player.pitch_scale = 1.0
		)
	else:
		for player: AudioStreamPlayer in players_to_stop:
			player.stop()
			player.pitch_scale = 1.0


## Controls the looping ethereal moonlight beam hum with low-battery pitch/tremolo modulation.
func set_beam_hum(active: bool, battery_ratio: float = 1.0) -> void:
	var was_active: bool = _beam_hum_active
	_beam_hum_active = active
	_beam_hum_battery_ratio = clampf(battery_ratio, 0.0, 1.0)

	if not is_instance_valid(_beam_hum_player) or _beam_hum_stream == null:
		return

	if not active or sfx_volume <= 0.001:
		if _beam_hum_player.playing and (was_active or _beam_hum_tween == null or not _beam_hum_tween.is_running()):
			if _beam_hum_tween != null and _beam_hum_tween.is_running():
				_beam_hum_tween.kill()
			_beam_hum_tween = create_tween()
			_beam_hum_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			_beam_hum_tween.tween_property(_beam_hum_player, "volume_db", -48.0, 0.12)
			_beam_hum_tween.tween_callback(func() -> void:
				if is_instance_valid(_beam_hum_player) and (not _beam_hum_active or sfx_volume <= 0.001):
					_beam_hum_player.stop()
			)
		return

	var target_db: float = _get_target_beam_hum_db()
	var target_pitch: float = 1.0
	if _beam_hum_battery_ratio < 0.25:
		var low_factor: float = 1.0 - clampf(_beam_hum_battery_ratio / 0.25, 0.0, 1.0)
		var t_sec: float = float(Time.get_ticks_msec()) * 0.001
		target_pitch = lerpf(1.0, 0.86, low_factor) + sin(t_sec * 18.0) * 0.035 * low_factor
		target_db -= (0.5 - 0.5 * sin(t_sec * 22.0)) * 3.5 * low_factor

	_beam_hum_player.pitch_scale = clampf(target_pitch, 0.6, 1.4)

	if not _beam_hum_player.playing:
		if _beam_hum_tween != null and _beam_hum_tween.is_running():
			_beam_hum_tween.kill()
		_beam_hum_player.stream = _beam_hum_stream
		_beam_hum_player.volume_db = -40.0
		_beam_hum_player.play()
		_beam_hum_tween = create_tween()
		_beam_hum_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_beam_hum_tween.tween_property(_beam_hum_player, "volume_db", target_db, 0.12)
	elif not was_active:
		if _beam_hum_tween != null and _beam_hum_tween.is_running():
			_beam_hum_tween.kill()
		_beam_hum_tween = create_tween()
		_beam_hum_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_beam_hum_tween.tween_property(_beam_hum_player, "volume_db", target_db, 0.10)
	elif _beam_hum_tween == null or not _beam_hum_tween.is_running():
		_beam_hum_player.volume_db = target_db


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
	_register_procedural_if_missing("sword_unsheathe", _synth_sword_unsheathe(rng))
	_register_procedural_if_missing("sword_sheathe", _synth_sword_sheathe(rng))
	_register_procedural_if_missing("heal", _synth_heal())
	_register_procedural_if_missing("arena_seal", _synth_arena_seal(rng))
	_register_procedural_if_missing("parry_clang", _synth_parry_clang(rng))


func _register_procedural_if_missing(key: String, stream: AudioStreamWAV) -> void:
	if not _sfx_cache.has(key) and stream != null:
		_sfx_cache[key] = stream


func _build_wav(
	samples: PackedFloat32Array,
	sample_rate: int = PROCEDURAL_SAMPLE_RATE,
	apply_edge_fade: bool = true
) -> AudioStreamWAV:
	var count: int = samples.size()
	var data := PackedByteArray()
	data.resize(count * 2)

	var edge_fade: int = mini(96, int(float(count) / 6.0)) if apply_edge_fade else 0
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
	var duration: float = 0.65
	var count: int = int(duration * PROCEDURAL_SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase: float = 0.0
	var brass_phase: float = 0.0
	var lp: float = 0.0

	for i: int in range(count):
		var t: float = float(i) / float(PROCEDURAL_SAMPLE_RATE)
		var progress: float = t / duration
		var base_freq: float = lerpf(112.0, 52.0, pow(progress, 0.80))
		var fm: float = sin(TAU * 24.0 * t) * 18.0
		phase += TAU * maxf(28.0, base_freq + fm) / float(PROCEDURAL_SAMPLE_RATE)
		var brass_freq: float = lerpf(82.41, 65.41, pow(progress, 0.65))
		brass_phase += TAU * brass_freq / float(PROCEDURAL_SAMPLE_RATE)
		var env: float = minf(1.0, progress * 11.0) * exp(-maxf(0.0, progress - 0.16) * 3.6)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.22)
		var low_brass: float = (sin(brass_phase) * 0.45 + sin(brass_phase * 2.0) * 0.30 + sin(brass_phase * 3.0) * 0.18)
		var growl: float = sin(phase) * 0.50 + sin(phase * 2.01) * 0.24 + lp * 0.38
		samples[i] = (growl * 0.62 + low_brass * 0.55) * env * 0.92

	# Subtle cathedral echo tail
	var delay_samples: int = int(0.11 * PROCEDURAL_SAMPLE_RATE)
	for i: int in range(delay_samples, count):
		samples[i] += samples[i - delay_samples] * 0.32

	return _build_wav(samples)


func _synth_parry_clang(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var duration: float = 0.28
	var count: int = int(duration * PROCEDURAL_SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase_a: float = 0.0
	var phase_b: float = 0.0
	var phase_c: float = 0.0
	var prev_noise: float = 0.0

	for i: int in range(count):
		var t: float = float(i) / float(PROCEDURAL_SAMPLE_RATE)
		var progress: float = t / duration
		var freq_a: float = lerpf(2180.0, 1960.0, pow(progress, 0.45))
		var freq_b: float = freq_a * 1.505
		var freq_c: float = freq_a * 2.38
		phase_a += TAU * freq_a / float(PROCEDURAL_SAMPLE_RATE)
		phase_b += TAU * freq_b / float(PROCEDURAL_SAMPLE_RATE)
		phase_c += TAU * freq_c / float(PROCEDURAL_SAMPLE_RATE)

		var raw: float = rng.randf_range(-1.0, 1.0)
		var transient: float = (raw - prev_noise * 0.85) * exp(-progress * 44.0) * 0.52
		prev_noise = raw

		var ring_env: float = minf(1.0, progress * 35.0) * exp(-progress * 5.8)
		var chime_env: float = minf(1.0, progress * 24.0) * exp(-progress * 4.2)
		var steel: float = (sin(phase_a) * 0.48 + sin(phase_b) * 0.32 + sin(phase_c) * 0.18) * ring_env
		var chime: float = (sin(TAU * 1318.51 * t) * 0.28 + sin(TAU * 2637.02 * t) * 0.16) * chime_env
		samples[i] = (steel + chime + transient) * 0.90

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


func _synth_sword_unsheathe(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var duration: float = 0.22
	var count: int = int(duration * PROCEDURAL_SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase_a: float = 0.0
	var phase_b: float = 0.0
	var phase_c: float = 0.0
	var prev_noise: float = 0.0

	for i: int in range(count):
		var t: float = float(i) / float(PROCEDURAL_SAMPLE_RATE)
		var progress: float = t / duration
		var freq: float = lerpf(1380.0, 2320.0, pow(progress, 0.55))
		phase_a += TAU * freq / float(PROCEDURAL_SAMPLE_RATE)
		phase_b += TAU * (freq * 1.94) / float(PROCEDURAL_SAMPLE_RATE)
		phase_c += TAU * (freq * 2.83) / float(PROCEDURAL_SAMPLE_RATE)

		var raw: float = rng.randf_range(-1.0, 1.0)
		var scrape: float = (raw - prev_noise * 0.82) * sin(PI * clampf(progress * 1.35, 0.0, 1.0)) * 0.34
		prev_noise = raw

		var ring_env: float = minf(1.0, progress * 14.0) * exp(-progress * 5.2)
		var steel: float = (sin(phase_a) * 0.48 + sin(phase_b) * 0.28 + sin(phase_c) * 0.14) * ring_env
		samples[i] = (steel + scrape * exp(-progress * 3.8)) * 0.82

	return _build_wav(samples)


func _synth_sword_sheathe(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var duration: float = 0.18
	var count: int = int(duration * PROCEDURAL_SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var lp: float = 0.0
	var phase_click: float = 0.0
	var phase_thud: float = 0.0

	for i: int in range(count):
		var t: float = float(i) / float(PROCEDURAL_SAMPLE_RATE)
		var progress: float = t / duration
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.24)
		var slide_env: float = sin(PI * clampf(progress / 0.55, 0.0, 1.0)) * (1.0 if progress < 0.55 else 0.0)
		var slide: float = lp * slide_env * 0.36

		var latch: float = 0.0
		if progress >= 0.40:
			var lt: float = (progress - 0.40) / 0.60
			phase_click += TAU * lerpf(820.0, 520.0, lt) / float(PROCEDURAL_SAMPLE_RATE)
			phase_thud += TAU * lerpf(210.0, 95.0, lt) / float(PROCEDURAL_SAMPLE_RATE)
			var click_env: float = exp(-lt * 12.5)
			var thud_env: float = exp(-lt * 9.5)
			latch = (sin(phase_click) * 0.42 + sin(phase_click * 2.18) * 0.18) * click_env + sin(phase_thud) * 0.45 * thud_env

		samples[i] = (slide + latch) * 0.84

	return _build_wav(samples)


func _synth_heal() -> AudioStreamWAV:
	var duration: float = 0.38
	var count: int = int(duration * PROCEDURAL_SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var notes: Array[float] = [587.33, 739.99, 880.0, 1174.66]

	for i: int in range(count):
		var t: float = float(i) / float(PROCEDURAL_SAMPLE_RATE)
		var shimmer: float = 1.0 + 0.10 * sin(TAU * 7.0 * t)
		var acc: float = 0.0
		for idx: int in range(notes.size()):
			var note_start: float = float(idx) * 0.042
			if t < note_start:
				continue
			var nt: float = t - note_start
			var env: float = minf(1.0, nt * 32.0) * exp(-nt * 6.4)
			var f: float = notes[idx]
			acc += (sin(TAU * f * nt) * 0.50 + sin(TAU * f * 2.0 * nt) * 0.22) * env
		samples[i] = acc * shimmer * 0.48

	return _build_wav(samples)


func _synth_arena_seal(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var duration: float = 0.42
	var count: int = int(duration * PROCEDURAL_SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase: float = 0.0
	var echo_phase: float = 0.0
	var lp: float = 0.0

	for i: int in range(count):
		var t: float = float(i) / float(PROCEDURAL_SAMPLE_RATE)
		var progress: float = t / duration
		var freq: float = lerpf(126.0, 36.0, pow(progress, 0.42))
		phase += TAU * freq / float(PROCEDURAL_SAMPLE_RATE)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.18)

		var impact: float = sin(phase) * exp(-progress * 5.8) * 0.85
		var stone_grit: float = lp * exp(-progress * 4.2) * 0.58
		var crack: float = rng.randf_range(-1.0, 1.0) * exp(-progress * 28.0) * 0.44

		var echo: float = 0.0
		if t >= 0.14:
			var et: float = (t - 0.14) / (duration - 0.14)
			echo_phase += TAU * lerpf(88.0, 34.0, et) / float(PROCEDURAL_SAMPLE_RATE)
			echo = (sin(echo_phase) * 0.42 + lp * 0.28) * exp(-et * 5.5) * 0.45

		samples[i] = (impact + stone_grit + crack + echo) * 0.90

	return _build_wav(samples)


func _synth_beam_hum() -> AudioStreamWAV:
	# Exact 1.0s buffer with integer frequencies for seamless click-free looping.
	var count: int = PROCEDURAL_SAMPLE_RATE
	var samples := PackedFloat32Array()
	samples.resize(count)

	for i: int in range(count):
		var t: float = float(i) / float(PROCEDURAL_SAMPLE_RATE)
		var lfo: float = 0.88 + 0.12 * sin(TAU * 3.0 * t)
		var hum: float = (
			sin(TAU * 110.0 * t) * 0.36
			+ sin(TAU * 220.0 * t) * 0.28
			+ sin(TAU * 330.0 * t) * 0.16
			+ sin(TAU * 440.0 * t) * 0.08
		)
		samples[i] = hum * lfo * 0.55

	var wav: AudioStreamWAV = _build_wav(samples, PROCEDURAL_SAMPLE_RATE, false)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = count
	return wav


func _on_music_finished(player: AudioStreamPlayer) -> void:
	if _current_track != "" and player == _active_music_player and player.stream != null:
		player.play()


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


func _get_target_beam_hum_db() -> float:
	if sfx_volume <= 0.001:
		return -80.0
	return linear_to_db(sfx_volume) + BEAM_HUM_ATTENUATION_DB


func _apply_music_volume() -> void:
	if is_instance_valid(_active_music_player):
		_active_music_player.volume_db = _get_target_music_db()
	if is_instance_valid(_ambience_player):
		_ambience_player.volume_db = _get_target_ambience_db()


func _apply_beam_hum_volume() -> void:
	if not is_instance_valid(_beam_hum_player):
		return
	if sfx_volume <= 0.001:
		if _beam_hum_player.playing:
			_beam_hum_player.stop()
	elif _beam_hum_active and _beam_hum_player.playing:
		_beam_hum_player.volume_db = _get_target_beam_hum_db()

