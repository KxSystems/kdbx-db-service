#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
: "${GW_URL:?Set GW_URL to the DB Service HTTP gateway URL}"
tables=$(curl -fsS --max-time 10 "$GW_URL/api/v1/tables")
jq -e 'type == "array"' <<<"$tables" >/dev/null

for table in analytictrade vwapstate; do
  if jq -e --arg table "$table" 'index($table) != null' <<<"$tables" >/dev/null; then
    # Refuse an incompatible existing table rather than silently using it.
    definition=$(curl -fsS --max-time 10 "$GW_URL/api/v1/tables/$table")
    jq -e --slurpfile expected "$ROOT/schemas/$table.json" '
      .type == $expected[0].type and
      (.prtnCol // "") == ($expected[0].prtnCol // "") and
      (.primaryKeys // []) == ($expected[0].primaryKeys // []) and
      [.columns[] | {name, type}] == $expected[0].columns
    ' <<<"$definition" >/dev/null || {
      echo "Existing $table schema differs from the example; inspect it before proceeding." >&2
      exit 1
    }
    echo "$table: already exists"
  else
    response=$(curl -fsS --max-time 90 -X POST "$GW_URL/api/v1/tables/$table" \
      -H 'Content-Type: application/json' --data-binary "@$ROOT/schemas/$table.json")
    jq . <<<"$response"
    jq -e '.status == "completed"' <<<"$response" >/dev/null || {
      echo "Table creation has not completed; check the response before continuing." >&2
      exit 1
    }
  fi
done
