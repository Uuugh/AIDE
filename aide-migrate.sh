#!/usr/bin/env bash
# aide-migrate.sh - copy data from an older setup into the AIDE layout. Alias: aide-move-staff.
# Run on the Docker HOST as root (sudo). It only COPIES. It never deletes or overwrites:
# an existing file in the new folder is kept. The old folders stay as they are.
# Layout: docs/layout.md. Shell: bash 4+ (GNU cp, sed, getent).
set -Eeuo pipefail

OLD=
NEW=
PROJECTS=
UID_=1000
GID_=100
DRY_RUN=0

usage() {
  cat <<'EOF'
Usage: sudo bash aide-migrate.sh [options]

  --projects DIR   old OpenCode /workspace folder on the host.
                   Copies repo/*, deliverables, flutter_projects into new/projects and the
                   decision log and handoffs into new/.local/state/aide.
  --old DIR        old data folder, holds opencode/{config,data}
  --new DIR        AIDE data folder on the host (PATH_HOME)        [~/aide of the sudo user]
  --uid N, --gid N owner of the new folders                        [1000, 100]
  --dry-run        print what would be done; change nothing
  -h, --help       this text

Give --projects, --old, or both.
With --old: config -> .config/opencode, data -> .local/share/opencode,
config/claude_auth -> .claude, config/github_ssh -> ssh (paths in its ssh_config are rewritten).
Does not touch compose.yaml or .env, and does not stop the old containers.
Exit: 0 ok, 1 runtime problem, 2 usage error.
EOF
}

die() { printf 'aide-migrate: %s\n' "$*" >&2; exit 1; }
usage_error() { printf 'aide-migrate: %s\n' "$*" >&2; usage >&2; exit 2; }
log() { printf 'aide-migrate: %s\n' "$*" >&2; }

run() {
  if (( DRY_RUN )); then
    printf '[dry-run]' >&2; printf ' %q' "$@" >&2; printf '\n' >&2
  else
    "$@"
  fi
}

# Copy the entries of directory $1 into directory $2 without overwriting.
# Names listed after the second argument are skipped.
copy_dir() {
  local src=$1 dst=$2 entry name skip s
  shift 2
  [[ -d $src ]] || { log "skip (not found): $src"; return 0; }
  run mkdir -p -- "$dst"
  for entry in "$src"/* "$src"/.[!.]* ; do
    [[ -e $entry || -L $entry ]] || continue
    name=${entry##*/}
    skip=0
    for s in "$@"; do [[ $name == "$s" ]] && skip=1; done
    (( skip )) && continue
    run cp -an -- "$entry" "$dst/"
  done
}

