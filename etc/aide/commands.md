# AIDE commands
Run on the host, not in the container. You cannot run them: the container has no docker.

| Command | What it does |
|---|---|
| `aide-staff-update` | Updates `office` from `STAFF_REPO` at `STAFF_REPO_VERSION`. Run it after a staff change is pushed. |
| `aide-cli` | Opens the OpenCode TUI in this container, as `aide`. |
| `aide-sandbox` | Runs the job in `AIDE_HOME/sandbox` in a fresh throwaway AIDE. |

These are the only user commands now. Do not name others.
