BLOOD ?= blood
APP := target/Vena.app
BIN := $(APP)/Contents/MacOS/Vena
ICON := target/Vena.icns
VERSION := $(shell plutil -extract CFBundleShortVersionString raw Info.plist)
ZIP := Vena-$(VERSION)-macos-arm64.zip

.PHONY: all check ui-check bench dist run
.DELETE_ON_ERROR:
all: $(BIN)

$(ICON): native/icon.m native/mark.h
	mkdir -p target/Vena.iconset
	xcrun clang -fobjc-arc -framework AppKit -Wall -Wextra -Werror native/icon.m -o target/icon
	target/icon target/Vena.iconset
	iconutil -c icns target/Vena.iconset -o $@

$(BIN): package.blood $(wildcard src/*.blood native/*) Info.plist $(ICON)
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources
	cp Info.plist $(APP)/Contents/
	cp $(ICON) $(APP)/Contents/Resources/
	$(BLOOD) build vena.main -o $@
	codesign --force --sign - $(APP)

check: all
	$(BLOOD) test --engine native
	$(BLOOD) check
	$(BLOOD) lint
	plutil -lint $(APP)/Contents/Info.plist
	codesign --verify --strict $(APP)
	/usr/bin/python3 tests/acceptance.py
	/usr/bin/python3 tests/reliability.py

target/VenaQA: package.blood $(wildcard src/*.blood native/*) tests/panel_driver.m tests/ui-check.sh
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

run: all
	open $(APP)
