#!/bin/sh
set -eu

until alembic upgrade head; do
  echo "Waiting for database..."
  sleep 3
done

exec "$@"
