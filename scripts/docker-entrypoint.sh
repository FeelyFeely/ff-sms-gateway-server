#!/bin/sh
# docker-entrypoint.sh

# Immediately exit if any command has a non-zero exit status.
set -e

# Execute DB migrations only when the main application is about to run
if [ $# -eq 1 ] && [ "${1:-}" = "/app/app" ]; then
  /app/app db:migrate up

  # FeelyFeely: INLINE_WORKER=1 runs the background worker in this container
  # next to the API, so the deployment needs one container instead of two.
  # If either process exits, the container exits so the platform restarts both.
  # ponytail: one container, shared memory and fate; go back to a separate
  # worker component if the cleanup tasks ever get heavy.
  if [ "${INLINE_WORKER:-}" = "1" ]; then
    # The worker serves its own health endpoint on HTTP__LISTEN: move it off the API port.
    HTTP__LISTEN="${WORKER_HTTP__LISTEN:-127.0.0.1:3001}" "$1" worker &
    worker_pid=$!
    "$1" &
    api_pid=$!
    trap 'kill -TERM "$worker_pid" "$api_pid" 2>/dev/null' TERM INT
    while kill -0 "$worker_pid" 2>/dev/null && kill -0 "$api_pid" 2>/dev/null; do
      sleep 5 &
      wait $! || true
    done
    kill -TERM "$worker_pid" "$api_pid" 2>/dev/null || true
    wait || true
    exit 1
  fi
fi

# Execute the main application
exec "$@"
