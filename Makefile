ARCHIVE := build/YubiGPG-Toggle.xcarchive
EXPORT_DIR := build/export
RELEASE_APP := $(EXPORT_DIR)/YubiGPG Toggle.app
RELEASE_ZIP := build/YubiGPG-Toggle.zip
# The keychain item that `xcrun notarytool store-credentials` created.
NOTARY_PROFILE := YubiGPGToggle

.PHONY: build test clean install package release

# Build number: commits in the history of HEAD (0 outside a git checkout).
# Commit: short hash, plus "-dirty" when there are uncommitted changes or new files,
# because Xcode also compiles new files that git does not track yet.
VERSION_SETTINGS = CURRENT_PROJECT_VERSION=$(or $(shell git rev-list --count HEAD),0) \
	GIT_COMMIT=$(shell git rev-parse --short HEAD)$(if $(shell git status --porcelain),-dirty)

build:
	xcodebuild build -scheme "YubiGPG Toggle" -destination "platform=macOS" $(VERSION_SETTINGS)

test:
	xcodebuild test -scheme YubiGPGToggleTests -destination "platform=macOS"

clean:
	xcodebuild clean -scheme "YubiGPG Toggle" -destination "platform=macOS"

# Builds into a staging folder first, so a failed build leaves the installed app alone.
install:
	set -e; staging=$$(mktemp -d); \
	xcodebuild install -scheme "YubiGPG Toggle" -configuration Release -destination "generic/platform=macOS" DSTROOT="$$staging" $(VERSION_SETTINGS); \
	pkill -U "$$(id -u)" -x "YubiGPG Toggle" || true; \
	while pgrep -U "$$(id -u)" -x "YubiGPG Toggle" >/dev/null; do sleep 0.2; done; \
	rm -rf "/Applications/YubiGPG Toggle.app"; \
	mv "$$staging/Applications/YubiGPG Toggle.app" /Applications/; \
	open "/Applications/YubiGPG Toggle.app"

# Signed with a Developer ID, but not notarized yet.
package:
	rm -rf $(ARCHIVE) $(EXPORT_DIR) $(RELEASE_ZIP)
	xcodebuild archive -scheme "YubiGPG Toggle" -configuration Release -destination "generic/platform=macOS" -archivePath $(ARCHIVE) $(VERSION_SETTINGS)
	xcodebuild -exportArchive -archivePath $(ARCHIVE) -exportPath $(EXPORT_DIR) -exportOptionsPlist ExportOptions.plist
	ditto -c -k --keepParent "$(RELEASE_APP)" $(RELEASE_ZIP)

# The zip is made again at the end, so that it holds the stapled app.
release: package
	xcrun notarytool submit $(RELEASE_ZIP) --keychain-profile $(NOTARY_PROFILE) --wait
	xcrun stapler staple "$(RELEASE_APP)"
	spctl --assess --type execute --verbose "$(RELEASE_APP)"
	ditto -c -k --keepParent "$(RELEASE_APP)" $(RELEASE_ZIP)
