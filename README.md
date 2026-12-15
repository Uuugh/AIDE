# AIDE

Ai Integrated Development Environment.

AIDE is a set of shared skills, agents and scripts for AI coding assistants. It is built to work in OpenCode, Claude Code, Codex and GitHub Copilot.

## Install

Run on the Docker host as root. Cut and paste. Untested until someone runs it.

```sh
# 1. Get the files and set your variables first.
mkdir -p ~/aide && cd ~/aide
curl -fsSLO https://raw.githubusercontent.com/Uuugh/AIDE/main/compose.yaml
curl -fsSL https://raw.githubusercontent.com/Uuugh/AIDE/main/.env.example -o .env
nano .env    # set AIDE_DATA and OPENCODE_PASSWORD

# 2. Load the variables and create the folders from them.
set -a; . ./.env; set +a
mkdir -p "$AIDE_DATA"/opencode/{data,config,ssh,office,projects,sdks}
chown -R 1000:100 "$AIDE_DATA"/opencode/{data,config,ssh,projects,sdks}
chmod 700 "$AIDE_DATA"/opencode/ssh

# 3. Start
docker compose pull && docker compose up -d && docker compose logs -f aide
```

Open `http://HOST:4096`. User `opencode`, your password. First start takes several minutes (Flutter download).

To push to GitHub, put a deploy key in `$AIDE_DATA/opencode/ssh`.

## Update

```sh
docker compose exec -u root aide git -C /home/aide/office pull --ff-only   # Office
docker compose exec aide flutter upgrade                                   # Flutter (stable channel only)
```

Watchtower updates the image by itself. To pin versions, set `AIDE_TAG`, `AIDE_STAFF_REF` or `FLUTTER_VERSION` in `.env`.

## License

AIDE is licensed under the PolyForm Shield License 1.0.0. See [LICENSE](LICENSE) for the full terms. It is source-available, not open source.

Required Notice: Copyright 2026 Uuugh (https://github.com/Uuugh/AIDE)

Third-party material is listed in [THIRD-PARTY-LICENSES.md](THIRD-PARTY-LICENSES.md).
