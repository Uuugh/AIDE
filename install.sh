#!/usr/bin/env bash
# Install AIDE on a Docker host. It asks for a few values, then does the rest.
# Run it again any time to change a value: Enter keeps the current one. Data is never deleted.
set -euo pipefail

RAW=https://raw.githubusercontent.com/Uuugh/AIDE/main
STACK=
BASE=
SOURCE=
BASHRC=${AIDE_BASHRC:-/etc/bash.bashrc}
START=1
DRY_RUN=0
CHANGED=0
OWNER=1000:100

usage() {
  cat <<'EOF'
Usage: bash install.sh [options]

  --base DIR     base folder (PATH_STACK); skips the first question
  --source DIR   copy compose.yaml and .env from DIR instead of downloading
  --no-start     set up only; do not start the containers
  --dry-run      print what would be done; change nothing
  -h, --help     this text

It shows the .env settings section by section, and asks about a section only if
you want to change it. Then the web password and the sandbox API key.
Run it again any time to change one of them.
Exit: 0 ok, 1 runtime problem, 2 usage error.
EOF
}
die() { printf 'install: %s\n' "$*" >&2; exit 1; }
usage_error() { printf 'install: %s\n' "$*" >&2; usage >&2; exit 2; }
say() { printf '\n== %s\n' "$*"; }

run() {
  if (( DRY_RUN )); then
    printf '[dry-run]'; printf ' %q' "$@"; printf '\n'
  else
    "$@"
  fi
}
as_root() { if (( EUID == 0 )); then run "$@"; else run sudo "$@"; fi; }

