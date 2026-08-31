#!/bin/bash
# ==============================================================================
#  ينشئ القواعد الفرعية للخدمات المساندة داخل نفس نسخة Postgres.
#  يُنفَّذ مرة واحدة فقط عند أول إقلاع (لما يكون مجلد البيانات فاضي).
# ==============================================================================
set -euo pipefail

echo "[init] creating service databases..."

for db in "${VAULTWARDEN_DB_NAME:-vaultwarden}" "${N8N_DB_NAME:-n8n}" "${METABASE_DB_NAME:-metabase}"; do
  echo "[init]   -> ${db}"
  psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
    SELECT 'CREATE DATABASE ${db}'
    WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = '${db}')\gexec
EOSQL
done

# مخطط منفصل لميتاداتا NocoDB داخل قاعدة الحوكمة
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-'EOSQL'
  CREATE SCHEMA IF NOT EXISTS nocodb_meta;
EOSQL

echo "[init] service databases ready."
