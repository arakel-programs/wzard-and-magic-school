extends Node
# Autoload singleton named "Audio". Sounds are looked up by name:
#   res://audio/sfx/<name>.ogg / .wav / .mp3
#   res://audio/music/<name>.ogg / .wav / .mp3
# A missing file is simply skipped, so the game works with any subset of sounds.

const SFX_DIR := "res://audio/sfx/"
const MUSIC_DIR := "res://audio/music/"
const EXTENSIONS := ["ogg", "wav", "mp3"]
const SFX_POOL_SIZE := 12

var _cache := {}
var _sfx_players: Array[AudioStreamPlayer] = []
var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer
var _active_music: AudioStreamPlayer
var _current_track := ""
var _music_tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # keep playing while the game is paused
	_ensure_bus("Music")
	_ensure_bus("SFX")

	for i in SFX_POOL_SIZE:
		var player := AudioStreamPlayer.new()
		player.bus = "SFX"
		add_child(player)
		_sfx_players.append(player)

	_music_a = _make_music_player()
	_music_b = _make_music_player()
	_active_music = _music_a


# ---------- Sound effects ----------

## Plays a non-positional sound (player actions, UI).
func play(sound_name: String, volume_db := 0.0, pitch_variation := 0.05) -> void:
	var stream := _find_stream(SFX_DIR, sound_name)
	if stream == null:
		return
	for player in _sfx_players:
		if not player.playing:
			player.stream = stream
			player.volume_db = volume_db
			player.pitch_scale = 1.0 + randf_range(-pitch_variation, pitch_variation)
			player.play()
			return


## Plays a sound at a place in the world (it gets quieter with distance).
func play_at(sound_name: String, position: Vector3, volume_db := 0.0, pitch_variation := 0.05) -> void:
	var stream := _find_stream(SFX_DIR, sound_name)
	var scene := get_tree().current_scene
	if stream == null or scene == null:
		return
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.bus = "SFX"
	player.volume_db = volume_db
	player.pitch_scale = 1.0 + randf_range(-pitch_variation, pitch_variation)
	player.finished.connect(player.queue_free)
	scene.add_child(player)
	player.global_position = position
	player.play()


# ---------- Music ----------

## Crossfades to a track. An empty name fades the music out.
func play_music(track: String, fade := 1.0) -> void:
	if track == _current_track:
		return
	_current_track = track

	var stream: AudioStream = null
	if track != "":
		stream = _find_stream(MUSIC_DIR, track)

	var old := _active_music
	var incoming := _music_b if old == _music_a else _music_a

	if _music_tween:
		_music_tween.kill()
	_music_tween = create_tween()
	_music_tween.set_parallel(true)

	var has_tween := false
	if old.playing:
		_music_tween.tween_property(old, "volume_db", -60.0, fade)
		has_tween = true
	if stream:
		incoming.stream = stream
		incoming.volume_db = -60.0
		incoming.play()
		_music_tween.tween_property(incoming, "volume_db", 0.0, fade)
		_active_music = incoming
		has_tween = true

	if has_tween:
		_music_tween.chain().tween_callback(old.stop)
	else:
		_music_tween.kill()


func stop_music(fade := 1.0) -> void:
	play_music("", fade)


# ---------- Volume (0.0 to 1.0) for the "Music" and "SFX" buses ----------

func set_volume(bus_name: String, linear: float) -> void:
	var index := AudioServer.get_bus_index(bus_name)
	if index == -1:
		return
	AudioServer.set_bus_volume_db(index, linear_to_db(clampf(linear, 0.0001, 1.0)))
	AudioServer.set_bus_mute(index, linear <= 0.001)


func get_volume(bus_name: String) -> float:
	var index := AudioServer.get_bus_index(bus_name)
	if index == -1:
		return 1.0
	return db_to_linear(AudioServer.get_bus_volume_db(index))


# ---------- Internals ----------

func _ensure_bus(bus_name: String) -> void:
	if AudioServer.get_bus_index(bus_name) != -1:
		return
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, bus_name)
	AudioServer.set_bus_send(index, "Master")


func _make_music_player() -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = "Music"
	# Loop by restarting when the track ends (no import settings needed)
	player.finished.connect(_on_music_finished.bind(player))
	add_child(player)
	return player


func _on_music_finished(player: AudioStreamPlayer) -> void:
	if player == _active_music:
		player.play()


func _find_stream(folder: String, sound_name: String) -> AudioStream:
	var key := folder + sound_name
	if _cache.has(key):
		return _cache[key]
	var stream: AudioStream = null
	for extension in EXTENSIONS:
		var path := "%s%s.%s" % [folder, sound_name, extension]
		if ResourceLoader.exists(path):
			stream = load(path)
			break
	if stream == null and OS.is_debug_build():
		print("Audio: no file found for '%s' in %s" % [sound_name, folder])
	_cache[key] = stream
	return stream
