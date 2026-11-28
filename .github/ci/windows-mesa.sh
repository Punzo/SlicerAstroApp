#!/bin/bash
# OpenGL of Mesa (llvmpipe, software rendering) for the smoke test on Windows:
# the runners have no GPU and the OpenGL 1.1 of Windows does not run the 3D
# views. Not part of the package.
#
#   windows-mesa.sh <dir>      (writes opengl32.dll and its libraries in <dir>)
set -euo pipefail
VERSION=26.3.1
SHA256=64e84cf13d67dd354640bf443ed0445e6a83afd06a5729f0750b3744d633b3f1
DIR=$1
mkdir -p "$DIR"
archive="$DIR/mesa3d-$VERSION-release-msvc.7z"
curl -sSL --retry 3 -o "$archive" "https://github.com/pal1000/mesa-dist-win/releases/download/$VERSION/mesa3d-$VERSION-release-msvc.7z"
echo "$SHA256  $archive" | sha256sum -c -
7z e -y -o"$DIR" "$archive" x64/opengl32.dll x64/libgallium_wgl.dll > /dev/null
rm -f "$archive"
ls "$DIR"
