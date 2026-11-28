#!/bin/bash
# Check that every program and library of an extracted Linux package finds its
# libraries (ldd) with the library paths of the launcher: the application
# stops at the first missing one, so this lists all of them (e.g. a library
# of a packaged tool, or a path of the build tree).
#
#   check-linux-libraries.sh <package dir>
set -euo pipefail
PACKAGE=$(cd "$1" && pwd)
SETTINGS=$(ls "$PACKAGE"/bin/*LauncherSettings.ini | grep -v -e PythonSlicer -e SlicerDesigner | head -1)
LD_LIBRARY_PATH=$(sed -n '/^\[LibraryPaths\]/,/^\[/p' "$SETTINGS" | sed -n 's/^[0-9]*\\path=//p' \
  | sed "s#<APPLAUNCHER_SETTINGS_DIR>#$PACKAGE/bin#" | grep '^/' | tr '\n' ':')
export LD_LIBRARY_PATH
# not loaded by anything of the package: the Fortran runtimes of an older
# build that the scipy wheel ships
ALLOWED='/scipy\.libs/libgfortran-'
count=0
problems=$(find "$PACKAGE" -type f \( -name '*.so*' -o -perm -u+x \) | while read -r f; do
  [ "$(head -c 4 "$f" | od -An -c | tr -d ' ')" = '177ELF' ] || continue
  ldd "$f" 2>/dev/null | grep -E 'not found' | sed "s#^#${f#"$PACKAGE"/}: #"
done | grep -vE "$ALLOWED" | sort -u || true)
if [ -n "$problems" ]; then
  echo "== libraries not found:"
  echo "$problems"
  exit 1
fi
echo "== libraries: all found"
