locals {
  dragon_metrics = "resourceId = \"${oci_core_instance.dragon.id}\""
}

resource "oci_ons_notification_topic" "alarms" {
  compartment_id = local.compartment_id
  name           = "topic-instance-alarms"
  description    = "Notification topic for compute instance alarms"
}

resource "oci_ons_subscription" "email" {
  compartment_id = local.compartment_id
  topic_id       = oci_ons_notification_topic.alarms.id
  protocol       = "EMAIL"
  endpoint       = "vian@idjo.cc"
}
