#!/usr/bin/env bash
# Install AIDE on a Docker host. It asks for a few values, then does the rest.
# Run it again any time to change a value: Enter keeps the current one. Data is never deleted.
set -euo pipefail

RAW=https://raw.githubusercontent.com/Uuugh/AIDE-Office/main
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
you want to change it. Then the web password and the sandbox login.
Run it again any time to change one of them.
Exit: 0 ok, 1 runtime problem, 2 usage error.
EOF
}
die() { printf 'install: %s\n' "$*" >&2; exit 1; }
# The shared parts: from --source, or downloaded to a temporary folder.
load_parts() {
  local dir name
  if [[ -n $SOURCE ]]; then
    dir=$SOURCE/scripts
  else
    PARTS=$(mktemp -d)
    trap 'rm -rf -- "$PARTS"' EXIT
    dir=$PARTS
    for name in common validate prompt; do
      curl -fsSL -o "$dir/$name.sh" "$RAW/scripts/$name.sh" || die "cannot download scripts/$name.sh"
    done
  fi
  # shellcheck source=scripts/common.sh
  source "$dir/common.sh"
  # shellcheck source=scripts/validate.sh
  source "$dir/validate.sh"
  # shellcheck source=scripts/prompt.sh
  source "$dir/prompt.sh"
}

usage_error() { printf 'install: %s\n' "$*" >&2; usage >&2; exit 2; }
fetch() {
  if [[ -n $SOURCE ]]; then run cp -- "$SOURCE/$1" "$1"; else run curl -fsSL -o "$1" "$RAW/$1"; fi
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
      '  StrictHostKeyChecking yes' | as_root tee "$dir/config" >/dev/null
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
INSTALL_LLAMA|no|install llama.cpp
LLAMA_PORT|8080|Local (llama) port
INSTALL_WHISPER|no|install whisper
WHISPER_PORT|8081|whisper port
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
    GIT_USER_EMAIL) # A personal address from this computer is never offered: it would be in every commit.
      if [[ -z $current ]]; then
        current=$(git config --global user.email 2>/dev/null || true)
        [[ $current == *@users.noreply.github.com ]] || current=''
      fi
      shown=${current:-none} ;;
    TZ) current=${current:-$(cat /etc/timezone 2>/dev/null || true)}; shown=${current:-$def} ;;
    PATH_HOME) current=${current:-$BASE/aide}; shown=$current ;;
    PATH_SECRETS) ;;
    PATH_*) if [[ -z $current ]]; then shown=$data${def#\$PATH_HOME}; fi ;;
  esac
}

# Ask for one variable and save it. Enter keeps the value in [ ].
ask_one() {
  local key def help value='' current shown prompt
  IFS='|' read -r key def help <<<"$1"
  # A port is asked only for a server that gets installed.
  case $key in
    LLAMA_PORT) [[ $(env_get INSTALL_LLAMA) == yes ]] || return 0 ;;
    WHISPER_PORT) [[ $(env_get INSTALL_WHISPER) == yes ]] || return 0 ;;
  esac
  lookup "$key" "$def"
  printf -v prompt '  %-*s (%s) [%s]: ' "$width" "$help" "$key" "$shown"
  if [[ $key == GIT_USER_EMAIL ]]; then
    box '' <<'EOF'
Every commit shows this email, also in public repos. Use your private one:
    github.com -> Settings -> Emails -> "Keep my email addresses private"
    It looks like  ID+USERNAME@users.noreply.github.com
EOF
  fi
  if [[ $key == WATCHTOWER_SCHEDULE ]]; then
    box '' <<'EOF'
The scheduler crontab has six fields, in this order (* means every one):
    second  minute  hour  day-of-month  month  day-of-week (0 = Sunday)
    0 0 4 * * *     every day at 04:00
    0 30 3 * * 0    every Sunday at 03:30
    0 0 */6 * * *   every 6 hours
