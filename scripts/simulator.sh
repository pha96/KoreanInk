#!/bin/sh
# Build, test và chạy Hangeul Ink trên iPad Simulator.
#
#   ./scripts/simulator.sh list    # liệt kê iPad simulator có sẵn
#   ./scripts/simulator.sh test    # chạy unit test trên simulator
#   ./scripts/simulator.sh run     # build, cài và mở app trên simulator
#
# Chọn simulator cụ thể bằng biến môi trường SIMULATOR (tên hoặc UDID):
#   SIMULATOR="iPad Air 11-inch (M3)" ./scripts/simulator.sh run
set -eu

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
project_dir=$(CDPATH= cd -- "$script_dir/.." && pwd)
derived_data="$project_dir/.build/DerivedData"
bundle_id="com.koreanink.handwriting"
command=${1:-run}

if ! xcodebuild -version >/dev/null 2>&1; then
    echo "Không tìm thấy Xcode đầy đủ. Cài Xcode từ App Store rồi chạy:" >&2
    echo "  sudo xcode-select -s /Applications/Xcode.app/Contents/Developer" >&2
    exit 1
fi

list_ipads() {
    xcrun simctl list devices available | grep -E '^[[:space:]]+iPad' || true
}

resolve_udid() {
    if [ -n "${SIMULATOR:-}" ]; then
        match=$(list_ipads | grep -F -- "$SIMULATOR" | head -n 1)
    else
        # Ưu tiên simulator đang bật, nếu không lấy iPad Pro đầu tiên, rồi bất kỳ iPad nào.
        match=$(list_ipads | grep '(Booted)' | head -n 1)
        [ -n "$match" ] || match=$(list_ipads | grep 'iPad Pro' | head -n 1)
        [ -n "$match" ] || match=$(list_ipads | head -n 1)
    fi

    if [ -z "$match" ]; then
        echo "Không tìm thấy iPad simulator. Mở Xcode > Settings > Components để tải iOS Simulator runtime," >&2
        echo "hoặc tạo thiết bị trong Window > Devices and Simulators." >&2
        exit 1
    fi
    printf '%s\n' "$match" | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/'
}

case "$command" in
    list)
        list_ipads
        ;;
    test)
        udid=$(resolve_udid)
        echo "Chạy test trên simulator $udid"
        xcodebuild \
            -project "$project_dir/KoreanInk.xcodeproj" \
            -scheme KoreanInk \
            -configuration Debug \
            -destination "id=$udid" \
            -derivedDataPath "$derived_data" \
            CODE_SIGNING_ALLOWED=NO \
            test
        ;;
    run)
        udid=$(resolve_udid)
        echo "Build cho simulator $udid"
        xcodebuild \
            -project "$project_dir/KoreanInk.xcodeproj" \
            -scheme KoreanInk \
            -configuration Debug \
            -destination "id=$udid" \
            -derivedDataPath "$derived_data" \
            CODE_SIGNING_ALLOWED=NO \
            build

        app_path="$derived_data/Build/Products/Debug-iphonesimulator/KoreanInk.app"
        xcrun simctl boot "$udid" 2>/dev/null || true
        open -a Simulator --args -CurrentDeviceUDID "$udid"
        xcrun simctl bootstatus "$udid" -b >/dev/null
        xcrun simctl install "$udid" "$app_path"
        xcrun simctl launch "$udid" "$bundle_id"
        ;;
    *)
        echo "Cách dùng: $0 [list|test|run]" >&2
        exit 2
        ;;
esac
