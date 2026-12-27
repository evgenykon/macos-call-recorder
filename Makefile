SWIFT ?= swift
BIN := .build/release/PocoCallRecorder
APP := dist/Call Recorder.app

.PHONY: build debug app run snapshot clean

build:
	$(SWIFT) build -c release

debug:
	$(SWIFT) build

app: build
	rm -rf "$(APP)"
	mkdir -p "$(APP)/Contents/MacOS"
	cp $(BIN) "$(APP)/Contents/MacOS/PocoCallRecorder"
	@printf '%s\n' \
		'<?xml version="1.0" encoding="UTF-8"?>' \
		'<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">' \
		'<plist version="1.0">' \
		'<dict>' \
		'	<key>CFBundleName</key><string>Call Recorder</string>' \
		'	<key>CFBundleDisplayName</key><string>Call Recorder</string>' \
		'	<key>CFBundleIdentifier</key><string>com.evgenykon.callrecorder</string>' \
		'	<key>CFBundleVersion</key><string>1.0</string>' \
		'	<key>CFBundleShortVersionString</key><string>1.0</string>' \
		'	<key>CFBundleExecutable</key><string>PocoCallRecorder</string>' \
		'	<key>CFBundlePackageType</key><string>APPL</string>' \
		'	<key>NSHighResolutionCapable</key><true/>' \
		'	<key>NSPrincipalClass</key><string>NSApplication</string>' \
		'</dict>' \
		'</plist>' > "$(APP)/Contents/Info.plist"
	@echo "App bundle: $(APP)"
	@echo "Run: open \"$(APP)\""

run: app
	open "$(APP)"

snapshot: build
	$(BIN) --snapshot /tmp/callrec_ui_recording.png recording
	$(BIN) --snapshot /tmp/callrec_ui_idle.png idle
	$(BIN) --snapshot /tmp/callrec_ui_disconnected.png disconnected

clean:
	rm -rf .build dist
