# Call Recorder

A macOS desktop app that records phone calls from a POCO phone connected over USB.

## Features

- Phone connection status (model, Android/HyperOS version, serial number, battery) — `adb` is polled every 2 seconds.
- Manual start/stop recording with a button, plus a recording timer.
- Live audio level meter (RMS over the recorded PCM stream).
- Recordings list (date, duration, size) with in-app playback.
- Files are stored in `~/Music/PocoCallRecorder/*.mp3`.

## Requirements

- `adb` (`brew install android-platform-tools`)
- `scrcpy` (`brew install scrcpy`)
- `ffmpeg` (`brew install ffmpeg`)
- On the phone: Developer options → enable "USB debugging"; when the cable is plugged in, approve the debugging prompt and choose "File transfer".

## How it works

Recording is done through `scrcpy`:

```
scrcpy --no-video --no-control --no-playback \
  --audio-source=voice-call --audio-codec=raw --record=<tmp>.wav
```

`voice-call` (Android `VOICE_CALL`) captures both sides of the conversation directly from the phone's audio path — speakerphone is not needed. The source yields audio only during an active call: with no call in progress the stream is silent. Audio arrives as WAV (16-bit PCM LE, 48 kHz), so it can be read on the fly to drive the level meter; on stop, `ffmpeg` converts the file to MP3 at 96 kbps and the WAV is removed.

Root is not required: on the POCO X4 Pro 5G (Android 13, HyperOS) `AudioRecord` with the `VOICE_CALL` source opens for the shell user (adb).

## Building

```bash
make build      # SwiftPM release binary
make app        # build dist/Call Recorder.app (with the icon)
make icon       # regenerate the icon: icons/AppIcon-1024.png -> .build/AppIcon.icns
make run        # build the bundle and open it
make install    # copy to /Applications (and register with LaunchServices)
make snapshot   # render the UI to PNG (ImageRenderer, no screen capture)
```

## Icon

`icons/AppIcon-1024.png` is drawn by `Tools/generate_icon.swift` (CoreGraphics, no external dependencies): a dark blue squircle with a red record disc and a white waveform. `make icon` turns the PNG into a `.icns` (sips + iconutil), and `make app` copies it to `Contents/Resources/AppIcon.icns`.

## Debug modes

- `--selftest <seconds>` — record for N seconds, stop, convert, print the result.
- `--snapshot <path> [recording|idle|disconnected]` — render the UI to a PNG using mock data (no phone needed).

Log: `~/Library/Application Support/PocoCallRecorder/debug.log`.
