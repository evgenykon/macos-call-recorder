# Call Recorder

Десктопное приложение для macOS: записывает звонки с телефона POCO, подключённого по USB.

## Что умеет

- Статус подключения телефона (модель, версия Android/HyperOS, серийник, заряд) — опрос `adb` каждые 2 секунды.
- Ручной старт/остановка записи кнопкой, таймер записи.
- Индикатор уровня звука в реальном времени (RMS по PCM-потоку записи).
- Список записей (дата, длительность, размер) с проигрыванием прямо в приложении.
- Файлы складываются в `~/Music/PocoCallRecorder/*.mp3`.

## Требования

- `adb` (`brew install android-platform-tools`)
- `scrcpy` (`brew install scrcpy`)
- `ffmpeg` (`brew install ffmpeg`)
- На телефоне: «Для разработчиков» → «Отладка по USB» включена, при подключении кабеля подтвердить отладку и выбрать «Передача файлов».

## Как это работает

Запись идёт через `scrcpy`:

```
scrcpy --no-video --no-control --no-playback \
  --audio-source=voice-call --audio-codec=raw --record=<tmp>.wav
```

`voice-call` (Android `VOICE_CALL`) пишет обе стороны разговора напрямую из аудиоконтура телефона — громкая связь не нужна. Источник не отдаёт звук вне активного звонка: пока никто не говорит/звонка нет, в потоке тишина. Аудио идёт как WAV (16 бит PCM LE, 48 кГц), поэтому его можно читать «на лету» и считать уровень сигнала; после остановки `ffmpeg` конвертирует файл в MP3 96 кбит/с, WAV удаляется.

Root не нужен: на POCO X4 Pro 5G (Android 13, HyperOS) `AudioRecord` с источником `VOICE_CALL` открывается от shell-пользователя (adb).

## Сборка

```bash
make build      # release-бинарь SwiftPM
make app        # собрать dist/Call Recorder.app (с иконкой)
make icon       # пересобрать иконку: icons/AppIcon-1024.png -> .build/AppIcon.icns
make run        # собрать бандл и открыть
make snapshot   # отрендерить UI в PNG (ImageRenderer, без скриншотов экрана)
```

## Иконка

`icons/AppIcon-1024.png` рисуется скриптом `Tools/generate_icon.swift` (CoreGraphics, без внешних зависимостей): тёмно-синий squircle, красный диск записи и белый waveform. `make icon` собирает из PNG `.icns` (sips + iconutil), `make app` кладёт его в `Contents/Resources/AppIcon.icns`.

Отладочные режимы бинаря:
- `--selftest <секунды>` — записать N секунд, остановить, сконвертировать, напечатать результат.
- `--snapshot <path> [recording|idle|disconnected]` — снимок UI в PNG.
- `--snapshot ...` использует фиктивные данные (без телефона).

Лог: `~/Library/Application Support/PocoCallRecorder/debug.log`.
