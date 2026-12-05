extends Node
## Звук игры: шины Music и SFX, пул голосов для эффектов, музыка с плавной сменой треков,
## джинглы с приглушением музыки. Звуки и музыка генерируются tools/gen_audio.py.
##
## Громкость — из Settings (music_volume, sfx_volume, music_enabled); после изменения
## настроек вызвать apply_volumes().

const SFX_DIR := "res://assets/audio/sfx/"
const MUSIC_DIR := "res://assets/audio/music/"
## Явный список: в собранной игре перебор папки res:// не видит исходных .wav.
const SFX_NAMES := [
	"paddle", "wall", "brick_hit", "brick_break_1", "brick_break_2", "brick_break_3", "metal", "gold", "explosion", "discharge",
	"reveal", "launch", "ball_lost", "life_lost", "capsule", "bonus_good", "bonus_bad",
	"laser", "laser_hit", "net", "warp", "drop", "multi", "extra_life", "bonus_end", "ui_click", "ui_move",
]
## Звуки с несколькими вариантами: play("brick_break") берёт случайный из brick_break_1…3.
const VARIANTS := {"brick_break": 3}
## Зацикленные треки уровней (чередуются по номеру уровня).
const LEVEL_TRACKS := ["neon_drive", "grid_runner", "chrome_pulse", "night_express", "overdrive"]
const VOICES := 16
## Один и тот же звук не чаще, чем раз в столько секунд (цепочки взрывов не «оглушают»).
const DEFAULT_MIN_INTERVAL := 0.03
## На сколько дБ приглушается музыка во время джингла и на паузе.
const DUCK_DB := -14.0
const PAUSE_DB := -10.0

var _sfx := {}
var _players: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _last_played := {}
var _music: Array[AudioStreamPlayer] = []
var _music_active := 0
var _music_name := ""
var _jingle: AudioStreamPlayer
var _duck := 0.0         # текущее приглушение, дБ
var _duck_target := 0.0
var _duck_until := 0.0   # до какого момента (с) держать приглушение джингла
var _paused_duck := false
var _music_pitch := 1.0
var _music_pitch_target := 1.0
var _fade_in := 1.0      # 0…1 — плавное появление нового трека
var _fade_speed := 1.0
## Затухание каждого из двух музыкальных плееров (Tween или null). Перед новым треком на плеере
## его незаконченное затухание отменяется — иначе отложенная остановка глушила новую музыку.
var _fades: Array = [null, null]
## Где играет текущий трек (с) — чтобы продолжить с того же места, если звук пропал.
var _music_pos := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_buses()
	for n in SFX_NAMES:
		_sfx[n] = load(SFX_DIR + n + ".wav")
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = &"SFX"
		add_child(p)
		_players.append(p)
	for i in 2:
		var m := AudioStreamPlayer.new()
		m.bus = &"Music"
		add_child(m)
		_music.append(m)
	_jingle = AudioStreamPlayer.new()
	_jingle.bus = &"Jingle"
	add_child(_jingle)
	apply_volumes()


func _setup_buses() -> void:
	# Лимитер на общей шине: взрыв поверх музыки не перегружает выход.
	var master := AudioServer.get_bus_index(&"Master")
	if AudioServer.get_bus_effect_count(master) == 0:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -1.0
		AudioServer.add_bus_effect(master, lim)
	for bus_name in ["Music", "SFX", "Jingle"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, &"Master")


func _exit_tree() -> void:
	# Остановить и отпустить потоки, иначе при выходе остаются «занятые» ресурсы.
	for p in _players + _music + [_jingle]:
		p.stop()
		p.stream = null
	_sfx.clear()


func apply_volumes() -> void:
	var music_db := linear_to_db(maxf(Settings.music_volume, 0.0001))
	var sfx_db := linear_to_db(maxf(Settings.sfx_volume, 0.0001))
	_set_bus(&"Music", music_db - 6.0, not Settings.music_enabled or Settings.music_volume <= 0.0)
	_set_bus(&"Jingle", music_db - 4.0, not Settings.music_enabled or Settings.music_volume <= 0.0)
	_set_bus(&"SFX", sfx_db, Settings.sfx_volume <= 0.0)


func _set_bus(bus_name: StringName, db: float, mute: bool) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx >= 0:
		AudioServer.set_bus_volume_db(idx, db)
		AudioServer.set_bus_mute(idx, mute)


