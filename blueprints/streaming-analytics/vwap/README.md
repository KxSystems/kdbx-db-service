# VWAP Blueprint

One q analytic calculates running volume-weighted average price (VWAP) from trades and stores the results in DB Service. You can replace the calculation with your own q code.

## Choose a deployment method

DB Service must already be running. The runbook adds the VWAP analytic to it. It does not deploy another database, RT stream or gateway.

| Runbook | Environment |
|---|---|
| [Helm](deploy/helm/README.md) | DB Service from the [single-database Helm guide](../../../referenceArchitectures/helm/single-database/README.md), on Minikube or another Kubernetes cluster. |

The runbook covers every step, from configuration to removing the analytic, and shows how to deploy your own q file.

## Architecture

![VWAP data flow](img/vwap.png)

1. Sample trades are published through Reliable Transport (RT) to the `analytictrade` table.
2. The VWAP real-time engine (RTE) reads the trades from RT, calculates running VWAP by UTC trading date and symbol, and publishes the results back through RT.
3. DB Service stores the results in the `vwapstate` table, which you query through the gateway.
