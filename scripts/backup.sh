#!/bin/sh
# Cold backup of the Shumoku data volume.
#
#   ./scripts/backup.sh [output.tgz]
#
# Stops the container, tars the whole /data volume (SQLite runs in WAL mode, so
# copying shumoku.db alone can miss recent writes), and starts it again.
set -eu

OUT="${1:-backups/shumoku-$(date +%Y%m%d-%H%M%S).tgz}"
VOLUME="${SHUMOKU_DATA_VOLUME:-shumoku-data}"

mkdir -p "$(dirname "$OUT")"

docker compose stop
docker run --rm -v "$VOLUME":/data -v "$PWD/$(dirname "$OUT")":/backup alpine \
  tar czf "/backup/$(basename "$OUT")" -C /data .
docker compose start

printf 'Backup written to %s\n' "$OUT"
