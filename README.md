# AIDE
Ai Integrated Development Environment.

AIDE is a set of shared skills, agents and scripts for AI coding assistants. It is built to work in OpenCode, Claude Code, Codex and GitHub Copilot.

## Install
You need Docker with Compose. Run as your normal user:
```sh
curl -fsSLO https://raw.githubusercontent.com/Uuugh/AIDE/main/install.sh
bash install.sh
```
It first asks where to build (`PATH_STACK`, your home folder by default): the stack goes in `aide_stack` there and your data in `aide`. It then goes through the settings, each with a default, and starts AIDE. **Run it again any time to change a value**; Enter keeps the current one.
The first start takes several minutes. Then open `http://HOST:4096` and log in as `opencode` with your password.

llama.cpp (needs a GPU) and whisper speech-to-text are optional and off by default. Whisper has no password, so it is reachable only from the server itself and from AIDE, at `http://whisper:8081`.

**Private git email.** Commits in AIDE use `GIT_USER_EMAIL` from `.env`, applied at every start. Use your GitHub noreply address, and set the same on the server itself and on your laptop:
```sh
git config --global user.email "ID+USERNAME@users.noreply.github.com"
```

| Command | What it does |
|---|---|
| `aide-cli` | OpenCode in the terminal |
| `aide-staff-update` | gets the latest agents and skills |
| `aide-sandbox` | runs one job in a throwaway AIDE |
| `aide-sandbox login` | signs the sandbox in to ChatGPT again |

## Update
```sh
aide-staff-update                                 # Office (alias from the install step)
docker compose exec -u aide aide flutter upgrade  # Flutter (stable channel only)
```

Watchtower updates the image by itself. To pin versions, set `AIDE_VERSION`, `STAFF_REPO_VERSION` or `FLUTTER_VERSION` in `.env`. To use a different staff, set `STAFF_REPO`.

## Building your own copy
Only if you build the image yourself: [docs/build.md](docs/build.md).

## License
AIDE is licensed under the PolyForm Shield License 1.0.0. See [LICENSE](LICENSE) for the full terms. It is source-available, not open source.

Required Notice: Copyright 2026 Uuugh (https://github.com/Uuugh/AIDE)

Third-party material is listed in [THIRD-PARTY-LICENSES.md](THIRD-PARTY-LICENSES.md).
