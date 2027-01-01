.PHONY: build test clean install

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
