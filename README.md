# Neon Breaker

Арканоид в стиле неонового киберпанка. Godot 4.7 + GDScript, Windows → Android.
Правила, числа и архитектура — в [docs/GDD.md](docs/GDD.md).

## Запуск

1. Установить Godot 4.7 (стандартная версия, не .NET): `winget install GodotEngine.GodotEngine`
2. Открыть Godot → Import → выбрать `project.godot` в этой папке.
3. F5 — запуск.

## Управление

| | |
|---|---|
| Мышь / ← → / A D / стик / палец | движение планки |
| ЛКМ / Пробел / Enter / тап | запуск |
| Esc / P | пауза |
| M | музыка вкл/выкл |
| F3 | диагностика ввода (какое устройство управляет планкой) |
| F11 | полный экран |

## Инструменты

Путь к Godot (консольная версия) удобно положить в переменную: `$g = "<путь>\Godot_v4.7.2-stable_win64_console.exe"`.

| Команда | Что делает |
|---|---|
| `& $g --headless --path . --script res://tools/sim_test.gd` | бот-автотест физики и проходимости уровней кампании без бонусов (`-- --level=<файл>` — один уровень, `--seeds=N`, `--verbose`, `--bonuses` — с бонусами и штрафами) |
| `& $g --headless --path . --script res://tools/level_format_test.gd` | тесты формата уровней и загрузчика |
| `& $g --headless --path . --script res://tools/sim_unit_test.gd` | модульные тесты правил кирпичей (взрыв, разряд, невидимые, металл) |
| `& $g --headless --path . --script res://tools/bonus_test.gd` | модульные тесты бонусов и штрафов |
| `& $g --headless --path . --script res://tools/leaderboard_test.gd` | тесты таблицы лидеров |
| `& $g --headless --path . --script res://tools/editor_flow_test.gd` | тест пути «конструктор → тест-игра → обратно» |
| `& $g --headless --path . --script res://tools/input_test.gd` | тест переключения устройства управления (мышь не перехватывает без движения) |
| `& $g --headless --path . --script res://tools/audio_test.gd` | тест музыки: быстрая смена треков и сбой вывода звука не оставляют тишину |
| `& $g --headless --path . --script res://tools/sticky_input_test.gd` | тест: «запуск» во время игры отпускает шарик с липкой планки |
| `& $g --headless --path . --script res://tools/shop_test.gd` | тесты магазина бесконечного режима (цены, улучшения, путь «итоги → магазин → сектор») |
| `& $g --headless --path . --script res://tools/endless_shop_test.gd -- --seed=1 --sectors=25` | экономика магазина: бот играет и покупает, видно, когда что доступно |
| `& $g --headless --path . --script res://tools/generator_test.gd` | тесты генератора бесконечного режима (`-- --print=N` — показать уровни 1…N) |
| `& $g --headless --path . --script res://tools/endless_test.gd -- --from=1 --to=40` | бот проходит сгенерированные уровни (`--seeds=N`) |
| `& $g --path . -- --autoplay` | демо-режим: планкой управляет бот |
| `& $g --path . -- --level=<файл>` | сыграть один уровень из файла |
| `& $g --path . -- --bonus-rain` | режим разработчика: капсулы всех бонусов и штрафов падают по очереди |
| `& $g --path . -- --endless=7` | бесконечный режим с заданным зерном (без числа — случайное) |
| `python tools/gen_sprites.py` | перегенерировать спрайты в `assets/sprites/` (нужен только numpy) |
| `python tools/gen_audio.py` | перегенерировать звуки и музыку в `assets/audio/` (numpy; `sfx` или `music` — только часть) |
| `& $g --path . res://tools/sprite_sheet.tscn` | превью-лист всех спрайтов |
| `& $g --path . res://tools/capsule_sheet.tscn` | превью-лист капсул бонусов и штрафов |
| `& $g --path . res://tools/phone_preview.tscn` | игра в окне телефона (узкая раскладка интерфейса) |
| `& $g --path . res://tools/card_preview.tscn` | все карточки интерфейса по очереди |
| `& $g --path . res://tools/menu_preview.tscn` | экраны меню, пауза, ввод имени, таблица (на временной таблице лидеров) |
| `& $g --path . res://tools/editor_preview.tscn` | конструктор: рисунок, параметры, проверка ботом (без сохранения) |
| `& $g --path . res://tools/campaign_sheet.tscn` | превью всей кампании: миниатюры 25 уровней |
| `& $g --path . res://tools/shop_preview.tscn` | превью магазина бесконечного режима |
| `& $g --path . res://tools/upgrade_icons_sheet.tscn` | лист значков улучшений магазина (крупно и в настоящем размере) |
| `& $g --path . -- --level=res://levels/test/polygon.json` | пробный уровень «Полигон»: все типы кирпичей, много бонусов |

## Сборка для Windows

1. Один раз — шаблоны экспорта Godot 4.7.2 в `%APPDATA%\Godot\export_templates\4.7.2.stable\`
   (редактор: «Редактор → Управление шаблонами экспорта → Загрузить»).
2. Сборка: `powershell -ExecutionPolicy Bypass -File tools\build_windows.ps1`
   → `build\windows\NeonBreaker.exe` (один файл, ресурсы внутри) и архив `build\NeonBreaker-<версия>-windows.zip`.

Игре нужен только этот exe; сохранения и настройки лежат в `%APPDATA%\Godot\app_userdata\Neon Breaker\`.
Значок генерируется вместе со спрайтами (`tools/gen_sprites.py` → `icon.png`, `icon.ico`).

## Сборка для Android

Один раз нужны (уже установлены на машине разработки):
- шаблоны экспорта Godot 4.7.2 (как для Windows);
- JDK 17: `winget install Microsoft.OpenJDK.17`;
- Android SDK в `%LOCALAPPDATA%\Android\Sdk`: Command-line Tools, затем
  `sdkmanager --sdk_root=<SDK> platform-tools "build-tools;35.0.0"` (принять лицензию Android SDK);
- в настройках редактора Godot («Редактор → Настройки редактора → Экспорт → Android»): путь к JDK, путь к SDK,
  отладочное хранилище ключей (`%APPDATA%\Godot\keystores\debug.keystore`, пользователь `androiddebugkey`, пароль `android`).

Сборка: `powershell -ExecutionPolicy Bypass -File tools\build_android.ps1` → `build\android\NeonBreaker.apk`
(отладочная подпись — для установки на свой телефон). С ключом `-Install` APK сразу ставится на телефон,
подключённый по USB с включённой «Отладкой по USB», и запускается.

Без кабеля: скопировать APK на телефон и открыть его (разрешить установку из этого источника).
Для Google Play понадобится своя подпись (release-хранилище ключей) и формат AAB — это отдельный шаг.

## Этапы

- [x] 0. Дизайн-документ
- [x] 1. Движок, каркас проекта, слой ввода
- [x] 2. Прототип геймплея
- [x] 3. Формат уровня и загрузчик
- [x] 4. Графика элементов (+ взрывные, невидимые и электрические кирпичи)
- [x] 5. Кирпичи, бонусы и штрафы
- [x] 6. Пробный уровень с HUD
- [x] 7. Звуки и музыка
- [x] 8. Меню, настройки, таблица лидеров, сохранения
- [x] 9. Конструктор уровней
- [x] 10. Кампания (25 уровней) + бот-автотест проходимости
- [x] 11. Бесконечный режим
- [x] 12. Сборка для Windows
- [x] 13. Порт на Android
