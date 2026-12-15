# Handoff: docker stack (ai_stack)

Saved: 2026-12-15. Read this before you rebuild. Secrets are not in this file.

## Where things live

- Host: server `<server>`, user `<host-user>` (uid 1000). Stack folder on the host: `/home/<host-user>/stacks/ai_stack`.
- Stack folder: `compose.yaml`, `.env`, `Dockerfile.opencode`, `flutter-builder/`, `git-mcp/`, `workspace/`.
- `./workspace` is mounted as `/workspace` in opencode, flutter_builder and git_mcp. The OpenCode container sees only this folder, so it cannot read or edit `compose.yaml`, `.env` or any Dockerfile in the stack folder.
- `.env` sets `PUID=1000`, `GUID=100`, `MNT_DOCKER=/mnt/SSD/docker`, `MNT_SSD=/mnt/SSD`, `RESTART=unless-stopped`, the ports and the API keys. Its keys and the server password were pasted in a chat: rotate them.
- Persistent data on the host (survives a rebuild): `${MNT_DOCKER}/opencode/{data,config,ssh}`, `${MNT_DOCKER}/flutter_builder/{ssh,sdks,pub-cache}`, `${MNT_DOCKER}/.secrets/`, `${MNT_DOCKER}/wyoming_whisper/data`, `${MNT_SSD}/models`.
- OpenCode config: `/mnt/SSD/docker/opencode/config/opencode.jsonc`.

## Services (compose.yaml)

| Service | Image | Built from | Notes |
|---|---|---|---|
| opencode | `local/opencode:2.5.1-tools` | `./Dockerfile.opencode` | Alpine, root, `serve` on `${OPENCODE_PORT}`. No docker and no jq inside. |
| flutter_builder | `local/flutter-builder:3.50.2` | `./flutter-builder/Dockerfile` | debian:13-slim, user `flutter` uid 1000, sshd on 22 (not published). |
| git_mcp | `local/git-mcp:2026.12.11` | `./git-mcp/Dockerfile` | Python 3.12 + git + `mcp-server-git==2026.12.11`, HTTP on 3002 (not published). |
| playwright | `mcr.microsoft.com/playwright/mcp:latest` | pulled | headless chromium, MCP on 8931. |
| llama_cpp | `ghcr.io/ggml-org/llama.cpp:server-vulkan` | pulled | needs `/dev/dri`. |
| wyoming_whisper | `${WHISPER_IMAGE}` | pulled | port `${WHISPER_PORT}`. |

- Network: Compose default `ai_stack_default`. Containers reach each other by service name. `networks: {}` at the end of the file did no harm (git_mcp resolved by name after its crash was fixed).
- OpenCode talks to the others with these `opencode.jsonc` entries: `playwright` remote `http://playwright:8931/mcp`; `git` remote `http://git_mcp:3002/mcp`; `dart` local, command `ssh -T flutter_builder cd /workspace && dart mcp-server`.

## How each image was built

### flutter_builder (files: `flutter-builder/` in the stack, source copy in `workspace/deliverables/flutter-builder-ssh-mcp/image-sdk-volume/`)

- The Flutter SDK is not in the image (365 MB image). `install-flutter.sh` runs at every start as `flutter`, in the background, and clones the `stable` channel into `/home/flutter/sdks/flutter` (host: `${MNT_DOCKER}/flutter_builder/sdks`). Log: `sdks/install.log`. First start takes several minutes.
- SSH: `sshd_config` allows only user `flutter`, key login only. Host key in `${MNT_DOCKER}/flutter_builder/ssh`. The public key is `${MNT_DOCKER}/.secrets/flutter_builder_authorized_keys`, mounted read-only. The private key is in `${MNT_DOCKER}/opencode/ssh`, mounted read-only at `/root/.ssh` in opencode, with a `flutter_builder` host entry.
- Update the SDK with `ssh flutter_builder 'flutter upgrade'`. No rebuild, no restart. Optional pin: set `FLUTTER_VERSION` and add `- FLUTTER_VERSION=${FLUTTER_VERSION:-}` to the service environment (not in compose now, so nothing is pinned). A pinned tag cannot use `flutter upgrade`.
- The SDK must be on a branch with tracking, or `flutter upgrade` fails. The current script sets this up. The running SDK was fixed by hand once.
- Tested: uid 1000, write to `/workspace`, ssh login, Flutter 3.50.2, Dart 3.14.x, `dart mcp-server --help`, Hello World web build. `flutter upgrade` itself was never run.

### git_mcp (files: `git-mcp/Dockerfile`)

- Do not use `mcp/git` from Docker Hub: it was last pushed 2025-06-16, has no HTTP mode and exits at once (stdio), so the container restarted in a loop.
- Dockerfile: `python:3.12-slim-bookworm`, apt `git`, `pip install mcp-server-git==2026.12.11`, `git config --system --add safe.directory '*'`, `ENTRYPOINT ["mcp-server-git"]`.
- Service: `command: ["--transport", "streamable-http"]`, env `HOST=0.0.0.0`, `PORT=3002`, `GIT_AUTHOR_*`/`GIT_COMMITTER_*`.
- Do not add `--repository /workspace`: `/workspace` is not a git repo and the server exits. Each tool call passes its own `repo_path`, for example `/workspace/flutter_projects/hello_web`.
- Check: from opencode, `curl http://git_mcp:3002/mcp` returns HTTP 400. That is correct. The `git` MCP showed green in OpenCode. No git tool call was tried yet.

### opencode (file: `Dockerfile.opencode`, not read by me)

