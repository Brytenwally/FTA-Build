# FTA-Build

Builds the From The Ashes server on GitHub Actions:
[AzerothCore_FTA](https://github.com/Brytenwally/AzerothCore_FTA) with
[mod-playerbots-COAFTA](https://github.com/Brytenwally/mod-playerbots-COAFTA) (SquidBots) in `modules/mod-playerbots` and
[COA-classes-FTA](https://github.com/Brytenwally/COA-classes-FTA) (the Conquest of Azeroth classes) in
`modules/mod-coa-classes`, and [mod-10-man-world](https://github.com/Brytenwally/mod-10-man-world) in
`modules/mod-10-man-world` (it does nothing until its config file is installed), and
[mod-dungeon-clear](https://github.com/Brytenwally/mod-dungeon-clear) in `modules/mod-dungeon-clear` (tank bots that lead a
dungeon; `scripts/prepare-dungeon-clear.py` adapts it) and [mod-bonusloot](https://github.com/Brytenwally/mod-bonusloot) in
`modules/mod-bonusloot` (extra items from dungeon and raid bosses).

## Running a build

- **Automatically**: every push to `main` here.
- **By hand**: Actions → build → Run workflow. You can pick the core, playerbots and CoA classes branch or commit,
  skip Windows, and tick **release** to publish the result.
- **Release**: tick *release* in a manual run, or push a tag such as `v1.0`.

The Linux build runs first. It is quicker and keeps going after an error, so a failed run lists every
compile error in its summary page. Windows only builds once Linux passes.

## What you get

| File | Contents |
|---|---|
| `FTA-server-windows-x64.zip` | `worldserver.exe`, `authserver.exe`, MySQL/OpenSSL DLLs, `configs/`, `source/` (SQL) |
| `FTA-server-linux-x64.tar.gz` | `bin/`, `etc/`, `source/` (SQL) |

Copy each `*.conf.dist` to `*.conf`, set the database settings, and set `SourceDirectory` in
`worldserver.conf` to the `source` folder. Game data (dbc, maps, vmaps, mmaps) is not included.

## Playerbots SQL (Windows)

`tools/apply-playerbots-sql.bat` (also shipped in the server packages) downloads the latest
playerbots SQL from mod-playerbots-COAFTA and applies it with `mysql.exe`:

- `acore_playerbots`: created if missing, filled from the base files when empty, then updated
  (CoA class rotations and chat lines included).
- `acore_world` and `acore_characters`: the playerbots tables and updates.

Every applied file is recorded in that database's `updates` table (same name and SHA1 the
worldserver uses), so running it again only applies new files. Base files whose table already
exists are recorded instead of run, so bot names in use are not wiped. The MySQL password is
asked at run time and never stored; edit the `$Settings` block at the top for other user or
database names.

If `acore` may not create `acore_playerbots` and the bundled MySQL's root password is unknown,
stop MySQL and run `tools/fix-playerbots-db-access.bat` once (place it in the server pack folder).
It starts the pack's `mysqld` with `--init-file` to create the database and grant `acore` access,
then shuts MySQL down. Root's password is neither needed nor changed.