## Сыграть эффект. pitch — высота (1 — исходная), лёгкий случайный разброс добавляется сам.
func play(sfx_name: String, pitch := 1.0, volume_db := 0.0, min_interval := DEFAULT_MIN_INTERVAL) -> void:
	var file_name := sfx_name
	if VARIANTS.has(sfx_name):
		file_name = "%s_%d" % [sfx_name, randi_range(1, VARIANTS[sfx_name])]
	var stream: AudioStream = _sfx.get(file_name)
	if stream == null:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_last_played.get(sfx_name, -1.0)) < min_interval:
		return
	_last_played[sfx_name] = now
	var p := _free_voice()
	p.stream = stream
	p.pitch_scale = pitch * randf_range(0.97, 1.03)
	p.volume_db = volume_db
	p.play()


func _free_voice() -> AudioStreamPlayer:
	for i in VOICES:
		var p := _players[(_next_voice + i) % VOICES]
		if not p.playing:
			_next_voice = (_next_voice + i + 1) % VOICES
			return p
	# Все заняты — перебиваем самый старый по кругу.
	var p := _players[_next_voice]
	_next_voice = (_next_voice + 1) % VOICES
	return p


## Музыка уровня по его номеру (с 1).
func play_level_music(level_number: int) -> void:
	play_music(LEVEL_TRACKS[(level_number - 1) % LEVEL_TRACKS.size()])


## Включить зацикленный трек; тот же трек не перезапускается. fade — секунды на смену.
func play_music(track: String, fade := 1.2) -> void:
	_duck_until = 0.0
	if track == _music_name and _music[_music_active].playing:
		return
	var stream: AudioStreamWAV = load(MUSIC_DIR + track + ".wav")
	if stream == null:
		return
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = int(stream.get_length() * stream.mix_rate)
	var old_index := _music_active
	_music_active = 1 - _music_active
	_cancel_fade(_music_active)
	var cur := _music[_music_active]
	cur.stream = stream
	cur.volume_db = -60.0
	cur.play()
	_music_name = track
	_music_pos = 0.0
	_fade_in = 0.0
	_fade_speed = 1.0 / maxf(fade, 0.01)
	# Старый трек затухает отдельно.
	_fade_out(old_index, fade)


func stop_music(fade := 1.0) -> void:
	_music_name = ""
	_fade_out(_music_active, fade)


func _cancel_fade(index: int) -> void:
	var tw: Tween = _fades[index]
	if tw and tw.is_valid():
		tw.kill()
	_fades[index] = null


## Плавно заглушить плеер index и остановить его — если к тому времени он не стал снова нужен.
func _fade_out(index: int, fade: float) -> void:
	_cancel_fade(index)
	var p := _music[index]
	if not p.playing:
		return
	var tw := create_tween()
	tw.tween_property(p, "volume_db", -60.0, fade)
	tw.tween_callback(func() -> void:
		if index != _music_active or _music_name == "":
			p.stop()
		_fades[index] = null)
	_fades[index] = tw


## Короткая мелодия (прохождение уровня, конец игры); музыка на это время приглушается.
func play_jingle(jingle_name: String, stop_after := false) -> void:
	var stream: AudioStream = load(MUSIC_DIR + jingle_name + ".wav")
	if stream == null:
		return
	_jingle.stream = stream
	_jingle.play()
	if stop_after:
		stop_music(0.6)
	else:
		_duck_until = Time.get_ticks_msec() / 1000.0 + stream.get_length()


## Приглушение музыки на паузе.
func set_paused(paused: bool) -> void:
	_paused_duck = paused


## Темп/высота музыки: замедление шарика — ниже и медленнее, ускорение — выше и быстрее.
func set_music_pitch(pitch: float) -> void:
	_music_pitch_target = pitch


func _process(delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	_duck_target = 0.0
	if now < _duck_until:
		_duck_target = DUCK_DB
	if _paused_duck:
		_duck_target = minf(_duck_target, PAUSE_DB)
	_duck = move_toward(_duck, _duck_target, delta * 40.0)
	_fade_in = minf(1.0, _fade_in + delta * _fade_speed)
	_music_pitch = move_toward(_music_pitch, _music_pitch_target, delta * 0.15)
	var cur := _music[_music_active]
	if cur.playing:
		cur.volume_db = _duck + linear_to_db(maxf(_fade_in, 0.001))
		cur.pitch_scale = _music_pitch
		_music_pos = cur.get_playback_position()
	elif _music_name != "" and cur.stream:
		# Трек должен звучать, но не играет (например, на телефоне сбился вывод звука
		# после сворачивания) — продолжаем с того же места.
		cur.play(_music_pos)


func _notification(what: int) -> void:
	# Вернулись из фона (Android) — заново применить громкости шин; пропавшую музыку
	# перезапустит _process.
	if what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		apply_volumes()
