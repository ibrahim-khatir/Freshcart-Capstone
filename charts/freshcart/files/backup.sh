#!/bin/sh
# Dump the database to the backup volume and keep only the newest $KEEP dumps.
set -eu
file="/backups/freshcart-$(date -u +%Y%m%dT%H%M%SZ).dump"
pg_dump --format=custom --file="$file"
echo "wrote $file ($(du -h "$file" | cut -f1))"
ls -1t /backups/*.dump | tail -n +$((KEEP + 1)) | xargs -r rm -v --