# Instructions the user needs at this point, in a box of stars.
box() {
  local line width=74 stars
  local -a lines=()
  while IFS= read -r line; do
    lines+=("$line")
    if (( ${#line} > width )); then width=${#line}; fi
  done
  printf -v stars '%*s' "$((width + 4))" ''
  stars=${stars// /*}
  # box '' leaves out the blank line above the box.
  printf '%s%s\n' "${1-$'\n'}" "$stars"
  for line in "${lines[@]}"; do printf '* %-*s *\n' "$width" "$line"; done
  printf '%s\n' "$stars"
}

# ask VARIABLE "Question" "default"
ask() {
  local reply=
  read -r -p "$2${3:+ [$3]}: " reply || true
  printf -v "$1" '%s' "${reply:-$3}"
}

# Value of KEY in .env, without quotes. Empty if not set.
env_get() {
  [[ -f .env ]] || return 0
  sed -n "s/^$1=//p" .env | tail -n 1 | sed 's/[[:space:]]*#.*$//; s/^"\(.*\)"$/\1/'
}

# Set KEY in .env, replacing its commented or set line.
env_set() {
  local key=$1 value=$2 tmp
  [[ -n $value ]] || return 0
  [[ $value == "$(env_get "$key")" ]] || CHANGED=1
  case $value in *[\"\$\`\\]*) die "$key must not contain \" \$ \` or \\" ;; esac
  if (( DRY_RUN )); then printf '[dry-run] set %s in .env\n' "$key"; return 0; fi
  tmp=$(mktemp ./.env.XXXXXX)
  K=$key V=$value awk '
    BEGIN { k = ENVIRON["K"]; line = k "=\"" ENVIRON["V"] "\"" }
    !done && ($0 ~ "^(# )?" k "=") { print line; done = 1; next }
    { print }
    END { if (!done) print line }' .env > "$tmp"
  cat "$tmp" > .env
  rm -f -- "$tmp"
}

fetch() {
  if [[ -n $SOURCE ]]; then run cp -- "$SOURCE/$1" "$1"; else run curl -fsSL -o "$1" "$RAW/$1"; fi
}

# secret FILE "Question" "default shown" [random]. Enter keeps the current value.
secret() {
  local value='' hint=" [$3]"
  [[ -s $1 ]] && hint=' [keep the current one]'
  read -r -s -p "$2$hint: " value || true
  printf '\n'
  [[ -z $value && -s $1 ]] && return 0
  if [[ -z $value && ${4:-} == random ]]; then
    value=$(head -c 18 /dev/urandom | base64 | tr -d '/+=')
    printf 'Your new web password (save it now): %s\n' "$value"
  fi
  [[ -z $value && -e $1 ]] && return 0
  if (( DRY_RUN )); then printf '[dry-run] write %s\n' "$1"; return 0; fi
  # Remove first: an older file may belong to another user.
  rm -f -- "$1"
  (umask 077; printf '%s' "$value" > "$1")
  CHANGED=1
}

# Make the GitHub SSH key once, in the folder that becomes ~/.ssh inside AIDE.
github_key() {
  local dir=$1
  PUBKEY=
  if (( DRY_RUN )); then printf '[dry-run] make a key in %s\n' "$dir"; return 0; fi
  if ! command -v ssh-keygen >/dev/null 2>&1; then echo "ssh-keygen is missing: no GitHub key made"; return 0; fi
  if ! as_root test -f "$dir/id_ed25519"; then
    as_root ssh-keygen -q -t ed25519 -N '' -C aide -f "$dir/id_ed25519"
  fi
  if ! as_root test -e "$dir/config"; then
    printf '%s\n' 'Host github.com' '  IdentityFile ~/.ssh/id_ed25519' '  IdentitiesOnly yes' \
      '  StrictHostKeyChecking accept-new' | as_root tee "$dir/config" >/dev/null
  fi
  PUBKEY=$(as_root cat "$dir/id_ed25519.pub")
  local file
  for file in "$dir/id_ed25519" "$dir/id_ed25519.pub" "$dir/config"; do as_root chown "$OWNER" "$file"; done
}

github_help() {
  [[ -n ${PUBKEY:-} ]] || return 0
  box <<EOF
To let AIDE push to GitHub (once):
1. github.com -> your picture (upper right) -> Settings
   -> SSH and GPG keys -> New SSH key
   Title        AIDE
   Key type     Authentication Key
   Key          the line under this box
   > Add SSH key

This key reaches all your repos. For one repo only, use instead:
   the repo -> Settings -> Deploy keys -> Add deploy key
   and check "Allow write access".
EOF
  printf '\n%s\n' "$PUBKEY"
}

add_alias() {
  local line="alias $1='$2'"
  grep -qs "^alias $1=" "$BASHRC" && return 0
  if (( DRY_RUN )); then printf '[dry-run] add to %s: %s\n' "$BASHRC" "$line"; return 0; fi
  if [[ -w $BASHRC ]]; then printf '%s\n' "$line" >> "$BASHRC"
  else printf '%s\n' "$line" | sudo tee -a "$BASHRC" >/dev/null; fi
}

# The steps of an install: the .env sections, then the two steps after them.
steps() {
  printf '%s\n' "Download docker files"
  variables | sed -n 's/^#//p'
  printf '%s\n' "Set up and start"
}

# What a step is about, in plain words.
about() {
  case $1 in
    Download*) echo "compose.yaml and .env, into your stack folder" ;;
    Credentials) echo "git config, web login, and sandbox login" ;;
    Server) echo "time zone, web page port, restarts" ;;
    Versions) echo "which AIDE, agents and Flutter you get" ;;
    Bind*) echo "where your files are saved on this computer" ;;
    OpenCode*) echo "rarely changed paths inside AIDE; most people skip" ;;
    Automatic*) echo "when AIDE updates itself" ;;
    Local*) echo "only if you run your own AI model" ;;
    Sandbox) echo "limits for trying code you do not trust" ;;
    Set*) echo "creates the folders and commands, starts AIDE" ;;
  esac
}

