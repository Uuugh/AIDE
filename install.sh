#!/usr/bin/env bash
# Install AIDE on a Docker host. It asks for a few values, then does the rest.
# Run it again any time to change a value: Enter keeps the current one. Data is never deleted.
set -euo pipefail

RAW=https://raw.githubusercontent.com/Uuugh/AIDE-Office/main
STACK=
BASE=
# Without a GPU, llama.cpp runs its CPU image. AIDE_GPU names another folder, for tests.
GPU=${AIDE_GPU:-/dev/dri}
TMP1=
TYPED_KEYS=()
SECRETS_BEFORE=
KEY_DIR=
SOURCE=
BASHRC=${AIDE_BASHRC:-/etc/bash.bashrc}
START=1
DRY_RUN=0
CHANGED=0
OWNER=1000:100

usage() {
  cat <<'EOF'
Usage: bash install.sh [options]

  --base DIR     the stack folder offered as PATH_STACK
  --source DIR   copy compose.yaml and .env from DIR instead of downloading
  --no-start     set up only; do not start the containers
  --dry-run      print what would be done; change nothing
  -h, --help     this text

It shows the .env settings section by section, and asks about a section only if
you want to change it. Then the web password.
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
  local dir=$1 x=as_root
  PUBKEY=
  SUDO_WHY="make the GitHub key and give it to user $OWNER"
  # User 1000 in a folder that is theirs needs no root.
  if [[ -w $dir ]] && (( $(id -u) == 1000 )); then x=run; fi
  if (( DRY_RUN )); then printf '[dry-run] make a key in %s\n' "$dir"; return 0; fi
  if ! command -v ssh-keygen >/dev/null 2>&1; then echo "ssh-keygen is missing: no GitHub key made"; return 0; fi
  if ! $x test -f "$dir/id_ed25519"; then
    $x ssh-keygen -q -t ed25519 -N '' -C aide -f "$dir/id_ed25519"
  fi
  if ! $x test -e "$dir/config"; then
    printf '%s\n' 'Host github.com' '  IdentityFile ~/.ssh/id_ed25519' '  IdentitiesOnly yes' \
      '  StrictHostKeyChecking yes' | $x tee "$dir/config" >/dev/null
  fi
  PUBKEY=$($x cat "$dir/id_ed25519.pub")
  local file
  if [[ $x == as_root ]]; then
    for file in "$dir/id_ed25519" "$dir/id_ed25519.pub" "$dir/config"; do as_root chown "$OWNER" "$file"; done
  fi
  SUDO_WHY=''

}

github_help() {
  [[ -n ${PUBKEY:-} ]] || return 0
  box <<EOF
To permit AIDE to upload code to your GitHub, add its key there (one time)
   github.com -> profile icon (upper rt) -> Settings -> SSH and GPG keys
   -> New SSH key
      Title        AIDE
      Key type     Authentication Key
      Key          copy & paste the following line
!$PUBKEY
      -> Add SSH key

This key reaches all your repos. For one repo only, use instead:
   the repo -> Settings -> Deploy keys -> Add deploy key
   -> "Allow write access"
EOF
}

# The steps of an install: the .env sections, then the last step.
steps() {
  variables | sed -n 's/^#//p'
  printf '%s\n' "Set up and start"
}

# What a step is about, in plain words.
about() {
  case $1 in
    Folders*) echo "compose.yaml and .env, into your stack folder" ;;
    Credentials) echo "git config and web login" ;;
    Server) echo "time zone, web page port, restarts" ;;
    Versions) echo "which AIDE, agents and Flutter you get" ;;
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
  if [[ $title == Versions ]]; then hint=' (Enter accepts the [default], none=do not install)'; fi
  # The last step asks nothing.
  if (( n == total )); then hint=''; fi
  printf '\n[%s/%s] %s%s\n' "$n" "$total" "$title" "$hint"
}

