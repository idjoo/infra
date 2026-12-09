terraform {
  required_providers {
    oci = {
      source  = "oracle/oci"
      version = "9.15.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "3.8.1"
    }
  }
}

provider "oci" {
  config_file_profile = "DEFAULT"
  region              = "ap-singapore-1"
}

locals {
  tenancy_id = "ocid1.tenancy.oc1..aaaaaaaa37n6ceykan2zojhazgt2crmix4ncqmiosmyin43gbac3sbdjzcnq"
}

resource "oci_identity_compartment" "homelab" {
  compartment_id = local.tenancy_id
  name           = "homelab"
  description    = "Homelab Always Free resources"

  lifecycle {
    prevent_destroy = true
  }
}