EOF
  fi
  ask_valid "$prompt" "$current" valid_answer "$key"
  value=$ANSWER
  if [[ -n $REPLIED ]]; then typed=1; fi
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

# Ask for a new API key. $1 the key file, $2 the page where the key is made.
api_key() {
  box <<EOF
1. Create a new key named aide-sandbox:
     $2
2. Set a small spending limit on your account. API use costs extra.
3. Paste it below. Press Enter to skip; you can rerun this script later.
EOF
  secret "$1" "  sandbox API key         (sandbox_api_key)" "skip"
}

claude_token() {
  box <<'EOF'
1. On a computer with Claude Code and a browser, run:
     claude setup-token
2. Code in the sandbox can read this token and use your Claude plan.
   It lasts a year. To cancel it: claude.ai -> Settings -> Claude Code
3. Paste it below. Press Enter to skip; you can rerun this script later.
EOF
  secret "$1" "  sandbox token           (sandbox_api_key)" "skip"
}

chatgpt_help() {
  box <<'EOF'
1. The sign-in starts at the last step, after AIDE is downloaded.
2. Open the link it shows and approve. Then paste back the address of the
   page your browser ends on.
3. Code in the sandbox can read this sign-in and use your ChatGPT plan.
   To sign in again later: aide-sandbox login
EOF
}

# Provider, then sign-in method. $1 is the folder with the password files.
# SANDBOX_KEY_ENV records the choice; aide-sandbox-run reads it.
sandbox_login() {
  local file=$1/sandbox_api_key was provider=1 method=1 kind
  was=$(env_get SANDBOX_KEY_ENV)
  [[ -s $file || $was == OPENAI_CHATGPT ]] || was=''
  case $was in
    CLAUDE_CODE_OAUTH_TOKEN) provider=2 ;;
    ANTHROPIC_API_KEY) provider=2 method=2 ;;
    OPENAI_CHATGPT) provider=3 ;;
    OPENAI_API_KEY) provider=3 method=2 ;;
    OPENCODE_API_KEY) provider=4 ;;
  esac
  pick "sandbox provider" "$provider" "none (sandbox inactive)" Claude OpenAI OpenCode
  provider=$ANSWER
  case $provider in
    2|3)
      pick "sign-in method  " "$method" subscription "API key"
      method=$ANSWER ;;
  esac
  case $provider$method in
    1*) kind=none ;;
    21) kind=CLAUDE_CODE_OAUTH_TOKEN ;;
    22) kind=ANTHROPIC_API_KEY ;;
    31) kind=OPENAI_CHATGPT ;;
    32) kind=OPENAI_API_KEY ;;
    4*) kind=OPENCODE_API_KEY ;;
  esac
  # A key of one kind is never used as another.
  if [[ $kind != "$was" || $kind == none ]]; then clear_sandbox_key "$file"; fi
  if [[ $kind != OPENAI_CHATGPT ]]; then as_root rm -rf -- "$1/sandbox_auth/openai.json"; fi
  if [[ $kind == none ]]; then env_set SANDBOX_KEY_ENV ANTHROPIC_API_KEY; return 0; fi
  env_set SANDBOX_KEY_ENV "$kind"
  case $kind in
    CLAUDE_CODE_OAUTH_TOKEN) claude_token "$file" ;;
    ANTHROPIC_API_KEY) api_key "$file" https://platform.claude.com/keys/api-keys ;;
    OPENAI_CHATGPT) chatgpt_help ;;
    OPENAI_API_KEY) api_key "$file" https://platform.openai.com/api-keys ;;
    OPENCODE_API_KEY) api_key "$file" https://opencode.ai/auth ;;
  esac
}

