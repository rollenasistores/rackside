#!/bin/sh
# Copies the accounts database out of the running API container, compressed and dated.
# Keeps the newest $KEEP copies. Run it from cron on the machine that runs the compose project:
#
#   15 3 * * * root /var/www/rackside/deploy/backup.sh
set -eu

PROJECT="${PROJECT:-rackside}"
DEST="${DEST:-/var/backups/rackside}"
KEEP="${KEEP:-30}"
CONTAINER="${PROJECT}-api-1"
STAMP="$(date -u +%Y%m%d-%H%M%S)"

umask 077
mkdir -p "$DEST"

# VACUUM INTO writes a consistent copy even while the service is being used.
docker exec "$CONTAINER" php -r '
    @unlink("/tmp/backup.sqlite");
    $db = new PDO("sqlite:/data/database.sqlite");
    $db->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
    $db->exec("VACUUM INTO \"/tmp/backup.sqlite\"");
'
docker cp -q "$CONTAINER:/tmp/backup.sqlite" "$DEST/rackside-$STAMP.sqlite"
docker exec "$CONTAINER" rm -f /tmp/backup.sqlite
gzip -f "$DEST/rackside-$STAMP.sqlite"

# Refuse to call an empty or broken file a backup.
gzip -t "$DEST/rackside-$STAMP.sqlite.gz"
[ "$(gzip -dc "$DEST/rackside-$STAMP.sqlite.gz" | head -c 15)" = "SQLite format 3" ]

ls -1t "$DEST"/rackside-*.sqlite.gz | tail -n +"$((KEEP + 1))" | xargs -r rm -f
echo "Saved $DEST/rackside-$STAMP.sqlite.gz"