# NAME|default shown|what it is. The order is the order of the questions.
# A variable that is not set in .env gets the default that compose.yaml holds.
variables() {
  cat <<'EOF'
#Versions
AIDE_VERSION|latest|AIDE-Office image version
STAFF_REPO|https://github.com/Uuugh/AIDE-Staff|agents/skills repo
STAFF_REPO_VERSION|latest|agents/skills version
FLUTTER_VERSION|stable|Flutter version
WATCHTOWER_VERSION|latest|Watchtower Version
LLAMA_VERSION|server-vulkan|llama.cpp version
WHISPER_VERSION|none|whisper version
#Folders and docker files
#Credentials
GIT_USER_NAME|none|git name ("git config --global user.name")
GIT_USER_EMAIL|none|git email
#Server
TZ|UTC|time zone
OPENCODE_PORT|4096|OpenCode port
RESTART|unless-stopped|restart policy
WATCHTOWER_SCHEDULE|0 0 4 * * *|Watchtower update sched
#Sandbox
SANDBOX_MODEL|OpenCode default|sandbox model
SANDBOX_TIMEOUT|900|seconds per sandbox run
SANDBOX_MEMORY|4g|sandbox memory
SANDBOX_CPUS|2|sandbox CPUs
EOF
}

# The llama.cpp image for this computer.
llama_default() { if [[ -e $GPU ]]; then echo server-vulkan; else echo server; fi; }

# The default of an optional part; "none" means it is not installed.
wanted() {
  local value default=none
  case $1 in
    FLUTTER_VERSION) default=stable ;;
    WATCHTOWER_VERSION) default=latest ;;
    LLAMA_VERSION) default=$(llama_default) ;;
  esac
  value=$(env_get "$1")
  [[ ${value:-$default} != none ]]
}

# Sets current and shown for one variable. data is the AIDE home folder.
lookup() {
  local key=$1 def=$2
  current=$(env_get "$key")
  shown=${current:-$def}
  case $key in
    LLAMA_VERSION) # Without a GPU the CPU image is saved, since compose.yaml defaults to Vulkan.
      if [[ ! -e $GPU ]]; then current=${current:-server}; shown=$current; fi ;;
    GIT_USER_NAME) current=${current:-$(git config --global user.name 2>/dev/null || true)}; shown=${current:-none} ;;
    GIT_USER_EMAIL) # A personal address from this computer is never offered: it would be in every commit.
      if [[ -z $current ]]; then
        current=$(git config --global user.email 2>/dev/null || true)
        [[ $current == *@users.noreply.github.com ]] || current=''
      fi
      shown=${current:-none} ;;
    TZ) current=${current:-$(cat /etc/timezone 2>/dev/null || true)}; shown=${current:-$def} ;;
    PATH_SECRETS) ;;
    PATH_*) if [[ -z $current ]]; then shown=$data${def#\$PATH_HOME}; fi ;;
  esac
}

# Ask for one variable and save it. Enter keeps the value in [ ].
ask_one() {
  local key def help value='' current shown prompt
  IFS='|' read -r key def help <<<"$1"
  if [[ $key == WATCHTOWER_SCHEDULE ]] && ! wanted WATCHTOWER_VERSION; then return 0; fi
  lookup "$key" "$def"
  printf -v prompt '%s%-*s (%s) [%s]: ' "$indent" "$width" "$help" "$key" "$shown"
  if [[ $key == LLAMA_VERSION ]]; then
    box '' <<'EOF'
llama.cpp version. Type one, or none to skip it:
    server-vulkan         GPU through Vulkan (AMD, Intel or NVIDIA)
    server                no GPU, runs on the CPU
    server-vulkan-b13409  the same, pinned to one build
    Other builds need extra compose settings. All of them:
    https://github.com/ggml-org/llama.cpp/pkgs/container/llama.cpp
EOF
  fi
  if [[ $key == GIT_USER_EMAIL ]]; then
    box '' <<'EOF'
git email "none" is on purpose. A personal address found on this computer
is never offered, because it would show in every commit.
Every commit shows your email, also in public repos. Use your private one:
    github.com -> Settings -> Emails -> "Keep my email addresses private"
    The result looks like  ID+USERNAME@users.noreply.github.com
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
  if [[ -n $REPLIED ]]; then TYPED_KEYS+=("$key"); fi
  if [[ $key == LLAMA_VERSION && $value == latest ]]; then value=$(llama_default); fi
  if [[ $key == *_VERSION && -n $value ]]; then value=$(version_tag "$key" "$value"); fi
  env_set "$key" "$value"
}

