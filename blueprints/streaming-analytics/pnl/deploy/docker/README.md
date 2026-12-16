# Run the P&L blueprint with Docker Compose

## Overview

Follow these steps to add the P&L workloads to an existing DB Service deployment running with Docker Compose. For what the workloads do and how the data flows, see the [blueprint overview](../../README.md).

## Contents

- [Overview](#overview)
- [Before you begin](#before-you-begin)
- [Run the blueprint](#run-the-blueprint)
  - [Step 1: Configure the deployment](#step-1-configure-the-deployment)
  - [Step 2: Create the tables](#step-2-create-the-tables)
  - [Step 3: Build and start the workloads](#step-3-build-and-start-the-workloads)
  - [Step 4: Verify prices, trades and P&L](#step-4-verify-prices-trades-and-pl)
  - [Optional: View P&L in KX Dashboard](#optional-view-pl-in-kx-dashboard)
- [Manage the blueprint](#manage-the-blueprint)
- [Reference](#reference)

## Before you begin

### Existing DB Service deployment

Start with DB Service running with Docker Compose. If you have not deployed DB Service yet, follow [Deploy DB Service](../../../../../referenceArchitectures/docker/single-node/README.md#deploy-db-service) first.

### Required tools and access

| Tool | Required for |
|---|---|
| Bash, Docker with Compose, `curl` and `jq` | Building and starting the workloads and checking the results. |
| `unzip` | Building the q image when downloading `rt.qpk`. |

Building the q image requires access to the KX registry (`docker login portal.dl.kx.com`). The workloads use the existing DB Service license.

## Run the blueprint

### Step 1: Configure the deployment

Replace `/path/to/db-service` with the path to your DB Service checkout. Update `GW_URL` if your gateway uses a different address:

```bash
export DB_SERVICE_DIR="/path/to/db-service"
export PNL_DIR="$DB_SERVICE_DIR/blueprints/streaming-analytics/pnl"
export GW_URL="http://localhost:8080"

cd "$DB_SERVICE_DIR"
```

Run the remaining commands from `$DB_SERVICE_DIR`.

#### Select an implementation

Choose either Python or q. Each option implements all three workloads. Do not run both implementations at the same time.

<details>
<summary>Use Python</summary>

```bash
export STREAMING_IMPLEMENTATION=python
export STREAMING_COMPOSE="$PNL_DIR/deploy/docker/compose/docker-compose.streaming-pnl-python.yaml"
```

The Python implementation builds one image for each workload.

</details>

<details>
<summary>Use q</summary>

```bash
export STREAMING_IMPLEMENTATION=q
export STREAMING_COMPOSE="$PNL_DIR/deploy/docker/compose/docker-compose.streaming-pnl-q.yaml"
```

The q implementation builds one shared image containing the q runtime and all three q workloads. The build downloads and unpacks the RT q client package (`rt.qpk`) version `1.18.1` from the KX portal; set `RT_QPK_DIR` to use an existing unpacked copy.

</details>

### Step 2: Create the tables

```bash
# Create mdquote, omstrade and pnlstate. Existing tables are left unchanged.
"$PNL_DIR/scripts/setup-tables.sh"

# Confirm that all three tables are listed.
curl -s "$GW_URL/api/v1/tables" | jq
```

### Step 3: Build and start the workloads

```bash
# Create separate writable RT replay-log directories for each workload.
mkdir -p data/rt-client-md data/rt-client-oms data/rt-client-pnl
chmod 777 data/rt-client-md data/rt-client-oms data/rt-client-pnl

# Build the selected implementation from the shared workflow source.
IMAGE_TAG=local \
STREAMING_IMPLEMENTATION="$STREAMING_IMPLEMENTATION" \
"$PNL_DIR/scripts/build-images.sh" docker

# Start the selected streaming workloads alongside the existing DB Service deployment.
docker compose \
  -f docker-compose.yaml \
  -f "$STREAMING_COMPOSE" \
  up -d

# Confirm that all three workloads are running and inspect their output.
docker compose \
  -f docker-compose.yaml \
  -f "$STREAMING_COMPOSE" \
  ps sim-marketdata sim-oms sim-pnl

docker compose \
  -f docker-compose.yaml \
  -f "$STREAMING_COMPOSE" \
  logs --tail=20 sim-marketdata sim-oms sim-pnl
```

The three workload containers should be running.

### Step 4: Verify prices, trades and P&L

```bash
# Allow time for the first events to flow through RT.
sleep 10

# Generated prices.
curl -s -X POST "$GW_URL/api/v1/query/simple" \
  -H "Content-Type: application/json" \
  -d '{"table":"mdquote","limit":5}' | jq

# Trades created from current prices.
curl -s -X POST "$GW_URL/api/v1/query/simple" \
  -H "Content-Type: application/json" \
  -d '{"table":"omstrade","limit":5}' | jq

# Running P&L calculated from prices and trades.
curl -s -X POST "$GW_URL/api/v1/query/simple" \
  -H "Content-Type: application/json" \
  -d '{"table":"pnlstate","limit":5}' | jq
```

Each query should return rows. If a table is empty, wait a few seconds and query again.

### Optional: View P&L in KX Dashboard

The Dashboard adds a web interface, a Dashboard gateway, and a q shim that exposes `pnlstate` to the Dashboard. Before you start, complete Steps 1 to 4, confirm that `pnlstate` contains data, and confirm that your registry account can pull `dash-web` and `kxi-gui-gateway`.

<details>
<summary>Install and open the P&amp;L Dashboard</summary>

```bash
# Start the Dashboard services alongside DB Service and the selected workloads.
# A one-shot service writes the existing DB Service license into a private,
# Docker-managed volume for the Dashboard gateway and q shim.
docker compose \
  -f docker-compose.yaml \
  -f "$STREAMING_COMPOSE" \
  -f "$PNL_DIR/deploy/docker/compose/docker-compose.pnl-dashboard.yaml" \
  up -d

# Install the P&L connection and dashboard definition.
"$PNL_DIR/deploy/docker/install-dashboard.sh"

# Verify the three Dashboard services.
docker compose \
  -f docker-compose.yaml \
  -f "$STREAMING_COMPOSE" \
  -f "$PNL_DIR/deploy/docker/compose/docker-compose.pnl-dashboard.yaml" \
  ps pnl-dashboard pnl-dashboard-gw pnl-dashboard-shim
```

If Docker is running locally, open `http://localhost:9090` and select **P&L by instrument and book**.

</details>

## Manage the blueprint

These operations leave DB Service and its tables in place. If you are continuing in a new terminal, first restore your settings using [Step 1](#step-1-configure-the-deployment).

### Workloads

**Stop**

```bash
docker compose -f docker-compose.yaml -f "$STREAMING_COMPOSE" stop sim-marketdata sim-oms sim-pnl
```

**Restart**

```bash
docker compose -f docker-compose.yaml -f "$STREAMING_COMPOSE" start sim-marketdata sim-oms sim-pnl
```

**Remove**

Stops and removes the workload containers. DB Service keeps the three tables and their data.

```bash
docker compose -f docker-compose.yaml -f "$STREAMING_COMPOSE" rm --stop --force sim-marketdata sim-oms sim-pnl

# q only: remove the completed license-initialization container.
docker compose -f docker-compose.yaml -f "$STREAMING_COMPOSE" rm --force streaming-pnl-q-license-init
```

### Dashboard

**Stop**

```bash
docker compose -f docker-compose.yaml -f "$PNL_DIR/deploy/docker/compose/docker-compose.pnl-dashboard.yaml" stop pnl-dashboard pnl-dashboard-gw pnl-dashboard-shim
```

**Restart**

```bash
docker compose -f docker-compose.yaml -f "$PNL_DIR/deploy/docker/compose/docker-compose.pnl-dashboard.yaml" start pnl-dashboard pnl-dashboard-gw pnl-dashboard-shim
```

**Remove**

Stops and removes the Dashboard containers.

```bash
docker compose -f docker-compose.yaml -f "$PNL_DIR/deploy/docker/compose/docker-compose.pnl-dashboard.yaml" rm --stop --force pnl-dashboard-license-init pnl-dashboard pnl-dashboard-gw pnl-dashboard-shim
```

To stop or reset DB Service itself, follow [Manage the deployment](../../../../../referenceArchitectures/docker/single-node/README.md#manage-the-deployment). Remove the workloads and the Dashboard before resetting DB Service.

## Reference

### Clients and API reference

Step 4 queries the results using REST. For API details and other ways to access the same gateway, see the following resources:

| Interface or client | Reference and examples |
|---|---|
| REST API | [DB Service API reference](https://code.kx.com/kdb-x/services/db-service/api/dbservice.html) |
| Python client | [KDB-X DB Service Python client](https://github.com/KxSystems/kdbx-db-service-python-client) |
| q client | [KDB-X DB Service q client](https://github.com/KxSystems/kdbx-db-service-q-client) |

### Source code and files

<details>
<summary>Source code</summary>

| Workload | Python source | q source |
|---|---|---|
| Market-data simulator | [Market-data source](../../src/python/marketdata/) | [marketdata.q](../../src/q/marketdata.q) |
| OMS simulator | [OMS source](../../src/python/oms/) | [oms.q](../../src/q/oms.q) |
| P&L RTE | [P&L source](../../src/python/pnl/) | [pnl.q](../../src/q/pnl.q) |

</details>

<details>
<summary>Configuration and supporting files</summary>

| File | Purpose |
|---|---|
| [compose/](compose/) | Compose files for the Python workloads, the q workloads and the Dashboard. |
| [install-dashboard.sh](install-dashboard.sh) | Installs the Dashboard definition and connection. |
| [scripts/](../../scripts/), [schemas/](../../schemas/) | Build the images and create `mdquote`, `omstrade` and `pnlstate`. |
| [Helm runbook](../helm/README.md) | The same blueprint on Kubernetes. |

</details>
