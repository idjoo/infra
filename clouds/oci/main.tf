terraform {
  # State in OCI Object Storage (tfstate.tf); credentials from clouds/.envrc.
  backend "s3" {
    bucket                      = "idjo-tfstate"
    key                         = "infra/oci.tfstate"
    region                      = "ap-singapore-1"
    endpoints                   = { s3 = "https://aximzhlt56zn.compat.objectstorage.ap-singapore-1.oraclecloud.com" }
    use_path_style              = true
    use_lockfile                = true
    skip_region_validation      = true
    skip_credentials_validation = true
    skip_requesting_account_id  = true
    skip_metadata_api_check     = true
    skip_s3_checksum            = true
  }

  required_providers {
    oci = {
      source  = "oracle/oci"
      version = "10.1.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "3.9.1"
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
