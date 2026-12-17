# FTA-Build

Builds the From The Ashes server on GitHub Actions:
[AzerothCore_FTA](https://github.com/Brytenwally/AzerothCore_FTA) with
[mod-playerbots-FTA](https://github.com/Brytenwally/mod-playerbots-FTA) in `modules/mod-playerbots`.

## Running a build

- **Automatically**: every push to `main` here.
- **By hand**: Actions → build → Run workflow. You can pick the core and playerbots branch or commit,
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
