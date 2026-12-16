# AIDE

Ai Integrated Development Environment.

AIDE is a set of shared skills, agents and scripts for AI coding assistants. It is built to work in OpenCode, Claude Code, Codex and GitHub Copilot.

## Install

Run on the Docker host as the user that owns your files (uid 1000). Cut and paste. Untested until someone runs it.

```sh
# 1. Get the files and set your variables first.
mkdir -p ~/aide-stack && cd ~/aide-stack
curl -fsSLO https://raw.githubusercontent.com/Uuugh/AIDE/main/compose.yaml
curl -fsSLO https://raw.githubusercontent.com/Uuugh/AIDE/main/.env
nano .env    # set OPENCODE_PASSWORD; change any DIR_* you want

# 2. Load the variables and create the folders from them.
set -a; . ./.env; set +a
D=${DIR_HOME:-$HOME/aide}
mkdir -p "$D"/{.config,.local,.cache,projects,sdks,ssh,office}
chmod 700 "$D/ssh"
sudo chown root:root "$D/office"    # Office is root-owned: aide reads it and cannot edit it

# 3. Start
docker compose pull && docker compose up -d && docker compose logs -f aide
```

This is the default layout. If you set `DIR_CONFIG`, `DIR_SSH` or another `DIR_*`, create that folder instead. The folders must be owned by uid 1000, except `office`. The layout is in [docs/layout.md](docs/layout.md).

Open `http://HOST:4096`. User `opencode`, your password. First start takes several minutes (Flutter download).

To push to GitHub, put a deploy key in `$D/ssh`.

## Update

```sh
docker compose exec -u root aide aide-office-update                        # Office
docker compose exec aide flutter upgrade                                   # Flutter (stable channel only)
```

Watchtower updates the image by itself. To pin versions, set `AIDE_VERSION`, `STAFF_REPO_VERSION` or `FLUTTER_VERSION` in `.env`. To use a different staff, set `STAFF_REPO`.

## Report

[docs/report.html](docs/report.html) describes what was built, how it runs, and how to install and use it. It embeds the Dockerfile, compose.yaml, .env and entrypoint. After you change any of them, run `python3 scripts/update-report.py` and commit the result. CI fails if the report is stale.

## License

AIDE is licensed under the PolyForm Shield License 1.0.0. See [LICENSE](LICENSE) for the full terms. It is source-available, not open source.

Required Notice: Copyright 2026 Uuugh (https://github.com/Uuugh/AIDE)

Third-party material is listed in [THIRD-PARTY-LICENSES.md](THIRD-PARTY-LICENSES.md).
