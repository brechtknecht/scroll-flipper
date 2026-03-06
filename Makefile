APP_NAME    = ScrollFlipper
BUNDLE      = $(APP_NAME).app
BINARY      = scroll-flipper
CONTENTS    = $(BUNDLE)/Contents
MACOS_DIR   = $(CONTENTS)/MacOS
INSTALL_DIR = /Applications
PLIST_NAME  = com.local.scroll-flipper.plist
PLIST_DIR   = $(HOME)/Library/LaunchAgents
MIN_MACOS   = 14.0

.PHONY: build clean install uninstall

build:
	mkdir -p $(MACOS_DIR)
	swiftc -O main.swift -o $(MACOS_DIR)/$(BINARY) \
		-target arm64-apple-macosx$(MIN_MACOS)
	cp Info.plist $(CONTENTS)/Info.plist
	codesign --force --sign - $(BUNDLE)
	@echo "Built $(BUNDLE) (macOS $(MIN_MACOS)+, arm64)"

clean:
	rm -rf $(BUNDLE)

install: build
	cp -R $(BUNDLE) $(INSTALL_DIR)/$(BUNDLE)
	@echo "Installed to $(INSTALL_DIR)/$(BUNDLE)"

uninstall:
	-launchctl bootout gui/$$(id -u) $(PLIST_DIR)/$(PLIST_NAME) 2>/dev/null
	-rm -f $(PLIST_DIR)/$(PLIST_NAME)
	-rm -rf $(INSTALL_DIR)/$(BUNDLE)
	@echo "Uninstalled."