overview() {
  local n=0 title
  cat <<'EOF'
This script installs AIDE, an OpenCode CLI and web page with:
  - Claude Code
  - Flutter and Dart
  - Playwright with Chromium (browser testing)
  - git, pandoc, ripgrep, ShellCheck, Node, Python
  - AIDE-Staff agents and skills
Overview of Steps:
EOF
  while IFS= read -r title; do
    n=$((n + 1))
    printf '  %2d. %-24s %s\n' "$n" "$title" "$(about "$title")"
  done < <(steps)
}

# Header of a step: its number, its name and what it is about.
step() {
  local title=$1 n=0 total=0 found=0 line
  while IFS= read -r line; do
    total=$((total + 1))
    if [[ $line == "$title" ]]; then found=1; n=$total; fi
  done < <(steps)
  (( found )) || die "unknown step: $title"
  local hint=' (Enter accepts the [default])'
  # The last step asks nothing.
  if (( n == total )); then hint=''; fi
  printf '\n[%s/%s] %s%s\n' "$n" "$total" "$title" "$hint"
}

# NAME|default shown|what it is. The order is the order of the questions.
# A variable that is not set in .env gets the default that compose.yaml holds.
variables() {
  cat <<'EOF'
#Credentials
GIT_USER_NAME|none|git name
GIT_USER_EMAIL|none|git email
#Server
TZ|UTC|time zone
OPENCODE_PORT|4096|OpenCode port
RESTART|unless-stopped|restart policy
#Versions
AIDE_VERSION|latest|image version
STAFF_REPO|https://github.com/Uuugh/AIDE-Staff|agents/skills repo
STAFF_REPO_VERSION|latest|agents/skills version
FLUTTER_VERSION|stable|Flutter version
#Bind mounts
PATH_HOME|$PATH_STACK/aide|data folder
PATH_CONFIG|$PATH_HOME/.config|settings
PATH_LOCAL|$PATH_HOME/.local|sessions and logs
PATH_CACHE|$PATH_HOME/.cache|cache
PATH_OFFICE|$PATH_HOME/office|agents and skills
PATH_PROJECTS|$PATH_HOME/projects|your code
PATH_SDKS|$PATH_HOME/sdks|SDKs
PATH_SSH|$PATH_HOME/.ssh|SSH key
PATH_SANDBOX|$PATH_HOME/sandbox|sandbox jobs
PATH_MODELS|$PATH_HOME/models|local models
PATH_SECRETS|./.secrets|password files
#OpenCode XDG paths
AIDE_HOME|/home/aide|home inside AIDE
XDG_CONFIG_HOME|$AIDE_HOME/.config|settings inside AIDE
XDG_DATA_HOME|$AIDE_HOME/.local/share|data inside AIDE
XDG_STATE_HOME|$AIDE_HOME/.local/state|state inside AIDE
XDG_CACHE_HOME|$AIDE_HOME/.cache|cache inside AIDE
#Automatic updates
WATCHTOWER_VERSION|latest|Watchtower Version
WATCHTOWER_SCHEDULE|0 0 4 * * *|Watchtower update sched
#Local model (optional)
LLAMA_PORT|8080|Local (llama) port
#Sandbox
SANDBOX_MODEL|OpenCode default|sandbox model
SANDBOX_TIMEOUT|900|seconds per sandbox run
SANDBOX_MEMORY|4g|sandbox memory
SANDBOX_CPUS|2|sandbox CPUs
EOF
}

# Sets current and shown for one variable. data is the data folder.
lookup() {
  local key=$1 def=$2
  current=$(env_get "$key")
  shown=${current:-$def}
  case $key in
    GIT_USER_NAME) current=${current:-$(git config --global user.name 2>/dev/null || true)}; shown=${current:-none} ;;
    GIT_USER_EMAIL) current=${current:-$(git config --global user.email 2>/dev/null || true)}; shown=${current:-none} ;;
    TZ) current=${current:-$(cat /etc/timezone 2>/dev/null || true)}; shown=${current:-$def} ;;
    PATH_HOME) current=${current:-$BASE/aide}; shown=$current ;;
    PATH_SECRETS) ;;
    PATH_*) if [[ -z $current ]]; then shown=$data${def#\$PATH_HOME}; fi ;;
  esac
}

