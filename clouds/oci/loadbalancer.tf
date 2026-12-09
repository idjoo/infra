# Public front door for the ox cluster: one Network Load Balancer (Always Free) that
# forwards 80/443/22 to Traefik on dragon at 80/443/2222 (sshd keeps 22), the ports k3s's ServiceLB binds
# for Traefik's LoadBalancer Service (clusters/ox/traefik). Traefik
# routes by hostname, so every public app shares this one public IP. Port 22 is Gitea SSH
# (git.idjo.cc), through Traefik's `ssh` entrypoint (clusters/ox/gitea/ingressroutetcp.yaml).
#
# Client source IPs are preserved, so dragon's subnet allows these ports from anywhere (see
# sl-public in network.tf). ServiceLB rewrites the source on its way to Traefik, so the
# listeners also send the client IP in a PROXY protocol v2 header, which Traefik reads.
#
# dragon needs return routing for the NLB's health checks, which come from subnet-public, a
# subnet that is directly connected on dragon's other VNIC (idjoo/dotfiles
# modules/nixos/k3s/public-ingress.nix).

locals {
  # Ports on dragon. Keep in sync with clusters/ox/traefik/helmrelease.yaml (exposedPort).
  nlb_ports = {
    http  = { listener = 80, backend = 80, target = "Traefik" }
    https = { listener = 443, backend = 443, target = "Traefik" }
    ssh   = { listener = 22, backend = 2222, target = "Traefik" }
  }
}

resource "oci_network_load_balancer_network_load_balancer" "public" {
  compartment_id                 = local.compartment_id
  display_name                   = "nlb-public"
  subnet_id                      = oci_core_subnet.public.id
  is_private                     = false
  is_preserve_source_destination = false
  network_security_group_ids     = [oci_core_network_security_group.nlb_public.id]
}

resource "oci_network_load_balancer_backend_set" "ox" {
  for_each = local.nlb_ports

  network_load_balancer_id = oci_network_load_balancer_network_load_balancer.public.id
  name                     = "ox-${each.key}"
  policy                   = "FIVE_TUPLE"
  is_preserve_source       = true

  health_checker {
    protocol = "TCP"
    port     = each.value.backend
  }
}

resource "oci_network_load_balancer_backend" "dragon" {
  for_each = local.nlb_ports

  network_load_balancer_id = oci_network_load_balancer_network_load_balancer.public.id
  backend_set_name         = oci_network_load_balancer_backend_set.ox[each.key].name
  name                     = "dragon-${each.key}"
  ip_address               = oci_core_instance.dragon.create_vnic_details[0].private_ip
  port                     = each.value.backend
}

resource "oci_network_load_balancer_listener" "ox" {
  for_each = local.nlb_ports

  network_load_balancer_id = oci_network_load_balancer_network_load_balancer.public.id
  name                     = each.key
  default_backend_set_name = oci_network_load_balancer_backend_set.ox[each.key].name
  port                     = each.value.listener
  protocol                 = "TCP"
  is_ppv2enabled           = true
}

# Only the NLB gets this group, so opening 80/443 here doesn't open them on dragon's
# public VNIC, which shares subnet-public.
resource "oci_core_network_security_group" "nlb_public" {
  compartment_id = local.compartment_id
  vcn_id         = oci_core_vcn.homelab.id
  display_name   = "nsg-nlb-public"
}

resource "oci_core_network_security_group_security_rule" "nlb_public_in" {
  for_each = local.nlb_ports

  network_security_group_id = oci_core_network_security_group.nlb_public.id
  description               = "Public ${each.key}"
  direction                 = "INGRESS"
  protocol                  = "6" # TCP
  source_type               = "CIDR_BLOCK"
  source                    = "0.0.0.0/0"
  tcp_options {
    destination_port_range {
      min = each.value.listener
      max = each.value.listener
    }
  }
}

resource "oci_core_network_security_group_security_rule" "nlb_public_to_dragon" {
  for_each = local.nlb_ports

  network_security_group_id = oci_core_network_security_group.nlb_public.id
  description               = "To ${each.value.target} ${each.key} on dragon"
  direction                 = "EGRESS"
  protocol                  = "6"
  destination_type          = "CIDR_BLOCK"
  destination               = oci_core_subnet.private.cidr_block
  tcp_options {
    destination_port_range {
      min = each.value.backend
      max = each.value.backend
    }
  }
}

output "nlb_public_ip" {
  description = "Point public DNS records here."
  value = one([
    for ip in oci_network_load_balancer_network_load_balancer.public.ip_addresses : ip.ip_address
    if ip.is_public
  ])
}
