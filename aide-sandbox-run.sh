#!/bin/sh
# Entrypoint of the sandbox service: run one agent job in a fresh container, then exit.
# Folder $AIDE_HOME/sandbox: job.md (the prompt), code/ (what is tested), out/ (results).
# Cleanup: job.md, code/ and any links are removed when the run ends. Only out/ stays.
set -eu

AIDE_HOME=${AIDE_HOME:-/home/aide}
BOX=${AIDE_SANDBOX_DIR:-$AIDE_HOME/sandbox}
KEY_FILE=${SANDBOX_KEY_FILE:-/run/secrets/sandbox_api_key}
KEY_ENV=${SANDBOX_KEY_ENV:-ANTHROPIC_API_KEY}
LIMIT=${SANDBOX_TIMEOUT:-900}

die() { printf 'aide-sandbox-run: %s\n' "$*" >&2; exit 1; }

case $KEY_ENV in ""|[0-9]*|*[!A-Z0-9_]*) die "bad SANDBOX_KEY_ENV: $KEY_ENV" ;; esac
case $LIMIT in ""|*[!0-9]*) die "bad SANDBOX_TIMEOUT: $LIMIT" ;; esac
[ -s "$BOX/job.md" ] || die "no job: $BOX/job.md"
[ -s "$KEY_FILE" ] || die "sandbox inactive: no key or token in sandbox_api_key (run install.sh)"

# The job may leave anything behind. Links go too: a link in out/ could point a
# later reader in aide at one of aide's own secrets.
# shellcheck disable=SC2329  # called by the trap below
cleanup() {
  rm -rf -- "$BOX/code" "$BOX/job.md"
  find "$BOX" -type l -exec rm -f -- {} +
}

rm -rf -- "$BOX/out"
mkdir -p "$BOX/code"
export "$KEY_ENV=$(cat "$KEY_FILE")"
cd "$BOX/code"
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# A Claude subscription token works only with Claude Code; API keys run OpenCode.
if [ "$KEY_ENV" = CLAUDE_CODE_OAUTH_TOKEN ]; then
  agent=claude
  set -- -p --dangerously-skip-permissions
  [ -n "${SANDBOX_MODEL:-}" ] && set -- "$@" --model "${SANDBOX_MODEL#anthropic/}"
else
  agent=opencode
  set -- run --standalone --auto
  [ -n "${SANDBOX_MODEL:-}" ] && set -- "$@" --model "$SANDBOX_MODEL"
fi
log=$(mktemp)
status=0
timeout "$LIMIT" "$agent" "$@" "$(cat "$BOX/job.md")" > "$log" 2>&1 || status=$?
cd "$BOX"
# out/ is made new here, so nothing the job put there is followed.
rm -rf -- "$BOX/out"
mkdir -p "$BOX/out"
cp -- "$log" "$BOX/out/result.log"
printf '%s\n' "$status" > "$BOX/out/status"
cat "$log"
printf 'aide-sandbox-run: exit %s, results in %s/out\n' "$status" "$BOX" >&2
exit "$status"
