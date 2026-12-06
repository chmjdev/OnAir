#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds the OnAir Android app (libonair.so + APK). Runs only as a GitLab CI job
# on the estate Arch Linux build VM (estate rules #52/#60); it is not a
# workstation build. The toolchain lives in the job's own .runtime/ and is
# fetched at pinned versions; nothing is installed on the VM.
set -euo pipefail

if [[ -z "${CI:-}" ]]; then
    echo "ci/android.sh runs in GitLab CI on the Arch build VM, not on a workstation." >&2
    exit 2
fi
if [[ "$(uname -s)" != "Linux" ]] || ! grep -q '^ID=arch$' /etc/os-release; then
    echo "Refusing: this job is routed to the Arch Linux build VM (found $(uname -s))." >&2
    exit 2
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUNTIME="${ROOT}/.runtime/android"
NDK_VERSION="27.2.12479018"
CMAKE_VERSION="3.31.5"
CMDLINE_TOOLS_ZIP="commandlinetools-linux-11076708_latest.zip"
CMDLINE_TOOLS_SHA256="2d2d50857e4eb553af5a6dc3ad507a17adf43d115264b1afc116f95c92e5e258"
JDK_URL="https://api.adoptium.net/v3/binary/latest/21/ga/linux/x64/jdk/hotspot/normal/eclipse"
mkdir -p "${RUNTIME}"

fetch() {   # repo ref folder: one pinned commit or tag, nothing from it is run
    rm -rf "$3"; mkdir -p "$3"; git -C "$3" init -q; git -C "$3" remote add origin "https://github.com/$1"
    git -C "$3" fetch -q --depth 1 origin "$2"; git -C "$3" checkout -q FETCH_HEAD
    echo "$1 at $(git -C "$3" rev-parse HEAD)"
}

# JDK 21: the VM's when it has one, otherwise a private Temurin.
java_major() { "$1" -version 2>&1 | sed -n 's/.*version "\([0-9]*\).*/\1/p' | head -1; }
if command -v java >/dev/null && [[ "$(java_major java)" == "21" ]]; then
    JAVA_HOME="$(dirname "$(dirname "$(readlink -f "$(command -v java)")")")"
else
    if [[ ! -x "${RUNTIME}/jdk/bin/java" ]]; then
        curl -fsSL --retry 3 -o "${RUNTIME}/jdk.tar.gz" "${JDK_URL}"
        mkdir -p "${RUNTIME}/jdk"
        tar -xzf "${RUNTIME}/jdk.tar.gz" -C "${RUNTIME}/jdk" --strip-components=1
        rm -f "${RUNTIME}/jdk.tar.gz"
    fi
    JAVA_HOME="${RUNTIME}/jdk"
fi
export JAVA_HOME PATH="${JAVA_HOME}/bin:${PATH}"
java -version 2>&1 | head -1

# Android SDK, NDK and the SDK's CMake.
export ANDROID_HOME="${RUNTIME}/sdk" ANDROID_SDK_ROOT="${RUNTIME}/sdk"
SDKMANAGER="${ANDROID_HOME}/cmdline-tools/latest/bin/sdkmanager"
if [[ ! -x "${SDKMANAGER}" ]]; then
    curl -fsSL --retry 3 -o "${RUNTIME}/cmdline-tools.zip" "https://dl.google.com/android/repository/${CMDLINE_TOOLS_ZIP}"
    echo "${CMDLINE_TOOLS_SHA256}  ${RUNTIME}/cmdline-tools.zip" | sha256sum -c -
    rm -rf "${RUNTIME}/cmdline-unpack" && mkdir -p "${RUNTIME}/cmdline-unpack" "${ANDROID_HOME}/cmdline-tools"
    (cd "${RUNTIME}/cmdline-unpack" && python3 -m zipfile -e "${RUNTIME}/cmdline-tools.zip" .)
    rm -rf "${ANDROID_HOME}/cmdline-tools/latest"
    mv "${RUNTIME}/cmdline-unpack/cmdline-tools" "${ANDROID_HOME}/cmdline-tools/latest"
    chmod +x "${ANDROID_HOME}/cmdline-tools/latest/bin/"*
    rm -rf "${RUNTIME}/cmdline-unpack" "${RUNTIME}/cmdline-tools.zip"
