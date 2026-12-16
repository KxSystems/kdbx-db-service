# DB Service Reference Architectures

These examples show how to deploy DB Service in several common configurations. Choose the one that suits your needs, then follow its README from start to finish.

## Deployment architectures

| Architecture | Technology | Use it to |
|---|---|---|
| [Single node](docker/single-node/) | Docker Compose | Run one DB Service database on a single machine. |
| [Single-node hot/hot](docker/single-node-hot-hot/) | Docker Compose | Run two DB Service instances behind a load balancer. |
| [Single database](helm/single-database/) | Kubernetes and Helm | Run one DB Service database on Minikube or an existing Kubernetes cluster. |
| [Sharded databases](helm/sharded-databases/) | Kubernetes and Helm | Run multiple database shards behind a shared gateway. |

The Kubernetes architectures use the reusable Helm charts under [`kxCharts`](kxCharts/).

Once DB Service is running, see the [blueprints](../blueprints/) for example workloads you can deploy alongside it.

Before you change a reference architecture, read [How to use DB Service reference architectures](how-to-use.md). It sets out which parts you own and which parts to leave as supplied.