# Last step: the ChatGPT sign-in, once, inside a throwaway sandbox.
chatgpt_sign_in() {
  [[ $(env_get SANDBOX_KEY_ENV) == OPENAI_CHATGPT ]] || return 0
  if (( ! DRY_RUN )); then as_root test -s "$1/sandbox_auth/openai.json" && return 0; fi
  echo "Signing in to ChatGPT for the sandbox"
  run docker compose run --rm sandbox login ||
    echo "The ChatGPT sign-in did not finish. Run later: aide-sandbox login"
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
  # The sandbox saves its ChatGPT sign-in here. Docker would create it as root.
  run mkdir -p -- "$secrets/sandbox_auth"
  sandbox_login "$secrets"
  if [[ ! -e $secrets/sandbox_api_key ]]; then clear_sandbox_key "$secrets/sandbox_api_key"; fi
  if [[ ! -e $secrets/llama_api_key ]]; then
    if (( DRY_RUN )); then printf '[dry-run] write %s\n' "$secrets/llama_api_key"
    else head -c 24 /dev/urandom | base64 > "$secrets/llama_api_key"; fi
  fi
  local file
  for file in "$secrets/opencode_password" "$secrets/sandbox_api_key" "$secrets/llama_api_key"; do
    if [[ -O $file ]]; then run chmod 600 "$file"; fi
  done
  # The sandbox runs as uid 1000 and must read its own key.
  (( $(id -u) == 1000 )) || as_root chown "$OWNER" "$secrets/sandbox_api_key" "$secrets/sandbox_auth"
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
  load_parts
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
    if [[ -d $before/sandbox_auth && ! -e $after/sandbox_auth ]]; then
      as_root mv -- "$before/sandbox_auth" "$after/sandbox_auth"
    fi
  fi

  local data profiles=''
  data=$(env_get PATH_HOME); data=${data:-$BASE/aide}
  if [[ $(env_get INSTALL_LLAMA) == yes ]]; then
    if [[ -e /dev/dri ]]; then profiles=llama
    else echo "llama.cpp needs a GPU (/dev/dri) and none was found: not installed"; fi
  fi
  if [[ $(env_get INSTALL_WHISPER) == yes ]]; then profiles+=${profiles:+,}whisper; fi
  env_set COMPOSE_PROFILES "${profiles:-none}"

  step "Set up and start"
  echo "Creating folders"
  local key sub dir
  for key in CONFIG:.config LOCAL:.local CACHE:.cache PROJECTS:projects SDKS:sdks SSH:.ssh MODELS:models SANDBOX:sandbox OFFICE:office; do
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
  if [[ -n $profiles ]]; then
    dir=$(env_get PATH_MODELS); dir=${dir:-$data/models}
    run mkdir -p -- "$dir"
    (( $(id -u) == 1000 )) || as_root chown "$OWNER" "$dir"
    # llama.cpp is started with this preset file.
    if [[ $profiles == llama* && ! -e $dir/models.ini ]]; then as_root touch "$dir/models.ini"; fi
  fi
  (( $(id -u) == 1000 )) || as_root chown "$OWNER" "$data"

  local ssh_dir
  ssh_dir=$(ssh_folder)
  move_key "$ssh_dir"
  github_key "$ssh_dir"

  echo "Adding shortcuts"
  fetch aide-migrate.sh
  add_alias aide-move-staff "sudo bash $PWD/aide-migrate.sh --new $data"
  add_alias aide-cli "docker exec -it -u aide aide opencode"
  add_alias aide-staff-update "docker exec -u root aide aide-office-update"
  add_alias aide-sandbox "docker compose -f $PWD/compose.yaml run --rm sandbox"

  if (( START )); then
    echo "Starting AIDE"
    # Turning one off must also remove its container.
    [[ $profiles == llama* ]] || run docker compose --profile llama rm -sf llama_cpp
    [[ $profiles == *whisper ]] || run docker compose --profile whisper rm -sf whisper
    run docker compose pull
    chatgpt_sign_in "$after"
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
  aide-move-staff    copy data from an older setup: --projects DIR
LIST
}

main "$@"