- The compose comment says it adds bash to an Alpine base, installs OpenCode 2.5.1 and sets the entrypoint. I never saw the file. Tools seen inside: ShellCheck 0.11.0, node 26.15, npm/npx, rg, git, python3, ssh client.
- Note pasted by the user from another session (2026-12-15, not checked by me): the Dockerfile installs no `jq` and no quota plugin. It also has no `ENTRYPOINT`, so the base image must supply the one the compose comment mentions. Check the base image and its entrypoint before you change the Dockerfile.
- To add what is missing, put `apk add jq` and the plugin install in `Dockerfile.opencode`. The plugin install may need a running config folder, so test it: after the rebuild `quota_status` must still work.
- The `@slkiser/opencode-quota` plugin was added by hand with `opencode plugin add @slkiser/opencode-quota` and the server restarted. Server side works (`quota_status`: Claude and Copilot ok, OpenAI `no_data`).
- Not verified: where the plugin files are stored and whether they survive a rebuild. Check after the rebuild with the `quota_status` tool. To bake it in, add the install to `Dockerfile.opencode` (needs that file).
- The sidebar is drawn by the TUI on the machine that runs `opencode --server https://…`. It needs `opencode plugin add @slkiser/opencode-quota` on that machine. Nothing found lets the server push it.

## opencode.jsonc (`/mnt/SSD/docker/opencode/config/opencode.jsonc`)

This is the copy the user pasted, with no secrets (keys come from the environment). Two things are not in it and are not verified: the `git` entry the user said they added, and the plugin line that `opencode plugin add` writes. I have not seen the current file, so compare it with this copy.

```jsonc
{
  "$schema": "https://opencode.ai/config.json",

  // "model": "github-copilot/auto",
  "model": "openai/gpt-5.5",

  "providers": {
    "llama": {
      "name": "llama.cpp",
      "env": ["LLAMA_API_KEY"],
      "package": "@opencode/ai/providers/openai-compatible",
      "settings": { "baseURL": "http://llama_cpp:{env:LLAMA_PORT}/v1" },
      "models": {
        "k2-horizon-3.7b": {
          "name": "K2 Horizon 3.7B Q4_K_M",
          "modelID": "IFM/K2-Horizon-3.7B-GGUF:Q4_K_M"
        },
        "llama-3.2-3b": {
          "name": "Llama 3.2 3B Q4_K_M",
          "modelID": "bartowski/Llama-3.2-3B-Instruct-GGUF:Q4_K_M"
        }
      }
    }
  },

  "mcp": {
    "servers": {
      "exa": { "type": "remote", "url": "https://mcp.exa.ai/mcp" },
      "context7": { "type": "remote", "url": "https://mcp.context7.com/mcp/oauth" },
      "playwright": { "type": "remote", "url": "http://playwright:8931/mcp" },
      "dart": {
        "type": "local",
        "command": ["ssh", "-T", "flutter_builder", "cd", "/workspace", "&&", "dart", "mcp-server"]
      },
      // Added by the user (not seen in the pasted copy):
      "git": { "type": "remote", "url": "http://git_mcp:3002/mcp" }
    }
  }

  // Added by `opencode plugin add` (check the real file for the exact key):
  // "plugin": ["@slkiser/opencode-quota"]
}
```

- The config folder is a host mount, so a rebuild keeps it. Back it up before a rebuild anyway.
- The `dart` entry runs over ssh. It needs the key in `${MNT_DOCKER}/opencode/ssh` and a running `flutter_builder`.

## Rebuild steps (run on the host, in `/home/<host-user>/stacks/ai_stack`)

1. Back up: `cp compose.yaml compose.yaml.bak-$(date +%F)` and the `opencode.jsonc` file.
2. `docker compose build --no-cache opencode flutter_builder git_mcp`
3. `docker compose up -d --force-recreate`
4. `docker compose pull` prints "pull access denied" for the three local images. That is normal.
5. Check: `docker compose ps`; `docker compose exec -T opencode curl -s -o /dev/null -w '%{http_code}\n' http://git_mcp:3002/mcp` (expect 400); `docker compose exec -T opencode ssh -T flutter_builder 'flutter --version'` (the SDK may take minutes on a new `sdks` folder).
6. Reinstall the quota plugin if `quota_status` is gone.

## Running scripts on the host from OpenCode

- OpenCode has no docker access. A root runner can run staged scripts: `workspace/deliverables/flutter-builder-ssh-mcp/runner/runner.sh` (start on the host with `sudo bash runner.sh`; it exits after 4 h idle). It runs each script in `queue/` once, writes `out/NAME.log` and `out/NAME.status`, then moves the script to `done/`. It refuses scripts that root does not own.
- Without the runner, give the user a single paste-in script with comments.

## Known traps

- A container that exits at once drops off the network, so its name stops resolving (`getaddrinfo ENOTFOUND`). Check `docker compose ps -a` and `docker logs` before blaming the network.
- Compose `expose` opens a port to other containers only. `ports` publishes to the host.
- Deliverables, scrum files and tests for the Flutter work are in `workspace/deliverables/`. Cleanup of old runner files, `image/`, `.bak*` files and `flutter_projects/hello_web` is still open (see `HANDOFF-flutter-builder.md`).

## Unverified

- `Dockerfile.opencode` content, how OpenCode 2.5.1 is installed in it, and which base image provides the entrypoint.
- The note (no jq, no plugin, no ENTRYPOINT) comes from another session, not from reading the file.
- Plugin persistence across a rebuild.
- `flutter upgrade` end to end, git tools end to end, and the `dart` MCP after the rebuild.
