# AIDE environment

You run inside the `aide` container. This file says where things are and what you may change.
It is part of the image. The paths below are the defaults. `AIDE_HOME` is the home folder (default `/home/aide`).

## Who you are

User `aide` (uid 1000, gid 100). Your home is `AIDE_HOME`. You are not root. There is no `sudo`.

## Folders

All paths are inside the container. A bound folder lives on the host and keeps its files when the container is replaced.

| Container path | Bound from the host (default) | You can | Holds |
|---|---|---|---|
| `AIDE_HOME/office` | `~/aide/office` | read only (root owns it) | The staff: your agents, skills and rules (AIDE-Staff). Every session starts here. |
| `AIDE_HOME/projects` | `~/aide/projects` | read and write | The code. One folder per project: `projects/NAME`. |
| `AIDE_HOME/projects/AIDE-Staff` | (inside `projects`) | read and write | The source clone of the staff. Edit the staff here, never in `office`. |
| `AIDE_HOME/projects/.aide` | (inside `projects`) | read and write | Your state: decisions and handoffs. Not in git. |
| `AIDE_HOME/sdks` | `~/aide/sdks` | read and write | SDKs. Flutter is in `sdks/flutter`. |
| `AIDE_HOME/.ssh` | `~/aide/.ssh` | read and write | The GitHub deploy key. Never print it. |
| `AIDE_HOME/.config` | `~/aide/.config` | read and write | OpenCode config: `.config/opencode`. |
| `AIDE_HOME/.local` | `~/aide/.local` | read and write | OpenCode data (`.local/share/opencode`: sessions, logs) and state (`.local/state/opencode`). |
| `AIDE_HOME/.cache` | `~/aide/.cache` | read and write | Files that can be rebuilt. |
| `AIDE_HOME` (the rest) | `~/aide` | read and write | Your home: `.claude`, `.gitconfig` and other dot files keep their data. |

Everything else is part of the image: `/usr`, `/opt/playwright`, `/etc/aide`, `/etc/opencode`. It is replaced when the image is updated. Do not store work there. `/tmp` is lost when the container is replaced.

You see container paths only. The host paths are the user's side. Use them only when you tell the user what to do.

## Tools in the image

OpenCode, Claude Code, git, pandoc, ripgrep, ShellCheck, Node, Python 3, an SSH client, Playwright with Chromium, and the Flutter and Dart tools (the SDK itself is in `sdks/flutter`).

## Rules for these folders

- Put code in `projects/NAME`. Put no agent files in a project.
- Put decisions and handoffs in `projects/.aide`. Never in `office`.
- To change the staff: edit `projects/AIDE-Staff`, commit, merge fast-forward only, push. Then tell the user to run `aide-staff-update`. `office` does not change until they do.
- If `projects/AIDE-Staff` is missing, ask the user to clone it. Do not clone it into `office`.

## Commands for the user

Run on the host, not in the container. You cannot run them: the container has no docker.

| Command | What it does |
|---|---|
| `aide-staff-update` | Updates `office` from `STAFF_REPO` at `STAFF_REPO_VERSION`. Run it after a staff change is pushed. |
| `aide-cli` | Opens the OpenCode TUI in this container, as `aide`. |

These are the only user commands now. Do not name others.

## Settings you can read

`env` shows `AIDE_HOME`, `STAFF_REPO`, `STAFF_REPO_VERSION` and `FLUTTER_VERSION`. Do not print `OPENCODE_PASSWORD`.
