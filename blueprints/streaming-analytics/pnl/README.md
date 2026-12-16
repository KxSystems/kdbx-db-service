# P&L Blueprint

Three workloads generate market prices and trades, calculate running profit and loss (P&L), and store the results in DB Service. An optional KX Dashboard displays them.

You choose:

- **Language:** Python or q. Both use the same data flow, calculation and tables.
- **Platform:** Docker Compose or Kubernetes.

## Choose a deployment method

DB Service must already be running. The runbooks add the P&L workloads to it. They do not deploy another database, RT stream or gateway.

| Runbook | Environment |
|---|---|
| [Docker Compose](deploy/docker/README.md) | DB Service from the [single-node Docker guide](../../../referenceArchitectures/docker/single-node/README.md). |
| [Helm](deploy/helm/README.md) | DB Service from the [single-database Helm guide](../../../referenceArchitectures/helm/single-database/README.md), on Minikube or another Kubernetes cluster. |

Each runbook covers every step, from configuration to removing the workloads, and includes the optional Dashboard.

## Architecture

![Streaming P&L data flow](img/streaming-pnl.png)

| Workload | What it does | Output table |
|---|---|---|
| Market-data simulator | Generates prices and publishes them through Reliable Transport (RT). | `mdquote` |
| Order management system (OMS) simulator | Reads current prices from DB Service and publishes simulated trades through RT. | `omstrade` |
| P&L real-time engine (RTE) | Reads prices and trades from RT, calculates P&L by weighted-average cost, and publishes the results back through RT. | `pnlstate` |

