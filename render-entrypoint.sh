#!/bin/sh
if [ -n "$INVOICE_DB_HOST" ] && [ -f /home/node/init-db/init-schema.js ]; then
  node /home/node/init-db/init-schema.js || true
fi
exec /docker-entrypoint.sh "$@"
