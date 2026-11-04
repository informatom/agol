#!/bin/sh
# Container entrypoint (DOCKER.md): migrations and the pattern library before
# every start; other commands go to the release, e.g.
# `docker compose exec app bin/agol remote`.
set -eu

case "${1:-start}" in
  start)
    /app/bin/agol eval "Agol.Release.setup()"
    exec /app/bin/agol start
    ;;
  *)
    exec /app/bin/agol "$@"
    ;;
esac
