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
# Helper scripts shipped with the server (e.g. apply-playerbots-sql.bat)
cp "$(dirname "$0")"/../tools/*.bat "$out/" 2>/dev/null || true

cat > "$out/README.txt" <<'TXT'
From The Ashes server build.

- configs/ (Windows) or etc/ (Linux): copy each *.conf.dist to *.conf and fill in the database settings.
- source/: the SQL the server applies on start. In worldserver.conf set
  SourceDirectory = "<this folder>/source" so Updates.AutoSetup / Updates.EnableDatabases find it.
- apply-playerbots-sql.bat (Windows): downloads the latest playerbots SQL and applies it to
  acore_playerbots, acore_world and acore_characters. Safe to run again; edit its settings block
  if your MySQL user or database names differ.
- fix-playerbots-db-access.bat (Windows, bundled MySQL): if acore may not create acore_playerbots and
  the root password is unknown, stop MySQL and run this once. It creates the database and grants acore
  access via MySQL's --init-file, without needing or changing the root password.
- Game data (dbc, maps, vmaps, mmaps) is not included: set DataDir to your extracted data.
TXT
