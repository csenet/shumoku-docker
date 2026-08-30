#!/bin/sh
# Generate the bootstrap administrator secret consumed by docker-compose.yml.
#
#   ./scripts/generate-admin-password.sh
#
# Writes a random 256-bit password to .shumoku/admin-password (mode 600) and
# prints it once. Shumoku hashes it with Argon2id on first start; after an
# administrator exists in the database it is ignored, so rotating the file does
# not change the password (do that from the web UI).
set -eu

DIR="${SHUMOKU_SECRET_DIR:-./.shumoku}"
FILE="$DIR/admin-password"

if [ -e "$FILE" ]; then
  printf 'Error: %s already exists. Remove it first if you really want a new one.\n' "$FILE" >&2
  exit 1
fi

install -d -m 700 "$DIR"
if command -v openssl >/dev/null 2>&1; then
  openssl rand -base64 32 > "$FILE"
else
  head -c 32 /dev/urandom | base64 > "$FILE"
fi
chmod 600 "$FILE"

printf 'Wrote %s\n\n' "$FILE"
printf 'Administrator password (store it in your password manager now):\n\n  %s\n\n' "$(cat "$FILE")"
printf 'Log in at http://localhost:8080/login with user "admin".\n'
