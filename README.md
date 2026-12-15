# AIDE

Ai Integrated Development Environment.

AIDE is a set of shared skills, agents and scripts for AI coding assistants. It is built to work in OpenCode, Claude Code, Codex and GitHub Copilot.

## Install

Run on the Docker host as root. Cut and paste. Untested until someone runs it.

```sh
# 1. Folders. Office stays root-owned. ssh must be 700.
mkdir -p /mnt/SSD/docker/opencode/{data,config,ssh,office,projects,sdks} /mnt/SSD/docker/.secrets
chown -R 1000:100 /mnt/SSD/docker/opencode/{data,config,ssh,projects,sdks}
chmod 700 /mnt/SSD/docker/opencode/ssh

# 2. Password. Change it.
echo 'OPENCODE_PASSWORD=change-me' > /mnt/SSD/docker/.secrets/OPENCODE_PASSWORD.txt
chmod 600 /mnt/SSD/docker/.secrets/OPENCODE_PASSWORD.txt

# 3. Files
mkdir -p ~/stacks/aide && cd ~/stacks/aide
curl -fsSLO https://raw.githubusercontent.com/Uuugh/AIDE/main/compose.yaml
curl -fsSL https://raw.githubusercontent.com/Uuugh/AIDE/main/.env.example -o .env
nano .env    # fill in the keys and ports

# 4. Start
docker compose pull && docker compose up -d && docker compose logs -f aide
```

Open `http://HOST:4096`. User `opencode`, your password. First start takes several minutes (Flutter download).

To push to GitHub, put a deploy key in `/mnt/SSD/docker/opencode/ssh`.

## Update

```sh
docker compose exec -u root aide git -C /home/aide/office pull --ff-only   # Office
docker compose exec aide flutter upgrade                                   # Flutter
```

Watchtower updates the image by itself. To pin it, set `AIDE_TAG` in `.env` to a dated tag.

## License

AIDE is licensed under the PolyForm Shield License 1.0.0. See [LICENSE](LICENSE) for the full terms. It is source-available, not open source.

Required Notice: Copyright 2026 Uuugh (https://github.com/Uuugh/AIDE)

Third-party material is listed in [THIRD-PARTY-LICENSES.md](THIRD-PARTY-LICENSES.md).
