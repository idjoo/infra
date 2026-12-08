resource "oci_bastion_bastion" "main" {
  compartment_id               = local.compartment_id
  name                         = "bastion"
  bastion_type                 = "STANDARD"
  target_subnet_id             = oci_core_subnet.private.id
  client_cidr_block_allow_list = ["0.0.0.0/0"]
  max_session_ttl_in_seconds   = 10800
}
