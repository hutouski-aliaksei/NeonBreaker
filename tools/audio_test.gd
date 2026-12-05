extends SceneTree
## Тест музыки: быстрая смена треков не должна оставлять игру в тишине.
## Сценарий ошибки: трек уровня → меню (старый плеер затухает 1,2 с и потом останавливается) →
## меньше чем через 1,2 с снова уровень — на том же плеере. Отложенная остановка глушила новый трек.
## Запуск:  godot --headless --path . --script res://tools/audio_test.gd

var _t := 0.0
var _step := 0
var _failures := 0
var _count := 0
var audio: Node


func _initialize() -> void:
	audio = root.get_node("Audio")


func _music_playing() -> bool:
	var p: AudioStreamPlayer = audio._music[audio._music_active]
	return p.playing


func _process(delta: float) -> bool:
	_t += delta
	match _step:
		0:
			audio.play_music("neon_drive")
			_step = 1
		1:
			if _t > 1.5:
				audio.play_music("menu_theme")        # вышли в меню
				_step = 2
		2:
			if _t > 1.9:
				audio.play_music("chrome_pulse")      # быстро вернулись в игру
				_step = 3
		3:
			if _t > 4.5:
				_check(_music_playing() and audio._music_name == "chrome_pulse", "после быстрой смены треков музыка играет")
				audio.play_jingle("level_clear", true)  # уровень пройден — музыка затихает
				_step = 4
		4:
			if _t > 4.8:
				audio.play_music("chrome_pulse")      # следующий уровень раньше, чем затихла старая
				_step = 5
		5:
			if _t > 7.0:
				_check(_music_playing(), "после джингла и быстрого старта уровня музыка играет")
				var p: AudioStreamPlayer = audio._music[audio._music_active]
				p.stop()                               # музыка «пропала» (сбой вывода звука)
				_step = 6
		6:
			if _t > 7.5:
				_check(_music_playing(), "пропавшая музыка сама перезапускается")
				print("ИТОГ: %s (%d проверок)" % ["OK" if _failures == 0 else "ПРОВАЛОВ: %d" % _failures, _count])
				quit(0 if _failures == 0 else 1)
	return false


func _check(ok: bool, what: String) -> void:
	_count += 1
	if not ok:
		_failures += 1
		print("ПРОВАЛ: ", what)
