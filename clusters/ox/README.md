# ox

Workloads for the `ox` k3s cluster, which runs on `dragon`.

Flux applies this directory through its `kustomization.yaml`, and manages itself from
`flux-system/`: the Flux Operator, and the FluxInstance that installs Flux and points it
here. Only the two Secrets Flux needs before it can read this repo (the deploy key and the
SOPS age key) come from NixOS, in `idjoo/dotfiles` → `modules/nixos/k3s/flux.nix`.

## Layout

One folder per namespace, organised with Kustomize: plain manifests, or a HelmRelease where
the app has an official chart:

| Folder       | What                                                                        |
|--------------|-----------------------------------------------------------------------------|
| `flux-system/` | Flux itself: the Flux Operator and the FluxInstance (never pruned)          |
| `tailscale/` | The Tailscale operator, and the `ingress` ProxyGroup that serves every Tailscale Ingress |
| `arr/`       | The media stack, namespace `arr`, one sub-folder per app                    |
| `homepage/`  | The tailnet start page, namespace `homepage`                                |
| `cnpg-system/` | CloudNativePG operator (never pruned)                                      |
| `databases/` | The shared PostgreSQL (`postgres/`, CNPG + TimescaleDB) and Valkey (`valkey/`) |
| `traefik/`   | Public ingress controller behind the OCI load balancer `nlb-public`         |
| `cert-manager/` | Let's Encrypt certificates for public Ingresses (`issuers/` holds the ClusterIssuers) |
| `gitea/`     | Gitea at git.idjo.cc (official Helm chart), the primary home of this repo   |
| `gitea-actions/` | Gitea Actions runner; each CI job runs as a pod here (no Docker daemon, unprivileged) |
| `vaultwarden/` | Vaultwarden at vault.idjo.cc                                              |
| `artex/`     | ARTEX at artex.wyvern-vector.ts.net, its own Tailscale node out through Mullvad |
| `cliproxyapi/` | CLIProxyAPI + its hub dashboard at hub.wyvern-vector.ts.net                |
| `headlamp/`  | Headlamp cluster UI with the Flux plugin at headlamp.wyvern-vector.ts.net (tailnet = auth) |
| `descheduler/` | Evicts pods so they return to the node their preferred nodeAffinity names (e.g. dragon-tail) |

A namespace folder's `kustomization.yaml` sets `namespace:` for everything under it, so
app manifests leave it out. A new folder must be added to the root `kustomization.yaml`.

## Conventions

- **Reaching an app from another pod:** `http://<service>.<namespace>.svc.cluster.local:<port>`.
- **Reaching an app from the tailnet:** a Tailscale `Ingress`, which becomes
  `https://<host>.wyvern-vector.ts.net`. It uses the annotations
  `tailscale.com/proxy-group: ingress` and `tailscale.com/tags: tag:server`. Standalone
  proxies and Funnel are rejected at admission (`tailscale/ingress-policy.yaml`).
- **Reaching an app from the internet:** an `Ingress` with `ingressClassName: traefik`,
  the annotation `cert-manager.io/cluster-issuer: letsencrypt` and a `tls:` block. The
  OCI Network Load Balancer `nlb-public` (161.118.214.250, `clouds/oci/loadbalancer.tf`)
  forwards 80/443 to Traefik, which k3s's ServiceLB serves on dragon's ports 80/443; point
  a DNS-only (unproxied) Cloudflare record at it.
  Raw TCP (Gitea SSH on port 22) goes through a dedicated Traefik entrypoint and an
  `IngressRouteTCP`, as in `gitea/ingressroutetcp.yaml`.
- **Service types:** ClusterIP only. Traefik is the one LoadBalancer Service (served by
  ServiceLB, no NodePorts); NodePort is only for the Tailscale proxies' direct-connection
  ports. A new public port becomes a Traefik entrypoint, not an app NodePort.
- **Databases:** never run a per-app database. Use the shared PostgreSQL
  (`pg-rw.databases.svc.cluster.local:5432`): add `databases/postgres/<app>.yaml` (a `DatabaseRole`
  and a `Database`) plus a `<app>-credentials.sops.yaml`. For Redis, use the shared Valkey
  (`valkey.databases.svc.cluster.local:6379`) with the next free DB number listed in
  `databases/valkey/statefulset.yaml`.
  For apps that only speak MySQL, use the shared MySQL (`mysql.databases.svc.cluster.local:3306`,
  OCI HeatWave Always Free, TLS required): create a database and user with the admin login
  in `databases/mysql/mysql-admin.sops.yaml` and list the app in `databases/mysql/service.yaml`.
- **Secrets:** SOPS-encrypted `*.sops.yaml` files (see `/.sops.yaml`), which Flux decrypts
  with the cluster's age key. To edit one: `sops clusters/ox/<ns>/<name>.sops.yaml`.
- **Images:** pinned as `tag@sha256:digest`.