# ask_group INDENT WIDTH ROW...
ask_group() {
  local indent=$1 width=$2 row
  shift 2
  for row in "$@"; do ask_one "$row"; done
}

# Use this stack folder: its .env and compose.yaml. Answers typed so far go with it.
use_stack() {
  local dir=$1 key value
  local -a keys=() values=()
  for key in "${TYPED_KEYS[@]}"; do keys+=("$key"); values+=("$(env_get "$key")"); done
  run mkdir -p -- "$dir"
  if (( DRY_RUN )) && [[ ! -d $dir ]]; then
    printf '[dry-run] the rest needs that folder; stopping here\n'; exit 0
  fi
  if [[ ! -f $dir/.env && -f .env ]]; then run cp -- .env "$dir/.env"; fi
  cd -- "$dir"
  STACK=$PWD
  [[ -f .env ]] || fetch .env
  refresh_compose
  local i
  for i in "${!keys[@]}"; do env_set "${keys[i]}" "${values[i]}"; done
  env_set PATH_STACK "$STACK"
}

# The settings only work with the matching compose.yaml. A changed one is kept as .bak.
refresh_compose() {
  if [[ ! -f compose.yaml ]]; then fetch compose.yaml; return 0; fi
  if (( DRY_RUN )); then printf '[dry-run] update compose.yaml\n'; return 0; fi
  cp -- compose.yaml compose.yaml.bak
  fetch compose.yaml
  if cmp -s compose.yaml compose.yaml.bak; then rm -f -- compose.yaml.bak
  else echo "Updated compose.yaml; the old one is compose.yaml.bak"; CHANGED=1; fi
}

# Step 2: where the stack is, then the folders.
# The $PATH_HOME and $AIDE_HOME in the rows are shown as text.
# shellcheck disable=SC2016
folders_step() {
  local dir
  printf '  What would you like as the full path to your AIDE docker stack?\n'
  ask_valid "                            (PATH_STACK) [$STACK]: " "$STACK" valid_answer PATH_STACK
  dir=${ANSWER%/}
  use_stack "$dir"
  data=$(home_folder)
  SECRETS_BEFORE=${SECRETS_BEFORE:-$(env_get PATH_SECRETS)}
  SECRETS_BEFORE=${SECRETS_BEFORE:-./.secrets}
  KEY_DIR=${KEY_DIR:-$(ssh_folder)}

  printf '  Bind mounts \n'
  ask_group '    ' 23 'PATH_CONFIG|$PATH_HOME/.config|settings' \
    'PATH_LOCAL|$PATH_HOME/.local|sessions and logs' 'PATH_CACHE|$PATH_HOME/.cache|cache' \
    'PATH_SSH|$PATH_HOME/.ssh|SSH key' \
    'PATH_OFFICE|$PATH_HOME/office|agents and skills' 'PATH_PROJECTS|$PATH_HOME/projects|your code' \
    'PATH_SDKS|$PATH_HOME/sdks|SDKs' \
    'PATH_SANDBOX|$PATH_HOME/sandbox|sandbox jobs' 'PATH_SECRETS|./.secrets|password files'
  if wanted LLAMA_VERSION || wanted WHISPER_VERSION; then
    ask_group '    ' 23 'PATH_MODELS|$PATH_HOME/models|local models'
    if wanted LLAMA_VERSION; then ask_group '    ' 23 'LLAMA_PORT|9931|Local (llama) port'; fi
    if wanted WHISPER_VERSION; then ask_group '    ' 23 'WHISPER_PORT|8081|whisper port'; fi
  fi

  printf '  OpenCode Internal XDG paths (Enter accepts the [default])\n'
  printf '          !!! STRONGLY RECOMMEND KEEPING DEFAULTS !!!\n'
  ask_group '    ' 23 'AIDE_HOME|/home/aide|home inside AIDE' \
    'XDG_CONFIG_HOME|$AIDE_HOME/.config|settings inside AIDE' \
    'XDG_DATA_HOME|$AIDE_HOME/.local/share|data inside AIDE' \
    'XDG_STATE_HOME|$AIDE_HOME/.local/state|state inside AIDE' \
    'XDG_CACHE_HOME|$AIDE_HOME/.cache|cache inside AIDE'
}

