#!/bin/sh
set -eu

# Writable data directory: config.json, requests.json, users.json, secret_key
# all live here. The store is read-only, so the source is copied here at
# start and gunicorn runs from this directory.
DATA_DIR="${LIBRESEERR_DATA_DIR:-/var/lib/libreseerr}"
APP_DIR="$DATA_DIR/app"

mkdir -p "$APP_DIR/data"

# Make everything writable so we can overwrite files from previous runs
chmod -R u+w "$APP_DIR" 2>/dev/null || true

# Copy source from the store to the writable location.
# Use install (not cp) so it overwrites read-only files from previous runs.
install -m 0644 @SOURCE_DIR@/app.py "$APP_DIR/"
install -m 0644 @SOURCE_DIR@/bookshelf.py "$APP_DIR/"
install -m 0644 @SOURCE_DIR@/readarr.py "$APP_DIR/"
install -m 0644 @SOURCE_DIR@/lazylibrarian.py "$APP_DIR/"
install -m 0644 @SOURCE_DIR@/oidc.py "$APP_DIR/"
cp -rf @SOURCE_DIR@/templates "$APP_DIR/"
cp -rf @SOURCE_DIR@/static "$APP_DIR/"

cd "$APP_DIR"

exec @GUNICORN@ --bind "${LIBRESEERR_HOST:-127.0.0.1}:${LIBRESEERR_PORT:-5000}" --workers 2 app:app
