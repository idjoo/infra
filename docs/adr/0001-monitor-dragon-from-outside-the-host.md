# Monitor Dragon with OCI

During the December 24 outage, OCI reported that Dragon was accessible while the Kubernetes control plane failed. A reusable Rust collector on NixOS will send host metrics and a heartbeat to OCI Monitoring. OCI will evaluate alarms and send all notifications by email only through the existing subscription.

## Scope

- Alert when OCI stops receiving the heartbeat. A missing heartbeat alone does not prove that Dragon is down.
- Give the collector read-only access to host data.
- Use free allowances. Obtain approval before adding recurring costs.
- Exclude external application checks, resource limits and automatic recovery.

## Repository boundaries

The public [oci-metrics repository](https://git.idjo.cc/idjo/oci-metrics) owns the Rust collector and Nix flake. Keep the executable independent of NixOS so other Linux distributions can run it. The dotfiles repository owns Dragon's deployment. This repository owns OCI permissions, alarms and email subscriptions.