main() {
  while (( $# )); do
    case $1 in
      --old) [[ $# -ge 2 ]] || usage_error "--old needs a value"; OLD=$2; shift 2 ;;
      --old=*) OLD=${1#*=}; shift ;;
      --new) [[ $# -ge 2 ]] || usage_error "--new needs a value"; NEW=$2; shift 2 ;;
      --new=*) NEW=${1#*=}; shift ;;
      --projects) [[ $# -ge 2 ]] || usage_error "--projects needs a value"; PROJECTS=$2; shift 2 ;;
      --projects=*) PROJECTS=${1#*=}; shift ;;
      --uid) [[ $# -ge 2 ]] || usage_error "--uid needs a value"; UID_=$2; shift 2 ;;
      --uid=*) UID_=${1#*=}; shift ;;
      --gid) [[ $# -ge 2 ]] || usage_error "--gid needs a value"; GID_=$2; shift 2 ;;
      --gid=*) GID_=${1#*=}; shift ;;
      --dry-run) DRY_RUN=1; shift ;;
      -h|--help) usage; return 0 ;;
      --) shift; break ;;
      -*) usage_error "unknown option: $1" ;;
      *) usage_error "unexpected argument: $1" ;;
    esac
  done
  (( $# == 0 )) || usage_error "unexpected argument: $1"
  [[ $UID_ =~ ^[0-9]+$ && $GID_ =~ ^[0-9]+$ ]] || usage_error "--uid and --gid must be numbers"

  if [[ -z $NEW ]]; then
    local user home
    user=${SUDO_USER:-$(id -un)}
    home=$(getent passwd "$user" | cut -d: -f6) || true
    [[ -n $home ]] || home=$HOME
    NEW=$home/aide
  fi
  OLD=${OLD%/}; NEW=${NEW%/}
  [[ -n $NEW ]] || usage_error "empty path"
  [[ -n $OLD || -n $PROJECTS ]] || usage_error "give --projects, --old, or both"
  [[ $OLD != "$NEW" ]] || die "--old and --new are the same folder"
  if [[ -n $OLD ]]; then
    [[ -d $OLD/opencode/config ]] || die "not found: $OLD/opencode/config"
    [[ -d $OLD/opencode/data ]] || die "not found: $OLD/opencode/data"
  fi
  [[ -z $PROJECTS || -d $PROJECTS ]] || die "not a folder: $PROJECTS"
  if (( ! DRY_RUN )) && (( EUID != 0 )); then die "run as root (sudo), or use --dry-run"; fi

  log "old:  ${OLD:-none}"
  log "new:  $NEW"
  (( DRY_RUN )) && log "dry run: nothing is changed"

  # 1. Folders.
  run mkdir -p -- "$NEW"/{.config,.local/share,.local/state,.cache,projects,sdks,.ssh,office}

  if [[ -n $OLD ]]; then
  # 2. OpenCode config, minus the two folders that go elsewhere.
  copy_dir "$OLD/opencode/config" "$NEW/.config/opencode" claude_auth github_ssh

  # 3. Claude login.
  copy_dir "$OLD/opencode/config/claude_auth" "$NEW/.claude"

  # 4. GitHub deploy key. ssh_config becomes "config", which ssh reads by default.
  copy_dir "$OLD/opencode/config/github_ssh" "$NEW/.ssh"
  if (( ! DRY_RUN )) && [[ -f $NEW/.ssh/ssh_config && ! -e $NEW/.ssh/config ]]; then
    sed 's#/root/\.config/opencode/github_ssh/#/home/aide/.ssh/#g' "$NEW/.ssh/ssh_config" > "$NEW/.ssh/config"
    log "wrote $NEW/.ssh/config (key paths now /home/aide/.ssh/)"
  fi

  # 5. OpenCode data.
  copy_dir "$OLD/opencode/data" "$NEW/.local/share/opencode"
  fi

  # 6. Projects, decision log and handoffs (optional).
  if [[ -n $PROJECTS ]]; then
    run mkdir -p -- "$NEW/.local/state/aide"
    if [[ -d $PROJECTS/repo ]]; then
      # AIDE-Staff is not copied: AIDE clones it into office itself.
      copy_dir "$PROJECTS/repo" "$NEW/projects/repo" AIDE-Staff
    fi
    for d in deliverables flutter_projects; do
      copy_dir "$PROJECTS/$d" "$NEW/projects/$d"
    done
    if [[ -f $PROJECTS/.agents/agents/decisions.tsv ]]; then
      run cp -an -- "$PROJECTS/.agents/agents/decisions.tsv" "$NEW/.local/state/aide/"
    fi
    for f in "$PROJECTS"/.agents/agents/*-handoff.md; do
      [[ -e $f ]] || continue
      run cp -an -- "$f" "$NEW/.local/state/aide/"
    done
  fi

  # 7. Ownership and modes. Office is left alone: root keeps it, and everything in it.
  run chown "$UID_:$GID_" -- "$NEW"
  local entry
  for entry in "$NEW"/* "$NEW"/.[!.]*; do
    [[ -e $entry && ${entry##*/} != office ]] || continue
    run chown -R "$UID_:$GID_" -- "$entry"
  done
  run chmod 700 -- "$NEW/.ssh"
  if (( ! DRY_RUN )); then
    find "$NEW/.ssh" -type f -name 'id_*' ! -name '*.pub' -exec chmod 600 {} +
  fi

  log "done. The old folders are unchanged."
  if [[ -n $OLD ]]; then log "Restart AIDE to load the copied settings: docker restart aide"; fi
}

main "$@"
