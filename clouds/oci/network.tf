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

# Private path to OCI services (Object Storage, etc.) so dragon reaches them inside Oracle's
# network instead of hairpinning through the NAT gateway.
data "oci_core_services" "osn" {
  filter {
    name   = "cidr_block"
    values = ["all-sin-services-in-oracle-services-network"]
  }
}

resource "oci_core_service_gateway" "main" {
  compartment_id = local.compartment_id
  vcn_id         = oci_core_vcn.homelab.id
  display_name   = "sgw-main"

  services {
    service_id = data.oci_core_services.osn.services[0].id
  }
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

  route_rules {
    destination       = data.oci_core_services.osn.services[0].cidr_block
    destination_type  = "SERVICE_CIDR_BLOCK"
    network_entity_id = oci_core_service_gateway.main.id
  }
}

# --- Security lists ---------------------------------------------------------

# Attached to subnet-public, which now holds only nlb-public (its own traffic rules are the
# NSG in loadbalancer.tf). The name is historical: dragon used to have a public-IP VNIC here
# for Tailscale direct connections.
resource "oci_core_security_list" "tailscale" {
  compartment_id = local.compartment_id
  vcn_id         = oci_core_vcn.homelab.id
  display_name   = "sl-tailscale"

  egress_security_rules {
    destination = "0.0.0.0/0"
    protocol    = "all"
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
