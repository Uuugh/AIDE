# shellcheck shell=bash
# Every question install.sh asks goes through one of these. Sourced by install.sh.
# ANSWER, REPLIED and CHANGED are read by install.sh.
# shellcheck disable=SC2034

# ask VARIABLE "Question" "default"
ask() {
  local reply=
  read -r -p "$2${3:+ [$3]}: " reply || true
  printf -v "$1" '%s' "${reply:-$3}"
}

# ask_valid "Prompt" DEFAULT CHECK [ARG...]: ask until CHECK ARG... VALUE accepts.
# Sets ANSWER (Enter gives DEFAULT) and REPLIED (what was typed).
ask_valid() {
  local prompt=$1 default=$2 reply more sure
  shift 2
  while :; do
    more=1 reply=''
    read -r -p "$prompt" reply || more=0
    # ~ is the home folder of the person running this script. Show it, and ask.
    # shellcheck disable=SC2088  # a typed ~ is text here
    if [[ $reply == '~' || $reply == '~/'* ]]; then
      reply=$HOME${reply#\~}
      sure=''
      read -r -p "  ~ is your home folder. Use $reply ? [yes]: " sure || true
      if [[ $sure == [nN]* ]]; then
        (( more )) || die "no valid answer for: $prompt"
        continue
      fi
    fi
    ANSWER=${reply:-$default}
    REPLIED=$reply
    "$@" "$ANSWER" && return 0
    (( more )) || die "no valid answer for: $prompt"
  done
}

# pick "label" DEFAULT NAME...: one numbered choice. Sets ANSWER to the number.
pick() {
  local label=$1 default=$2 list='' name n=0
  shift 2
  for name in "$@"; do n=$((n + 1)); list+=" $n) $name"; done
  ask_valid "  $label$list [$default]: " "$default" valid_choice "$label" "$n"
}

# secret FILE "label" "default shown" [random] ["(NAME)" COLUMN]. Enter keeps the current value.
# With NAME and COLUMN, the ":" ends in that column, like the other questions.
secret() {
  local value='' hint="[$3]" prompt
  [[ -s $1 ]] && hint='[keep the current one]'
  if [[ -n ${5:-} ]]; then
    printf -v prompt '%s%s%*s%s: ' "$2" "$5" "$((${6:-0} - ${#5} - ${#hint} - 1))" '' "$hint"
  else
    prompt="$2 $hint: "
  fi
  while :; do
    read -r -s -p "$prompt" value || true
    printf '\n'
    # A password that is typed (not made for you) must be at least 8 characters.
    if [[ ${4:-} == random && -n $value && ${#value} -lt 8 ]]; then
      printf '  the password must be at least 8 characters\n'
      continue
    fi
    break
  done
  [[ -z $value && -s $1 ]] && return 0
  if [[ -z $value && ${4:-} == random ]]; then
    value=$(head -c 18 /dev/urandom | base64 | tr -d '/+=')
    center "!! Your new web password (save it now): $value !!"
  fi
  [[ -z $value && -e $1 ]] && return 0
  if (( DRY_RUN )); then printf '[dry-run] write %s\n' "$1"; return 0; fi
  # Remove first: an older file may belong to another user.
  rm -f -- "$1"
  (umask 077; printf '%s' "$value" > "$1")
  CHANGED=1
}
