# AIDE folders
All paths are inside the container. A bound folder lives on the host and keeps its files when the container is replaced.

| Container path | Bound from the host (default) | You can | Holds |
|---|---|---|---|
| `AIDE_HOME/office` | `~/aide/office` | read only (root owns it) | The staff: your agents, skills and rules (AIDE-Staff). Every session starts here. |
| `AIDE_HOME/projects` | `~/aide/projects` | read and write | The code. One folder per project: `projects/NAME`. |
| `AIDE_HOME/projects/AIDE-Staff` | (inside `projects`) | read and write | The source clone of the staff. Edit the staff here, never in `office`. |
| `AIDE_HOME/.local/state/aide` | (inside `.local`) | read and write | Your state: decisions and handoffs. Not in git. |
| `AIDE_HOME/sdks` | `~/aide/sdks` | read and write | SDKs. Flutter is in `sdks/flutter`. |
| `AIDE_HOME/.ssh` | `~/aide/.ssh` | read only | The GitHub key. Never print it. |
| `AIDE_HOME/models` | `~/aide/models` | read only | Local models, written by llama.cpp and whisper. |
| `AIDE_HOME/.config` | `~/aide/.config` | read and write | OpenCode config: `.config/opencode`. |
| `AIDE_HOME/.local` | `~/aide/.local` | read and write | OpenCode data (`.local/share/opencode`: sessions, logs) and state (`.local/state/opencode`). |
| `AIDE_HOME/.cache` | `~/aide/.cache` | read and write | Files that can be rebuilt. |
| `AIDE_HOME` (the rest) | `~/aide` | read and write | Your home: `.claude`, `.gitconfig` and other dot files keep their data. |

Everything else is part of the image: `/usr`, `/opt/playwright`, `/etc/aide`, `/etc/opencode`. It is replaced when the image is updated. Do not store work there. `/tmp` is lost when the container is replaced.

You see container paths only. The host paths are the user's side. Use them only when you tell the user what to do.
