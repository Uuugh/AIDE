#!/bin/sh
# shellcheck disable=SC2015
# AIDE entrypoint. Starts as root, prepares the mounts, pulls Office, then runs the command as aide.
# DRAFT: not run yet. Layout: docs/layout.md.
set -eu

AIDE_HOME=${AIDE_HOME:-/home/aide}
OFFICE=$AIDE_HOME/office
STAFF_REPO=${AIDE_STAFF_REPO:-https://github.com/Uuugh/AIDE-Staff.git}
STAFF_REF=${AIDE_STAFF_REF:-main}
FLUTTER_HOME=${FLUTTER_HOME:-$AIDE_HOME/sdks/flutter}
export FLUTTER_HOME
PATH="$FLUTTER_HOME/bin:$FLUTTER_HOME/bin/cache/dart-sdk/bin:$PATH"
export PATH

log() { printf 'aide-entrypoint: %s\n' "$*" >&2; }

# Mount points that Docker created as root: give the top folders to aide.
# Office is NOT in this list: root keeps it.
for d in "$AIDE_HOME" "$AIDE_HOME/.config" "$AIDE_HOME/.local" "$AIDE_HOME/.cache" \
         "$AIDE_HOME/sdks" "$AIDE_HOME/projects"; do
  [ -d "$d" ] && chown aide:users "$d" 2>/dev/null || true
done

# Writable state: decisions and handoffs. Git-ignored, outside Office.
gosu aide mkdir -p "$AIDE_HOME/projects/.aide" || log "WARN: cannot create projects/.aide"

# Office (AIDE-Staff): root owns it, mode 755, so aide reads it and cannot edit it.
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
