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

resource "oci_monitoring_alarm" "cpu_high" {
  compartment_id               = local.compartment_id
  metric_compartment_id        = local.compartment_id
  display_name                 = "alarm-cpu-high"
  is_enabled                   = true
  namespace                    = "oci_computeagent"
  severity                     = "WARNING"
  query                        = "CpuUtilization[5m]{${local.dragon_metrics}}.mean() > 80"
  body                         = "CPU utilization on dragon exceeded 80%"
  destinations                 = [oci_ons_notification_topic.alarms.id]
  pending_duration             = "PT5M"
  repeat_notification_duration = "PT1H"
}

resource "oci_monitoring_alarm" "memory_high" {
  compartment_id               = local.compartment_id
  metric_compartment_id        = local.compartment_id
  display_name                 = "alarm-memory-high"
  is_enabled                   = true
  namespace                    = "oci_computeagent"
  severity                     = "WARNING"
  query                        = "MemoryUtilization[5m]{${local.dragon_metrics}}.mean() > 85"
  body                         = "Memory utilization on dragon exceeded 85%"
  destinations                 = [oci_ons_notification_topic.alarms.id]
  pending_duration             = "PT5M"
  repeat_notification_duration = "PT1H"
}

resource "oci_monitoring_alarm" "disk_high" {
  compartment_id               = local.compartment_id
  metric_compartment_id        = local.compartment_id
  display_name                 = "alarm-disk-high"
  is_enabled                   = true
  namespace                    = "oci_computeagent"
  severity                     = "WARNING"
  query                        = "DiskBytesUsed[5m]{${local.dragon_metrics}}.mean() / DiskBytesTotal[5m]{${local.dragon_metrics}}.mean() * 100 > 85"
  body                         = "Disk utilization on dragon exceeded 85%"
  destinations                 = [oci_ons_notification_topic.alarms.id]
  pending_duration             = "PT10M"
  repeat_notification_duration = "PT4H"
}

resource "oci_monitoring_alarm" "instance_down" {
  compartment_id        = local.compartment_id
  metric_compartment_id = local.compartment_id
  display_name          = "alarm-instance-down"
  is_enabled            = true
  namespace             = "oci_compute_infrastructure_health"
  severity              = "CRITICAL"
  query                 = "instance_status[1m]{${local.dragon_metrics}}.absent()"
  body                  = "Instance dragon is down"
  destinations          = [oci_ons_notification_topic.alarms.id]
  pending_duration      = "PT5M"
}
