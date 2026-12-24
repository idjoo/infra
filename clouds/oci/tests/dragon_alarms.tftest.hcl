# The mock provider keeps these tests offline. They read no state and no credentials.
# The expected values are literals from the tables in monitoring.md.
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
  values = { id = "ocid1.instance.oc1..dragon" }
}

override_resource {
  target = oci_ons_notification_topic.alarms
  values = { id = "ocid1.onstopic.oc1..alarms" }
}

run "each_signal_has_the_planned_threshold_and_duration" {
  command = plan

  plan_options {
    target = [oci_monitoring_alarm.dragon]
  }

  assert {
    condition = { for name, alarm in oci_monitoring_alarm.dragon : name => "${alarm.severity} ${alarm.pending_duration} ${alarm.query}" if alarm.namespace == "linux_host" } == {
      cpu-warning              = "WARNING PT5M CpuUtilization[1m]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(resourceId).mean() > 80"
      cpu-critical             = "CRITICAL PT3M CpuUtilization[1m]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(resourceId).mean() > 95"
      memory-warning           = "WARNING PT3M MemoryAvailableBytes[1m]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(resourceId).mean() < 5368709120"
      memory-critical          = "CRITICAL PT1M MemoryAvailableBytes[1m]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(resourceId).mean() < 2147483648"
      memory-pressure-warning  = "WARNING PT2M MemoryPressureFull[1m]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(resourceId).mean() > 10"
      memory-pressure-critical = "CRITICAL PT1M MemoryPressureFull[1m]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(resourceId).mean() > 30"
      io-pressure-warning      = "WARNING PT5M IoPressureFull[1m]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(resourceId).mean() > 20"
      io-pressure-critical     = "CRITICAL PT2M IoPressureFull[1m]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(resourceId).mean() > 50"
      filesystem-warning       = "WARNING PT10M FilesystemUtilization[1m]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(resourceId, mountPoint).mean() > 85"
      filesystem-critical      = "CRITICAL PT5M FilesystemUtilization[1m]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(resourceId, mountPoint).mean() > 95"
      oom-kill-critical        = "CRITICAL PT1M OomKills[15m]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(resourceId).sum() > 0"
      heartbeat-critical       = "CRITICAL PT3M Heartbeat[1m]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(resourceId).absent(3d)"
      dropped-samples-warning  = "WARNING PT1M DroppedSamples[15m]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(resourceId).sum() > 0"
    }
    error_message = "The collector alarms must match the thresholds and durations in monitoring.md."
  }
}

run "platform_signals_are_independent_of_the_collector" {
  command = plan

  plan_options {
    target = [oci_monitoring_alarm.dragon]
  }

  assert {
    condition = { for name, alarm in oci_monitoring_alarm.dragon : name => "${alarm.namespace} ${alarm.severity} ${alarm.pending_duration} ${alarm.query}" if alarm.namespace != "linux_host" } == {
      inaccessible-critical   = "oci_compute_instance_health CRITICAL PT2M InstanceAccessibilityStatus[5m]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(resourceId).max() > 0"
      infrastructure-critical = "oci_compute_infrastructure_health CRITICAL PT1M instance_status[5m]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(resourceId).max() > 0"
    }
    error_message = "Accessibility and infrastructure failure must be separate alarms on OCI platform metrics."
  }

  # One failed check stays in the five-minute window, so it can start an alarm.
  assert {
    condition = alltrue([
      for name in ["inaccessible-critical", "infrastructure-critical"] :
      strcontains(oci_monitoring_alarm.dragon[name].body, "In a 5-minute window, at least one OCI check found") && strcontains(oci_monitoring_alarm.dragon[name].body, "This does not prove a continuous failure")
    ])
    error_message = "The platform emails must not claim a continuous failure."
  }
}