# A later run may choose another password folder: the files go with it.
move_secrets() {
  local before=$SECRETS_BEFORE after file
  after=$(env_get PATH_SECRETS); after=${after:-./.secrets}
  [[ $before != "$after" ]] || return 0
  run mkdir -p -- "$after"
  run chmod 700 "$after"
  for file in opencode_password sandbox_api_key llama_api_key; do
    if [[ -e $before/$file ]]; then run mv -- "$before/$file" "$after/$file"; fi
  done
  if [[ -d $before/sandbox_auth && ! -e $after/sandbox_auth ]]; then
    as_root mv -- "$before/sandbox_auth" "$after/sandbox_auth"
  fi
}

# One step: ask each of its values.
section() {
  local title=$1
  shift
  step "$title"
  case $title in
    Folders*) folders_step; move_secrets ;;
    Credentials) passwords; ask_group '  ' 25 "$@"; github_step ;;
    # every "(" sits in one column: 25 is the longest label
    *) ask_group '  ' 25 "$@" ;;
  esac
}

# act VERB WHAT [NOTE]: show one thing the script does.
act() { printf '  %-9s %s%s\n' "$1" "$2" "${3:+   ($3)}"; }

# Docker works, and no other stack already uses a container name that this one needs.
check_system() {
  local name state dir stop rm
  local -a names=(aide aide_sandbox)
  act ok "docker and docker compose found"
  if wanted LLAMA_VERSION; then names+=(llama_cpp); fi
  if wanted WHISPER_VERSION; then names+=(whisper); fi
  if wanted WATCHTOWER_VERSION; then names+=(watchtower); fi
  for name in "${names[@]}"; do
    state=$(docker ps -a --filter "name=^${name}\$" --format '{{.Status}}' 2>/dev/null | head -n 1 || true)
    [[ -n $state ]] || continue
    dir=$(docker inspect -f '{{ index .Config.Labels "com.docker.compose.project.working_dir" }}' "$name" 2>/dev/null || true)
    [[ $(realpath -m -- "$dir" 2>/dev/null || echo "$dir") == "$(realpath -- "$PWD")" ]] && continue
    printf '  There is already a "%s" (%s), from another stack.\n' "$name" "$state"
    printf '  Would you like this new container to replace it?\n'
    stop='' rm=''
    read -r -p "    docker container stop $name [yes]: " stop || true
    if [[ $stop != [nN]* ]]; then run docker container stop "$name"; fi
    read -r -p "    docker container rm $name [yes]: " rm || true
    if [[ $rm != [nN]* ]]; then
      run docker container rm "$name" || printf '  Could not remove %s: stop it first.\n' "$name"
    fi
  done
}

# The address of this server, for the last lines.
web_line() {
  local host ip
  host=$(hostname 2>/dev/null || true)
  ip=$(hostname -I 2>/dev/null | awk '{print $1}' || true)
  printf '\nWeb page: http://%s:%s' "${host:-localhost}" "$1"
  if [[ -n $ip ]]; then printf '  or  http://%s:%s' "$ip" "$1"; fi
  printf '  (user name: opencode)\n'
}

# The stack folder of an earlier install, else the default one.
find_stack() {
  local dir
  dir=$(docker inspect aide --format '{{ index .Config.Labels "com.docker.compose.project.working_dir" }}' 2>/dev/null || true)
  if [[ -n $dir && -f $dir/.env ]]; then printf '%s' "$dir"
  elif [[ -f compose.yaml && -f .env ]]; then printf '%s' "$PWD"
  else printf '%s' "$HOME/aide_stack"; fi
}

# The AIDE home folder on this computer: PATH_HOME, or PATH_STACK/aide.
home_folder() {
  local dir
  dir=$(env_get PATH_HOME)
  [[ -n $dir ]] || dir=$STACK/aide
  printf '%s' "$dir"
}

