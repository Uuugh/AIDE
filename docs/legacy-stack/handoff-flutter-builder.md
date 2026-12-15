# Handoff: Flutter builder over SSH and Dart MCP

Saved 2026-12-11. Read this first, then `deliverables/flutter-builder-ssh-mcp/flutter-builder-ssh-mcp.md`.

## Goal
OpenCode (container `opencode`, root) reaches a Flutter builder container (`flutter_builder`) over SSH.
Dart MCP runs through SSH stdio. No Flutter or Docker CLI in OpenCode.
The user wants the `.md` cleaned up at the end into the correct installation procedure (no failed attempts, no 9a to 9d patch steps).

## Host facts (verified)
- Host user `<host-user>` uid 1000, group `users` gid 100. Host uid 1001 is user `<other-user>`: do NOT use uid 1001 for this project.
- Stack: `/home/<host-user>/stacks/ai_stack` (compose.yaml, Dockerfile.opencode, flutter-builder/). `MNT_DOCKER=/mnt/SSD/docker`.
- The OpenCode `/workspace` is host `/home/<host-user>/stacks/ai_stack/workspace`. `/workspace` is owned by <host-user>:users, mode 755.
- Docker disk `/` is a 42 GB VM disk. About 7.8 GB free. Docker images live in `/var/lib/containerd` (18 GB). `/mnt/SSD` is a separate disk.
- `opencode` runs as root. Its compose mounts include `${MNT_DOCKER}/opencode/ssh:/root/.ssh:ro`.

## What works now (old image, running)
- Key login OpenCode -> builder works. Key: `/mnt/SSD/docker/opencode/ssh/flutter_builder` (+ `config`, root-owned, mode 600; ssh refuses a config owned by another user).
- Public key file: `/mnt/SSD/docker/.secrets/flutter_builder_authorized_keys`. It is now root:root 644 (a stop-gap, for the old image where `flutter` is uid 1001).
- `flutter --version` (3.50.2), `dart --version` (3.14.2) work over ssh. Dart MCP shows connected in OpenCode config (step 10 done).
- Hello World web app built and was seen in a browser (served from the host on port 8081).
- Old image: `local/flutter-builder:3.50.2`, built FROM `ghcr.io/gmeligio/flutter-android:3.50.2`. Its user `flutter` is hardcoded uid/gid 1001 (made for GitHub Actions). Cannot change without a 5.6 GB copy-up layer.

## Problems found and fixes (for the clean procedure)
1. sshd refuses a locked account when `UsePAM no`: use `usermod -p '*' flutter` (not locked).
2. sshd StrictModes: `authorized_keys` must be owned by the login user or root, not group/world writable.
3. ssh refuses a config file not owned by the current user or root. Mounted `/root/.ssh/config` must be root-owned.
4. sshd sessions do not get container ENV. Put PATH, FLUTTER_ROOT, PUB_CACHE in `sshd_config` `SetEnv`. Sessions start in `/home/flutter`.
5. `flutter config --enable-web` is stored in the container. Bake it in the image.
6. uid mismatch: builder user must be uid 1000 so `/workspace` is writable. `usermod -u` duplicates the home dir (layer copy-up): rejected. Decision: build a new image where `flutter` is 1000 from the start.
7. Blocks pasted in an interactive shell must not use `set -e` or `exit`: wrap in `bash -s <<'RUN' ... RUN`.
8. Use absolute paths after `cd`, chained with `&&`. Variables exist only in the shell that set them.
9. Serve the built app from `hello_web/build/web`, not `hello_web/web`.

## In progress (this is where we stopped)
- Decision: rebuild the builder image as a lean image: `debian:13-slim`, Flutter SDK + web only (no Android SDK, JDK, NDK, fastlane, Ruby), user `flutter` uid/gid 1000, sshd, python3. MIT attribution to gmeligio/flutter-docker-image.
- A subagent (session `ses_d9c967b1fffeTyJm3YmRnpZJS3`) writes the files into `deliverables/flutter-builder-ssh-mcp/image/`: `Dockerfile`, `sshd_config`, `start-sshd.sh`, `.dockerignore`, `NOTES.md`. Check they exist and read NOTES.md.
- Not done yet: build script for the runner, the build itself, test, and the cleanup of the `.md`.

## Runner (root on the host)
- Folder: `deliverables/flutter-builder-ssh-mcp/runner/`. Start by the user: `sudo bash /home/<host-user>/stacks/ai_stack/workspace/deliverables/flutter-builder-ssh-mcp/runner/runner.sh`
- It runs `queue/*.sh` (root-owned, mode 644) once, logs to `out/NAME.log` and `out/NAME.status`, then moves them to `done/`. It exits after 4 hours idle (`MAXIDLE`).
- The user stopped it. Do not assume it is running: check `out/` and `ls queue`. I cannot start it (needs the sudo password).
- `held/11a-old-uid-change.sh.disabled` is the old failed uid-change script. Do not run it.
- Stale state to fix: the Dockerfile in `/home/<host-user>/stacks/ai_stack/flutter-builder/` still has the `RUN groupmod -g 1000 flutter && usermod -u 1000 ...` line. `Dockerfile.bak002` exists beside it. The new build will replace that Dockerfile.

