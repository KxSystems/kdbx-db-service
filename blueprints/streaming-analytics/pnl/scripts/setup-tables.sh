#!/usr/bin/env bash
#
# setup-tables.sh - create the tables the simulators publish into.
#
# The table definitions are in ../schemas/, one JSON file per table.
#
# Idempotent: a table that already exists is left alone. Safe to run before
# every simulator start.
#
#   mdquote  <- market-data workload   market data: bid/ask/last  (append-only)
#   omstrade <- OMS workload           trades: side/qty/price/book (append-only)
#   pnlstate <- P&L RTE                running P&L                 (KEYED/upsert)
#
# Both feed tables deliberately share the trddate/ts/sym column names so an
# as-of join needs no renaming:
#   aj[`sym`ts; select from omstrade ...; select from mdquote ...]
#
# NOTE: the trade price column is `lastpx`, not `last` - `last` is a q
# reserved word and the DB Service rejects it outright.
#
# pnlstate is the odd one out: it is a KEYED table on (sym, book), so each
# publish upserts the row for that key instead of appending. Publishing the
# same key twice leaves one row, holding the second value. Three things that
# had to be established by testing, all of them easy to get wrong:
#   * `primaryKeys` columns MUST be listed first in `columns`, in the same
#     order as primaryKeys, or every import into the table fails.
#   * the type CANNOT be `partitioned`: that is rejected with
#     "primaryKeys MUST include prtnCol 'ts' if specified", and keying on a
#     tick timestamp would defeat upsert. `splayed_mem` keeps it in memory
#     and visible immediately; `basic`/`splayed` hold updates until
#     end-of-interval write-down, so they are not visible straight away.
#   * a keyed table is NOT readable through /api/v1/query/q (it errors with
#     "Unexpected error (<table>) encountered executing .query.q").
#     Use /api/v1/query/simple.

set -euo pipefail

SCHEMA_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../schemas" && pwd)"

if [ -n "${GW_URL:-}${DBS_GATEWAY:-}" ]; then
    GW="${GW_URL:-${DBS_GATEWAY:-}}"
else
    GW=http://localhost:8080
    echo "==> GW_URL is not set, so using the Docker Compose default $GW" >&2
    echo "    For Kubernetes, forward the gateway and export GW_URL first." >&2
fi
WAIT_SECS="${DBS_WAIT_SECS:-90}"
CREATE_TIMEOUT="${DBS_CREATE_TIMEOUT:-90}"

# --- wait for the gateway ----------------------------------------------------
# The gateway answers before the Coordinator and Storage Manager register, so
# a create issued too early can return 500. Poll until /tables responds, then
# retry transient 500 responses while registration completes.
echo "==> waiting for $GW (up to ${WAIT_SECS}s)"
deadline=$(( $(date +%s) + WAIT_SECS ))
until [ "$(curl -s -m 5 -o /dev/null -w '%{http_code}' "$GW/api/v1/tables" 2>/dev/null)" = "200" ]; do
    if [ "$(date +%s)" -ge "$deadline" ]; then
        echo "error: gateway did not become ready within ${WAIT_SECS}s" >&2
        echo "  check the gateway port-forward and DB Service pod logs" >&2
        exit 1
    fi
    sleep 3
done
echo "    ready: $(curl -s -m 5 "$GW/api/v1/tables")"

existing="$(curl -s -m 10 "$GW/api/v1/tables")"

create() {
    local name="$1" body="$2"
    if printf '%s' "$existing" | grep -q "\"$name\""; then
        echo "    $name: already exists, skipping"
        return 0
    fi
    local out retry=0
    while [ "$retry" -lt 5 ]; do
        out="$(curl -s -m "$CREATE_TIMEOUT" -X POST "$GW/api/v1/tables/$name" \
            -H 'Accept: application/json' -H 'Content-Type: application/json' \
            -d "$body")"
        if printf '%s' "$out" | grep -q '"status":"completed"'; then
            if [ "$retry" -gt 0 ]; then
                echo "    $name: created after $retry retries"
            else
                echo "    $name: created"
            fi
            return 0
        fi
        if printf '%s' "$out" | grep -q '"code":"500"'; then
            retry=$((retry + 1))
            if [ "$retry" -lt 5 ]; then
                echo "    $name: retrying ($retry/5) after $((2 * retry))s..." >&2
                sleep $((2 * retry))
                continue
            fi
        fi
        echo "    $name: FAILED -> $out" >&2
        return 1
    done
}

echo "==> creating tables"

# Read the notes at the top of this file before changing a definition.
for table in mdquote omstrade pnlstate; do
    body="$(cat "$SCHEMA_DIR/$table.json")"
    create "$table" "$body"
done

echo "==> tables now: $(curl -s -m 10 "$GW/api/v1/tables")"