# The folder that becomes ~/.ssh inside AIDE, from what .env holds now.
ssh_folder() {
  local dir
  dir=$(env_get PATH_SSH)
  [[ -n $dir ]] || dir=$(home_folder)/.ssh
  printf '%s' "$dir"
}

# Make the key and say where to add it.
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
  printf '  opencode user name        (hardcoded by OpenCode): opencode\n'
  secret "$secrets/opencode_password" "  opencode password         (opencode_password)" "auto-generated" random
  if (( ! DRY_RUN )) && [[ ! -s $secrets/opencode_password ]]; then
    rm -f -- "$secrets/opencode_password"
    die "the web password cannot be empty"
  fi
  # The sandbox runs OpenCode, which needs no key for its free models. Compose needs the file.
  [[ -n $(env_get SANDBOX_KEY_ENV) ]] || env_set SANDBOX_KEY_ENV OPENCODE_API_KEY
  run mkdir -p -- "$secrets/sandbox_auth"
  if [[ ! -e $secrets/sandbox_api_key ]]; then
    if (( DRY_RUN )); then printf '[dry-run] write %s\n' "$secrets/sandbox_api_key"
    else (umask 077; : > "$secrets/sandbox_api_key"); fi
  fi
  if [[ ! -e $secrets/llama_api_key ]]; then
    if (( DRY_RUN )); then printf '[dry-run] write %s\n' "$secrets/llama_api_key"
    else head -c 24 /dev/urandom | base64 > "$secrets/llama_api_key"; fi
  fi
  local file
  for file in "$secrets/opencode_password" "$secrets/sandbox_api_key" "$secrets/llama_api_key"; do
    if [[ -O $file ]]; then run chmod 600 "$file"; fi
  done
  # The sandbox runs as uid 1000 and must read its own key.
  SUDO_WHY="give the password files to user $OWNER"
  (( $(id -u) == 1000 )) || as_root chown "$OWNER" "$secrets/sandbox_api_key" "$secrets/sandbox_auth"
  SUDO_WHY=''
}

