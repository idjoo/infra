# The mock provider keeps these tests offline. They read no state and no credentials.
# Each run is a plan, so no provisioner starts and nothing calls the OCI CLI.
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
  target = oci_identity_compartment.homelab
  values = { id = "ocid1.compartment.oc1..homelab" }
}

run "each_chart_shows_the_planned_signal_in_the_unit_of_its_title" {
  command = plan

  plan_options {
    target = [terraform_data.dragon_dashboard]
  }

  # The Console replaces ${interval} with the interval for the selected time range.
  assert {
    condition = { for widget in jsondecode(terraform_data.dragon_dashboard[0].triggers_replace).dashboard.widgets : widget.title => "${widget.data.api.variables[0].namespace.value} ${widget.data.api.variables[0].query.value}" } == {
      "Instance not accessible, 1 is a failure"     = "oci_compute_instance_health InstanceAccessibilityStatus[$${interval}]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(resourceDisplayName).max()"
      "OCI infrastructure status, 1 is a failure"   = "oci_compute_infrastructure_health instance_status[$${interval}]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(resourceDisplayName).max()"
      "Collector heartbeat missing, 1 is a failure" = "linux_host Heartbeat[$${interval}]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(resourceDisplayName).absent(3d)"
      "CPU utilization, percent"                    = "linux_host CpuUtilization[$${interval}]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(resourceDisplayName).mean()"
      "Load average, processes"                     = "linux_host LoadAverage[$${interval}]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(resourceDisplayName).mean()"
      "Memory utilization, percent"                 = "linux_host MemoryUtilization[$${interval}]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(resourceDisplayName).mean()"
      "Available memory, GiB"                       = "linux_host MemoryAvailableBytes[$${interval}]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(resourceDisplayName).mean() / 1073741824"
      "Out-of-memory kills, count per point"        = "linux_host OomKills[$${interval}]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(resourceDisplayName).sum()"
      "CPU pressure, some tasks waiting, percent"   = "linux_host CpuPressureSome[$${interval}]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(resourceDisplayName).mean()"
      "Memory pressure, all tasks waiting, percent" = "linux_host MemoryPressureFull[$${interval}]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(resourceDisplayName).mean()"
      "I/O pressure, all tasks waiting, percent"    = "linux_host IoPressureFull[$${interval}]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(resourceDisplayName).mean()"
      "Filesystem utilization, percent"             = "linux_host FilesystemUtilization[$${interval}]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(mountPoint).mean()"
      "Disk reads, bytes per second"                = "linux_host DiskReadBytes[$${interval}]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(device).mean() / 10"
      "Disk writes, bytes per second"               = "linux_host DiskWriteBytes[$${interval}]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(device).mean() / 10"
      "Disk reads, operations per second"           = "linux_host DiskReadIops[$${interval}]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(device).mean()"
      "Disk writes, operations per second"          = "linux_host DiskWriteIops[$${interval}]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(device).mean()"
      "Network received, bytes per second"          = "linux_host NetworkReceiveBytes[$${interval}]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(interface).mean() / 10"
      "Network transmitted, bytes per second"       = "linux_host NetworkTransmitBytes[$${interval}]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(interface).mean() / 10"
      "Collector failed uploads, count per point"   = "linux_host FailedUploads[$${interval}]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(resourceDisplayName).sum()"
      "Collector dropped samples, count per point"  = "linux_host DroppedSamples[$${interval}]{resourceId = \"ocid1.instance.oc1..dragon\"}.groupBy(resourceDisplayName).sum()"
    }
    error_message = "The dashboard must show the 20 signals in dashboard.md, for Dragon only."
  }
}

run "charts_fill_the_console_grid_without_overlap" {
  command = plan

  plan_options {
    target = [terraform_data.dragon_dashboard]
  }

  # Each value contains left, top, width and height. The Console grid has 24 columns.
  assert {
    condition = { for widget in jsondecode(terraform_data.dragon_dashboard[0].triggers_replace).dashboard.widgets : widget.id => "${widget.layout.left} ${widget.layout.top} ${widget.layout.width} ${widget.layout.height}" } == {
      accessibility    = "0 0 8 9"
      infrastructure   = "8 0 8 9"
      heartbeat        = "16 0 8 9"
      cpu              = "0 9 12 9"
      load             = "12 9 12 9"
      memory           = "0 18 8 9"
      memory-available = "8 18 8 9"
      oom-kills        = "16 18 8 9"
      cpu-pressure     = "0 27 8 9"
      memory-pressure  = "8 27 8 9"
      io-pressure      = "16 27 8 9"
      filesystem       = "0 36 8 9"
      disk-read-bytes  = "8 36 8 9"
      disk-write-bytes = "16 36 8 9"
      disk-read-iops   = "0 45 12 9"
      disk-write-iops  = "12 45 12 9"
      network-receive  = "0 54 12 9"
      network-transmit = "12 54 12 9"
      failed-uploads   = "0 63 12 9"
      dropped-samples  = "12 63 12 9"
    }
    error_message = "Each row must fill 24 columns, and no chart can cover a different chart."
  }
}

run "each_chart_has_the_inputs_that_the_console_requires" {
  command = plan

  plan_options {
    target = [terraform_data.dragon_dashboard]
  }

  # Without resourceGroup, the Console stops with "cannot replace".
  assert {
    condition = alltrue([
      for widget in jsondecode(terraform_data.dragon_dashboard[0].triggers_replace).dashboard.widgets :
      widget.data.dataSource == "Monitoring" &&
      widget.data.api.type == "urlTemplate" &&
      widget.data.api.variables[0].regionId.value == "ap-singapore-1" &&
      widget.data.api.variables[0].compartmentId.value == "ocid1.compartment.oc1..homelab" &&
      widget.data.api.variables[0].resourceGroup.value == ""
    ])
    error_message = "Each chart must read Monitoring in the homelab compartment and set all the variables of the Console."
  }
}

run "the_owner_record_does_not_depend_on_the_content" {
  command = plan

  plan_options {
    target = [terraform_data.dragon_dashboard_owner]
  }

  # A replacement of this record would delete the dashboard, so it must not have the charts or a trigger.
  assert {
    condition = terraform_data.dragon_dashboard_owner[0].triggers_replace == null && jsondecode(terraform_data.dragon_dashboard_owner[0].input) == {
      profile       = "DEFAULT"
      region        = "ap-singapore-1"
      compartmentId = "ocid1.compartment.oc1..homelab"
      tag           = "dragon"
    }
    error_message = "The owner record must contain only the location and the tag of the dashboard."
  }
}

run "the_switch_removes_both_records" {
  command = plan

  variables {
    dragon_dashboard_enabled = false
  }

  plan_options {
    target = [terraform_data.dragon_dashboard, terraform_data.dragon_dashboard_owner]
  }

  assert {
    condition     = length(terraform_data.dragon_dashboard) == 0 && length(terraform_data.dragon_dashboard_owner) == 0
    error_message = "The value false must remove the dashboard."
  }
}
