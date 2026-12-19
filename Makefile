.PHONY: configure project test mac-build mac-run mac-install sim-list sim-test sim-run

configure:
	./scripts/configure-secrets.sh

project:
	xcodegen generate --spec project.yml

# Command Line Tools (không có Xcode) không tự nạp plugin macro của Swift Testing,
# nên phải chỉ đường dẫn plugin; với Xcode đầy đủ thư mục này không tồn tại và cờ được bỏ qua.
TESTING_PLUGINS := $(shell xcode-select -p)/usr/lib/swift/host/plugins/testing
SWIFT_TEST_FLAGS := $(if $(wildcard $(TESTING_PLUGINS)),-Xswiftc -plugin-path -Xswiftc $(TESTING_PLUGINS))

test:
	swift test $(SWIFT_TEST_FLAGS)

# App macOS native. Kéo cửa sổ sang màn hình iPad (Sidecar) để viết bằng Apple Pencil.
MAC_APP := .build/DerivedData/Build/Products/Debug/Hangeul Ink.app

mac-build:
	xcodebuild -project KoreanInk.xcodeproj -scheme KoreanInkMac -configuration Debug \
		-destination 'platform=macOS' -derivedDataPath .build/DerivedData build

mac-run: mac-build
	open "$(MAC_APP)"

# Cài app vào /Applications để mở bằng icon (Launchpad, Spotlight, Dock) như app thường.
# Mặc định build Release: tối ưu và không nhúng API key từ .env (nhập key một lần trong nút bánh răng).
# `make mac-install CONFIG=Debug` nếu muốn bản cài dùng luôn key trong .env.
CONFIG ?= Release
INSTALL_DIR ?= /Applications

mac-install:
	xcodebuild -project KoreanInk.xcodeproj -scheme KoreanInkMac -configuration $(CONFIG) \
		-destination 'platform=macOS' -derivedDataPath .build/DerivedData build
	rm -rf "$(INSTALL_DIR)/Hangeul Ink.app"
	ditto ".build/DerivedData/Build/Products/$(CONFIG)/Hangeul Ink.app" "$(INSTALL_DIR)/Hangeul Ink.app"
	@echo "Đã cài: $(INSTALL_DIR)/Hangeul Ink.app"

sim-list:
	./scripts/simulator.sh list

sim-test:
	./scripts/simulator.sh test

sim-run:
	./scripts/simulator.sh run
