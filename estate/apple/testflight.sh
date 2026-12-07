#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Uploads the Binteca build of OnAir (io.binteca.onair) to App Store Connect for
# TestFlight (estate rule #69). Runs on the MacBook Pro build host.
#
#   estate/apple/testflight.sh <build-number> [ios|macos|all]
#
# The build number must be higher than every build App Store Connect already
# has for io.binteca.onair on that platform. Upload uses the Apple account
# signed in to Xcode; this script handles no credential.
#
# iOS:   builds the core (ios/scripts/build_core.sh device), generates the Xcode
#        project from ios/project.binteca.yml, archives and uploads.
# macOS: takes the OnAir.app that tools/package/make_dmg.sh built
#        (ONAIR_BUILD_DIR=build-release.noindex), gives it the estate bundle ID,
#        name and icon, signs it for the App Sandbox, wraps it in an Xcode
#        archive and uploads.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "${HERE}/../.." && pwd)"
TEAM="7H64C3G53A"
BUNDLE_ID="io.binteca.onair"
NAME="Binteca OnAir"
VERSION="$(grep -m1 'project(' "${ROOT}/CMakeLists.txt" | sed -E 's/.*VERSION ([0-9.]+).*/\1/')"
[[ "${VERSION}" =~ ^[0-9]+\.[0-9]+$ ]] && VERSION="${VERSION}.0"
OUT="${HERE}/build.noindex"   # .noindex keeps app bundles out of Spotlight (estate rule #29)

build="${1:-}"; what="${2:-all}"
if ! [[ "${build}" =~ ^[0-9]+$ ]]; then
    echo "usage: estate/apple/testflight.sh <build-number> [ios|macos|all]" >&2
    exit 2
fi
if [[ "$(uname -s)" != "Darwin" ]]; then
    echo "Apple builds run on the MacBook Pro build host." >&2
    exit 2
fi
mkdir -p "${OUT}"

upload() {   # archive export-dir
    rm -rf "$2"
    xcodebuild -exportArchive -archivePath "$1" -exportOptionsPlist "${HERE}/ExportOptions.plist" \
        -exportPath "$2" -allowProvisioningUpdates
}

ship_ios() {
    local archive="${OUT}/OnAir-iOS.xcarchive"
    export PATH="$(brew --prefix rustup)/bin:${HOME}/.cargo/bin:${PATH}"   # rustup's cargo: only rustup has the iOS target
    [[ -f "${ROOT}/ios/build/device.filelist" ]] || "${ROOT}/ios/scripts/build_core.sh" device
    (cd "${ROOT}/ios" && xcodegen generate --spec project.binteca.yml >/dev/null)
    rm -rf "${archive}"
    xcodebuild -project "${ROOT}/ios/OnAir.xcodeproj" -scheme OnAir \
        -destination "generic/platform=iOS" -derivedDataPath "${OUT}/dd" -archivePath "${archive}" \
        -allowProvisioningUpdates MARKETING_VERSION="${VERSION}" CURRENT_PROJECT_VERSION="${build}" archive \
        | grep -E 'error|ARCHIVE' || true
    [[ -d "${archive}" ]] || { echo "archive failed for iOS" >&2; exit 1; }
    upload "${archive}" "${OUT}/export-ios"
    echo "uploaded iOS ${VERSION} build ${build} from $(git -C "${ROOT}" rev-parse --short HEAD)"
}

