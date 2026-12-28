# Glossary

**dragon**: The OCI host machine. It runs the ox cluster and standalone Docker containers.

**ox**: The single-node Kubernetes cluster on dragon. Flux keeps it in line with `clusters/ox` in this repo.

**Stack**: A Docker Compose project on dragon.

**App**: One workload on ox, such as Sonarr or Jellyfin. It gets its own folder under its namespace's folder in `clusters/ox`.

**arr**: The media apps: the *arrs, Jellyfin, Decypharr, Tracearr and the apps that support them. It runs in the arr namespace on ox.

**Media root**: `/var/lib/stacks/media` on dragon. It holds the app config, downloads, library and the Real-Debrid mount, and every arr app sees it at the same path.

## Monitoring

**Dragon heartbeat**

A periodic signal from **dragon** that confirms that the host can send a report to the monitoring service. A heartbeat does not confirm that **ox** or any **App** is available.

## Provider quotas

**Quota window**

The period for which a provider sets a usage limit. An account can have a five-hour limit and a weekly limit at the same time.

**Quota pool**

An allowance that one or more models share. Use of one model reduces the allowance for all models in the same pool.

**Quota pace**

A comparison of the percentage of quota used with the percentage of the **Quota window** that has elapsed. For example, an account that uses 70% of its quota halfway through the window is ahead of pace.

**Expected remaining quota**

The percentage of quota that would remain if the account used its full allowance at a constant rate through the **Quota window**.

**Provider average**

The mean percentage of quota that remains across accounts with the same provider, **Quota pool**, and type of **Quota window**. Each account has equal weight, even if the plans have different limits.

**Next recovery**

The expected increase in the **Provider average** at the next reset, in percentage points. The estimate assumes no further use before the reset.