# One crontab field: numbers, *, lists, ranges and steps, within minimum and maximum.
# From syskit (syskit_cron_field).
valid_cron_field() {
  local field=$1 minimum=$2 maximum=$3 part base step low high
  local -a parts=()
  [[ $field =~ ^[0-9*/,-]+$ && $field != ,* && $field != *, && $field != *,,* ]] || return 1
  IFS=, read -r -a parts <<< "$field"
  for part in "${parts[@]}"; do
    base=$part
    if [[ $part == */* ]]; then
      base=${part%%/*}; step=${part#*/}
      [[ $step =~ ^[0-9]{1,2}$ ]] && ((10#$step>=1 && 10#$step<=maximum+1)) || return 1
    fi
    [[ $base == '*' ]] && continue
    if [[ $base =~ ^([0-9]{1,2})-([0-9]{1,2})$ ]]; then
      low=$((10#${BASH_REMATCH[1]})); high=$((10#${BASH_REMATCH[2]}))
    elif [[ $base =~ ^[0-9]{1,2}$ ]]; then
      low=$((10#$base)); high=$low
    else
      return 1
    fi
    ((low>=minimum && high<=maximum && low<=high)) || return 1
  done
}

# Watchtower's six fields: second minute hour day month weekday.
valid_schedule() {
  local -a f=()
  read -r -a f <<< "$1"
  (( ${#f[@]} == 6 )) || return 1
  valid_cron_field "${f[0]}" 0 59 && valid_cron_field "${f[1]}" 0 59 &&
    valid_cron_field "${f[2]}" 0 23 && valid_cron_field "${f[3]}" 1 31 &&
    valid_cron_field "${f[4]}" 1 12 && valid_cron_field "${f[5]}" 0 6
}

valid_port() { [[ $1 =~ ^[0-9]{1,5}$ ]] && ((10#$1>=1 && 10#$1<=65535)); }

# Says what is wrong with an answer. Empty means "not set" and is fine.
valid_answer() {
  local key=$1 value=$2 problem=''
  [[ -n $value ]] || return 0
  case $value in *[\"\$\`\\]*) problem="must not contain \" \$ \` or \\" ;; esac
  case $key in
    PATH_SECRETS) ;;
    PATH_*) [[ $value == /* ]] || problem="must be a full path, starting with /" ;;
    *_PORT) valid_port "$value" || problem="must be a number from 1 to 65535" ;;
    WATCHTOWER_SCHEDULE) valid_schedule "$value" || problem="must be six crontab fields, each in range" ;;
  esac
  [[ -z $problem ]] && return 0
  printf '  %s %s\n' "$key" "$problem"
  return 1
}

# Ask for one variable and save it. Enter keeps the value in [ ].
ask_one() {
  local key def help value='' current shown prompt
  IFS='|' read -r key def help <<<"$1"
  lookup "$key" "$def"
  printf -v prompt '  %-*s (%s) [%s]: ' "$width" "$help" "$key" "$shown"
  if [[ $key == WATCHTOWER_SCHEDULE ]]; then
    box '' <<'EOF'
The scheduler crontab has six fields, in this order (* means every one):
    second  minute  hour  day-of-month  month  day-of-week (0 = Sunday)
    0 0 4 * * *     every day at 04:00
    0 30 3 * * 0    every Sunday at 03:30
    0 0 */6 * * *   every 6 hours
EOF
  fi
  local reply more
  while :; do
    more=1 reply=''
    read -r -p "$prompt" reply || more=0
    value=${reply:-$current}
    valid_answer "$key" "$value" && break
    (( more )) || die "no valid answer for $key"
  done
  if [[ -n $reply ]]; then typed=1; fi
  if [[ $key == PATH_HOME ]]; then data=$value; fi
  env_set "$key" "$value"
}

# One step: ask each of its values. After a change, confirm before moving on.
section() {
  # every "(" sits in one column: 23 is the longest label
  local title=$1 row key def help width=23 typed next
  shift
  step "$title"
  for row in "$@"; do
    IFS='|' read -r key def help <<<"$row"
    if (( ${#help} > width )); then width=${#help}; fi
  done
  while :; do
    typed=0
    for row in "$@"; do ask_one "$row"; done
    if [[ $title == Credentials ]]; then passwords; github_step; fi
    (( typed )) || return 0
    next=
    read -r -p "Move on? (no = ask this step again) [yes]: " next || true
    [[ $next == [nN]* ]] || return 0
  done
}

# Empty the sandbox key file. Compose needs the file to exist.
clear_sandbox_key() {
  if (( DRY_RUN )); then printf '[dry-run] empty %s\n' "$1"; return 0; fi
  if [[ -s $1 ]]; then echo "  Removed the saved sandbox key"; CHANGED=1; fi
  rm -f -- "$1"
  (umask 077; : > "$1")
}

# Ask how the sandbox logs in, then for the key or token. $1 is the key file.
sandbox_login() {
  local file=$1 reply more was=1 choice
  if [[ -s $file ]]; then
    was=3
    [[ $(env_get SANDBOX_KEY_ENV) != CLAUDE_CODE_OAUTH_TOKEN ]] || was=2
  fi
  while :; do
    more=1 reply=''
    read -r -p "  sandbox login 1) none (sandbox inactive) 2) Claude subscription 3) API key [$was]: " reply || more=0
    choice=${reply:-$was}
    case $choice in 1|2|3) break ;; esac
    printf '  sandbox login must be 1, 2 or 3\n'
    (( more )) || die "no valid answer for the sandbox login"
  done
  # A key of one kind is never used as the other.
  if [[ $choice == 1 || $choice != "$was" ]]; then clear_sandbox_key "$file"; fi
  case $choice in
    2)
      env_set SANDBOX_KEY_ENV CLAUDE_CODE_OAUTH_TOKEN
      box <<'EOF'
1. On a computer with Claude Code and a browser, run:
     claude setup-token
2. Code in the sandbox can read this token and use your Claude plan.
   It lasts a year. To cancel it: claude.ai -> Settings -> Claude Code
3. Paste it below. Press Enter to skip; you can rerun this script later.
EOF
      secret "$file" "  sandbox token           (sandbox_api_key)" "skip" ;;
    3)
      sandbox_provider
      secret "$file" "  sandbox API key         (sandbox_api_key)" "skip" ;;
  esac
}

# Ask who the sandbox key is from, save the variable name, and show where to make the key.
sandbox_provider() {
  local reply='' choice url key_env
  case $(env_get SANDBOX_KEY_ENV) in
    OPENAI_API_KEY) choice=2 ;;
    OPENCODE_API_KEY) choice=3 ;;
    *) choice=1 ;;
  esac
  local more
  while :; do
    more=1 reply=''
    read -r -p "  sandbox provider 1) Claude 2) OpenAI 3) OpenCode [$choice]: " reply || more=0
    case ${reply:-$choice} in
      1) key_env=ANTHROPIC_API_KEY url=https://platform.claude.com/keys/api-keys; break ;;
      2) key_env=OPENAI_API_KEY url=https://platform.openai.com/api-keys; break ;;
      3) key_env=OPENCODE_API_KEY url=https://opencode.ai/auth; break ;;
    esac
    printf '  sandbox provider must be 1, 2 or 3\n'
    (( more )) || die "no valid answer for the sandbox provider"
  done
  env_set SANDBOX_KEY_ENV "$key_env"
  box <<EOF
1. Create a new key named aide-sandbox:
     $url
2. Set a small spending limit on your account. API use costs extra.
3. Paste it below. Press Enter to skip; you can rerun this script later.
EOF
}

# The folder that becomes ~/.ssh inside AIDE, from what .env holds now.
ssh_folder() {
  local dir
  dir=$(env_get PATH_SSH)
  [[ -n $dir ]] || { dir=$(env_get PATH_HOME); dir=${dir:-$BASE/aide}/.ssh; }
  printf '%s' "$dir"
}

# Step 2: make the key and say where to add it.
github_step() {
  KEY_DIR=$(ssh_folder)
  run mkdir -p -- "$KEY_DIR"
  github_key "$KEY_DIR"
  github_help
}

# A later step may change the folder. Only a key made here (comment "aide") is moved.
move_key() {
  local new=$1 file
  [[ -n ${KEY_DIR:-} && $KEY_DIR != "$new" ]] || return 0
  as_root test -e "$new/id_ed25519" && return 0
  as_root grep -qs ' aide$' "$KEY_DIR/id_ed25519.pub" || return 0
  for file in id_ed25519 id_ed25519.pub; do as_root mv -- "$KEY_DIR/$file" "$new/$file"; done
  echo "Moved the GitHub key to $new"
}

# Web password, sandbox key and llama key, as files.
passwords() {
  local secrets
  secrets=$(env_get PATH_SECRETS); secrets=${secrets:-./.secrets}
  run mkdir -p -- "$secrets"
  run chmod 700 "$secrets"
  printf '  opencode user name      (hardcoded by OpenCode and cannot be changed) : opencode\n'
  secret "$secrets/opencode_password" "  opencode password       (opencode_password)" "auto-generated" random
  if (( ! DRY_RUN )) && [[ ! -s $secrets/opencode_password ]]; then
    rm -f -- "$secrets/opencode_password"
    die "the web password cannot be empty"
  fi
  box <<'EOF'
The sandbox is for agents to test skills or code obtained from elsewhere.
"aide-sandbox" runs a second, temporary AIDE that is deleted afterwards.
Sandbox agents and code cannot see your projects, SSH key or web password.
Sandbox agents and code CAN reach the network.
The code in the sandbox can read this key, so never use your real key.
EOF
  sandbox_login "$secrets/sandbox_api_key"
  if [[ ! -e $secrets/llama_api_key ]]; then
    if (( DRY_RUN )); then printf '[dry-run] write %s\n' "$secrets/llama_api_key"
    else head -c 24 /dev/urandom | base64 > "$secrets/llama_api_key"; fi
  fi
  local file
  for file in "$secrets/opencode_password" "$secrets/sandbox_api_key" "$secrets/llama_api_key"; do
    if [[ -O $file ]]; then run chmod 600 "$file"; fi
  done
  # The sandbox runs as uid 1000 and must read its own key.
  (( $(id -u) == 1000 )) || as_root chown "$OWNER" "$secrets/sandbox_api_key"

}

questions() {
  local line title='' data=$BASE/aide
  local -a rows=()
  # The list is read on fd 3, so that the answers still come from the keyboard.
  while IFS= read -r -u 3 line; do
    if [[ $line == '#'* ]]; then
      if [[ -n $title ]]; then section "$title" "${rows[@]}"; fi
      title=${line#\#}
      rows=()
    else
      rows+=("$line")
    fi
  done 3< <(variables)
  section "$title" "${rows[@]}"
}

main() {
  while (( $# )); do
    case $1 in
      --base) [[ $# -ge 2 ]] || usage_error "--base needs a value"; BASE=$2; shift 2 ;;
      --source) [[ $# -ge 2 ]] || usage_error "--source needs a value"; SOURCE=$2; shift 2 ;;
      --no-start) START=0; shift ;;
      --dry-run) DRY_RUN=1; shift ;;
      -h|--help) usage; return 0 ;;
      *) usage_error "unknown argument: $1" ;;
    esac
  done
  if [[ -n $SOURCE ]]; then
    [[ -d $SOURCE ]] || die "not a folder: $SOURCE"
    SOURCE=$(cd "$SOURCE" && pwd)
  fi
  command -v docker >/dev/null 2>&1 || die "docker is not installed"
  docker compose version >/dev/null 2>&1 || die "docker compose is not available"

  echo "AIDE (AI Integrated Development Environment) Installation Script"
  echo "  - You may rerun this script again at any time to change your answers."
  echo "  - Enter accepts the [default]."
  echo "  - A new data folder does not move your old data."
  overview

  step "Download docker files"
  if [[ -z $BASE ]]; then
    local default=$HOME
    # Run from inside a stack folder: its parent is the default.
    if [[ -f compose.yaml && -f .env ]]; then default=$(dirname -- "$PWD"); fi
    ask BASE "  Where would you like your stack and docker folder built (PATH_STACK)" "$default"
  fi
  BASE=${BASE/#\~/$HOME}
  [[ $BASE == /* ]] || BASE=$PWD/${BASE#./}
  BASE=${BASE%/.}
  BASE=${BASE%/}
  STACK=$BASE/aide_stack
  echo "Stack: $STACK    Data: $BASE/aide"
  run mkdir -p -- "$STACK"
  if (( DRY_RUN )) && [[ ! -d $STACK ]]; then
    printf '[dry-run] the rest needs that folder; stopping here\n'; return 0
  fi
  cd -- "$STACK"
  [[ -f compose.yaml ]] || fetch compose.yaml
  [[ -f .env ]] || fetch .env

  env_set PATH_STACK "$BASE"
  local before after file
  before=$(env_get PATH_SECRETS); before=${before:-./.secrets}
  questions
  after=$(env_get PATH_SECRETS); after=${after:-./.secrets}
  if [[ $before != "$after" ]]; then
    run mkdir -p -- "$after"
    run chmod 700 "$after"
    for file in opencode_password sandbox_api_key llama_api_key; do
      if [[ -e $before/$file ]]; then run mv -- "$before/$file" "$after/$file"; fi
    done
  fi

  local data
  data=$(env_get PATH_HOME); data=${data:-$BASE/aide}

  step "Set up and start"
  echo "Creating folders"
  local key sub dir
  for key in CONFIG:.config LOCAL:.local CACHE:.cache PROJECTS:projects SDKS:sdks SSH:.ssh SANDBOX:sandbox OFFICE:office; do
    sub=${key#*:}; key=${key%%:*}
    dir=$(env_get "PATH_$key"); dir=${dir:-$data/$sub}
    run mkdir -p -- "$dir"
    if [[ $key == OFFICE ]]; then
      as_root chown root:root "$dir"
    else
      (( $(id -u) == 1000 )) || as_root chown "$OWNER" "$dir"
    fi
    if [[ $key == SSH ]]; then as_root chmod 700 "$dir"; fi
  done
  (( $(id -u) == 1000 )) || as_root chown "$OWNER" "$data"

  local ssh_dir
  ssh_dir=$(ssh_folder)
  move_key "$ssh_dir"
  github_key "$ssh_dir"

  echo "Adding shortcuts"
  add_alias aide-cli "docker exec -it -u aide aide opencode"
  add_alias aide-staff-update "docker exec -u root aide aide-office-update"
  add_alias aide-sandbox "docker compose -f $PWD/compose.yaml run --rm sandbox"

  if (( START )); then
    echo "Starting AIDE"
    run docker compose pull
    # A changed password or value needs new containers. This ends running sessions.
    if (( CHANGED )); then run docker compose up -d --force-recreate; else run docker compose up -d; fi
  fi
  say "Done"
  echo "Run this script again to change a value."
  printf '\nWeb page: http://HOST:%s  (user name: opencode)\n' "$(env_get OPENCODE_PORT | grep . || echo 4096)"
  cat <<'LIST'
Aliases (open a new shell first):
  aide-cli           OpenCode in the terminal
  aide-staff-update  update the agents and skills
  aide-sandbox       try code you do not trust
LIST
}

main "$@"
