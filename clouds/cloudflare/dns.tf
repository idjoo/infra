# Public: served from the internet through nlb-public and Traefik (ingressClassName: traefik).

resource "cloudflare_dns_record" "git" {
  zone_id = local.zone_id
  name    = "git.idjo.cc"
  type    = "A"
  content = local.nlb_public
  ttl     = 1
  proxied = false
  comment = "Gitea on ox via nlb-public (HTTPS + SSH)"
}

resource "cloudflare_dns_record" "vault" {
  zone_id = local.zone_id
  name    = "vault.idjo.cc"
  type    = "A"
  content = local.nlb_public
  ttl     = 1
  proxied = false
  comment = "Vaultwarden on ox via nlb-public"
}

resource "cloudflare_dns_record" "openpgpkey" {
  zone_id = local.zone_id
  name    = "openpgpkey.idjo.cc"
  type    = "A"
  content = local.nlb_public
  ttl     = 1
  proxied = false
  comment = "WKD (infra clusters/ox/wkd)"
}

# Not on ox.

resource "cloudflare_dns_record" "apex" {
  zone_id = local.zone_id
  name    = "idjo.cc"
  type    = "CNAME"
  content = "ghs.googlehosted.com"
  ttl     = 1
  proxied = true
}

resource "cloudflare_dns_record" "www" {
  zone_id = local.zone_id
  name    = "www.idjo.cc"
  type    = "CNAME"
  content = "idjo.cc"
  ttl     = 1
  proxied = true
}

resource "cloudflare_dns_record" "ember" {
  zone_id = local.zone_id
  name    = "ember.idjo.cc"
  type    = "CNAME"
  content = "c.storage.googleapis.com"
  ttl     = 1
  proxied = true
}

resource "cloudflare_dns_record" "widget_xlsmart" {
  zone_id = local.zone_id
  name    = "widget-xlsmart.idjo.cc"
  type    = "CNAME"
  content = "chatbot.paulsjob.ai"
  ttl     = 1
  proxied = false
}

# Mail (Google Workspace) and verification.

resource "cloudflare_dns_record" "mx" {
  zone_id  = local.zone_id
  name     = "idjo.cc"
  type     = "MX"
  content  = "smtp.google.com"
  priority = 1
  ttl      = 1
  proxied  = false
}

resource "cloudflare_dns_record" "spf" {
  zone_id = local.zone_id
  name    = "idjo.cc"
  type    = "TXT"
  content = "\"v=spf1 include:_spf.google.com ~all\""
  ttl     = 3600
  proxied = false
}

resource "cloudflare_dns_record" "google_site_verification" {
  zone_id = local.zone_id
  name    = "idjo.cc"
  type    = "TXT"
  content = "\"google-site-verification=PwvszBCKUltUpsITf6UCQTCWKd7HlhpcglCaN0h_CUk\""
  ttl     = 3600
  proxied = false
}

resource "cloudflare_dns_record" "ens" {
  zone_id = local.zone_id
  name    = "idjo.cc"
  type    = "TXT"
  content = "\"ENS1 dnsname.ens.eth 0x88d26375366330e21196e54fdAbE4E3B4Bbd75C1\""
  ttl     = 1
  proxied = false
}

# Internal: tailnet only. Resolves for anyone, but the address is a tailnet VIP, so only
# tailnet devices can connect. One wildcard instead of a record per app keeps app names private.

resource "cloudflare_dns_record" "int_wildcard" {
  zone_id = local.zone_id
  name    = "*.int.idjo.cc"
  type    = "A"
  content = local.int_ingress
  ttl     = 1
  proxied = false
  comment = "Internal Traefik on ox (tailnet VIP, svc:int-ingress)"
}

resource "cloudflare_dns_record" "pkg" {
  zone_id = local.zone_id
  name    = "pkg.idjo.cc"
  type    = "A"
  content = local.nlb_public
  ttl     = 1
  proxied = false
  comment = "NORA registry on ox via nlb-public (HTTPS)"
}

resource "cloudflare_dns_record" "ci" {
  zone_id = local.zone_id
  name    = "ci.idjo.cc"
  type    = "A"
  content = local.nlb_public
  ttl     = 1
  proxied = false
  comment = "Woodpecker CI on ox via nlb-public (HTTPS)"
}

resource "cloudflare_dns_record" "auth" {
  zone_id = local.zone_id
  name    = "auth.idjo.cc"
  type    = "A"
  content = local.nlb_public
  ttl     = 1
  proxied = false
  comment = "Authentik SSO on ox via nlb-public (HTTPS)"
}
