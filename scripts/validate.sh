# shellcheck shell=bash
# Checks for the answers. Sourced by install.sh.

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

# A version: an exact tag, "latest", or "none" for a part that can be left out.
valid_version() {
  [[ $2 =~ ^[A-Za-z0-9._/-]+$ ]] || return 1
  case $1 in
    AIDE_VERS|STAFF_VERS) [[ $2 != none ]] ;;
    *) [[ $2 != */* ]] ;;
  esac
}

# What is saved for a version: "latest" becomes the tag that exists for that part.
version_tag() {
  case $1:$2 in
    LLAMA_VERS:latest) echo server-vulkan ;;
    WHISPER_VERS:latest) echo main ;;
    FLUTTER_VERS:latest) echo stable ;;
    *) printf '%s\n' "$2" ;;
  esac
}

# Says what is wrong with an answer. Empty means "not set" and is fine.
valid_answer() {
  local key=$1 value=$2 problem=''
  [[ -n $value ]] || return 0
  case $value in *[\"\$\`\\]*) problem="must not contain \" \$ \` or \\" ;; esac
  case $key in
    PATH_SECRETS) [[ $value == /* || $value == ./* ]] || problem="must start with / or ./" ;;
    PATH_*) [[ $value == /* ]] || problem="must be a full path, starting with /" ;;
    STAFF_REPO|FLUTTER_REPO) [[ $value =~ ^(https?://|git@)[^[:space:]]+$ ]] || problem="must be a git address, such as https://github.com/owner/name" ;;
    *_REPO) [[ $value =~ ^[a-z0-9][a-z0-9._/:-]*$ ]] || problem="must be an image name such as ghcr.io/owner/name" ;;
    *_VERS) valid_version "$key" "$value" || problem="is not a version; none works only for optional parts" ;;
    *_PORT) valid_port "$value" || problem="must be a number from 1 to 65535" ;;
    WATCHTOWER_SCHEDULE) valid_schedule "$value" || problem="must be six crontab fields, each in range" ;;
  esac
  [[ -z $problem ]] && return 0
  printf '  %s %s\n' "$key" "$problem"
  return 1
}

valid_yesno() { [[ $1 == yes || $1 == no ]] || { printf '  must be yes or no\n'; return 1; }; }
valid_folder() { [[ -d $1 ]] || { printf '  not a folder: %s\n' "${1:-(empty)}"; return 1; }; }

# valid_choice LABEL COUNT VALUE: a number from 1 to COUNT.
valid_choice() {
  [[ $3 =~ ^[1-9]$ ]] && (($3<=$2)) && return 0
  printf '  %s must be a number from 1 to %s\n' "${1%"${1##*[![:space:]]}"}" "$2"
  return 1
}
