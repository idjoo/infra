# OpenTofu state for every stack in this repo, in OCI Object Storage through its S3
# Compatibility API (see the `backend "s3"` blocks in clouds/*/main.tf). One object per stack:
# infra/oci.tfstate, infra/cloudflare.tfstate. Versioning keeps every previous state.
#
# Access is through a dedicated least-privilege IAM user (`tofu-state`) restricted to this
# bucket. Its Customer Secret Key is created outside OpenTofu and kept in dotfiles
# secrets/config.yaml → apiKeys/ociTofuState; each stack's .envrc exports it as
# AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY.
#
# This bucket lives in the state it stores. If it is ever lost, recover with
# `tofu init -reconfigure` against a local backend and the newest state backup.

resource "oci_objectstorage_bucket" "tfstate" {
  compartment_id        = local.compartment_id
  namespace             = data.oci_objectstorage_namespace.ns.namespace
  name                  = "idjo-tfstate"
  access_type           = "NoPublicAccess"
  storage_tier          = "Standard"
  auto_tiering          = "Disabled"
  object_events_enabled = false
  versioning            = "Enabled"

  lifecycle {
    prevent_destroy = true
  }
}

# Keep 90 days of old state versions; the current version is never touched.
resource "oci_objectstorage_object_lifecycle_policy" "tfstate" {
  namespace = data.oci_objectstorage_namespace.ns.namespace
  bucket    = oci_objectstorage_bucket.tfstate.name

  depends_on = [oci_identity_policy.tofu_state]

  rules {
    action      = "DELETE"
    is_enabled  = true
    name        = "delete-old-state-versions"
    target      = "previous-object-versions"
    time_amount = "90"
    time_unit   = "DAYS"
  }

  rules {
    action      = "ABORT"
    is_enabled  = true
    name        = "abort-incomplete-multipart-uploads"
    target      = "multipart-uploads"
    time_amount = "7"
    time_unit   = "DAYS"
  }
}

resource "oci_identity_user" "tofu_state" {
  compartment_id = local.tenancy_id
  name           = "tofu-state"
  email          = "tofu-state@idjo.cc"
  description    = "S3-compatible Object Storage user for OpenTofu state (idjo-tfstate only)"
}

resource "oci_identity_group" "tofu_state" {
  compartment_id = local.tenancy_id
  name           = "tofu-state"
  description    = "Access to the idjo-tfstate Object Storage bucket"
}

resource "oci_identity_user_group_membership" "tofu_state" {
  user_id  = oci_identity_user.tofu_state.id
  group_id = oci_identity_group.tofu_state.id
}

resource "oci_identity_policy" "tofu_state" {
  compartment_id = local.compartment_id
  name           = "tofu-state-storage"
  description    = "Allow tofu-state group and Object Storage lifecycle service to manage idjo-tfstate"
  statements = [
    "Allow group ${oci_identity_group.tofu_state.name} to read buckets in compartment ${oci_identity_compartment.homelab.name} where target.bucket.name='${oci_objectstorage_bucket.tfstate.name}'",
    "Allow group ${oci_identity_group.tofu_state.name} to manage objects in compartment ${oci_identity_compartment.homelab.name} where target.bucket.name='${oci_objectstorage_bucket.tfstate.name}'",
    "Allow service objectstorage-ap-singapore-1 to manage object-family in compartment ${oci_identity_compartment.homelab.name} where target.bucket.name='${oci_objectstorage_bucket.tfstate.name}'",
  ]
}

output "tofu_state_user_id" {
  value = oci_identity_user.tofu_state.id
}