fi
set +o pipefail
yes | "${SDKMANAGER}" --licenses >/dev/null
set -o pipefail
"${SDKMANAGER}" "platforms;android-35" "build-tools;35.0.0" "platform-tools" "ndk;${NDK_VERSION}" "cmake;${CMAKE_VERSION}" >/dev/null
export ANDROID_NDK="${ANDROID_HOME}/ndk/${NDK_VERSION}" CMAKE="${ANDROID_HOME}/cmake/${CMAKE_VERSION}/bin/cmake"

# Rust stable with the Android target, private to the job.
export RUSTUP_HOME="${RUNTIME}/rustup" CARGO_HOME="${RUNTIME}/cargo"
export PATH="${CARGO_HOME}/bin:${PATH}"
if [[ ! -x "${CARGO_HOME}/bin/rustup" ]]; then
    curl -fsSL --retry 3 -o "${RUNTIME}/rustup-init.sh" https://sh.rustup.rs
    sh "${RUNTIME}/rustup-init.sh" -y --no-modify-path --profile minimal --default-toolchain stable >/dev/null
    rm -f "${RUNTIME}/rustup-init.sh"
fi
rustup target add aarch64-linux-android >/dev/null
rustc --version

# Radio library sources (the same pins as upstream's .github/actions/android-native-deps).
SRC="${RUNTIME}/src"
fetch libusb/libusb refs/tags/v1.0.27 "${SRC}/libusb"
fetch airspy/airspyone_host fc61ab6be57ed61f0e2bdd9c6dfae74cacef57d0 "${SRC}/airspy"
fetch airspy/airspyhf 24fe8ffcb00b14f827268bbad89ae1392de055e5 "${SRC}/airspyhf"
export LIBUSB_SRC="${SRC}/libusb" AIRSPY_SRC="${SRC}/airspy" AIRSPYHF_SRC="${SRC}/airspyhf"

# Host headers: the core is configured with the FFmpeg, libusb and HackRF
# headers of the build machine (only headers; the Android library has its own
# stand-ins). They are staged so no host include path reaches the NDK compile.
missing=()
for m in libavformat libavcodec libavutil libswscale libswresample libusb-1.0 libhackrf; do
    pkg-config --exists "$m" || missing+=("$m")
done
if (( ${#missing[@]} )); then
    echo "The Arch build VM lacks development headers for: ${missing[*]}" >&2
    echo "Install them on the VM (pacman packages: ffmpeg libusb hackrf pkgconf) and retry the job." >&2
    exit 3
fi
STAGE="${RUNTIME}/host-headers"
rm -rf "${STAGE}"
"${ROOT}/android/tools/stage_host_headers.sh" "${STAGE}"
export PKG_CONFIG_LIBDIR="${STAGE}/lib/pkgconfig"

JOBS="$(nproc)" "${ROOT}/android/tools/build_native.sh"

# No signing environment exists for this app yet: the job builds the DEBUG
# variant (debug key, not for distribution) under the estate id and name.
export GRADLE_USER_HOME="${RUNTIME}/gradle-home"
cd "${ROOT}/android"
echo "NOTE: building the DEBUG variant (debug key, not for distribution)."
./gradlew --no-daemon --console=plain -PonairApplicationId=io.binteca.onair "-PonairAppLabel=Binteca OnAir" assembleDebug

VERSION="$(grep -m1 'project(' "${ROOT}/CMakeLists.txt" | sed -E 's/.*VERSION ([0-9.]+).*/\1/')"
OUT="${ROOT}/dist/android"
rm -rf "${OUT}" && mkdir -p "${OUT}"
apk="$(find app/build/outputs/apk/debug -name '*.apk' | head -1)"
name="OnAir-${VERSION}-debug.apk"
cp "${apk}" "${OUT}/${name}"
"${ANDROID_HOME}/build-tools/35.0.0/apksigner" verify --print-certs "${OUT}/${name}" | grep -E 'SHA-256|DN' || true
"${ANDROID_HOME}/build-tools/35.0.0/aapt2" dump badging "${OUT}/${name}" | grep -E "^package:|^sdkVersion|^targetSdkVersion|native-code" || true
(cd "${OUT}" && sha256sum "${name}" | tee SHA256SUMS)
echo "source ${CI_COMMIT_SHA:-unknown} · job ${CI_JOB_ID:-unknown} · runner ${CI_RUNNER_ID:-unknown} ${CI_RUNNER_DESCRIPTION:-} · $(uname -m)"
