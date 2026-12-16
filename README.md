# AIDE
Ai Integrated Development Environment.

AIDE is a set of shared skills, agents and scripts for AI coding assistants. It is built to work in OpenCode, Claude Code, Codex and GitHub Copilot.

## Install
Run on the Docker host as the user that owns your files (uid 1000). Cut and paste. Untested until someone runs it.

```sh
# 1. Get the files and set your variables first.
mkdir -p ~/aide_stack && cd ~/aide_stack
curl -fsSLO https://raw.githubusercontent.com/Uuugh/AIDE/main/compose.yaml
curl -fsSLO https://raw.githubusercontent.com/Uuugh/AIDE/main/.env
nano .env                                            # set GIT_USER_*; change any DIR_* you want

# 2. Host setup. Load the variables, then create each folder from its variable. Your edits in .env count.
set -a; . ./.env; set +a
D=${DIR_HOME:-$HOME/aide}
for dir in "${DIR_CONFIG:-$D/.config}" "${DIR_LOCAL:-$D/.local}" "${DIR_CACHE:-$D/.cache}" \
           "${DIR_OFFICE:-$D/office}" "${DIR_PROJECTS:-$D/projects}" "${DIR_SDKS:-$D/sdks}" "${DIR_SSH:-$D/.ssh}" \
           "${DIR_SANDBOX:-$D/sandbox}"; do
  mkdir -p "$dir"
done
chmod 700 "${DIR_SSH:-$D/.ssh}"
sudo chown root:root "${DIR_OFFICE:-$D/office}"      # Office is root-owned: aide reads it and cannot edit it

# Passwords are kept in files, not in .env.
S=${DIR_SECRETS:-./.secrets}
mkdir -p "$S" && chmod 700 "$S"                      # only you can open the folder

# Web password: asks once, shows nothing as you type, keeps an existing one.
[ -s "$S/opencode_password" ] || { read -rsp 'Web password: ' PW; echo; printf '%s' "$PW" > "$S/opencode_password"; unset PW; }

# Random key for the optional llama server.
[ -s "$S/llama_api_key" ] || head -c 24 /dev/urandom | base64 > "$S/llama_api_key"

chmod 600 "$S/opencode_password" "$S/llama_api_key"  # only you can read the files

# API key for the sandbox, with a spending limit set at your provider. Enter nothing to skip.
[ -e "$S/sandbox_api_key" ] || { read -rsp 'Sandbox API key: ' K; echo; printf '%s' "$K" > "$S/sandbox_api_key"; unset K; }
chmod 600 "$S/sandbox_api_key"

# Shortcuts (open a new shell to use them):
#   aide-staff-update   update the staff (Office)
#   aide-cli            the OpenCode TUI in the container
#   aide-sandbox        run one job in a throwaway AIDE
grep -qs aide-staff-update /etc/bash.bashrc || echo "alias aide-staff-update='docker exec -u root aide aide-office-update'" | sudo tee -a /etc/bash.bashrc >/dev/null
grep -qs aide-cli /etc/bash.bashrc || echo "alias aide-cli='docker exec -it -u aide aide opencode'" | sudo tee -a /etc/bash.bashrc >/dev/null
grep -qs aide-sandbox /etc/bash.bashrc || echo "alias aide-sandbox='docker compose -f $HOME/aide_stack/compose.yaml run --rm sandbox'" | sudo tee -a /etc/bash.bashrc >/dev/null

# 3. Start
docker compose pull && docker compose up -d && docker compose logs -f aide
```

The folders must be owned by uid 1000, the user who runs these steps. Only `office` is root-owned. The layout is in [docs/layout.md](docs/layout.md).

Open `http://HOST:4096` for the web UI. User `opencode`, the password you typed. For the CLI (TUI) run `aide-cli` in a new shell. First start takes several minutes (Flutter download).

To push to GitHub, put a deploy key in `$D/.ssh`.

## Update
```sh
aide-staff-update                                 # Office (alias from the install step)
docker compose exec -u aide aide flutter upgrade  # Flutter (stable channel only)
```

Watchtower updates the image by itself. To pin versions, set `AIDE_VERSION`, `STAFF_REPO_VERSION` or `FLUTTER_VERSION` in `.env`. To use a different staff, set `STAFF_REPO`.

## Build secrets (optional)
```text
1. hub.docker.com → Account settings (profile circle in upper rt corner) → Personal access tokens → Generate new token
   Description                      AIDE
   Expiration                       None
   Repo Permissions                 Repo Read Only
   Allow Cloud Sandboxes access     Enabled
   > Generate > Copy Token

2. GitHub repo: Settings → Secrets and variables → Actions → Secrets tab → New repository secret:
   Name                             AIDE
   Secret                           the token you copied
   > Add Secret
   Own copy of the repo: also add a variable (Variables tab) DOCKERHUB_USERNAME with your user name.
```

## License
AIDE is licensed under the PolyForm Shield License 1.0.0. See [LICENSE](LICENSE) for the full terms. It is source-available, not open source.

Required Notice: Copyright 2026 Uuugh (https://github.com/Uuugh/AIDE)

Third-party material is listed in [THIRD-PARTY-LICENSES.md](THIRD-PARTY-LICENSES.md).
