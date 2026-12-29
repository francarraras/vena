BLOOD ?= blood
APP := target/Vena.app
BIN := $(APP)/Contents/MacOS/Vena
ICON := target/Vena.icns

.PHONY: all check run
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

run: all
	open $(APP)
