extends Node

const MUSIC_TRACKS := {
	"menu": "res://assets/audio/music/unveil_theme.ogg",
	"level": "res://assets/audio/music/unveil_theme.ogg",
	"fase_1": "res://assets/audio/music/unveil_theme.ogg",
	"fase_2": "res://assets/audio/music/fase2_catacombs.wav",
	"fase_3": "res://assets/audio/music/fase3_sanctum.wav",
	"boss": "res://assets/audio/music/boss_dark_souls.wav",
}

const SFX_PATHS := {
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

const SFX_POOL_SIZE := 8

var music_volume: float = 0.65:
	set(value):
		music_volume = clampf(value, 0.0, 1.0)
		_apply_music_volume()

var sfx_volume: float = 0.85:
	set(value):
		sfx_volume = clampf(value, 0.0, 1.0)

var _music_player: AudioStreamPlayer
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_cache: Dictionary = {}
var _music_cache: Dictionary = {}
var _current_track: String = ""
var _music_tween: Tween = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MusicPlayer"
	add_child(_music_player)
	_music_player.finished.connect(_on_music_finished)

	for i in range(SFX_POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.name = "SFXPlayer_%d" % i
		add_child(player)
		_sfx_players.append(player)

	_preload_sfx()
	_apply_music_volume()


func _preload_sfx() -> void:
	for key in SFX_PATHS:
		var path: String = SFX_PATHS[key]
		if ResourceLoader.exists(path):
			_sfx_cache[key] = load(path)


func play_sfx(sfx_name: String, volume_offset_db: float = 0.0, pitch_variance: float = 0.06) -> void:
	if sfx_volume <= 0.001:
		return
	var stream: AudioStream = _sfx_cache.get(sfx_name, null)
	if stream == null:
		return

	var player := _get_available_sfx_player()
	player.stream = stream
	player.volume_db = linear_to_db(sfx_volume) + volume_offset_db
	player.pitch_scale = randf_range(1.0 - pitch_variance, 1.0 + pitch_variance) if pitch_variance > 0.0 else 1.0
	player.play()


func play_music(track_name: String, fade_duration: float = 0.6) -> void:
	if track_name == _current_track and _music_player.playing:
		return
	if not MUSIC_TRACKS.has(track_name):
		return

	var path: String = MUSIC_TRACKS[track_name]
	if not ResourceLoader.exists(path):
		return

	var stream: AudioStream = _music_cache.get(track_name, null)
	if stream == null:
		stream = load(path)
		if stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true
		elif stream is AudioStreamWAV:
			var wav: AudioStreamWAV = stream as AudioStreamWAV
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			var total_frames: int = int(round(wav.get_length() * float(wav.mix_rate)))
			if total_frames > 0:
				wav.loop_end = total_frames
		_music_cache[track_name] = stream

	_current_track = track_name
	var target_db := _get_target_music_db()

	if _music_tween and _music_tween.is_running():
		_music_tween.kill()

	if _music_player.playing and fade_duration > 0.0:
		_music_tween = create_tween()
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
			_music_tween.tween_property(_music_player, "volume_db", target_db, fade_duration)


func stop_music(fade_duration: float = 0.4) -> void:
	_current_track = ""
	if not _music_player.playing:
		return
	if _music_tween and _music_tween.is_running():
		_music_tween.kill()
	if fade_duration > 0.0:
		_music_tween = create_tween()
		_music_tween.tween_property(_music_player, "volume_db", -40.0, fade_duration)
		_music_tween.tween_callback(_music_player.stop)
	else:
		_music_player.stop()


func _on_music_finished() -> void:
	if _current_track != "" and _music_player.stream != null:
		_music_player.play()


func _get_available_sfx_player() -> AudioStreamPlayer:
	for player in _sfx_players:
		if not player.playing:
			return player
	return _sfx_players[0]


func _get_target_music_db() -> float:
	if music_volume <= 0.001:
		return -80.0
	return linear_to_db(music_volume) - 6.0


func _apply_music_volume() -> void:
	if is_instance_valid(_music_player):
		_music_player.volume_db = _get_target_music_db()
