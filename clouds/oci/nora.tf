resource "oci_objectstorage_bucket" "nora" {
  compartment_id        = local.compartment_id
  namespace             = data.oci_objectstorage_namespace.ns.namespace
  name                  = "idjo-pkg"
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
resource "oci_objectstorage_object_lifecycle_policy" "nora" {
  namespace = data.oci_objectstorage_namespace.ns.namespace
  bucket    = oci_objectstorage_bucket.nora.name

  depends_on = [oci_identity_policy.nora]

  rules {
    action      = "ABORT"
    is_enabled  = true
    name        = "abort-incomplete-multipart-uploads"
    target      = "multipart-uploads"
    time_amount = "7"
    time_unit   = "DAYS"
  }
}

resource "oci_identity_user" "nora" {
  compartment_id = local.tenancy_id
  name           = "nora-packages"
  email          = "nora-packages@idjo.cc"
  description    = "S3-compatible Object Storage user for Gitea packages (idjo-pkg only)"
}

resource "oci_identity_group" "nora" {
  compartment_id = local.tenancy_id
  name           = "nora-packages"
  description    = "Access to the idjo-pkg Object Storage bucket"
}

resource "oci_identity_user_group_membership" "nora" {
  user_id  = oci_identity_user.nora.id
  group_id = oci_identity_group.nora.id
}

resource "oci_identity_policy" "nora" {
  compartment_id = local.compartment_id
  name           = "nora-packages-storage"
  description    = "Allow nora-packages group and Object Storage lifecycle service to manage idjo-pkg"
  statements = [
    "Allow group ${oci_identity_group.nora.name} to read buckets in compartment ${oci_identity_compartment.homelab.name} where target.bucket.name='${oci_objectstorage_bucket.nora.name}'",
    "Allow group ${oci_identity_group.nora.name} to manage objects in compartment ${oci_identity_compartment.homelab.name} where target.bucket.name='${oci_objectstorage_bucket.nora.name}'",
    "Allow service objectstorage-ap-singapore-1 to manage object-family in compartment ${oci_identity_compartment.homelab.name} where target.bucket.name='${oci_objectstorage_bucket.nora.name}'",
  ]
}
