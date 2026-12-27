# The mock provider keeps these tests offline. They read no state and no credentials.
mock_provider "oci" {}
mock_provider "random" {}

# Dragon depends on the network, which indexes this list.
override_data {
  target = data.oci_core_services.osn
  values = {
    services = [{ id = "ocid1.service.oc1..example", cidr_block = "all-example-services", name = "example", description = "example" }]
  }
}

override_resource {
  target = oci_core_instance.dragon
  values = { id = "ocid1.instance.oc1..exampledragon" }
}

run "only_dragon_can_publish_linux_host_metrics" {
  command = plan

  plan_options {
    target = [oci_identity_policy.oci_metrics]
  }

  assert {
    condition     = oci_identity_dynamic_group.oci_metrics.matching_rule == "instance.id = 'ocid1.instance.oc1..exampledragon'"
    error_message = "Only Dragon can be a member of the dynamic group."
  }

  assert {
    condition = oci_identity_policy.oci_metrics.statements == tolist([
      "Allow dynamic-group oci-metrics-dragon to {METRIC_WRITE} in compartment homelab where target.metrics.namespace='linux_host'",
    ])
    error_message = "The policy must grant only METRIC_WRITE, in homelab, for the linux_host namespace."
  }
}
