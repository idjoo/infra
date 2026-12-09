locals {
  compartment_id = oci_identity_compartment.homelab.id
}

resource "oci_core_vcn" "homelab" {
  compartment_id = local.compartment_id
  display_name   = "vcn-homelab"
  cidr_blocks    = ["10.0.0.0/16"]
  dns_label      = "homelab"
}

resource "oci_core_internet_gateway" "main" {
  compartment_id = local.compartment_id
  vcn_id         = oci_core_vcn.homelab.id
  display_name   = "igw-main"
  enabled        = true
}

resource "oci_core_nat_gateway" "main" {
  compartment_id = local.compartment_id
  vcn_id         = oci_core_vcn.homelab.id
  display_name   = "natgw-main"
  public_ip_id   = "ocid1.publicip.oc1.ap-singapore-1.aaaaaaaautrtpseaefea3nnvl24eomgfim57qg3upir7kgdtdlecpkokeixq"
}

# --- Route tables -----------------------------------------------------------

resource "oci_core_route_table" "public" {
  compartment_id = local.compartment_id
  vcn_id         = oci_core_vcn.homelab.id
  display_name   = "rt-public"

  route_rules {
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_internet_gateway.main.id
  }
}

resource "oci_core_route_table" "private" {
  compartment_id = local.compartment_id
  vcn_id         = oci_core_vcn.homelab.id
  display_name   = "rt-private"

  route_rules {
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_nat_gateway.main.id
  }
}

# --- Security lists ---------------------------------------------------------

# Attached to subnet-public (dragon's public VNIC).
resource "oci_core_security_list" "tailscale" {
  compartment_id = local.compartment_id
  vcn_id         = oci_core_vcn.homelab.id
  display_name   = "sl-tailscale"

  egress_security_rules {
    destination = "0.0.0.0/0"
    protocol    = "all"
  }

  ingress_security_rules {
    description = "Tailscale direct"
    protocol    = "17" # UDP
    source      = "0.0.0.0/0"
    udp_options {
      min = 41641
      max = 41641
    }
  }

  # Static endpoints of the ox ingress ProxyGroup (one NodePort per replica; see
  # clusters/ox/tailscale/proxyclass.yaml), so tailnet clients reach it directly, not via DERP.
  ingress_security_rules {
    description = "Tailscale direct (ox ingress proxies)"
    protocol    = "17" # UDP
    source      = "0.0.0.0/0"
    udp_options {
      min = 30641
      max = 30642
    }
  }

  # ICMP type 3 code 4: path MTU discovery
  ingress_security_rules {
    protocol = "1"
    source   = "0.0.0.0/0"
    icmp_options {
      type = 3
      code = 4
    }
  }
}

# Attached to subnet-private (dragon's primary VNIC), despite the name.
resource "oci_core_security_list" "public" {
  compartment_id = local.compartment_id
  vcn_id         = oci_core_vcn.homelab.id
  display_name   = "sl-public"

  egress_security_rules {
    destination = "0.0.0.0/0"
    protocol    = "all"
  }

  ingress_security_rules {
    protocol = "6" # TCP
    source   = "0.0.0.0/0"
    tcp_options {
      min = 22
      max = 22
    }
  }

  ingress_security_rules {
    protocol = "1"
    source   = "0.0.0.0/0"
    icmp_options {
      type = 3
      code = 4
    }
  }

  ingress_security_rules {
    protocol = "1"
    source   = "10.0.0.0/8"
    icmp_options {
      type = 3
      code = -1
    }
  }

  # Traefik's ServiceLB ports (http, https, Gitea SSH), reached through nlb-public (loadbalancer.tf). The NLB preserves
  # client IPs, so the source is anyone; this subnet has no public IPs, so only the NLB
  # can actually deliver here.
  dynamic "ingress_security_rules" {
    for_each = local.nlb_ports
    content {
      description = "${ingress_security_rules.value.target} ${ingress_security_rules.key} via nlb-public"
      protocol    = "6"
      source      = "0.0.0.0/0"
      tcp_options {
        min = ingress_security_rules.value.backend
        max = ingress_security_rules.value.backend
      }
    }
  }
}

# Attached to subnet-private alongside sl-public: MySQL (mysql.tf) from inside the VCN.
resource "oci_core_security_list" "mysql" {
  compartment_id = local.compartment_id
  vcn_id         = oci_core_vcn.homelab.id
  display_name   = "sl-mysql"

  egress_security_rules {
    destination = "0.0.0.0/0"
    protocol    = "all"
  }

  ingress_security_rules {
    protocol = "6"
    source   = "10.0.0.0/16"
    tcp_options {
      min = 3306
      max = 3306
    }
  }

  ingress_security_rules {
    protocol = "6"
    source   = "10.0.0.0/16"
    tcp_options {
      min = 33060
      max = 33060
    }
  }
}

# --- Subnets ----------------------------------------------------------------

resource "oci_core_subnet" "public" {
  compartment_id             = local.compartment_id
  vcn_id                     = oci_core_vcn.homelab.id
  display_name               = "subnet-public"
  cidr_block                 = "10.0.1.0/24"
  dns_label                  = "tailscale"
  prohibit_public_ip_on_vnic = false
  route_table_id             = oci_core_route_table.public.id
  security_list_ids          = [oci_core_security_list.tailscale.id]
}

resource "oci_core_subnet" "private" {
  compartment_id             = local.compartment_id
  vcn_id                     = oci_core_vcn.homelab.id
  display_name               = "subnet-private"
  cidr_block                 = "10.0.0.0/24"
  dns_label                  = "subnetpub"
  prohibit_public_ip_on_vnic = true
  route_table_id             = oci_core_route_table.private.id
  security_list_ids          = [oci_core_security_list.public.id, oci_core_security_list.mysql.id]
}
