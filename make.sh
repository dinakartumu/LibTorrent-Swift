#!/bin/zsh
set -e
cd "$(dirname "$0")"

# Compile against OpenSSL 3.x headers: the app ships the OpenSSL 3.x framework,
# while Homebrew's default "openssl" may be a newer, incompatible major version.
OPENSSL_ROOT="$(brew --prefix openssl@3)"

cmake ./Thirdparty/libtorrent \
    -DOPENSSL_ROOT_DIR="$OPENSSL_ROOT" \
    -B./libtorrent-build \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_CXX_STANDARD=17 \
    -DCMAKE_OSX_ARCHITECTURES="\$(ARCHS_STANDARD)" \
    -DCMAKE_ARCHIVE_OUTPUT_DIRECTORY="$PWD/libtorrent-build/\$<CONFIG>\$(EFFECTIVE_PLATFORM_NAME)" \
    -G Xcode \
    -DCMAKE_XCODE_ATTRIBUTE_ALLOW_TARGET_PLATFORM_SPECIALIZATION=YES \
    -DCMAKE_XCODE_ATTRIBUTE_SDKROOT=auto \
    -DCMAKE_XCODE_ATTRIBUTE_SUPPORTS_MACCATALYST=YES \
    -DCMAKE_XCODE_ATTRIBUTE_IPHONEOS_DEPLOYMENT_TARGET=16.0 \
    -DCMAKE_XCODE_ATTRIBUTE_TVOS_DEPLOYMENT_TARGET=15.0 \
    -DCMAKE_XCODE_ATTRIBUTE_XROS_DEPLOYMENT_TARGET=1.0 \
    -DCMAKE_XCODE_ATTRIBUTE_WATCHOS_DEPLOYMENT_TARGET=8.0 \
    -DCMAKE_OSX_DEPLOYMENT_TARGET=12.0 \
    -DCMAKE_CXX_FLAGS="-DTORRENT_HAVE_MMAP=0 -DNDEBUG" \
    -Ddeprecated-functions=OFF \
    -Dwebtorrent=OFF \
    -DBUILD_SHARED_LIBS=OFF \
    -DCMAKE_XCODE_ATTRIBUTE_ARCHS="\$(ARCHS_STANDARD)" \
    -DCMAKE_XCODE_ATTRIBUTE_SUPPORTED_PLATFORMS="xrsimulator xros watchsimulator watchos macosx iphonesimulator iphoneos driverkit appletvsimulator appletvos"

# CMake generates a new product identifier on a fresh checkout. Keep the
# wrapper's cross-project reference in sync so Xcode builds the native library.
python3 - <<'PYTHON'
import json
from pathlib import Path
import re
import subprocess

native_project = "libtorrent-build/libtorrent.xcodeproj/project.pbxproj"
objects = json.loads(subprocess.check_output([
    "plutil", "-convert", "json", "-o", "-", native_project
]))["objects"]
target_id, target = next((key, obj) for key, obj in objects.items()
                        if obj.get("isa") == "PBXNativeTarget"
                        and obj.get("name") == "torrent-rasterbar")
product = target["productReference"]
wrapper = Path("LibTorrent.xcodeproj/project.pbxproj")
contents, count = re.subn(
    r'(proxyType = 2;\s*remoteGlobalIDString = )[A-F0-9]+(;\s*remoteInfo = "torrent-rasterbar";)',
    lambda match: match[1] + product + match[2], wrapper.read_text())
if count != 1:
    raise SystemExit("Expected one native libtorrent product reference")
contents, count = re.subn(
    r'(proxyType = 1;\s*remoteGlobalIDString = )[A-F0-9]+(;\s*remoteInfo = "torrent-rasterbar";)',
    lambda match: match[1] + target_id + match[2], contents)
if count != 1:
    raise SystemExit("Expected one native libtorrent target dependency")
wrapper.write_text(contents)
PYTHON
