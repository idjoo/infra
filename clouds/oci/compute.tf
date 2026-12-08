resource "oci_core_instance" "dragon" {
  compartment_id      = local.compartment_id
  availability_domain = "mgql:AP-SINGAPORE-1-AD-1"
  fault_domain        = "FAULT-DOMAIN-2"
  display_name        = "dragon"
  shape               = "VM.Standard.A1.Flex"

  shape_config {
    ocpus         = 4
    memory_in_gbs = 24
  }

  source_details {
    source_type             = "image"
    source_id               = "ocid1.image.oc1.ap-singapore-1.aaaaaaaagqbo3txvqssrzxf3uvgdrjzuyqqiq2xifiziy7rxua6w7wmz2jpq"
    boot_volume_size_in_gbs = "200"
    boot_volume_vpus_per_gb = "10"
  }

  # Primary VNIC: private subnet, no public IP.
  create_vnic_details {
    subnet_id        = oci_core_subnet.private.id
    display_name     = "vnic-primary"
    hostname_label   = "dragon"
    private_ip       = "10.0.0.86"
    assign_public_ip = "false"
  }

  metadata = {
    ssh_authorized_keys = join("\n", [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDU/Xo4ax3/WcsICw4thl4oDurw6j2ThuOlcWAxQBQoy adrianus.vian.habirowo@devoteam.com",
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOWyabW5NL2Ul6e1/FIn/nbx+Dl1GlpBOtNDRhba6YLd vian@idjo.cc",
    ])
  }

  agent_config {
    plugins_config {
      name          = "Bastion"
      desired_state = "ENABLED"
    }
  }

  lifecycle {
    prevent_destroy = true
  }
}

# Secondary VNIC: public subnet with a public IP (Tailscale direct connections).
resource "oci_core_vnic_attachment" "dragon_public" {
  instance_id  = oci_core_instance.dragon.id
  display_name = "vnicattachment20261204230702"

  create_vnic_details {
    subnet_id        = oci_core_subnet.public.id
    display_name     = "vnic-public"
    private_ip       = "10.0.1.15"
    assign_public_ip = "true"
  }
}
