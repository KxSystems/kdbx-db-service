# DB Service: Single-database deployment on Kubernetes

## Overview

This reference architecture deploys a single DB Service database on Minikube or an existing Kubernetes cluster. The deployment includes the database components, Reliable Transport (RT) for streaming data, and a shared gateway for table, import, and query APIs.

## Contents

- [Overview](#overview)
- [Architecture](#architecture)
- [Before you begin](#before-you-begin)
- [Deploy DB Service](#deploy-db-service)
  - [Step 1: Prepare the Kubernetes cluster](#step-1-prepare-the-kubernetes-cluster)
  - [Step 2: Configure the deployment](#step-2-configure-the-deployment)
  - [Step 3: Install the Helm chart](#step-3-install-the-helm-chart)
  - [Step 4: Connect to the gateway](#step-4-connect-to-the-gateway)
- [Add custom code](#add-custom-code)
  - [Load the fsi-lib package](#load-the-fsi-lib-package)
- [Manage the deployment](#manage-the-deployment)
- [Reference](#reference)
  - [Clients and API reference](#clients-and-api-reference)
  - [Configuration and charts](#configuration-and-charts)

## Architecture

An umbrella Helm chart deploys three local subcharts:

| Chart | Purpose |
|---|---|
| `db` | Deploys the DB Service components that ingest, persist, and serve data. |
| `rt` | Deploys Reliable Transport as the streaming message bus. |
| `gw` | Deploys the gateway components that route API and query requests. |

![DB Service single-database architecture](../../img/db-service-single-database-arch.png)

Together, these charts deploy one DB Service database instance, a three-replica RT stream, and one gateway.

## Before you begin

### Required access

- Valid credentials for the KX image registry
- A valid KX license
- For Minikube deployments, access to Docker and local administrative privileges where host configuration changes are required
- For existing Kubernetes clusters, sufficient RBAC permissions to create and manage namespaces, secrets, workloads, services, and persistent volume claims

### Required tools

| Tool | Required for | Purpose |
|---|---|---|
| [`bash`](https://www.gnu.org/software/bash/) | All deployments | Runs the shell commands in this guide. |
| [`curl`](https://curl.se/download.html) | All deployments | Calls the DB Service APIs. |
| [`helm`](https://helm.sh/docs/intro/install/) | All deployments | Builds and deploys the umbrella chart. |
| [`kubectl`](https://kubernetes.io/docs/tasks/tools/) | All deployments | Manages Kubernetes resources and verifies the deployment. |
| [`jq`](https://jqlang.github.io/jq/download/) | All deployments | Displays JSON API responses. |
| [Docker](https://docs.docker.com/engine/install/) | Minikube only | Runs the Minikube node. |
| [Minikube](https://minikube.sigs.k8s.io/docs/start/) | Minikube only | Creates the local Kubernetes cluster. |

## Deploy DB Service

Run all commands in this guide from `referenceArchitectures/helm/single-database`. Choose Minikube or an existing Kubernetes cluster.

| Target | Storage requirement | Typical use |
|---|---|---|
| Minikube | `standard`, `ReadWriteOnce` (`RWO`) | Local evaluation on one machine |
| Existing Kubernetes cluster | An RWX StorageClass, such as `sharedfiles` | Shared or production-like infrastructure |

### Step 1: Prepare the Kubernetes cluster

Select the option for your environment:

<details>
<summary>Minikube</summary>

This Minikube configuration was tested on x86_64 Ubuntu with Minikube `v1.39.0`, 6 CPUs, 16 GB of memory, and 40 GB of disk. This is a tested configuration, not a minimum specification. It uses Minikube's default `standard` StorageClass.

**Install Minikube**

If Minikube is not installed, the following commands install `v1.39.0` on x86_64 Linux. For other platforms, follow the official [Minikube installation instructions](https://minikube.sigs.k8s.io/docs/start/); these platforms have not been validated with this example.

```bash
MINIKUBE_VERSION=v1.39.0

curl -LO "https://github.com/kubernetes/minikube/releases/download/${MINIKUBE_VERSION}/minikube-linux-amd64"

sudo install minikube-linux-amd64 /usr/local/bin/minikube
rm minikube-linux-amd64

minikube version
```

**Start Minikube**

```bash
# Configure the Minikube profile and resources.
export MINIKUBE_PROFILE="${MINIKUBE_PROFILE:-db-service-refarch}"
export MINIKUBE_CPUS="${MINIKUBE_CPUS:-6}"
export MINIKUBE_MEMORY="${MINIKUBE_MEMORY:-16g}"
export MINIKUBE_DISK_SIZE="${MINIKUBE_DISK_SIZE:-40g}"

# Optional: uncomment to delete an existing profile and all of its data.
# minikube delete -p "$MINIKUBE_PROFILE"

# Ensure the Linux host has sufficient inotify capacity.
if [ "$(uname -s)" = "Linux" ]; then
  MAX_USER_INSTANCES=$(sysctl -n fs.inotify.max_user_instances)
  MAX_USER_WATCHES=$(sysctl -n fs.inotify.max_user_watches)

  if [ "$MAX_USER_INSTANCES" -lt 8192 ] || [ "$MAX_USER_WATCHES" -lt 524288 ]; then
    printf '%s\n' \
      'fs.inotify.max_user_instances=8192' \
      'fs.inotify.max_user_watches=524288' \
      | sudo tee /etc/sysctl.d/99-db-service-minikube.conf

    sudo sysctl -p /etc/sysctl.d/99-db-service-minikube.conf
  fi
fi

# Create a new profile, or resume an existing profile with its data intact.
# This does not deploy DB Service.
./setup-minikube.sh

# Verify the cluster, node, and storage class.
minikube status -p "$MINIKUBE_PROFILE"
kubectl config current-context
kubectl get nodes
kubectl get storageclass
```

</details>

<details>
<summary>Existing Kubernetes cluster</summary>

An existing cluster requires an RWX StorageClass. The supplied values use `sharedfiles`, which must already exist in the cluster. To use another StorageClass, update `db.db.idb.storageClassName` and `db.db.hdbt1.storageClassName` in `config/db-service-single-database-values.yaml`.

```bash
# Review the available contexts and select the target cluster.
kubectl config get-contexts
kubectl config use-context "<context-name>"

# Confirm the selected cluster is accessible and inspect its storage classes.
kubectl config current-context
kubectl get nodes
kubectl get storageclass
```

</details>

### Step 2: Configure the deployment

> **Terminal state:** Exported variables apply only to the current terminal. If you continue in a new terminal, restore the deployment variables below before running commands that use them.

Replace the registry placeholders and uncomment one license export before running the block below. For a Community Edition license, also update `kxLicenseName` as described in the comments.

Use the supplied namespace and release names for this walkthrough. The values file is configured for `db-service-single`, and some connection and cleanup commands use these names explicitly.

```bash
# Set the registry credentials and address.
export KX_USER="<registry-username>"
export KX_PASS="<registry-password>"
export KX_REGISTRY=portal.dl.kx.com

# Set the deployment names and values files.
export NAMESPACE=db-service

# The supplied values file is configured for this release name.
export RELEASE_NAME=db-service-single

export VALUESFILE=./config/db-service-single-database-values.yaml
export MINIKUBE_VALUESFILE=./config/db-service-single-database-minikube-values.yaml

# Supply the license using one of these variables.
# For a K4 license, the chart defaults to kxLicenseName: "k4.lic".
# export LIC_FILE="/path/to/k4.lic"
# export KDB_K4LICENSE_B64="<base64-encoded-K4-license>"
#
# For a Community Edition license, add kxLicenseName: "kc.lic" under
# .common_values in config/db-service-single-database-values.yaml, then set one of:
# export LIC_FILE="/path/to/kc.lic"
# export KDB_LICENSE_B64="<base64-encoded-CE-license>"

# Create the namespace, registry secret, and license secret.
./setup-secrets.sh
```

### Step 3: Install the Helm chart

<details>
<summary>Minikube</summary>

```bash
# Build the local chart dependencies.
helm dependency build --skip-refresh

# Deploy DB Service using the Minikube storage overrides.
helm upgrade --install "$RELEASE_NAME" . -f "$VALUESFILE" -f "$MINIKUBE_VALUESFILE" -n "$NAMESPACE" --wait --timeout=5m

# Confirm that the workloads are running and the storage claims are bound.
kubectl get pods -n "$NAMESPACE"
kubectl get pvc -n "$NAMESPACE"
```

</details>

<details>
<summary>Existing Kubernetes cluster</summary>

```bash
# Build the local chart dependencies.
helm dependency build --skip-refresh

# Deploy DB Service using the existing-cluster storage configuration.
helm upgrade --install "$RELEASE_NAME" . -f "$VALUESFILE" -n "$NAMESPACE" --wait --timeout=5m

# Confirm that the workloads are running and the storage claims are bound.
kubectl get pods -n "$NAMESPACE"
kubectl get pvc -n "$NAMESPACE"
```

</details>

### Step 4: Connect to the gateway

Port-forward the gateway at `http://localhost:18080` on your local shell.
```bash
pkill -f 'kubectl port-forward.*18080:8080' 2>/dev/null; kubectl port-forward svc/db-service-single-gw-sg 18080:8080 -n db-service &

export GW_URL="http://localhost:18080"
```

Once DB Service is running, see the [blueprints](../../../blueprints/) for example workloads you can deploy alongside it.

## Add custom code

To load custom q code into DB Service, create a package and enable it for the components that need it.

1. **Create the package.** In the [`packages/`](../../../packages/) directory, create a folder named `custom` for your package. Inside `custom`, create a `1.0.0` folder for this version and place your q files there. In the same `custom/1.0.0/` folder, create `manifest.yaml`. Under `entrypoints`, list each component that needs your code and the q file it should load e.g.

   ```yaml
   name: custom
   version: 1.0.0
   entrypoints:
     aggregator: agg.q
     resource-coordinator: rc.q
     data-access: da.q
     storage-manager: sm.q
   ```

2. **Copy the package to the cluster.** All components share the packages volume, so copy the package once through the Storage Manager pod.

   ```bash
   kubectl cp ../../../packages/custom "$NAMESPACE/db-service-single-db-sm-0:/packages" -c sm
   ```

3. **Enable the package.** In [`values.yaml`](values.yaml), find the `envs` list for each component listed under `entrypoints` in your manifest. If `KXI_PACKAGES` is missing, add an entry with `name: KXI_PACKAGES` and `value: "custom"`. If it already lists other packages, append `,custom` to the value, for example `value: "fsi-lib,custom"`.

   | Component | `envs` list |
   | --- | --- |
   | Aggregator | `gw.dbsAgg.envs` |
   | Resource Coordinator | `gw.dbsRc.envs` |
   | Data Access | `db.dbsDa.envs` |
   | Storage Manager | `db.dbsSm.envs` |

4. **Apply the changes.** Repeat [Step 3: Install the Helm chart](#step-3-install-the-helm-chart).

### Load the fsi-lib package

DB Service includes the [KX FSI Library](https://code.kx.com/accelerators/fsi-lib-overview.html) in `../../../packages/fsi-lib`. Follow steps 2–4 using `fsi-lib` as the package name. Enable it for all four components.

<a id="clean-up"></a>

## Manage the deployment

Choose the option for your deployment target and whether you need to retain its data. These commands use the default namespace, release name, and Minikube profile from this guide.

> **Warning:** Removing the Minikube deployment deletes the selected profile and its local storage. For an existing cluster, the delete-data option deletes the listed PVCs; the StorageClass reclaim policy determines when the underlying storage is deleted.

Remove any installed blueprints using their own runbooks before removing DB Service.

<details>
<summary>Remove the Minikube deployment and data</summary>

```bash
# Stop the gateway port-forward.
pkill -f 'kubectl port-forward.*18080:8080' 2>/dev/null || true

# Delete the Minikube profile, including its workloads and local storage.
minikube delete -p db-service-refarch
```

Repeat [Deploy DB Service](#deploy-db-service) to recreate the deployment.

</details>

<details>
<summary>Remove the existing-cluster deployment and retain data</summary>

```bash
# Stop the gateway port-forward.
pkill -f 'kubectl port-forward.*18080:8080' 2>/dev/null || true

# Uninstall DB Service. Its retained PVCs remain available for a later deployment.
helm uninstall db-service-single -n db-service

# Confirm that the retained PVCs are still present.
kubectl get pvc -n db-service
```

</details>

<details>
<summary>Remove the existing-cluster deployment and data</summary>

```bash
# Stop the gateway port-forward.
pkill -f 'kubectl port-forward.*18080:8080' 2>/dev/null || true

# Uninstall DB Service.
helm uninstall db-service-single -n db-service

# Delete the DB Service data, RT logs, and packages.
kubectl delete pvc --ignore-not-found \
  db-service-single-packages \
  db-service-single-hdbt1 \
  db-service-single-idb \
  db-service-single-rt-db-service-single-db-da-0 \
  db-service-single-rt-db-service-single-db-sm-0 \
  rt-db-service-single-rt-db-service-single-0 \
  rt-db-service-single-rt-db-service-single-1 \
  rt-db-service-single-rt-db-service-single-2 \
  -n db-service

# Confirm that the PVCs have been removed. The namespace and secrets are retained.
kubectl get pvc -n db-service
```

The StorageClass reclaim policy determines when the underlying storage is deleted.

</details>

## Reference

### Clients and API reference

For table creation, data imports, queries, and other ways to access the gateway, see:

| Interface or client | Reference and examples |
|---|---|
| REST API | [DB Service API reference](https://code.kx.com/kdb-x/services/db-service/api/dbservice.html) |
| Python client | [KDB-X DB Service Python client](https://github.com/KxSystems/kdbx-db-service-python-client) |
| q client | [KDB-X DB Service q client](https://github.com/KxSystems/kdbx-db-service-q-client) |

### Configuration and charts

<details>
<summary>Configuration and supporting files</summary>

| File | Purpose |
|---|---|
| `config/db-service-single-database-values.yaml` | Main DB Service, RT, gateway, stream, and existing-cluster storage configuration |
| `config/db-service-single-database-minikube-values.yaml` | Minikube `standard` storage and `RWO` overrides |
| `setup-minikube.sh` | Creates and selects the local Minikube cluster; it does not deploy DB Service |
| `setup-secrets.sh` | Creates the namespace, registry secret, and license secret |
| `values.yaml` | Umbrella-chart defaults passed to the local subcharts |
| `../../kxCharts/db/assembly.yaml` | Deployment wiring for RT, mounts, DAPs, and Storage Manager tiers |
| `../../../packages/` | Packages that the DB Service processes can load, including `fsi-lib` and your custom code |

</details>

<details>
<summary>Chart dependencies</summary>

| Repository | Chart | Version |
|---|---|---|
| `file://../../kxCharts/gw` | `gw` | `0.1.0` |
| `file://../../kxCharts/db` | `db` | `0.1.0` |
| `file://../../kxCharts/rt` | `rt` | `1.20.0` |

</details>

<details>
<summary>Subchart configuration</summary>

See the local chart READMEs for the complete configuration reference:

- [Gateway chart](../../kxCharts/gw/README.md)
- [Database chart](../../kxCharts/db/README.md)
- [RT chart](../../kxCharts/rt/README.md)

</details>
