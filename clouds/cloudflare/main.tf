# Cloudflare DNS for idjo.cc. Records here are the source of truth: don't edit them in the
# dashboard, change this file and `tofu apply`.
#
# Auth: CLOUDFLARE_API_TOKEN, an account-owned token `opentofu-dns` (DNS Write + Zone Read on
# idjo.cc only). It lives in dotfiles secrets/config.yaml → apiKeys/cloudflareDns, and this
# directory's .envrc exports it (run `direnv allow` once).

terraform {
  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "5.30.0"
    }
  }
}

provider "cloudflare" {}

locals {
  zone_id = "876204a456e1cbcd7d1bc68e97432d47" # idjo.cc

  # OCI Network Load Balancer nlb-public (clouds/oci/loadbalancer.tf) → Traefik on ox.
  nlb_public = "161.118.214.250"

  # Tailnet VIP of svc:int-ingress, the internal Traefik (clusters/ox/traefik-internal). Fixed
  # while that Service exists; if it is ever recreated, read the new one from
  # `kubectl -n traefik-internal get svc traefik-internal`.
  int_ingress = "100.123.172.22"
}
