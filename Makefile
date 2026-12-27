SWIFT ?= swift
BIN := .build/release/PocoCallRecorder
APP := dist/Call Recorder.app
ICON_PNG := icons/AppIcon-1024.png
ICON_ICNS := .build/AppIcon.icns

.PHONY: build debug app icon run install snapshot clean

build:
	$(SWIFT) build -c release

icon: $(ICON_ICNS)

$(ICON_PNG): Tools/generate_icon.swift
	$(SWIFT) Tools/generate_icon.swift $(ICON_PNG)

$(ICON_ICNS): $(ICON_PNG)
	rm -rf .build/AppIcon.iconset
	mkdir -p .build/AppIcon.iconset
	@set -e; for s in 16 32 128 256 512; do \
		sips -z $$s $$s "$(ICON_PNG)" --out .build/AppIcon.iconset/icon_$${s}x$${s}.png >/dev/null; \
		d=$$((s * 2)); \
		sips -z $$d $$d "$(ICON_PNG)" --out .build/AppIcon.iconset/icon_$${s}x$${s}@2x.png >/dev/null; \
	done
	iconutil -c icns .build/AppIcon.iconset -o $(ICON_ICNS)

debug:
	$(SWIFT) build

app: build $(ICON_ICNS)
	rm -rf "$(APP)"
	mkdir -p "$(APP)/Contents/MacOS" "$(APP)/Contents/Resources"
	cp $(BIN) "$(APP)/Contents/MacOS/PocoCallRecorder"
	cp $(ICON_ICNS) "$(APP)/Contents/Resources/AppIcon.icns"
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
		'	<key>CFBundleIconFile</key><string>AppIcon</string>' \
		'	<key>CFBundlePackageType</key><string>APPL</string>' \
		'	<key>NSHighResolutionCapable</key><true/>' \
		'	<key>NSPrincipalClass</key><string>NSApplication</string>' \
		'</dict>' \
		'</plist>' > "$(APP)/Contents/Info.plist"
	@echo "App bundle: $(APP)"
	@echo "Run: open \"$(APP)\""

run: app
	open "$(APP)"

install: app
	rm -rf "/Applications/Call Recorder.app"
	cp -R "$(APP)" "/Applications/Call Recorder.app"
	codesign --force --deep -s - "/Applications/Call Recorder.app"
	/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "/Applications/Call Recorder.app"
	@echo "Installed: /Applications/Call Recorder.app"

snapshot: build
	$(BIN) --snapshot /tmp/callrec_ui_recording.png recording
	$(BIN) --snapshot /tmp/callrec_ui_idle.png idle
	$(BIN) --snapshot /tmp/callrec_ui_disconnected.png disconnected

clean:
	rm -rf .build dist
