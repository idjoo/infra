# Dragon publishes host metrics as its own instance principal (docs/adr/0001).
# METRIC_WRITE permits PostMetricData only. "use metrics" would also permit metric reads and lists.
locals {
  collector_namespace = "linux_host"
}

resource "oci_identity_dynamic_group" "oci_metrics" {
  compartment_id = local.tenancy_id
  name           = "oci-metrics-dragon"
  description    = "The dragon instance only, for the oci-metrics collector"
  matching_rule  = "instance.id = '${oci_core_instance.dragon.id}'"
}

resource "oci_identity_policy" "oci_metrics" {
  compartment_id = local.compartment_id
  name           = "oci-metrics-publish"
  description    = "Allow dragon to publish metrics to the ${local.collector_namespace} namespace only"
  statements = [
    "Allow dynamic-group ${oci_identity_dynamic_group.oci_metrics.name} to {METRIC_WRITE} in compartment ${oci_identity_compartment.homelab.name} where target.metrics.namespace='${local.collector_namespace}'",
  ]
}
