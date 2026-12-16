# DB Service: Single-node deployment with Docker Compose

## Overview

This reference architecture deploys one DB Service database on a single machine using Docker Compose. The deployment includes the database components, Reliable Transport (RT) for streaming data, and a gateway for table, import, and query APIs.

## Contents

- [Overview](#overview)
- [Architecture](#architecture)
- [Before you begin](#before-you-begin)
- [Deploy DB Service](#deploy-db-service)
  - [Step 1: Initialize the data directories](#step-1-initialize-the-data-directories)
  - [Step 2: Start DB Service](#step-2-start-db-service)
  - [Step 3: Connect to the gateway](#step-3-connect-to-the-gateway)
- [Import and query sample data](#import-and-query-sample-data)
- [Manage the deployment](#manage-the-deployment)
- [Reference](#reference)
  - [Clients and API reference](#clients-and-api-reference)

## Architecture

The root [`docker-compose.yaml`](../../../docker-compose.yaml) deploys the following components on the `kx-db` Docker network:

| Component | Compose services | Purpose |
|---|---|---|
| RT | `kx-db-rt` | Receives and distributes streaming data. |
| Database | `kx-db-sm`, `kx-db-da` | Ingests, persists, and serves data. |
| Gateway | `kx-db-rc`, `kx-db-agg`, `kx-db-gw` | Routes table, import, and query requests. |

## Before you begin

### Required access

- Valid credentials for the KX image registry
- A valid KDB-X license, set in the root `.env`

If you have not set these up yet, follow the [prerequisites in the root README](../../../README.md#prerequisites).

### Required tools

| Tool | Purpose |
|---|---|
| [`bash`](https://www.gnu.org/software/bash/) | Runs the shell commands and scripts in this guide. |
| [Docker with Compose](https://docs.docker.com/compose/install/) | Runs the DB Service containers. |
| [`curl`](https://curl.se/download.html) | Calls the DB Service APIs. |
| [`jq`](https://jqlang.github.io/jq/download/) | Displays JSON API responses. |

## Deploy DB Service

Run all commands in this guide from the repository root, which contains `docker-compose.yaml`.

### Step 1: Initialize the data directories

For a new checkout, initialize the data directories before starting DB Service.

```bash
./init-db.sh
```

### Step 2: Start DB Service

```bash
docker compose up -d

# Confirm that the containers are running.
docker compose ps
```

### Step 3: Connect to the gateway

Confirm that the gateway responds at `http://localhost:8080`. Once it does, you can [import and query sample data](#import-and-query-sample-data), or see the [blueprints](../../../blueprints/) for example workloads you can deploy alongside it.

```bash
# Confirm that the gateway is available.
export GW_URL=http://localhost:8080
curl -s "$GW_URL/api/v1/tables" | jq
```

## Import and query sample data

These steps create the `quote` table, import three rows through the REST API, and query them back. If you are continuing in a new terminal, set the gateway URL first:

```bash
export GW_URL=http://localhost:8080
```

### Step 1: Create the `quote` table

```bash
curl -s -X POST "$GW_URL/api/v1/tables/quote" \
  -H "Accept: application/json" \
  -H "Content-Type: application/json" \
  -d '{
    "type": "partitioned",
    "prtnCol": "time",
    "columns": [
      {"name": "sym", "type": "symbol"},
      {"name": "time", "type": "timestamp"},
      {"name": "bid", "type": "float"},
      {"name": "ask", "type": "float"},
      {"name": "bsize", "type": "long"},
      {"name": "asize", "type": "long"},
      {"name": "mode", "type": "char"},
      {"name": "ex", "type": "symbol"}
    ]
  }' | jq
```

### Step 2: Import three rows

The import request returns a job ID. Use it to check the import status, and wait for `completed` before running the query.

```bash
IMPORT_JOB_ID=$(curl -s -X POST "$GW_URL/api/v1/imports/data" \
  -H "Accept: application/json" \
  -H "Content-Type: application/json" \
  -d '{
    "table": "quote",
    "data": [
      ["AAPL", "2026-01-21T10:00:00.000", 255.40, 255.50, 60, 45, "R", "Q"],
      ["MSFT", "2026-01-21T10:00:01.000", 520.30, 520.42, 35, 80, "R", "Q"],
      ["IBM", "2026-01-21T10:00:02.000", 285.95, 286.05, 50, 25, "R", "N"]
    ],
    "columnNames": ["sym", "time", "bid", "ask", "bsize", "asize", "mode", "ex"]
  }' | jq -r '.jobId')

# Repeat until status is completed.
curl -s "$GW_URL/api/v1/imports/$IMPORT_JOB_ID" | jq
```

### Step 3: Query the imported rows

The query should return the three imported rows.

```bash
curl -s -X POST "$GW_URL/api/v1/query/simple" \
  -H "Accept: application/json" \
  -H "Content-Type: application/json" \
  -d '{
    "table": "quote",
    "limit": 5
  }' | jq
```

## Manage the deployment

Stop or remove any installed [blueprints](../../../blueprints/) using their own runbooks before stopping or resetting DB Service.

Each command below is a separate operation:

```bash
# Stop DB Service without deleting data.
docker compose stop

# Start DB Service.
docker compose start

# Remove DB Service and delete its persisted data.
./reset-db.sh
```

## Reference

### Clients and API reference

For table creation, data imports, queries, and other ways to access the gateway, see:

| Interface or client | Reference and examples |
|---|---|
| REST API | [DB Service API reference](https://code.kx.com/kdb-x/services/db-service/api/dbservice.html) |
| Python client | [KDB-X DB Service Python client](https://github.com/KxSystems/kdbx-db-service-python-client) |
| q client | [KDB-X DB Service q client](https://github.com/KxSystems/kdbx-db-service-q-client) |
