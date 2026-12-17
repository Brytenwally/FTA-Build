#!/usr/bin/env bash
# Copies what the server needs next to the binaries but `cmake --install` leaves out:
# the SQL the database updater applies, for the core and for every module.
# Usage: package-extras.sh <core source dir> <install dir>
set -euo pipefail
core="$1"; out="$2"
mkdir -p "$out/source"
cp -r "$core/data" "$out/source/data"
for mod in "$core"/modules/*/; do
    name=$(basename "$mod")
    [ -d "$mod/data" ] || continue
    mkdir -p "$out/source/modules/$name"
    cp -r "$mod/data" "$out/source/modules/$name/data"
done
cat > "$out/README.txt" <<'TXT'
From The Ashes server build.

- configs/ (Windows) or etc/ (Linux): copy each *.conf.dist to *.conf and fill in the database settings.
- source/: the SQL the server applies on start. In worldserver.conf set
  SourceDirectory = "<this folder>/source" so Updates.AutoSetup / Updates.EnableDatabases find it.
- Game data (dbc, maps, vmaps, mmaps) is not included: set DataDir to your extracted data.
TXT