questions() {
  local line title='' data
  data=$(home_folder)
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
  echo "  - A new AIDE home folder does not move your old files."
  overview

  # Step 1 is asked before the stack folder is chosen, so it works on a copy.
  STACK=${BASE:-$(find_stack)}
  STACK=${STACK/#\~/$HOME}
  [[ $STACK == /* ]] || STACK=$PWD/${STACK#./}
  TMP1=$(mktemp -d)
  trap 'rm -rf -- "${PARTS:-}" "$TMP1"' EXIT
  if [[ -f $STACK/.env ]]; then
    echo "Found an install in $STACK: your values are the defaults."
    cp -- "$STACK/.env" "$TMP1/.env"
    cd -- "$TMP1"
  else
    cd -- "$TMP1"
    fetch .env
  fi

  questions

  local data profiles=''
  data=$(home_folder)
  if wanted LLAMA_VERSION; then
    profiles=llama
    # compose.yaml passes the GPU to llama.cpp; without one, a harmless device takes its place.
    # The groups that own the GPU nodes on this computer (not fixed numbers).
    if [[ -e $GPU ]]; then
      local card render
      card=$(find "$GPU" -maxdepth 1 -name 'card*' 2>/dev/null | sort | head -n 1 || true)
      render=$(find "$GPU" -maxdepth 1 -name 'renderD*' 2>/dev/null | sort | head -n 1 || true)
      [[ -z $card ]] || env_set LLAMA_GID_VIDEO "$(stat -c %g "$card")"
      [[ -z $render ]] || env_set LLAMA_GID_RENDER "$(stat -c %g "$render")"
      env_set LLAMA_GIDLIST "$(env_get LLAMA_GID_VIDEO),$(env_get LLAMA_GID_RENDER)"
    fi
    if [[ ! -e $GPU ]]; then env_set LLAMA_DEVICE /dev/null
    elif [[ $(env_get LLAMA_DEVICE) == /dev/null ]]; then env_set LLAMA_DEVICE /dev/dri; fi
  fi
  if wanted WHISPER_VERSION; then profiles+=${profiles:+,}whisper; fi
  if wanted WATCHTOWER_VERSION; then profiles+=${profiles:+,}watchtower; fi
  env_set COMPOSE_PROFILES "${profiles:-none}"

  step "Set up and start"
  echo "Checking"
  check_system
  echo "Creating folders"
  local key sub dir
  local -a dirs=()
  for key in CONFIG:.config LOCAL:.local CACHE:.cache PROJECTS:projects SDKS:sdks SSH:.ssh MODELS:models SANDBOX:sandbox; do
    sub=${key#*:}; key=${key%%:*}
    dir=$(env_get "PATH_$key"); dir=${dir:-$data/$sub}
    dirs+=("$dir")
    if [[ $key == SSH ]]; then act creating "$dir" "mode 700"; else act creating "$dir"; fi
    run mkdir -p -- "$dir"
    if [[ $key == SSH ]]; then run chmod 700 "$dir" 2>/dev/null || as_root chmod 700 "$dir"; fi
  done
  local office
  office=$(env_get PATH_OFFICE); office=${office:-$data/office}
  if (( ${AIDE_AS_USER:-$EUID} != 0 )); then
    box '' <<'EOF'
The remaining items need root (sudo) to create:
  - the office folder (root-owned, so agents cannot change their own rules)
  - models.ini
  - the owner of the folders, if you are not user 1000
EOF
    SUDO_OK=1
    (( DRY_RUN )) || sudo -v
  fi
  act creating "$office" "root-owned, read-only for agents"
  as_root mkdir -p -- "$office"
  as_root chown root:root "$office"
  act chown "$office" "root:root"
  if (( $(id -u) != 1000 )); then
    for dir in "${dirs[@]}" "$data"; do
      act chown "$dir" "$OWNER"
      as_root chown "$OWNER" "$dir"
    done
  fi
  if wanted LLAMA_VERSION; then
    dir=$(env_get PATH_MODELS); dir=${dir:-$data/models}
    # llama.cpp is started with this preset file.
    if [[ ! -e $dir/models.ini ]]; then
      act creating "$dir/models.ini" "root"
      as_root touch "$dir/models.ini"
    fi
  fi

  local ssh_dir
  ssh_dir=$(ssh_folder)
  move_key "$ssh_dir"
  github_key "$ssh_dir"

  echo "Adding shortcuts"
  act adding "aide-move-staff, aide-cli, aide-staff-update, aide-sandbox" "to $BASHRC"
  fetch aide-migrate.sh
  add_alias aide-move-staff "sudo bash $PWD/aide-migrate.sh --new $data"
  add_alias aide-cli "docker exec -it -u aide aide opencode"
  add_alias aide-staff-update "docker exec -u root aide aide-office-update"
  add_alias aide-sandbox "docker compose -f $PWD/compose.yaml run --rm sandbox"

  if (( START )); then
    echo "Starting AIDE"
    # Turning one off must also remove its container.
    [[ ,$profiles, == *,llama,* ]] || run docker compose --profile llama rm -sf llama_cpp
    [[ ,$profiles, == *,whisper,* ]] || run docker compose --profile whisper rm -sf whisper
    [[ ,$profiles, == *,watchtower,* ]] || run docker compose --profile watchtower rm -sf watchtower
    act running "docker compose pull"
    run docker compose pull
    # A changed password or value needs new containers. This ends running sessions.
    if (( CHANGED )); then
      act running "docker compose up -d --force-recreate"
      run docker compose up -d --force-recreate
    else
      act running "docker compose up -d"
      run docker compose up -d
    fi
  fi
  say "Done"
  echo "Run this script again to change a value."
  web_line "$(env_get OPENCODE_PORT | grep . || echo 4096)"
  printf 'To load the bashrc aliases created during this installation either open a new shell or run:\n  source %s\n' "$BASHRC"
  cat <<'LIST'
Aliases:
  aide-cli           OpenCode in the terminal
  aide-staff-update  update the agents and skills
  aide-sandbox       try code you do not trust
  aide-move-staff    copy data from an older setup: --projects DIR
LIST
}

main "$@"
