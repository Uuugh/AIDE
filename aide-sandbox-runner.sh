#!/bin/sh
# Entrypoint of the sandbox_runner container. It holds the docker socket, so it is kept small.
# Every 2 seconds: if $BOX/run is a regular file, delete it and run ONE fixed command.
# Nothing from the job, the trigger or the sandbox folder is ever read or run.
# The log is kept in /tmp and published by rename, so a link in $BOX is never followed.
set -u

BOX=${RUNNER_BOX:-/home/aide/sandbox}
STACK=${PATH_STACK:-}
LIMIT=${RUNNER_TIMEOUT:-1800}
TICK=${RUNNER_TICK:-2}
WORK=${RUNNER_WORK:-/tmp/runner}
stop=0

[ -n "$STACK" ] || { echo "aide-sandbox-runner: PATH_STACK is not set" >&2; exit 1; }
case $LIMIT in ""|*[!0-9]*) echo "aide-sandbox-runner: bad RUNNER_TIMEOUT" >&2; exit 1 ;; esac
mkdir -p "$WORK" || exit 1
HIST=$WORK/history.log
LOCK=$WORK/lock

trap 'stop=1' TERM INT

# Publish the history: a new file in $BOX (mktemp never reuses a name), then rename over the log.
publish() {
  tmp=$(mktemp "$BOX/.out-runner.XXXXXX" 2>/dev/null) || return 0
  if tail -n 300 "$HIST" > "$tmp" 2>/dev/null && chmod 644 "$tmp"; then
    mv -f -- "$tmp" "$BOX/out-runner.log"
  else
    rm -f -- "$tmp"
  fi
}

# One run. The command is fixed.
run_once() {
  start=$(date -u +%FT%TZ)
  out=$WORK/out.$$
  if command -v timeout >/dev/null 2>&1; then
    timeout "$LIMIT" docker compose --project-directory "$STACK" -f "$STACK/compose.yaml" run --rm sandbox >"$out" 2>&1
  else
    docker compose --project-directory "$STACK" -f "$STACK/compose.yaml" run --rm sandbox >"$out" 2>&1
  fi
  code=$?
  end=$(date -u +%FT%TZ)
  {
    printf 'run start=%s end=%s exit=%s\n' "$start" "$end" "$code"
    tail -n 40 "$out" | sed 's/^/  /'
  } >> "$HIST"
  rm -f -- "$out"
  publish
}

while [ "$stop" -eq 0 ]; do
  if [ -f "$BOX/run" ] && [ ! -L "$BOX/run" ]; then
    # The lock: one run at a time. Stale locks cannot happen, it is in /tmp of this container.
    if mkdir "$LOCK" 2>/dev/null; then
      rm -f -- "$BOX/run"
      run_once
      rmdir "$LOCK"
    fi
  fi
  # Sleep in the background so a SIGTERM ends the wait at once.
  sleep "$TICK" &
  wait $! 2>/dev/null
done
exit 0
