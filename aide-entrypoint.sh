#!/bin/sh
# shellcheck disable=SC2015
# AIDE entrypoint. Starts as root, prepares the volumes, then runs the command as aide.
# DRAFT: not run yet.
set -eu
# The "A && B || warn" lines are intended: a failure only logs a warning.

OFFICE=/home/aide/office
STAFF_REPO=${AIDE_STAFF_REPO:-https://github.com/Uuugh/AIDE-Staff.git}
STAFF_REF=${AIDE_STAFF_REF:-main}
FLUTTER_HOME=${FLUTTER_HOME:-/home/aide/sdks/flutter}

log() { printf 'aide-entrypoint: %s\n' "$*" >&2; }

# Mount points that Docker created as root: give the top folders to aide.
for d in /home/aide/opencode /home/aide/opencode/config /home/aide/opencode/data \
         /home/aide/sdks /home/aide/projects; do
  [ -d "$d" ] && chown aide:users "$d" 2>/dev/null || true
done

# OpenCode reads ~/.config/opencode and ~/.local/share/opencode (XDG).
# The mounts are at /home/aide/opencode/{config,data}, so link them. Not tested.
gosu aide mkdir -p /home/aide/.config /home/aide/.local/share
[ -e /home/aide/.config/opencode ] || gosu aide ln -s /home/aide/opencode/config /home/aide/.config/opencode
[ -e /home/aide/.local/share/opencode ] || gosu aide ln -s /home/aide/opencode/data /home/aide/.local/share/opencode

# Office (AIDE-Staff): root owns it, mode 755, so aide can read it and not edit it.
# A failure here never stops the container: it starts with the existing copy.
if [ ! -d "$OFFICE/.git" ]; then
  git clone --depth 1 --branch "$STAFF_REF" "$STAFF_REPO" "$OFFICE" \
    || log "WARN: could not clone $STAFF_REPO ($STAFF_REF)"
else
  # fetch + checkout also works for a tag, where "git pull --ff-only" does not.
  git -C "$OFFICE" fetch --depth 1 origin "$STAFF_REF" \
    && git -C "$OFFICE" checkout -q --detach FETCH_HEAD \
    || log "WARN: could not update Office; using the existing copy"
fi
[ -d "$OFFICE" ] && chmod -R go-w "$OFFICE" 2>/dev/null || true

# Flutter SDK: installed once into the sdks mount. FLUTTER_VERSION is optional:
# empty = the stable channel (flutter upgrade works), a tag = pinned (upgrade does not work).
if [ ! -x "$FLUTTER_HOME/bin/flutter" ]; then
  FLUTTER_REF=${FLUTTER_VERSION:-stable}
  log "installing Flutter $FLUTTER_REF into $FLUTTER_HOME"
  gosu aide git clone --depth 1 --branch "$FLUTTER_REF" \
    https://github.com/flutter/flutter.git "$FLUTTER_HOME" \
    && gosu aide flutter --version >/dev/null \
    || log "WARN: Flutter install failed"
fi

exec gosu aide "$@"
