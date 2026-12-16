#!/bin/sh
# Update Office (the AIDE-Staff clone) to STAFF_REPO at STAFF_REPO_VERSION.
# Runs as root: at container start (from the entrypoint) and on demand:
#   docker compose exec -u root aide aide-office-update
# STAFF_REPO_VERSION: "latest" follows the default branch (git pull --ff-only).
# Any other value is a tag or branch and is pinned (detached checkout).
# A new STAFF_REPO, or a switch from a pin back to "latest", clones again:
# Office is a managed copy. Edit the staff in projects/AIDE-Staff, not here.
# DRAFT: tested only in a scratch fixture. Layout: docs/layout.md.
set -eu

OFFICE=${AIDE_HOME:-/home/aide}/office
REPO=${STAFF_REPO:-https://github.com/Uuugh/AIDE-Staff}
VER=${STAFF_REPO_VERSION:-latest}

log() { printf 'aide-office-update: %s\n' "$*" >&2; }
g() { git -c safe.directory='*' -C "$OFFICE" "$@"; }

case $VER in
  *[!A-Za-z0-9._/-]*|"") log "bad STAFF_REPO_VERSION: $VER"; exit 1 ;;
esac

clone() {
  if [ "$VER" = latest ]; then
    git clone --depth 1 -- "$REPO" "$OFFICE"
  else
    git clone --depth 1 --branch "$VER" -- "$REPO" "$OFFICE"
  fi
}

wipe() {
  case $OFFICE in ""|/) log "refusing to empty '$OFFICE'"; exit 1 ;; esac
  find "$OFFICE" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +
}

mkdir -p "$OFFICE"
need_clone=0
if [ ! -d "$OFFICE/.git" ]; then
  need_clone=1
elif [ "$(g remote get-url origin 2>/dev/null || true)" != "$REPO" ]; then
  log "STAFF_REPO changed: cloning $REPO"
  need_clone=1
elif [ "$VER" = latest ] && ! g symbolic-ref -q HEAD >/dev/null 2>&1; then
  log "back to latest: cloning again"
  need_clone=1
fi

if [ "$need_clone" -eq 1 ]; then
  [ -d "$OFFICE/.git" ] && wipe
  clone
elif [ "$VER" = latest ]; then
  g pull --ff-only
else
  g fetch --depth 1 origin "$VER"
  g checkout -q --detach FETCH_HEAD
fi

chmod -R go-w "$OFFICE"
log "Office at $(g rev-parse --short HEAD) ($REPO, $VER)"
