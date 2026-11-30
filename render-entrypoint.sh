#!/bin/sh
if [ -n "$INVOICE_DB_HOST" ] && [ -f /home/node/init-db/01-schema.sql ]; then
  echo "Initializing invoice database schema on $INVOICE_DB_HOST..."
  PGPASSWORD="$INVOICE_DB_PASSWORD" psql -h "$INVOICE_DB_HOST" -p "${INVOICE_DB_PORT:-5432}" -U "$INVOICE_DB_USER" -d "$INVOICE_DB_NAME" -f /home/node/init-db/01-schema.sql || true
fi
exec /docker-entrypoint.sh "$@"
