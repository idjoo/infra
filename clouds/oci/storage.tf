# OCI Object Storage bucket for Gitea's package registry (container images, etc.), so multi-GB
# layers don't eat dragon's boot disk. Uses OCI's Always Free 20 GiB Standard Object Storage tier.
#
# Access is via OCI's S3 Compatibility API using a dedicated least-privilege IAM user
# (`gitea-packages`) restricted to this bucket. Its Customer Secret Key is created outside
# OpenTofu (never written into this git-tracked state) and stored encrypted in
# clusters/ox/gitea/gitea-env.sops.yaml.

data "oci_objectstorage_namespace" "ns" {
  compartment_id = local.tenancy_id
}

# OCI's S3 Compatibility API only serves buckets in the namespace's designated S3 compartment.
resource "oci_objectstorage_namespace_metadata" "s3" {
  namespace                = data.oci_objectstorage_namespace.ns.namespace
  default_s3compartment_id = local.compartment_id
}

resource "oci_objectstorage_bucket" "gitea_packages" {
  compartment_id        = local.compartment_id
  namespace             = data.oci_objectstorage_namespace.ns.namespace
  name                  = "gitea-packages"
  access_type           = "NoPublicAccess"
  storage_tier          = "Standard"
  auto_tiering          = "Disabled"
  object_events_enabled = false
  versioning            = "Disabled"

  lifecycle {
    prevent_destroy = true
  }
}

# Reap abandoned multipart uploads from failed pushes so they don't silently eat the 20 GiB free tier.
resource "oci_objectstorage_object_lifecycle_policy" "gitea_packages" {
  namespace = data.oci_objectstorage_namespace.ns.namespace
  bucket    = oci_objectstorage_bucket.gitea_packages.name

  depends_on = [oci_identity_policy.gitea_packages]

  rules {
    action      = "ABORT"
    is_enabled  = true
    name        = "abort-incomplete-multipart-uploads"
    target      = "multipart-uploads"
    time_amount = "7"
    time_unit   = "DAYS"
  }
}

resource "oci_identity_user" "gitea_packages" {
  compartment_id = local.tenancy_id
  name           = "gitea-packages"
  email          = "gitea-packages@idjo.cc"
  description    = "S3-compatible Object Storage user for Gitea packages (gitea-packages bucket only)"
}

resource "oci_identity_group" "gitea_packages" {
  compartment_id = local.tenancy_id
  name           = "gitea-packages"
  description    = "Access to the gitea-packages Object Storage bucket"
}

resource "oci_identity_user_group_membership" "gitea_packages" {
  user_id  = oci_identity_user.gitea_packages.id
  group_id = oci_identity_group.gitea_packages.id
}

resource "oci_identity_policy" "gitea_packages" {
  compartment_id = local.compartment_id
  name           = "gitea-packages-storage"
  description    = "Allow gitea-packages group and Object Storage lifecycle service to manage gitea-packages"
  statements = [
    "Allow group ${oci_identity_group.gitea_packages.name} to read buckets in compartment ${oci_identity_compartment.homelab.name} where target.bucket.name='${oci_objectstorage_bucket.gitea_packages.name}'",
    "Allow group ${oci_identity_group.gitea_packages.name} to manage objects in compartment ${oci_identity_compartment.homelab.name} where target.bucket.name='${oci_objectstorage_bucket.gitea_packages.name}'",
    "Allow service objectstorage-ap-singapore-1 to manage object-family in compartment ${oci_identity_compartment.homelab.name} where target.bucket.name='${oci_objectstorage_bucket.gitea_packages.name}'",
  ]
}

output "gitea_packages_bucket" {
  value = oci_objectstorage_bucket.gitea_packages.name
}

output "gitea_packages_s3_endpoint" {
  value = "${data.oci_objectstorage_namespace.ns.namespace}.compat.objectstorage.ap-singapore-1.oraclecloud.com"
}

output "gitea_packages_user_id" {
  value = oci_identity_user.gitea_packages.id
}
