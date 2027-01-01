ARCHIVE := build/YubiGPG-Toggle.xcarchive
EXPORT_DIR := build/export
RELEASE_APP := $(EXPORT_DIR)/YubiGPG Toggle.app
# Holds only the files to attach to the GitHub release: the zip and the appcast.
RELEASE_DIR := build/release
RELEASE_ZIP := $(RELEASE_DIR)/YubiGPG-Toggle.zip
REPO_URL := https://github.com/amatos/YubiGPGToggle
PACKAGES_DIR := build/SourcePackages
GENERATE_APPCAST := $(PACKAGES_DIR)/artifacts/sparkle/Sparkle/bin/generate_appcast
# The GitHub release tag, used in the appcast's download link.
RELEASE_TAG ?= v$$(plutil -extract CFBundleShortVersionString raw "$(RELEASE_APP)/Contents/Info.plist")
# The keychain item that `xcrun notarytool store-credentials` created.
NOTARY_PROFILE := YubiGPGToggle

.PHONY: build test clean install package release appcast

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
	rm -rf $(ARCHIVE) $(EXPORT_DIR) $(RELEASE_DIR)
	mkdir -p $(RELEASE_DIR)
	xcodebuild archive -scheme "YubiGPG Toggle" -configuration Release -destination "generic/platform=macOS" -archivePath $(ARCHIVE) -clonedSourcePackagesDirPath $(PACKAGES_DIR) $(VERSION_SETTINGS)
	xcodebuild -exportArchive -archivePath $(ARCHIVE) -exportPath $(EXPORT_DIR) -exportOptionsPlist ExportOptions.plist
	ditto -c -k --keepParent "$(RELEASE_APP)" $(RELEASE_ZIP)

# The zip is made again at the end, so that it holds the stapled app.
release: package
	xcrun notarytool submit $(RELEASE_ZIP) --keychain-profile $(NOTARY_PROFILE) --wait
	xcrun stapler staple "$(RELEASE_APP)"
	spctl --assess --type execute --verbose "$(RELEASE_APP)"
	ditto -c -k --keepParent "$(RELEASE_APP)" $(RELEASE_ZIP)
	$(MAKE) appcast

# Signs the zip with the Sparkle key in the login keychain.
# The download link only works if the GitHub release is tagged RELEASE_TAG.
appcast:
	$(GENERATE_APPCAST) --link $(REPO_URL) --download-url-prefix "$(REPO_URL)/releases/download/$(RELEASE_TAG)/" $(RELEASE_DIR)
	grep -q 'sparkle:edSignature=' $(RELEASE_DIR)/appcast.xml
