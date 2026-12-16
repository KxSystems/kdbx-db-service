# P&L Dashboard Helm Chart

This optional chart adds a KX Dashboard to an existing single-database DB Service deployment. It reads the `pnlstate` table produced by the P&L blueprint.

## Requirements

- The DB Service [single-database architecture](../../../../../../referenceArchitectures/helm/single-database/) is running.
- The P&L blueprint has created and populated `pnlstate`.
- The namespace contains the DB Service image-pull and license secrets.
- Your registry account can pull the KX Dashboard images configured in `values.yaml`.

## Configuration

| Value | Purpose |
|---|---|
| `dbService.release` | Identifies the DB Service release that the Dashboard reads from. |
| `license` | Selects the Kubernetes secret and license filename used by the q shim. |
| `persistence` | Configures storage for Dashboard connections and definitions. |
| `shim` | Configures the q shim that exposes `pnlstate` to the Dashboard. |
| `shim.source` | The shared q shim, supplied with `--set-file shim.source=/path/to/pnl_shim.q`. |
| `webImage` and `gatewayImage` | Select the Dashboard container images. |

Follow the Helm runbook's [optional Dashboard instructions](../README.md#optional-view-pl-in-kx-dashboard) to install and verify this chart, and [Manage the blueprint](../README.md#manage-the-blueprint) to remove it. The shared source is [dashboards/pnl_shim.q](../../../dashboards/pnl_shim.q); there are no symlinks outside the chart.
