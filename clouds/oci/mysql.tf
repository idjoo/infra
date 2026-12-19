# Shared MySQL (HeatWave, Always Free shape MySQL.Free: 1 core, 8 GB, 50 GB storage, daily
# backups kept 7 days). Private subnet only; the cluster reaches it as
# mysql.databases.svc.cluster.local (clusters/ox/databases/mysql).
#
# The admin password below only bootstraps the DB system: it was rotated with
# `ALTER USER admin ...` right after creation, and the real one is in
# clusters/ox/databases/mysql/mysql-admin.sops.yaml (rotated again 2026-12-19). The state therefore
# only holds a dead password; `ignore_changes` keeps tofu from resetting it.
resource "random_password" "mysql_bootstrap" {
  length           = 32
  min_upper        = 2
  min_lower        = 2
  min_numeric      = 2
  min_special      = 2
  override_special = "_-.#%"
}

resource "oci_mysql_mysql_db_system" "shared" {
  compartment_id      = local.compartment_id
  availability_domain = "mgql:AP-SINGAPORE-1-AD-1"
  display_name        = "mysql-shared"
  shape_name          = "MySQL.Free"

  subnet_id  = oci_core_subnet.private.id
  ip_address = "10.0.0.20"

  data_storage_size_in_gb = 50
  is_highly_available     = false

  admin_username = "admin"
  admin_password = random_password.mysql_bootstrap.result

  deletion_policy {
    is_delete_protected = true
    final_backup        = "REQUIRE_FINAL_BACKUP"
  }

  lifecycle {
    prevent_destroy = true
    # Always Free must run the newest Innovation release (26.10.0 at creation) and OCI
    # upgrades it itself, so the version is not pinned.
    ignore_changes = [admin_password, mysql_version]
  }
}

output "mysql_ip" {
  value = oci_mysql_mysql_db_system.shared.ip_address
}
