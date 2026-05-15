APP_NAME      := Tunes2Tube
BUNDLE_ID     := dev.ericspencer.tunes2tube
VERSION       := 0.1.0
BUILD_NUMBER  := 1
BUILD_DIR     := build
APP_BUNDLE    := $(BUILD_DIR)/$(APP_NAME).app

.PHONY: all run build app clean test fmt

all: app

# Dev: run directly with SwiftUI's normal window (no .app bundle needed).
run:
	swift run -c release $(APP_NAME)

# Build the release binary.
build:
	swift build -c release --product $(APP_NAME)

# Assemble a redistributable .app bundle around the binary.
app: build
	@rm -rf "$(APP_BUNDLE)"
	@mkdir -p "$(APP_BUNDLE)/Contents/MacOS"
	@mkdir -p "$(APP_BUNDLE)/Contents/Resources"
	@cp "$$(swift build -c release --show-bin-path)/$(APP_NAME)" "$(APP_BUNDLE)/Contents/MacOS/$(APP_NAME)"
	@/usr/libexec/PlistBuddy -c "Clear dict" "$(APP_BUNDLE)/Contents/Info.plist" >/dev/null 2>&1 || true
	@/usr/libexec/PlistBuddy \
		-c "Add :CFBundleName string $(APP_NAME)" \
		-c "Add :CFBundleDisplayName string $(APP_NAME)" \
		-c "Add :CFBundleIdentifier string $(BUNDLE_ID)" \
		-c "Add :CFBundleVersion string $(BUILD_NUMBER)" \
		-c "Add :CFBundleShortVersionString string $(VERSION)" \
		-c "Add :CFBundleExecutable string $(APP_NAME)" \
		-c "Add :CFBundlePackageType string APPL" \
		-c "Add :CFBundleSupportedPlatforms array" \
		-c "Add :CFBundleSupportedPlatforms:0 string MacOSX" \
		-c "Add :LSMinimumSystemVersion string 13.0" \
		-c "Add :NSHighResolutionCapable bool true" \
		-c "Add :NSPrincipalClass string NSApplication" \
		-c "Add :NSHumanReadableCopyright string MIT licensed. github.com/EricSpencer00/tunes2tube-mac" \
		"$(APP_BUNDLE)/Contents/Info.plist"
	@codesign --force --deep --sign - "$(APP_BUNDLE)" >/dev/null 2>&1 || true
	@echo "Built $(APP_BUNDLE)"

test:
	swift test

clean:
	swift package clean
	rm -rf $(BUILD_DIR) .build
