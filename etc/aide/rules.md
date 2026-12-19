# AIDE folder rules
- Put code in `projects/NAME`. Put no agent files in a project.
- Put decisions and handoffs in `~/.local/state/aide`. Never in `staff`.
- Rules, agents, skills: edit `projects/AIDE-Staff`, commit, push. Then the user runs `aide-staff-update`. `staff` is read only.
- The image (tools, packages, `/etc` settings, compose, installer): edit `projects/AIDE-Office`, push, CI builds, then the user runs `docker pull`.
- If a clone is missing, ask the user to clone it. Never clone into `staff`.
