# FTA-Build

## Branch rule

Commit and push every change directly to the default branch of each repository: `main` for
AzerothCore_FTA, FTA-Build and COA-classes-FTA, `master` for mod-playerbots-FTA,
`coa` for mod-playerbots-COAFTA. Do not create
feature branches or pull requests.

## The From The Ashes repositories

- [AzerothCore_FTA](https://github.com/Brytenwally/AzerothCore_FTA) (`main`): the core (AzerothCore + NPCbots + Eluna + AIO + custom modules).
- [mod-playerbots-COAFTA](https://github.com/Brytenwally/mod-playerbots-COAFTA) (`coa`): SquidBots, playerbots for the CoA classes, built in `modules/mod-playerbots` of the core.
- [mod-playerbots-FTA](https://github.com/Brytenwally/mod-playerbots-FTA) (`master`): the first playerbots port (stock classes only), replaced by SquidBots in the builds.
- [COA-classes-FTA](https://github.com/Brytenwally/COA-classes-FTA) (`main`): the Conquest of Azeroth classes 12 to 32, built in `modules/mod-coa-classes`.
- [mod-10-man-world](https://github.com/Brytenwally/mod-10-man-world) (`master`): raids of 10 in dungeons and battlegrounds, off until its `.conf` exists.
- [mod-dungeon-clear](https://github.com/Brytenwally/mod-dungeon-clear) (`coa`): Dungeon Clear, tank bots that lead a dungeon. An unchanged copy of the SquidBots author's module: never edit it for FTA.
- [mod-bonusloot](https://github.com/Brytenwally/mod-bonusloot) (`main`): dungeon and raid bosses drop extra items. Our own module; settings `ModBonusLoot.*` (FTA's own `BonusLoot.*` is something else).
- [FTA-Build](https://github.com/Brytenwally/FTA-Build) (`main`): GitHub Actions that build all of them together and publish releases.
- [azerothcore-wotlk-coa](https://github.com/Brytenwally/azerothcore-wotlk-coa): the CoA source, read-only (never push).

The full project notes (rules, class IDs, data pipeline, CI, the user's PC) are in COA-classes-FTA's
[CLAUDE.md](https://github.com/Brytenwally/COA-classes-FTA/blob/main/CLAUDE.md).

## Shared rules

- Never write secrets (DB passwords, tokens) into files, commits or output; `.bat` tools never store passwords.
- Never commit client files or game data; they stay on the user's PC.
- After starting a CI build, always keep checking it until it finishes, for up to 4 hours. If it fails, fix the
  errors, push the fixes and start a new build without asking first, unless the user says otherwise. Then report
  what happened: the result, the errors and the fixes.
- Keep `CLAUDE.md` up to date as a toolbox: after each successful step add what a future session needs (working
  commands, findings, pitfalls), without being asked, and correct what turned out wrong or old. The shared toolbox
  is the `CLAUDE.md` of COA-classes-FTA; keep here only what concerns this repository.

## This repository

- `.github/workflows/build.yml`: Windows only for now (MSVC 2022; build errors listed in the run summary,
  `build-log-windows` artifact), then a release when asked. Linux (clang, ccache) is off: the project targets
  Windows; a manual run with `inputs[linux]=true` still builds it. Inputs: `linux`, `windows`, `release`,
  `core_ref`, `module_ref`, `coa_ref`, `tmw_ref` (mod-10-man-world), `dc_ref` (mod-dungeon-clear), `bl_ref` (mod-bonusloot). A new run cancels older ones, and a push to this repo starts a run
  (Markdown-only pushes do not), so avoid pushing here while a build you need is running.
- Start a run: `gh api -X POST repos/Brytenwally/FTA-Build/actions/workflows/build.yml/dispatches -f ref=main -f 'inputs[windows]=true'`
  (add `-f 'inputs[release]=true'` for a release; give the refs as full 40-character commit ids, so that later pushes don't matter; COA-classes-FTA's `make-package.bat` downloads the latest
  release's `FTA-server-windows-x64.zip`).
- Compiling takes 2 to 3 h 30 (build 48: 3 h 29); GitHub stops a job after 6 hours. There is no live log: only the
  steps' states show until it ends. Put `[skip ci]` in the commit message of a push that should not start a build.
- Before a build: `python3 tools/wincheck.py win.all win.base <repository> <commit of the last good build>`
  on each repository: finds names that are macros in the Windows headers (its first lines say how to make the two lists).
- `scripts/prepare-dungeon-clear.py` ("Adapt mod-dungeon-clear" step) changes the few lines FTA needs in the build's copy of
  that module (its own Dungeon Finder fill off, the group game at Karazhan's chess), and stops the build when a new version
  no longer has them. Run it on a fresh checkout before dispatching a build with a new `dc_ref`.
- `scripts/windows-rc.ps1` ("Resource file" step): shortens the include list of `worldserver.rc` and compiles it before
  everything else, because `rc.exe` fails above 32,000 characters (build 47, after two and a half hours).
- `scripts/`: Windows dependency install and packaging helpers used by the workflow. `tools/` holds
  `apply-playerbots-sql.bat` and `fix-playerbots-db-access.bat` (shipped in the Windows package) for the bundled MySQL of a repack.
