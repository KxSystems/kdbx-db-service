# Run the VWAP blueprint with Helm

## Overview

Follow these steps to add the VWAP analytic to an existing DB Service deployment on Kubernetes. For what the analytic does and how the data flows, see the [blueprint overview](../../README.md).

## Contents

- [Overview](#overview)
- [Before you begin](#before-you-begin)
- [Run the blueprint](#run-the-blueprint)
  - [Step 1: Configure the deployment](#step-1-configure-the-deployment)
  - [Step 2: Create the tables](#step-2-create-the-tables)
  - [Step 3: Build the runtime image](#step-3-build-the-runtime-image)
  - [Step 4: Deploy the analytic](#step-4-deploy-the-analytic)
  - [Step 5: Publish sample trades and verify](#step-5-publish-sample-trades-and-verify)
- [Run your own analytic](#run-your-own-analytic)
- [Manage the blueprint](#manage-the-blueprint)
- [Reference](#reference)

## Before you begin

### Existing DB Service deployment

Start with a running DB Service deployment and access to its gateway. If you have not deployed DB Service yet, follow the [single-database reference architecture](../../../../../referenceArchitectures/helm/single-database/README.md#deploy-db-service).

### Required tools and access

| Tool | Required for |
|---|---|
| Bash, Helm, a compatible `kubectl`, `curl` and `jq` | Deploying the analytic and checking the results. |
| Docker | Building the runtime image. |
| Minikube | Loading the image into a Minikube profile. |
| `unzip` | Building the image when downloading `rt.qpk`. |

Building the image requires access to the KX registry (`docker login portal.dl.kx.com`). The q process uses the existing DB Service license secret.

## Run the blueprint

Run all commands in this guide from `blueprints/streaming-analytics/vwap`.

### Step 1: Configure the deployment

Edit [deploy/helm/values.yaml](values.yaml) only if your DB Service differs from the single-database guide's defaults, for example a `kc.lic` license instead of `k4.lic`. Then set the namespace and gateway address:

```bash
# Confirm that the current context is the cluster containing DB Service.
kubectl config current-context

# Namespace containing DB Service and its image-pull and license secrets.
export NAMESPACE=db-service

# Keep the gateway port-forward running when using this local address.
export GW_URL=http://localhost:18080
```

### Step 2: Create the tables

```bash
# Create analytictrade (input trades) and vwapstate (VWAP results).
bash scripts/setup-tables.sh

# Confirm both tables are listed.
curl -fsS "$GW_URL/api/v1/tables" | jq -c
```

### Step 3: Build the runtime image

Build the KDB-X + RT client image below. To use an existing compatible image, set `image.repository` and `image.tag` in [deploy/helm/values.yaml](values.yaml) and skip the build.

<details>
<summary>Minikube</summary>

```bash
# Build the runtime image and load it into Minikube.
# This uses the Minikube profile db-service-refarch; set MINIKUBE_PROFILE for another.
ANALYTIC_IMAGE=q-rte:local bash deploy/helm/q-rte/image/build.sh minikube
```

</details>

<details>
<summary>Existing Kubernetes cluster</summary>

```bash
# Log in to a registry your cluster can pull from before building.
# Use a new tag for each runtime-image rebuild.
export ANALYTIC_IMAGE="<registry>/<namespace>/q-rte:v1"

# Build and push the runtime image.
bash deploy/helm/q-rte/image/build.sh push

# In deploy/helm/values.yaml, set:
# image.repository: <registry>/<namespace>/q-rte
# image.tag: v1
# Configure imagePullSecrets if the registry needs a different pull secret.
```

</details>

### Step 4: Deploy the analytic

```bash
# Deploy the analytic and wait until it is ready.
helm upgrade --install vwap-example deploy/helm/q-rte \
  -f deploy/helm/values.yaml \
  --set-file code.source=src/q/analytic.q \
  -n "$NAMESPACE" \
  --wait --timeout=5m

# Check for: [analytic] subscribed to analytictrade; output vwapstate
kubectl logs deployment/vwap-example-q-rte -n "$NAMESPACE" --tail=20
```

### Step 5: Publish sample trades and verify

```bash
# Publish three sample trades through RT from inside the analytic's pod.
kubectl exec -i deployment/vwap-example-q-rte -n "$NAMESPACE" -- \
  /opt/kx/l64/q -q < src/q/publish.q

# Allow time for the results to reach DB Service.
sleep 5

# Query the results through the gateway. Expect header.rc=0.
# On a fresh run, today's UTC EXAMPLE row has vwap=110, volume=40, notional=4400.
curl -fsS --max-time 70 -X POST "$GW_URL/api/v1/query/simple" \
  -H 'Content-Type: application/json' \
  -d '{"table":"vwapstate","limit":10}' | jq

# Publishing again adds more trades: volume and notional increase; VWAP stays 110.
```

## Run your own analytic

1. Copy `src/q/analytic.q` to `my-analytic.q`.
2. In `my-analytic.q`, replace the body of `.analytic.update` with your calculation.
3. If your analytic reads from or writes to different tables, create those tables in DB Service if they don't already exist. In `deploy/helm/values.yaml`, update `rt.inputTables` for the tables it reads from and `rt.outputTable` for the table it writes to.

Deploy your file in place of the VWAP analytic. You don't need to rebuild the image.

```bash
helm upgrade --install vwap-example deploy/helm/q-rte \
  -f deploy/helm/values.yaml \
  --set-file code.source=my-analytic.q \
  -n "$NAMESPACE" \
  --wait --timeout=5m
```

## Manage the blueprint

Each block is a separate action. These operations leave DB Service and its tables in place. If you are continuing in a new terminal, first restore your settings using [Step 1](#step-1-configure-the-deployment). After a removal, repeat [Step 4](#step-4-deploy-the-analytic) to deploy the analytic again.

### Stop the analytic

Scale the analytic to zero, keeping its deployment and its RT publisher log.

```bash
kubectl scale deployment/vwap-example-q-rte --replicas=0 -n "$NAMESPACE"
kubectl get pods -n "$NAMESPACE"
```

The `vwap-example-q-rte` pod should terminate and drop out of the list.

### Restart the analytic

Scale back to one replica, which rebuilds the state by replaying the input RT still retains.

```bash
kubectl scale deployment/vwap-example-q-rte --replicas=1 -n "$NAMESPACE"
kubectl rollout status deployment/vwap-example-q-rte -n "$NAMESPACE" --timeout=5m
kubectl logs deployment/vwap-example-q-rte -n "$NAMESPACE" --tail=20
```

The rollout should complete and the log should show the subscription line from Step 4 again.

### Remove the analytic

Uninstall the Helm release, including its log volume.

```bash
helm uninstall vwap-example -n "$NAMESPACE"
helm list -n "$NAMESPACE"
```

The release `vwap-example` should be gone from the list. DB Service keeps both tables.

## Reference

### Clients and API reference

Step 5 queries the results using REST. For API details and other ways to access the same gateway, see the following resources:

| Interface or client | Reference and examples |
|---|---|
| REST API | [DB Service API reference](https://code.kx.com/kdb-x/services/db-service/api/dbservice.html) |
| Python client | [KDB-X DB Service Python client](https://github.com/KxSystems/kdbx-db-service-python-client) |
| q client | [KDB-X DB Service q client](https://github.com/KxSystems/kdbx-db-service-q-client) |

### Configuration and files

Settings for this example are in [deploy/helm/values.yaml](values.yaml). Each chart setting is described by a comment in the chart's [values.yaml](q-rte/values.yaml). The image build options are the variables at the top of [image/build.sh](q-rte/image/build.sh).

| File | Purpose |
|---|---|
| [src/q/analytic.q](../../src/q/analytic.q) | The analytic. Calculates running VWAP by UTC trading date and symbol. |
| [deploy/helm/values.yaml](values.yaml) | Image, license filename, RT stream and table names. |
| [deploy/helm/q-rte/](q-rte/) | Chart that runs the analytic. Its helper functions are described in [files/rte.q](q-rte/files/rte.q). |
| [scripts/setup-tables.sh](../../scripts/setup-tables.sh), [schemas/](../../schemas/) | Create `analytictrade` and `vwapstate`. |
| [src/q/publish.q](../../src/q/publish.q) | Publishes the three sample trades. |