ship_macos() {
    local src="${ROOT}/${ONAIR_BUILD_DIR:-build-release.noindex}/OnAir.app"
    local archive="${OUT}/OnAir-macOS.xcarchive"
    local app="${archive}/Products/Applications/OnAir.app"
    local dev; dev="$(security find-identity -v -p codesigning | sed -n 's/.*"\(Apple Development: [^"]*\)".*/\1/p' | head -1)"
    [[ -d "${src}" ]] || { echo "no ${src}: run ONAIR_BUILD_DIR=build-release.noindex tools/package/make_dmg.sh first" >&2; exit 1; }
    [[ -n "${dev}" ]] || { echo "no Apple Development signing identity in the keychain" >&2; exit 1; }
    rm -rf "${archive}"; mkdir -p "$(dirname "${app}")"
    ditto "${src}" "${app}"

    # estate identity: bundle ID, name, version/build, icon
    local plist="${app}/Contents/Info.plist" pb=/usr/libexec/PlistBuddy
    set_key() { "${pb}" -c "Set :$1 $2" "${plist}" 2>/dev/null || "${pb}" -c "Add :$1 $3 $2" "${plist}"; }
    set_key CFBundleIdentifier "${BUNDLE_ID}" string
    set_key CFBundleName "${NAME}" string
    set_key CFBundleDisplayName "${NAME}" string
    set_key CFBundleShortVersionString "${VERSION}" string
    set_key CFBundleVersion "${build}" string
    set_key ITSAppUsesNonExemptEncryption false bool
    # An App Store app is updated by the store: switch off the startup check for upstream releases.
    "${pb}" -c "Add :LSEnvironment dict" "${plist}" 2>/dev/null || true
    "${pb}" -c "Add :LSEnvironment:ONAIR_NO_UPDATE_CHECK string 1" "${plist}" 2>/dev/null || true
    "${pb}" -c "Add :CFBundleSupportedPlatforms array" -c "Add :CFBundleSupportedPlatforms:0 string MacOSX" "${plist}" 2>/dev/null || true
    set_key DTPlatformName macosx string
    set_key DTSDKName "macosx$(xcrun --sdk macosx --show-sdk-version)" string
    set_key DTPlatformVersion "$(xcrun --sdk macosx --show-sdk-version)" string
    set_key DTSDKBuild "$(xcrun --sdk macosx --show-sdk-build-version)" string
    set_key DTXcode "$(xcodebuild -version | awk '/^Xcode/{split($2,v,"."); printf "%d%d%d", v[1], v[2], v[3]}')" string
    set_key DTXcodeBuild "$(xcodebuild -version | awk '/^Build version/{print $3}')" string
    set_key DTCompiler com.apple.compilers.llvm.clang.1_0 string
    set_key BuildMachineOSBuild "$(sw_vers -buildVersion)" string
    local iconset="${OUT}/AppIcon.iconset" set="${HERE}/Assets.xcassets/AppIcon.appiconset"
    rm -rf "${iconset}"; mkdir -p "${iconset}"
    cp "${set}/mac-16.png" "${iconset}/icon_16x16.png";     cp "${set}/mac-32.png" "${iconset}/icon_16x16@2x.png"
    cp "${set}/mac-32.png" "${iconset}/icon_32x32.png";     cp "${set}/mac-64.png" "${iconset}/icon_32x32@2x.png"
    cp "${set}/mac-128.png" "${iconset}/icon_128x128.png";  cp "${set}/mac-256.png" "${iconset}/icon_128x128@2x.png"
    cp "${set}/mac-256.png" "${iconset}/icon_256x256.png";  cp "${set}/mac-512.png" "${iconset}/icon_256x256@2x.png"
    cp "${set}/mac-512.png" "${iconset}/icon_512x512.png";  cp "${set}/mac-1024.png" "${iconset}/icon_512x512@2x.png"
    iconutil -c icns -o "${app}/Contents/Resources/OnAir.icns" "${iconset}"

    # App Store Connect (90284) rejects anything in Contents/MacOS that is not signed Mach-O code. The RX888
    # firmware image is data: keep it in Resources and leave a relative link where OnAir looks for it.
    local fw="${app}/Contents/MacOS/codecs/SDDC_FX3.img"
    if [[ -f "${fw}" && ! -L "${fw}" ]]; then
        mkdir -p "${app}/Contents/Resources/firmware"
        mv "${fw}" "${app}/Contents/Resources/firmware/SDDC_FX3.img"
        ln -s ../../Resources/firmware/SDDC_FX3.img "${fw}"
    fi

    # App Store Connect (91061) wants gRPC to carry its privacy manifest, and a bare dylib cannot hold one.
    # Ship libgrpc++ (pulled in by the USRP driver) as a framework with gRPC's own manifest (grpc-PrivacyInfo.xcprivacy,
    # copied from src/objective-c/PrivacyInfo.xcprivacy of the gRPC release) and repoint whatever links it.
    local grpc gfw="${app}/Contents/Frameworks/grpcpp.framework"
    grpc="$(find "${app}/Contents/Frameworks" -maxdepth 1 -type f -name 'libgrpc++.*.dylib' | head -1)"
    if [[ -n "${grpc}" ]]; then
        local old new="@executable_path/../Frameworks/grpcpp.framework/Versions/A/grpcpp"
        old="$(otool -D "${grpc}" | tail -1)"
        mkdir -p "${gfw}/Versions/A/Resources"
        mv "${grpc}" "${gfw}/Versions/A/grpcpp"
        cp "${HERE}/grpc-PrivacyInfo.xcprivacy" "${gfw}/Versions/A/Resources/PrivacyInfo.xcprivacy"
        cat > "${gfw}/Versions/A/Resources/Info.plist" <<GPLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>grpcpp</string>
  <key>CFBundleIdentifier</key><string>${BUNDLE_ID}.grpcpp</string>
  <key>CFBundleName</key><string>grpcpp</string>
  <key>CFBundlePackageType</key><string>FMWK</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${build}</string>
  <key>CFBundleSupportedPlatforms</key><array><string>MacOSX</string></array>
  <key>LSMinimumSystemVersion</key><string>$("${pb}" -c "Print :LSMinimumSystemVersion" "${plist}")</string>
</dict></plist>
GPLIST
        ln -s A "${gfw}/Versions/Current"
        ln -s Versions/Current/grpcpp "${gfw}/grpcpp"
        ln -s Versions/Current/Resources "${gfw}/Resources"
        install_name_tool -id "${new}" "${gfw}/Versions/A/grpcpp" 2>/dev/null
        while IFS= read -r -d '' f; do
            otool -L "${f}" | grep -qF "${old}" && install_name_tool -change "${old}" "${new}" "${f}" 2>/dev/null
        done < <(find "${app}/Contents/Frameworks" "${app}/Contents/MacOS" -type f -print0)
    fi

    # sign inside-out for the App Sandbox; the export re-signs with the distribution identity and keeps these entitlements
    xattr -cr "${app}"
    while IFS= read -r -d '' f; do
        codesign --force -s "${dev}" "${f}"
    done < <(find "${app}/Contents/Frameworks" "${app}/Contents/MacOS/codecs" -type f \( -name '*.dylib' -o -name '*.so' \) -print0 2>/dev/null)
    [[ -d "${gfw}" ]] && codesign --force -s "${dev}" "${gfw}/Versions/A"
    for f in "${app}"/Contents/MacOS/*; do
        [[ -f "${f}" && ! -L "${f}" && "$(basename "${f}")" != "OnAir" ]] || continue
        codesign --force -s "${dev}" --entitlements "${HERE}/macos-helper.entitlements" "${f}"
    done
    codesign --force -s "${dev}" --entitlements "${HERE}/macos-sandbox.entitlements" "${app}"
    codesign --verify --strict --verbose=1 "${app}"

    cat > "${archive}/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>ApplicationProperties</key><dict>
    <key>ApplicationPath</key><string>Applications/OnAir.app</string>
    <key>Architectures</key><array><string>$(uname -m)</string></array>
    <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
    <key>CFBundleShortVersionString</key><string>${VERSION}</string>
    <key>CFBundleVersion</key><string>${build}</string>
    <key>SigningIdentity</key><string>${dev}</string>
    <key>Team</key><string>${TEAM}</string>
  </dict>
  <key>ArchiveVersion</key><integer>2</integer>
  <key>CreationDate</key><date>$(date -u +%Y-%m-%dT%H:%M:%SZ)</date>
  <key>Name</key><string>${NAME}</string>
  <key>SchemeName</key><string>OnAir</string>
</dict></plist>
PLIST
    upload "${archive}" "${OUT}/export-macos"
    echo "uploaded macOS ${VERSION} build ${build} from $(git -C "${ROOT}" rev-parse --short HEAD)"
}

case "${what}" in
    ios)   ship_ios ;;
    macos) ship_macos ;;
    all)   ship_ios; ship_macos ;;
    *)     echo "unknown target: ${what}" >&2; exit 2 ;;
esac