## Plan for the build script (queue it when the runner runs)
1. Check `/` has enough free space (the old image must go first).
2. Stop and remove container `flutter_builder`. Remove image `local/flutter-builder:3.50.2`. `docker builder prune -f`.
3. Copy `image/*` into `/home/<host-user>/stacks/ai_stack/flutter-builder/` (back up the old Dockerfile first).
4. `docker compose build flutter_builder`.
5. `chown <host-user>:users` and `chmod 600` on the authorized key file (uid 1000 in the new image).
6. `docker compose up -d flutter_builder`. Test: `id` is 1000, write to `/workspace` works, `ssh flutter_builder 'flutter --version'`, `dart --version`, `dart mcp-server --help`, `flutter build web` of a tiny test app under `/workspace/flutter_projects`.
7. Note: the existing compose `flutter_builder` service has `build: context ./flutter-builder`, `image: local/flutter-builder:3.50.2`, mounts `./workspace:/workspace`, the authorized key (ro) and `${MNT_DOCKER}/flutter_builder/ssh:/var/lib/ssh`. No change needed.
- Risk: if the build fails after the old image is removed, the builder stays down. Record the failure in the log and report it.

## Cleanup of the .md (last task)
Rewrite `flutter-builder-ssh-mcp.md` into the correct procedure only: Variables block, Dockerfile/sshd_config/start-sshd.sh files, key setup, compose changes, build, test, MCP config, cleanup. Fold fixes 1 to 9 into the right steps. Move the failure story to "Methods that fail on this setup". Keep the Appendix A results from real tests and the Sources/Unverified lists, updated. Follow the `help` skill rules (raw Markdown, run the formatter once, chat of one or two sentences, commands in the document, never `0.0.0.0`). Remove `runner` steps from the procedure (the runner is a tool for the agent, not for the installation).
Then delete `deliverables/flutter-builder-ssh-mcp/runner/` leftovers that are not needed, and the `.bak` files named in step 999.

## User preferences seen
- Short chat. Commands go in the document. Do not ask the user to paste long blocks in chat.
- Do not remove the user's commented lines in compose.yaml. Do not use uid 1001. Do not stop `flutter_builder` in cleanup.
- Keep project SSH keys inside the project (`/mnt/SSD/docker/opencode/ssh`), not in `/home/<host-user>/.ssh`.

## Update 2026-12-11 (night)
- DONE: lean image built and tested via runner (`runner/out/sdk-volume.log`): `debian:13-slim`, 365 MB, user flutter uid/gid 1000, Flutter SDK NOT in the image. SDK is in host folder `/mnt/SSD/docker/flutter_builder/sdks` (686 MB) and pub cache in `.../flutter_builder/pub-cache`; both mounted in compose (compose.yaml.bak003 is the backup). Files: `image-sdk-volume/` (Dockerfile, sshd_config, start-sshd.sh, install-flutter.sh, .dockerignore). `image/` is the earlier 2.31 GB variant (SDK in image): delete it in cleanup.
- Tests passed: uid 1000, write to /workspace, ssh login, flutter 3.50.2, dart, `dart mcp-server --help`, Hello World web build in `/workspace/flutter_projects/hello_web` (builder runs as uid 1000).
- User decision: the coder updates the SDK through ssh (`ssh flutter_builder 'flutter upgrade'`), no rebuild, no restart. Optional pin: `FLUTTER_VERSION` in the stack `.env` (compose needs `- FLUTTER_VERSION=${FLUTTER_VERSION:-}` under flutter_builder environment; NOT yet added). Pin is re-applied at each start.
- Running builder: SDK was moved by hand to branch `stable` with tracking (git config remote.origin.fetch +refs/heads/stable:refs/remotes/origin/stable; branch.stable.remote/merge). `flutter upgrade --verify-only` now works. `flutter upgrade` itself NOT yet run.
- The running container uses the OLD install-flutter.sh/Dockerfile (tag clone, FLUTTER_VERSION=3.50.2 forced at start!). The updated source in `image-sdk-volume/` (channel stable, optional pin) is NOT built. Because the old script pins 3.50.2 at each restart, a restart would put the SDK back on the tag. Apply with `runner/staged/sdk-channel.sh` (rebuilds and recreates the builder) after the user agrees to a restart, or fold it into the clean procedure.
- Remaining: (1) test `flutter upgrade` itself; (2) apply sdk-channel.sh with user's OK; (3) add FLUTTER_VERSION line to compose (optional); (4) rewrite the .md as the clean installation procedure; (5) cleanup: delete `image/`, `runner/` (after stopping the runner), `.bak*` files, `/workspace/flutter_projects/hello_web` if the user wants.
