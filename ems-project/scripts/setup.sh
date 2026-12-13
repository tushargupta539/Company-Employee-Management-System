#!/usr/bin/env bash
# Rebuilds the company_ems database from the SQL files.
# Usage: scripts/setup.sh
# Connection options go in MYSQL_ARGS, for example:
#   MYSQL_ARGS="-uroot -p" scripts/setup.sh
set -euo pipefail

MYSQL_BIN="${MYSQL_BIN:-mysql}"
MYSQL_ARGS="${MYSQL_ARGS:--uroot}"
SQL_DIR="$(cd "$(dirname "$0")/../sql" && pwd)"

for f in 01_schema.sql 02_seed.sql 03_views.sql 04_routines.sql; do
    echo "Loading $f"
    # shellcheck disable=SC2086
    "$MYSQL_BIN" $MYSQL_ARGS < "$SQL_DIR/$f"
done
echo "Done. Database company_ems is ready."
