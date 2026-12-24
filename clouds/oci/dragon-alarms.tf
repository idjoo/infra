# Dragon's alarm plan (monitoring.md). These alarms run together with the old alarms in monitoring.tf until the cutover.
locals {
  dragon_alarms = {
    cpu-warning              = { severity = "WARNING", minutes = 5, query = "CpuUtilization[1m]{${local.dragon_metrics}}.groupBy(resourceId).mean() > 80", condition = "CPU utilization is above 80% for 5 minutes" }
    cpu-critical             = { severity = "CRITICAL", minutes = 3, query = "CpuUtilization[1m]{${local.dragon_metrics}}.groupBy(resourceId).mean() > 95", condition = "CPU utilization is above 95% for 3 minutes" }
    memory-warning           = { severity = "WARNING", minutes = 3, query = "MemoryAvailableBytes[1m]{${local.dragon_metrics}}.groupBy(resourceId).mean() < ${5 * pow(1024, 3)}", condition = "Available RAM is below 5 GiB for 3 minutes" }
    memory-critical          = { severity = "CRITICAL", minutes = 1, query = "MemoryAvailableBytes[1m]{${local.dragon_metrics}}.groupBy(resourceId).mean() < ${2 * pow(1024, 3)}", condition = "Available RAM is below 2 GiB for 1 minute" }
    memory-pressure-warning  = { severity = "WARNING", minutes = 2, query = "MemoryPressureFull[1m]{${local.dragon_metrics}}.groupBy(resourceId).mean() > 10", condition = "Full memory pressure is above 10% for 2 minutes" }
    memory-pressure-critical = { severity = "CRITICAL", minutes = 1, query = "MemoryPressureFull[1m]{${local.dragon_metrics}}.groupBy(resourceId).mean() > 30", condition = "Full memory pressure is above 30% for 1 minute" }
    io-pressure-warning      = { severity = "WARNING", minutes = 5, query = "IoPressureFull[1m]{${local.dragon_metrics}}.groupBy(resourceId).mean() > 20", condition = "Full I/O pressure is above 20% for 5 minutes" }
    io-pressure-critical     = { severity = "CRITICAL", minutes = 2, query = "IoPressureFull[1m]{${local.dragon_metrics}}.groupBy(resourceId).mean() > 50", condition = "Full I/O pressure is above 50% for 2 minutes" }
    filesystem-warning       = { severity = "WARNING", minutes = 10, query = "FilesystemUtilization[1m]{${local.dragon_metrics}}.groupBy(resourceId, mountPoint).mean() > 85", condition = "Filesystem utilization is above 85% for 10 minutes" }
    filesystem-critical      = { severity = "CRITICAL", minutes = 5, query = "FilesystemUtilization[1m]{${local.dragon_metrics}}.groupBy(resourceId, mountPoint).mean() > 95", condition = "Filesystem utilization is above 95% for 5 minutes" }

    # The 15-minute window finds samples that arrive late, because the collector keeps them for 15 minutes.
    # It also puts repeated events into one incident.
    oom-kill-critical       = { severity = "CRITICAL", minutes = 1, query = "OomKills[15m]{${local.dragon_metrics}}.groupBy(resourceId).sum() > 0", condition = "The kernel killed a process in the last 15 minutes because memory ran out" }
    dropped-samples-warning = { severity = "WARNING", minutes = 1, query = "DroppedSamples[15m]{${local.dragon_metrics}}.groupBy(resourceId).sum() > 0", condition = "The collector reported dropped samples in the last 15 minutes" }

    # Three days is the maximum absence detection period. OCI then resets the alarm.
    heartbeat-critical = { severity = "CRITICAL", minutes = 3, query = "Heartbeat[1m]{${local.dragon_metrics}}.groupBy(resourceId).absent(3d)", condition = "OCI received no heartbeat for 3 minutes. The host, the network or the collector can be the cause" }

    # OCI measures these signals outside Dragon. The value 1 is a failure. A stopped instance has no value.
    # OCI does not send a value each minute. The 5-minute window covers the gaps, so one failed check can start an alarm.
    inaccessible-critical   = { severity = "CRITICAL", minutes = 2, namespace = "oci_compute_instance_health", query = "InstanceAccessibilityStatus[5m]{${local.dragon_metrics}}.groupBy(resourceId).max() > 0", condition = "In a 5-minute window, at least one OCI check found that the instance did not respond. This does not prove a continuous failure" }
    infrastructure-critical = { severity = "CRITICAL", minutes = 1, namespace = "oci_compute_infrastructure_health", query = "instance_status[5m]{${local.dragon_metrics}}.groupBy(resourceId).max() > 0", condition = "In a 5-minute window, at least one OCI check found an infrastructure failure. This does not prove a continuous failure" }

    # The value 1 starts the warning. The value 2 starts both. The value 0 clears both.
    # These alarms use the same resource as the real alarms, so a test verifies the same email rules.
    test-warning  = { severity = "WARNING", minutes = 1, query = "CollectorTest[1m]{${local.dragon_metrics}}.groupBy(resourceId).max() > 0", condition = "This is a test. No action is necessary" }
    test-critical = { severity = "CRITICAL", minutes = 1, query = "CollectorTest[1m]{${local.dragon_metrics}}.groupBy(resourceId).max() > 1", condition = "This is a test. No action is necessary" }
  }
}

resource "oci_monitoring_alarm" "dragon" {
  for_each = { for name, alarm in local.dragon_alarms : name => alarm if !startswith(name, "test-") || var.dragon_test_alarms_enabled }

  compartment_id        = local.compartment_id
  metric_compartment_id = local.compartment_id
  display_name          = "dragon-${each.key}"
  is_enabled            = startswith(each.key, "test-") || var.dragon_alarms_enabled
  namespace             = lookup(each.value, "namespace", local.collector_namespace)
  severity              = each.value.severity
  query                 = each.value.query
  body                  = "Condition: ${each.value.condition}. FIRING_TO_OK means that the condition cleared. RESET does not confirm recovery, because OCI no longer receives the data."
  destinations          = [oci_ons_notification_topic.alarms.id]
  message_format        = "ONS_OPTIMIZED"

  # OCI waits this time for late data. It is separate from the duration of the condition.
  evaluation_slack_duration = "PT3M"
  pending_duration          = "PT${each.value.minutes}M"

  # Without an interval, OCI sends one email when the alarm starts and one when it clears.
  repeat_notification_duration = each.value.severity == "CRITICAL" ? "PT1H" : null

  # A second full filesystem must send its own email while the first alarm is active.
  is_notifications_per_metric_dimension_enabled = true
}

variable "dragon_alarms_enabled" {
  description = "Enable the new alarms. Keep this off until OCI receives the collector metrics (monitoring.md)."
  type        = bool
  default     = false
}

variable "dragon_test_alarms_enabled" {
  description = "Create the test alarms. Use this only during the email test (monitoring.md)."
  type        = bool
  default     = false
}
