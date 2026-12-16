# Run the P&L blueprint with Helm

## Overview

Follow these steps to add the P&L workloads to an existing DB Service deployment on Kubernetes. For what the workloads do and how the data flows, see the [blueprint overview](../../README.md).

## Contents

- [Overview](#overview)
- [Before you begin](#before-you-begin)
- [Run the blueprint](#run-the-blueprint)
  - [Step 1: Configure the deployment](#step-1-configure-the-deployment)
  - [Step 2: Create the tables](#step-2-create-the-tables)
  - [Step 3: Build and deploy the workloads](#step-3-build-and-deploy-the-workloads)
  - [Step 4: Verify prices, trades and P&L](#step-4-verify-prices-trades-and-pl)
  - [Optional: View P&L in KX Dashboard](#optional-view-pl-in-kx-dashboard)
- [Manage the blueprint](#manage-the-blueprint)
- [Reference](#reference)

## Before you begin

### Existing DB Service deployment

Start with a running DB Service deployment in Kubernetes and access to its gateway. If you have not deployed DB Service yet, follow [Deploy DB Service](../../../../../referenceArchitectures/helm/single-database/README.md#deploy-db-service) first.

### Required tools and access

| Tool | Required for |
|---|---|
| Bash, Helm, a compatible `kubectl`, `curl` and `jq` | Deploying the workloads and checking the results. |
| Docker | Building the workload images. |
| Minikube | Loading the images into a Minikube profile. |
| `unzip` | Building the q image when downloading `rt.qpk`. |

Building the q image requires access to the KX registry (`docker login portal.dl.kx.com`). The workloads use the existing DB Service license secret.

## Run the blueprint

Choose Minikube or an existing Kubernetes cluster where a step offers both.

### Step 1: Configure the deployment

Set the blueprint path and deployment settings:

```bash
# Replace this with the location of your P&L blueprint.
export PNL_DIR="/path/to/db-service/blueprints/streaming-analytics/pnl"

# Namespace containing your existing DB Service deployment.
export NAMESPACE=db-service

# Name for the separate P&L deployment.
export PNL_RELEASE=pnl

# Local address of the DB Service gateway.
export GW_URL=http://localhost:18080

# If the gateway port-forward has stopped, uncomment the commands below.
# Adjust the service name and port if your deployment uses different values.
# kubectl port-forward svc/db-service-single-gw-sg 18080:8080 -n "$NAMESPACE" \
#   > /tmp/db-service-gateway-port-forward.log 2>&1 &
# sleep 2

# Check that the gateway is reachable.
curl -s "$GW_URL/api/v1/tables" | jq
```

The last command should print a JSON list of table names.

Check [connection-values.yaml](connection-values.yaml) matches your DB Service deployment; change it only if needed.

#### Select an implementation

Choose either Python or q. Each option implements all three workloads. Do not run both implementations at the same time.

<details>
<summary>Use Python</summary>

```bash
export STREAMING_IMPLEMENTATION=python
export STREAMING_VALUESFILE="$PNL_DIR/deploy/helm/python-values.yaml"
```

The Python implementation builds one image for each workload.

</details>

<details>
<summary>Use q</summary>

```bash
export STREAMING_IMPLEMENTATION=q
export STREAMING_VALUESFILE="$PNL_DIR/deploy/helm/q-values.yaml"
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

### Step 3: Build and deploy the workloads

<details>
<summary>Minikube</summary>

Build the selected workload images and load them into Minikube.

```bash
# Match the Minikube profile used for DB Service.
export MINIKUBE_PROFILE=db-service-refarch

# Validate the workflow selection without exiting the current terminal.
(
if [ -z "${STREAMING_IMPLEMENTATION:-}" ] || [ -z "${STREAMING_VALUESFILE:-}" ]; then
  echo "Select Python or q under Configure the workflow before continuing." >&2
  exit 1
fi

if [ ! -f "$STREAMING_VALUESFILE" ]; then
  echo "Values file not found: $STREAMING_VALUESFILE" >&2
  exit 1
fi

# Build and load the selected images.
IMAGE_REGISTRY="" \
IMAGE_TAG=local \
STREAMING_IMPLEMENTATION="$STREAMING_IMPLEMENTATION" \
"$PNL_DIR/scripts/build-images.sh" minikube

# Confirm that the selected images are available to the Minikube node.
minikube -p "$MINIKUBE_PROFILE" image ls \
  | grep -E 'sim-(marketdata|oms|pnl|streaming-pnl-q)'

# Deploy the selected implementation.
helm upgrade --install "$PNL_RELEASE" "$PNL_DIR/deploy/helm/streaming-pnl" \
  -f "$PNL_DIR/deploy/helm/connection-values.yaml" \
  -f "$STREAMING_VALUESFILE" \
  -n "$NAMESPACE"

# Restart the workloads so that reruns use the newly loaded images.
kubectl rollout restart deployment -n "$NAMESPACE" -l "app.kubernetes.io/instance=$PNL_RELEASE,app.kubernetes.io/part-of=streaming-pnl"
kubectl rollout status deployment -n "$NAMESPACE" -l "app.kubernetes.io/instance=$PNL_RELEASE,app.kubernetes.io/part-of=streaming-pnl" --timeout=5m

# Confirm that the workloads are running and inspect their output.
kubectl get pods -n "$NAMESPACE" -l "app.kubernetes.io/instance=$PNL_RELEASE,app.kubernetes.io/part-of=streaming-pnl"
kubectl logs -n "$NAMESPACE" \
  -l "app.kubernetes.io/instance=$PNL_RELEASE,app.kubernetes.io/part-of=streaming-pnl" \
  --all-containers=true \
  --prefix \
  --tail=20
)
```

</details>

<details>
<summary>Existing Kubernetes cluster</summary>

Build the selected workload images and push them to a registry the cluster can access.

```bash
# Validate the workflow selection without exiting the current terminal.
(
if [ -z "${STREAMING_IMPLEMENTATION:-}" ] || [ -z "${STREAMING_VALUESFILE:-}" ]; then
  echo "Select Python or q under Configure the workflow before continuing." >&2
  exit 1
fi

if [ ! -f "$STREAMING_VALUESFILE" ]; then
  echo "Values file not found: $STREAMING_VALUESFILE" >&2
  exit 1
fi

# Set the destination registry and use a unique tag for shared clusters.
export IMAGE_REGISTRY="<registry>/<namespace>"
export IMAGE_TAG="<image-tag>"

# Build and push the selected images.
STREAMING_IMPLEMENTATION="$STREAMING_IMPLEMENTATION" \
"$PNL_DIR/scripts/build-images.sh" push

# Deploy the selected implementation.
helm upgrade --install "$PNL_RELEASE" "$PNL_DIR/deploy/helm/streaming-pnl" \
  -f "$PNL_DIR/deploy/helm/connection-values.yaml" \
  -f "$STREAMING_VALUESFILE" \
  --set-string streamingPnl.imageRegistry="${IMAGE_REGISTRY:-}" \
  --set-string streamingPnl.imageTag="${IMAGE_TAG:-local}" \
  -n "$NAMESPACE"

# Restart and wait for all three workloads.
kubectl rollout restart deployment -n "$NAMESPACE" -l "app.kubernetes.io/instance=$PNL_RELEASE,app.kubernetes.io/part-of=streaming-pnl"
kubectl rollout status deployment -n "$NAMESPACE" -l "app.kubernetes.io/instance=$PNL_RELEASE,app.kubernetes.io/part-of=streaming-pnl" --timeout=5m

# Confirm that the workloads are running and inspect their output.
kubectl get pods -n "$NAMESPACE" -l "app.kubernetes.io/instance=$PNL_RELEASE,app.kubernetes.io/part-of=streaming-pnl"
kubectl logs -n "$NAMESPACE" \
  -l "app.kubernetes.io/instance=$PNL_RELEASE,app.kubernetes.io/part-of=streaming-pnl" \
  --all-containers=true \
  --prefix \
  --tail=20
)
```
</details>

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

The Dashboard runs as a separate Helm release and uses the existing `kx-license` secret. It has been validated with Helm `v4.3.0`.

> **License:** The Dashboard defaults to `k4.lic`. For Community Edition, add `--set-string license.fileName=kc.lic` to the Helm command below.

**1. Install the Dashboard workloads**

```bash
# Existing DB Service release, matching connection-values.yaml.
export RELEASE_NAME=db-service-single

helm upgrade --install pnl-dashboard "$PNL_DIR/deploy/helm/pnl-dashboard" \
  --set-string dbService.release="$RELEASE_NAME" \
  --set-file shim.source="$PNL_DIR/dashboards/pnl_shim.q" \
  -n "$NAMESPACE"

kubectl rollout status deployment \
  -n "$NAMESPACE" \
  -l app.kubernetes.io/part-of=pnl-dashboard \
  --timeout=5m
```

For a cluster without a default `ReadWriteOnce` StorageClass, add `--set-string persistence.storageClassName=<storage-class>` to the Helm command.

**2. Install the Dashboard definition**

```bash
# Remove the gateway image's sample dashboards, install the P&L dashboard
# and connection, and restart the Dashboard gateway.
"$PNL_DIR/deploy/helm/install-dashboard.sh"
```

**3. Connect to the Dashboard**

```bash
# Use local port 9091 to avoid conflicts with Docker Compose on port 9090.
pkill -f 'kubectl port-forward.*9091:8080' 2>/dev/null; kubectl port-forward svc/pnl-dashboard 9091:8080 -n "$NAMESPACE" >/tmp/pnl-dashboard-port-forward.log 2>&1 &

# Confirm that the Dashboard endpoint is available.
curl -s -o /dev/null -w '%{http_code}\n' http://localhost:9091
```

Open `http://localhost:9091` and select **P&L by instrument and book**.

**4. Verify the Dashboard data source**

```bash
kubectl get pods -n "$NAMESPACE" -l app.kubernetes.io/part-of=pnl-dashboard
kubectl logs -n "$NAMESPACE" deployment/${RELEASE_NAME}-pnl-dashboard-shim --tail=5
```

Once data is flowing, the shim logs a successful poll approximately every 60 seconds.

</details>

## Manage the blueprint

These operations leave DB Service and its tables in place. If you are continuing in a new terminal, first restore your settings using [Step 1](#step-1-configure-the-deployment).

### Workloads

**Stop**

Keeps the deployments and replay-log volumes. In-memory state is lost.

```bash
kubectl scale deployment -n "$NAMESPACE" \
  -l "app.kubernetes.io/instance=$PNL_RELEASE,app.kubernetes.io/part-of=streaming-pnl" \
  --replicas=0
```

**Restart**

With the default settings, the P&L process rebuilds its calculation by replaying the input RT still retains.

```bash
kubectl scale deployment -n "$NAMESPACE" \
  -l "app.kubernetes.io/instance=$PNL_RELEASE,app.kubernetes.io/part-of=streaming-pnl" \
  --replicas=1
kubectl rollout status deployment -n "$NAMESPACE" \
  -l "app.kubernetes.io/instance=$PNL_RELEASE,app.kubernetes.io/part-of=streaming-pnl" \
  --timeout=5m
```

**Remove**

Deletes the release and its replay-log volumes. DB Service keeps the three tables and their data.

```bash
helm uninstall "$PNL_RELEASE" -n "$NAMESPACE"
```

### Dashboard

**Stop**

Keeps the Dashboard configuration.

```bash
kubectl scale deployment -n "$NAMESPACE" \
  -l "app.kubernetes.io/instance=pnl-dashboard,app.kubernetes.io/part-of=pnl-dashboard" \
  --replicas=0
```

**Restart**

If the port-forward has stopped, reconnect as described in [Optional: View P&L in KX Dashboard](#optional-view-pl-in-kx-dashboard).

```bash
kubectl scale deployment -n "$NAMESPACE" \
  -l "app.kubernetes.io/instance=pnl-dashboard,app.kubernetes.io/part-of=pnl-dashboard" \
  --replicas=1
kubectl rollout status deployment -n "$NAMESPACE" \
  -l "app.kubernetes.io/instance=pnl-dashboard,app.kubernetes.io/part-of=pnl-dashboard" \
  --timeout=5m
```

**Remove**

Deletes the Dashboard and its stored configuration.

```bash
pkill -f 'kubectl port-forward.*9091:8080' 2>/dev/null || true
helm uninstall pnl-dashboard -n "$NAMESPACE"
kubectl delete pvc -n "$NAMESPACE" \
  -l "app.kubernetes.io/instance=pnl-dashboard,app.kubernetes.io/part-of=pnl-dashboard" \
  --ignore-not-found
```

To remove DB Service itself, follow [Manage the deployment](../../../../../referenceArchitectures/helm/single-database/README.md#manage-the-deployment) in the deployment guide.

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
| [connection-values.yaml](connection-values.yaml) | Existing DB Service release, RT stream, replica count, and license settings |
| [python-values.yaml](python-values.yaml) | Enables the Python market-data, OMS, and P&L workloads |
| [q-values.yaml](q-values.yaml) | Enables the q market-data, OMS, and P&L workloads |
| [streaming-pnl/](streaming-pnl/) | Helm chart for the three P&L workloads |
| [pnl-dashboard/](pnl-dashboard/) | Optional Helm chart for the KX Dashboard extension |
| [install-dashboard.sh](install-dashboard.sh) | Installs the Dashboard definition and connection |
| [P&L blueprint](../../) | Python and q workload source, image definitions, table setup, and Dashboard assets |

</details>
