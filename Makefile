BLOOD ?= blood
BLOOD_ROOT ?= $(dir $(realpath $(shell command -v $(BLOOD))))
APP := target/Vena.app
BIN := $(APP)/Contents/MacOS/Vena
ICON := target/Vena.icns
VERSION := $(shell plutil -extract CFBundleShortVersionString raw Info.plist)
ZIP := Vena-$(VERSION)-macos-arm64.zip

SPARKLE_VERSION := 2.11.1
SPARKLE_ARCHIVE := target/Sparkle-$(SPARKLE_VERSION).tar.xz
SPARKLE_SHA256 := d1ab0b72bb04127d1bc3c530a65521a69399149c772d18937e4b5a18a73ade98
SPARKLE_SDK := target/sparkle
SPARKLE_FRAMEWORK := $(SPARKLE_SDK)/Sparkle.framework
SPARKLE_STAMP := $(SPARKLE_SDK)/.verified-$(SPARKLE_VERSION)
SPARKLE_HEADERS := target/include/Sparkle

.PHONY: all sparkle verify-sparkle check ui-check bench dist update-package run
.DELETE_ON_ERROR:
all: $(BIN)
	codesign --verify --deep --strict $(APP)

sparkle: $(SPARKLE_HEADERS)/Sparkle.h

$(SPARKLE_ARCHIVE):
	mkdir -p target
	curl -fsSL --proto '=https' -o $@ https://github.com/sparkle-project/Sparkle/releases/download/$(SPARKLE_VERSION)/$(notdir $@)

verify-sparkle: $(SPARKLE_ARCHIVE)
	printf '%s  %s\n' '$(SPARKLE_SHA256)' '$<' | shasum -a 256 -c -

$(SPARKLE_STAMP): $(SPARKLE_ARCHIVE) Makefile | verify-sparkle
	rm -rf $(SPARKLE_SDK)
	mkdir -p $(SPARKLE_SDK)
	tar -xf $< -C $(SPARKLE_SDK)
	codesign --verify --deep --strict $(SPARKLE_FRAMEWORK)
	touch $@

# Blood resolves includes within the package, not through framework symlinks.
$(SPARKLE_HEADERS)/Sparkle.h: $(SPARKLE_STAMP)
	rm -rf $(SPARKLE_HEADERS)
	mkdir -p $(SPARKLE_HEADERS)
	cp $(SPARKLE_FRAMEWORK)/Headers/*.h $(SPARKLE_HEADERS)/

$(ICON): native/icon.m native/mark.h
	mkdir -p target/Vena.iconset
	xcrun clang -fobjc-arc -framework AppKit -Wall -Wextra -Werror native/icon.m -o target/icon
	target/icon target/Vena.iconset
	iconutil -c icns target/Vena.iconset -o $@

$(BIN): Makefile package.blood $(wildcard src/*.blood native/*) Info.plist LICENSE $(ICON) $(SPARKLE_HEADERS)/Sparkle.h
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources/Blood $(APP)/Contents/Frameworks
	cp Info.plist $(APP)/Contents/
	cp $(ICON) LICENSE $(APP)/Contents/Resources/
	cd "$(BLOOD_ROOT)" && cp LICENSE THIRD-PARTY-NOTICES.md UNICODE-LICENSE.txt "$(CURDIR)/$(APP)/Contents/Resources/Blood/"
	cp $(SPARKLE_SDK)/LICENSE $(APP)/Contents/Resources/Sparkle-LICENSE.txt
	ditto $(SPARKLE_FRAMEWORK) $(APP)/Contents/Frameworks/Sparkle.framework
	$(BLOOD) build vena.main -o $@
	codesign --force --sign - $(APP)

check: all
	$(BLOOD) test --engine native
	$(BLOOD) check
	$(BLOOD) lint
	plutil -lint $(APP)/Contents/Info.plist
	/usr/bin/python3 tests/acceptance.py
	/usr/bin/python3 tests/reliability.py
	/usr/bin/python3 tests/triage.py

target/VenaQA: package.blood $(wildcard src/*.blood native/*) tests/panel_driver.m tests/ui-check.sh $(SPARKLE_HEADERS)/Sparkle.h
	BLOOD="$(BLOOD)" sh tests/ui-check.sh build

ui-check: target/VenaQA
	sh tests/ui-check.sh run
	/usr/bin/python3 tests/launch.py

bench: all
	$(BLOOD) bench --samples 9 --warmup-ms 10 --min-ms 15
	/usr/bin/python3 tests/bench.py

dist: check
	test "$$(lipo -archs $(BIN))" = arm64
	ditto -c -k --keepParent --norsrc $(APP) target/$(ZIP)
	cd target && shasum -a 256 $(ZIP) > $(ZIP).sha256

update-package: dist
	/usr/bin/python3 update-package.py target/$(ZIP)

run: all
	open $(APP)
