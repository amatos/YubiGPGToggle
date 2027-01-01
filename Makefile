ARCHIVE := build/YubiGPG-Toggle.xcarchive
EXPORT_DIR := build/export
RELEASE_APP := $(EXPORT_DIR)/YubiGPG Toggle.app
RELEASE_ZIP := build/YubiGPG-Toggle.zip
# The keychain item that `xcrun notarytool store-credentials` created.
NOTARY_PROFILE := YubiGPGToggle

.PHONY: build test clean install package release

build:
	xcodebuild build -scheme "YubiGPG Toggle" -destination "platform=macOS"

test:
	xcodebuild test -scheme YubiGPGToggleTests -destination "platform=macOS"

clean:
	xcodebuild clean -scheme "YubiGPG Toggle" -destination "platform=macOS"

# Builds into a staging folder first, so a failed build leaves the installed app alone.
install:
	set -e; staging=$$(mktemp -d); \
	xcodebuild install -scheme "YubiGPG Toggle" -configuration Release -destination "generic/platform=macOS" DSTROOT="$$staging"; \
	pkill -U "$$(id -u)" -x "YubiGPG Toggle" || true; \
	while pgrep -U "$$(id -u)" -x "YubiGPG Toggle" >/dev/null; do sleep 0.2; done; \
	rm -rf "/Applications/YubiGPG Toggle.app"; \
	mv "$$staging/Applications/YubiGPG Toggle.app" /Applications/; \
	open "/Applications/YubiGPG Toggle.app"

# Signed with a Developer ID, but not notarized yet.
package:
	rm -rf $(ARCHIVE) $(EXPORT_DIR) $(RELEASE_ZIP)
	xcodebuild archive -scheme "YubiGPG Toggle" -configuration Release -destination "generic/platform=macOS" -archivePath $(ARCHIVE)
	xcodebuild -exportArchive -archivePath $(ARCHIVE) -exportPath $(EXPORT_DIR) -exportOptionsPlist ExportOptions.plist
	ditto -c -k --keepParent "$(RELEASE_APP)" $(RELEASE_ZIP)

# The zip is made again at the end, so that it holds the stapled app.
release: package
	xcrun notarytool submit $(RELEASE_ZIP) --keychain-profile $(NOTARY_PROFILE) --wait
	xcrun stapler staple "$(RELEASE_APP)"
	spctl --assess --type execute --verbose "$(RELEASE_APP)"
	ditto -c -k --keepParent "$(RELEASE_APP)" $(RELEASE_ZIP)
