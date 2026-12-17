# AIDE folder rules
- Put code in `projects/NAME`. Put no agent files in a project.
- Put decisions and handoffs in `~/.local/state/aide`. Never in `office`.
- To change the staff: edit `projects/AIDE-Staff`, commit, merge fast-forward only, push. Then tell the user to run `aide-staff-update`. `office` does not change until they do.
- If `projects/AIDE-Staff` is missing, ask the user to clone it. Do not clone it into `office`.
