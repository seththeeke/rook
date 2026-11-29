SHELL := /bin/bash
SCHEME := Rook
PROJECT := Rook.xcodeproj
SIMULATOR ?= iPhone 16 Pro
DESTINATION := platform=iOS Simulator,name=$(SIMULATOR)
# UI tests expect a signed-out install, so they run on their own simulator that is erased each run.
TEST_SIMULATOR := Rook Tests
TEST_DEVICE_TYPE := com.apple.CoreSimulator.SimDeviceType.iPhone-16-Pro
BUILD_DIR := build
RESULT_BUNDLE := $(BUILD_DIR)/RookTests.xcresult
# Amplify's dependency smithy-swift ships an SPM build plugin; Xcode asks to trust it once in the UI,
# and command-line builds need these flags instead. Simulator builds are signed locally (see project.yml)
# so Keychain entitlements are present; never pass CODE_SIGNING_ALLOWED=NO or sign-in breaks.
XCODE_FLAGS := -skipPackagePluginValidation -skipMacroValidation
# Release builds: every archive gets a unique, increasing build number (CFBundleVersion for the app and
# its widget extension). The version (MARKETING_VERSION) lives in Config/Base.xcconfig.
# Evaluated once (`:=`), so the archive and the messages agree; override with `make upload BUILD_NUMBER=…`.
ifndef BUILD_NUMBER
BUILD_NUMBER := $(shell date +%Y%m%d%H%M)
endif
ARCHIVE := $(BUILD_DIR)/Rook.xcarchive
EXPORT_DIR := $(BUILD_DIR)/export
EXPORT_OPTIONS := Config/ExportOptions.plist

.PHONY: help generate test test-kit test-app uitest build lint clean open release-check archive export upload

help:
	@echo "make generate   Generate Rook.xcodeproj from project.yml (XcodeGen)"
	@echo "make test       RookKit (swift test) + app unit & UI tests on $(SIMULATOR)"
	@echo "make test-kit   RookKit tests only (fast, no simulator)"
	@echo "make build      Debug build for the simulator"
	@echo "make lint       Brand check (no 'repwise' in user-facing code)"
	@echo "make open       Generate and open in Xcode"
	@echo "make release-check  Release build for the simulator (compiles Release; no signing)"
	@echo "make archive    Release archive for the App Store (build number = BUILD_NUMBER, default a timestamp)"
	@echo "make export     archive + .ipa in $(EXPORT_DIR) (no upload)"
	@echo "make upload     archive + upload to App Store Connect -> TestFlight (uses Xcode's signed-in account)"

generate:
	@command -v xcodegen >/dev/null || { echo "Install XcodeGen: brew install xcodegen"; exit 1; }
	xcodegen generate --use-cache --quiet  # only rewrites the project when project.yml changes

test: lint test-kit test-app

test-kit:
	cd RookKit && swift test --enable-code-coverage
	python3 scripts/check-coverage.py "$$(cd RookKit && swift test --show-codecov-path)"

test-app: generate
	rm -rf $(RESULT_BUNDLE)
	@xcrun simctl list devices | grep -q "$(TEST_SIMULATOR) (" || xcrun simctl create "$(TEST_SIMULATOR)" $(TEST_DEVICE_TYPE) >/dev/null
	@xcrun simctl shutdown "$(TEST_SIMULATOR)" >/dev/null 2>&1 || true
	@xcrun simctl erase "$(TEST_SIMULATOR)"
	xcodebuild test -project $(PROJECT) -scheme $(SCHEME) \
		-destination 'platform=iOS Simulator,name=$(TEST_SIMULATOR)' -resultBundlePath $(RESULT_BUNDLE) \
		$(XCODE_FLAGS) -quiet
	@xcrun xccov view --report --only-targets $(RESULT_BUNDLE) || true

build: generate
	xcodebuild build -project $(PROJECT) -scheme $(SCHEME) -destination '$(DESTINATION)' \
		$(XCODE_FLAGS) -quiet

# Fails if the old brand appears anywhere in the app source or config.
lint:
	@if grep -rniI "repwise" --exclude-dir=build --exclude-dir=.build \
		--exclude-dir='*.xcodeproj' --exclude=Makefile --exclude=README.md . ; then \
		echo "error: 'repwise' found above — Rook must not ship Repwise branding."; exit 1; \
	else echo "brand check: ok"; fi

open: generate
	open $(PROJECT)

clean:
	rm -rf $(BUILD_DIR) $(PROJECT) RookKit/.build

# --- Release ------------------------------------------------------------------------------------
# Signing is automatic: the first archive creates the team's Apple Distribution certificate if this
# Mac doesn't have one (Xcode -> Settings -> Accounts must be signed in to the team).

release-check: generate
	xcodebuild build -project $(PROJECT) -scheme $(SCHEME) -configuration Release \
		-destination 'generic/platform=iOS Simulator' $(XCODE_FLAGS) -quiet

archive: lint test-kit generate
	rm -rf $(ARCHIVE)
	xcodebuild archive -project $(PROJECT) -scheme $(SCHEME) -configuration Release \
		-destination 'generic/platform=iOS' -archivePath $(ARCHIVE) \
		CURRENT_PROJECT_VERSION=$(BUILD_NUMBER) -allowProvisioningUpdates $(XCODE_FLAGS) -quiet
	@echo "Archived $$(/usr/libexec/PlistBuddy -c 'Print :ApplicationProperties:CFBundleShortVersionString' $(ARCHIVE)/Info.plist) ($(BUILD_NUMBER)) -> $(ARCHIVE)"

export: archive
	rm -rf $(EXPORT_DIR) && mkdir -p $(EXPORT_DIR)
	cp $(EXPORT_OPTIONS) $(BUILD_DIR)/ExportOptions-local.plist
	plutil -replace destination -string export $(BUILD_DIR)/ExportOptions-local.plist
	xcodebuild -exportArchive -archivePath $(ARCHIVE) -exportPath $(EXPORT_DIR) \
		-exportOptionsPlist $(BUILD_DIR)/ExportOptions-local.plist -allowProvisioningUpdates
	@ls -1 $(EXPORT_DIR)/*.ipa

upload: archive
	rm -rf $(EXPORT_DIR) && mkdir -p $(EXPORT_DIR)
	xcodebuild -exportArchive -archivePath $(ARCHIVE) -exportPath $(EXPORT_DIR) \
		-exportOptionsPlist $(EXPORT_OPTIONS) -allowProvisioningUpdates
	@echo "Uploaded build $(BUILD_NUMBER). It appears in TestFlight (Rook Team) once App Store Connect finishes processing (~10-30 min)."