run "warnings_send_one_email_and_critical_alarms_repeat_every_hour" {
  command = plan

  plan_options {
    target = [oci_monitoring_alarm.dragon, oci_ons_subscription.email]
  }

  # The mock provider puts random text in an unset attribute, so an absent interval is not null here.
  assert {
    condition     = !anytrue([for alarm in oci_monitoring_alarm.dragon : can(regex("^PT?[0-9]+[DHM]$", alarm.repeat_notification_duration)) if alarm.severity == "WARNING"])
    error_message = "A warning must not repeat."
  }

  assert {
    condition     = alltrue([for alarm in oci_monitoring_alarm.dragon : alarm.repeat_notification_duration == "PT1H" if alarm.severity == "CRITICAL"])
    error_message = "A critical alarm must repeat every hour."
  }

  assert {
    condition     = alltrue([for alarm in oci_monitoring_alarm.dragon : alarm.destinations == tolist(["ocid1.onstopic.oc1..alarms"])])
    error_message = "Alarms must use only the existing topic."
  }

  assert {
    condition     = oci_ons_subscription.email.protocol == "EMAIL" && oci_ons_subscription.email.topic_id == "ocid1.onstopic.oc1..alarms"
    error_message = "The topic must send email."
  }

  assert {
    condition     = alltrue([for alarm in oci_monitoring_alarm.dragon : alarm.evaluation_slack_duration == "PT3M"])
    error_message = "OCI must wait three minutes for late data."
  }

  # A full second filesystem must send its own email while the first alarm is active.
  assert {
    condition     = alltrue([for alarm in oci_monitoring_alarm.dragon : alarm.is_notifications_per_metric_dimension_enabled])
    error_message = "Each filesystem must have its own notifications."
  }

  assert {
    condition     = alltrue([for alarm in oci_monitoring_alarm.dragon : alarm.message_format == "ONS_OPTIMIZED" && strcontains(alarm.body, "RESET does not confirm recovery")])
    error_message = "Each email must be readable and explain that a reset is not a recovery."
  }
}

run "new_alarms_are_enabled_by_default_and_the_old_alarms_stay" {
  command = plan

  plan_options {
    target = [
      oci_monitoring_alarm.dragon,
      oci_monitoring_alarm.cpu_high,
      oci_monitoring_alarm.memory_high,
      oci_monitoring_alarm.disk_high,
      oci_monitoring_alarm.instance_down,
    ]
  }

  assert {
    condition     = length(oci_monitoring_alarm.dragon) == 15 && alltrue([for alarm in oci_monitoring_alarm.dragon : alarm.is_enabled])
    error_message = "The default values must enable the 15 new alarms and create no test alarm."
  }

  assert {
    condition = alltrue([
      oci_monitoring_alarm.cpu_high.is_enabled,
      oci_monitoring_alarm.memory_high.is_enabled,
      oci_monitoring_alarm.disk_high.is_enabled,
      oci_monitoring_alarm.instance_down.is_enabled,
    ])
    error_message = "The old alarms must stay enabled until the cutover."
  }
}

run "one_switch_disables_the_new_alarms" {
  command = plan

  variables {
    dragon_alarms_enabled = false
  }

  plan_options {
    target = [oci_monitoring_alarm.dragon]
  }

  assert {
    condition     = length(oci_monitoring_alarm.dragon) == 15 && !anytrue([for alarm in oci_monitoring_alarm.dragon : alarm.is_enabled])
    error_message = "The rollback switch must keep the 15 new alarms and disable each one."
  }
}

run "test_alarms_use_a_separate_metric_and_do_not_enable_the_real_alarms" {
  command = plan

  variables {
    dragon_alarms_enabled      = false
    dragon_test_alarms_enabled = true
  }

  plan_options {
    target = [oci_monitoring_alarm.dragon]
  }

  assert {
    condition = { for name, alarm in oci_monitoring_alarm.dragon : name => "${alarm.namespace} ${alarm.severity} ${alarm.pending_duration} ${alarm.query}" if alarm.is_enabled } == {
      test-warning  = "linux_host WARNING PT1M CollectorTest[1m]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(resourceId).max() > 0"
      test-critical = "linux_host CRITICAL PT1M CollectorTest[1m]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(resourceId).max() > 1"
    }
    error_message = "Only the test alarms must be active, and they must use only the test metric."
  }

  assert {
    condition     = oci_monitoring_alarm.dragon["test-critical"].repeat_notification_duration == "PT1H" && !can(regex("^PT?[0-9]+[DHM]$", oci_monitoring_alarm.dragon["test-warning"].repeat_notification_duration))
    error_message = "Only the critical test alarm must repeat every hour."
  }
}
