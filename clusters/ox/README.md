# ox

Workloads for the `ox` k3s cluster, which runs on `dragon`.

Flux applies this directory through its `kustomization.yaml`. The Flux Operator installs
Flux and points it here. Both are set up in NixOS, in `idjoo/dotfiles` →
`modules/nixos/k3s/flux.nix`, not in this repo.

## Layout

One folder per namespace, plain manifests organised with Kustomize:

| Folder       | What                                                                        |
|--------------|-----------------------------------------------------------------------------|
| `tailscale/` | The `ingress` ProxyGroup that serves every Tailscale Ingress (cluster-scoped) |
| `arr/`       | The media stack, namespace `arr`, one sub-folder per app                    |
| `homepage/`  | The tailnet start page, namespace `homepage`                                |
| `traefik/`   | Public ingress controller behind the OCI load balancer `nlb-public`         |
| `cert-manager/` | Let's Encrypt certificates for public Ingresses (`issuers/` holds the ClusterIssuers) |

A namespace folder's `kustomization.yaml` sets `namespace:` for everything under it, so
app manifests leave it out. A new folder must be added to the root `kustomization.yaml`.

## Conventions

- **Reaching an app from another pod:** `http://<service>.<namespace>.svc.cluster.local:<port>`.
- **Reaching an app from the tailnet:** a Tailscale `Ingress`, which becomes
  `https://<host>.wyvern-vector.ts.net`. It uses the annotations
  `tailscale.com/proxy-group: ingress` and `tailscale.com/tags: tag:server`.
- **Reaching an app from the internet:** an `Ingress` with `ingressClassName: traefik`,
  the annotation `cert-manager.io/cluster-issuer: letsencrypt` and a `tls:` block. The
  OCI Network Load Balancer `nlb-public` (161.118.214.250, `clouds/oci/loadbalancer.tf`)
  forwards 80/443 to Traefik's NodePorts 30080/30443; point a DNS-only (unproxied)
  Cloudflare record at it. Use Tailscale Funnel instead for quick, temporary sharing.
- **Secrets:** SOPS-encrypted `*.sops.yaml` files (see `/.sops.yaml`), which Flux decrypts
  with the cluster's age key. To edit one: `sops clusters/ox/<ns>/<name>.sops.yaml`.
- **Images:** pinned as `tag@sha256:digest`.
