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
| `lile-beaute/` | WAHA with its Cloudflare Tunnel sidecar and the existing dragon session |
| `cnpg-system/` | CloudNativePG operator (never pruned)                                      |
| `databases/` | The shared PostgreSQL (`postgres/`, CNPG + TimescaleDB) and Valkey (`valkey/`) |
| `traefik/`   | Public ingress controller behind the OCI load balancer `nlb-public`         |
| `traefik-internal/` | Tailnet-only ingress controller for *.int.idjo.cc |
| `cert-manager/` | Let's Encrypt certificates (HTTP-01 public, DNS-01 for *.int.idjo.cc) (`issuers/` holds the ClusterIssuers) |
| `gitea/`     | Gitea at git.idjo.cc (official Helm chart), the primary home of this repo   |
| `nora/` | NORA at pkg.idjo.cc, private registry backed by the idjo-pkg OCI bucket |
| `woodpecker/` | Woodpecker CI at ci.idjo.cc; each step runs as a pod in `woodpecker-jobs` (CI/CD model in its README) |
| `vaultwarden/` | Vaultwarden at vault.idjo.cc                                              |
| `artex/`     | ARTEX at artex.int.idjo.cc, the autonomous pentest platform |
| `cliproxyapi/` | CLIProxyAPI + its hub dashboard at hub.int.idjo.cc                |
| `headlamp/`  | Headlamp cluster UI with the Flux plugin at headlamp.int.idjo.cc (tailnet = auth) |

A namespace folder's `kustomization.yaml` sets `namespace:` for everything under it, so
app manifests leave it out. A new folder must be added to the root `kustomization.yaml`.

## Conventions

- **Reaching an app from another pod:** `http://<service>.<namespace>.svc.cluster.local:<port>`.
- **Reaching an app from the tailnet:** an `Ingress` with `ingressClassName: traefik-internal`
  and host `<app>.int.idjo.cc`, with a `tls:` block naming that host and no `secretName`.
  The internal Traefik (`traefik-internal/`) is reached through the Tailscale Service
  `svc:int-ingress`, serves the one `*.int.idjo.cc` wildcard certificate, and Cloudflare's
  `*.int.idjo.cc` record points at its tailnet VIP (`clouds/cloudflare/dns.tf`), so a new
  app needs no DNS or certificate work. Only the legacy Jellyfin name (until its
  TV and tablet clients are re-pointed) still uses a Tailscale `Ingress` (`ingressClassName: tailscale`,
  annotations `tailscale.com/proxy-group: ingress` and `tailscale.com/tags: tag:server`);
  standalone proxies and Funnel are rejected at admission (`tailscale/ingress-policy.yaml`).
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
