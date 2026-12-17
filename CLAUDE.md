# FTA-Build

## Branch rule

Commit and push every change directly to the default branch of each repository: `main` for
AzerothCore_FTA and FTA-Build, `master` for mod-playerbots-FTA. Do not create feature branches
or pull requests.

## The From The Ashes repositories

- [AzerothCore_FTA](https://github.com/Brytenwally/AzerothCore_FTA): the core (AzerothCore + NPCbots + custom modules).
- [mod-playerbots-FTA](https://github.com/Brytenwally/mod-playerbots-FTA): playerbots, built in `modules/mod-playerbots` of the core.
- [FTA-Build](https://github.com/Brytenwally/FTA-Build): GitHub Actions that build both together and publish releases.

## This repository

- `.github/workflows/build.yml`: Linux build first (ccache, keeps going after errors and lists them in the run summary), then Windows (MSVC 2022), then a release when asked.
- `scripts/`: Windows dependency install and packaging helpers used by the workflow.
