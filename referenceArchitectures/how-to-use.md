# How to use DB Service reference architectures

KX publishes reference architectures for the DB Service in the kdbx-db-service GitHub repository, for both single-node (Docker Compose) and clustered (Kubernetes and Helm) deployments.

These are supported as reference implementations. They are a starting point: you build your own application, and the DB Service is one component within it. This page sets out which parts you are expected to own and change, and which parts you should leave as supplied.

## Support position

- The parts you own (configuration, shards, deployment and cleanup scripts) are yours to change. Changing them keeps you within the supported reference.
- The parts KX owns (base charts, templates and core service definitions) power the DB Service. Editing them takes your deployment outside the supported reference.
- If you need a change to a KX-owned part, raise it as a feature request rather than editing it locally. During Preview, send requests to preview@kx.com.

## Single-node deployments (Docker Compose)

This applies to the [single-node](docker/single-node/) and [single-node hot/hot](docker/single-node-hot-hot/) reference architectures. The same principle applies to both: configure, extend alongside, and don't edit the core.

### You can change these

- Environment settings in `.env`: license, image registry and tags, memory limits, and the path to custom q code (`KXI_CUSTOM_FILE`)
- Tables and data: define tables through the DB Service API, and load your own data and custom q code
- Your own workloads: add services in separate Compose files layered on the core deployment, as the [blueprints](../blueprints/) do
- Deployment, reset and cleanup scripts: write and maintain your own

### Leave these as supplied

- Core service definitions in the root [`docker-compose.yaml`](../docker-compose.yaml) (storage manager, data access, gateway and RT services). If you need a change here, raise a feature request.

## Clustered deployments: single database (Kubernetes and Helm)

This applies to the [single-database](helm/single-database/) reference architecture, which deploys one DB Service database on Minikube or an existing Kubernetes cluster using the same base charts.

### You can change these

| Area | Where | What you can do |
|---|---|---|
| DB Service settings | `config/` values files and `values.yaml` | Set license name, image pull secrets, storage classes and sizes, replica counts and stream settings. Change only settings the `values.yaml` comments describe as configurable; leave anything else as default. |
| Tables and data | DB Service API | Define tables and load your own data through the API. |
| Setup and deployment scripts | `setup-minikube.sh`, `setup-secrets.sh` and your own repository | Treat the supplied scripts as examples. Write and maintain your own deployment and cleanup scripts. |
| Example workloads | The [blueprints](../blueprints/) | These are samples. Replace them with your own workloads, deployed as separate charts. |

### Leave these as supplied

| Area | Where | Why |
|---|---|---|
| Base charts | `kxCharts/` (`db`, `gw`, `rt`) | These power the DB Service and are supplied for reference only. |
| Templates and chart definition | `templates/` folder and `Chart.yaml` in the single-database chart | These wire the base charts together and run the Helm tests. Add your own workloads as separate charts rather than editing them. |

## Clustered deployments: sharded databases (Kubernetes and Helm)

This applies to the [sharded-databases](helm/sharded-databases/) reference architecture and the base charts they use.

### You can change these

| Area | Where | What you can do |
|---|---|---|
| Shard configuration | `config/` | Create, remove and rename shards. Each shard values file is a separate DB Service deployment. Define your tables in assembly files. Keep `gw.dbsSg.smAddrs` in gateway values in step with your shard release names. |
| Tables and data | DB Service API | Define tables and load your own data through the API. |
| DB Service settings | `db-service-api/values.yaml`, `db-service-db-shard/values.yaml`, and your overrides in `config/` | Set the limited configuration the DB Service exposes, such as license name, image pull secrets, storage classes and sizes, replica counts, stream names and query labels. Change only settings the `values.yaml` comments describe as configurable; leave anything else at its default. |
| Deployment scripts | Your own repository | Write and maintain your own. The commands in the README are examples, not supported install scripts. |
| Cleanup scripts | Your own repository | Write and maintain your own. |

### Leave these as supplied

| Area | Where | Why |
|---|---|---|
| Base charts | `kxCharts/` (`db`, `gw`, `rt`) | These power the DB Service and are supplied for reference only. The one expected exception is copying your assembly files into `kxCharts/db/`, as the deployment steps describe. |
| Templates and chart definitions | `templates/` folders and `Chart.yaml` files in any directory under `sharded-databases` | These define how the DB Service is assembled. Configure behavior through values files instead. |

## Related

- [DB Service introduction](https://code.kx.com/kdb-x/services/db-service/introduction.html)
- [DB Service reference architectures](README.md)
