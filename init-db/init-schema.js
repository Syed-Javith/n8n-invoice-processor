const fs = require('fs');
const path = require('path');

async function main() {
  const host = process.env.INVOICE_DB_HOST;
  if (!host) {
    console.log('INVOICE_DB_HOST not set; skipping invoice schema initialization.');
    return;
  }

  const pnpmDir = '/usr/local/lib/node_modules/n8n/node_modules/.pnpm';
  const pgEntry = fs.readdirSync(pnpmDir).find((d) => d.startsWith('pg@'));
  if (!pgEntry) {
    throw new Error('Could not locate pg package in n8n node_modules');
  }

  const { Client } = require(path.join(pnpmDir, pgEntry, 'node_modules/pg'));
  const sql = fs.readFileSync('/home/node/init-db/01-schema.sql', 'utf8');

  const client = new Client({
    host,
    port: Number(process.env.INVOICE_DB_PORT || 5432),
    database: process.env.INVOICE_DB_NAME,
    user: process.env.INVOICE_DB_USER,
    password: process.env.INVOICE_DB_PASSWORD,
    ssl: false
  });

  try {
    await client.connect();
    await client.query(sql);
    console.log('Invoice PostgreSQL schema initialized successfully.');
  } finally {
    await client.end().catch(() => {});
  }
}

main().catch((err) => {
  console.error('Invoice schema initialization warning:', err.message);
  process.exit(0);
});
