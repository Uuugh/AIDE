# AIDE

Ai Integrated Development Environment.

AIDE is a set of shared skills, agents and scripts for AI coding assistants. It is built to work in OpenCode, Claude Code, Codex and GitHub Copilot.

## License

AIDE is licensed under the PolyForm Shield License 1.0.0. See [LICENSE](LICENSE) for the full terms. It is source-available, not open source.

Required Notice: Copyright 2026 Uuugh (https://github.com/Uuugh/AIDE)

Third-party material is listed in [THIRD-PARTY-LICENSES.md](THIRD-PARTY-LICENSES.md).

## Install the aide server

GitHub Actions builds the `aide` image and pushes it to `ghcr.io/uuugh/aide` (tags `latest` and a date). You never build it on the server. The steps below are untested until someone runs them.

1. On the Docker host, make the folders and give them to uid 1000. `ssh` must be mode 700.

       mkdir -p /mnt/SSD/docker/opencode/{data,config,ssh,projects,sdks} /mnt/SSD/docker/.secrets
       chown -R 1000:100 /mnt/SSD/docker/opencode
       chmod 700 /mnt/SSD/docker/opencode/ssh
       mkdir -p /mnt/SSD/docker/opencode/office   # root-owned: stays root:root, mode 755

2. Put the GitHub deploy key (an ed25519 key with write access to your repos) in `opencode/ssh`, with a `config` and `known_hosts`.
3. Write the password file, then `chmod 600` it: `echo 'OPENCODE_PASSWORD=your-password' > /mnt/SSD/docker/.secrets/OPENCODE_PASSWORD.txt`.
4. Copy `compose.yaml` and `.env.example` to the stack folder. Rename the example to `.env` and fill it in.
5. Start: `docker compose pull && docker compose up -d && docker compose logs -f aide`.
6. Open `http://HOST:4096`. Log in as user `opencode` with your password. Put it behind HTTPS before using a microphone.

On first start the entrypoint clones AIDE-Staff into `/home/aide/office` and installs Flutter into `sdks` (this takes several minutes).

### Update

- Office on demand: `docker compose exec -u root aide git -C /home/aide/office pull --ff-only`. A restart also pulls it.
- Image: Watchtower pulls a new `aide:latest` on its schedule. To pin, set `AIDE_TAG` to a dated tag.
- Flutter: `docker compose exec aide flutter upgrade`.
