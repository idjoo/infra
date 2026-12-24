# Dragon's dashboard in the OCI Console (dashboard.md).
# The OCI provider has no resource for Console Dashboards, so console-dashboard.sh calls the OCI CLI.
locals {
  # One entry for each row, from top to bottom. The charts in a row have the same width.
  # A chart shows one query. Its legend shows the value of the group dimension.
  dragon_dashboard_rows = [
    [
      { id = "accessibility", title = "Instance not accessible, 1 is a failure", namespace = "oci_compute_instance_health", metric = "InstanceAccessibilityStatus", statistic = "max()", description = "OCI measures this outside Dragon" },
      { id = "infrastructure", title = "OCI infrastructure status, 1 is a failure", namespace = "oci_compute_infrastructure_health", metric = "instance_status", statistic = "max()", description = "OCI measures this outside Dragon" },
      # The Console does not show a gap in the data, so this chart shows the absence as a value.
      { id = "heartbeat", title = "Collector heartbeat missing, 1 is a failure", metric = "Heartbeat", statistic = "absent(3d)", description = "The host, the network or the collector can be the cause" },
    ],
    [
      { id = "cpu", title = "CPU utilization, percent", metric = "CpuUtilization" },
      { id = "load", title = "Load average, processes", metric = "LoadAverage", description = "One-minute load average, not divided by the number of CPUs" },
    ],
    [
      { id = "memory", title = "Memory utilization, percent", metric = "MemoryUtilization" },
      { id = "memory-available", title = "Available memory, GiB", metric = "MemoryAvailableBytes", divisor = 1073741824 },
      { id = "oom-kills", title = "Out-of-memory kills, count per point", metric = "OomKills", statistic = "sum()", type = "Bar" },
    ],
    [
      # The kernel always reports zero for full CPU pressure on the whole host.
      { id = "cpu-pressure", title = "CPU pressure, some tasks waiting, percent", metric = "CpuPressureSome" },
      { id = "memory-pressure", title = "Memory pressure, all tasks waiting, percent", metric = "MemoryPressureFull" },
      { id = "io-pressure", title = "I/O pressure, all tasks waiting, percent", metric = "IoPressureFull" },
    ],
    [
      { id = "filesystem", title = "Filesystem utilization, percent", metric = "FilesystemUtilization", dimension = "mountPoint" },
      { id = "disk-read-bytes", title = "Disk reads, bytes per second", metric = "DiskReadBytes", dimension = "device", divisor = local.dragon_sample_seconds },
      { id = "disk-write-bytes", title = "Disk writes, bytes per second", metric = "DiskWriteBytes", dimension = "device", divisor = local.dragon_sample_seconds },
    ],
    [
      { id = "disk-read-iops", title = "Disk reads, operations per second", metric = "DiskReadIops", dimension = "device" },
      { id = "disk-write-iops", title = "Disk writes, operations per second", metric = "DiskWriteIops", dimension = "device" },
    ],
    [
      { id = "network-receive", title = "Network received, bytes per second", metric = "NetworkReceiveBytes", dimension = "interface", divisor = local.dragon_sample_seconds },
      { id = "network-transmit", title = "Network transmitted, bytes per second", metric = "NetworkTransmitBytes", dimension = "interface", divisor = local.dragon_sample_seconds },
    ],
    [
      { id = "failed-uploads", title = "Collector failed uploads, count per point", metric = "FailedUploads", statistic = "sum()", type = "Bar" },
      { id = "dropped-samples", title = "Collector dropped samples, count per point", metric = "DroppedSamples", statistic = "sum()", type = "Bar" },
    ],
  ]

  # The byte metrics count the bytes in one sample interval of the collector.
  dragon_sample_seconds = 10

  # The Console grid has 24 columns. A chart is 9 rows high by default.
  dragon_dashboard_columns      = 24
  dragon_dashboard_chart_height = 9

  dragon_dashboard_widgets = flatten([
    for row, charts in local.dragon_dashboard_rows : [
      for column, chart in charts : {
        id          = chart.id
        title       = chart.title
        description = lookup(chart, "description", "")
        type        = lookup(chart, "type", "Line")
        layout = {
          left   = column * local.dragon_dashboard_columns / length(charts)
          top    = row * local.dragon_dashboard_chart_height
          width  = local.dragon_dashboard_columns / length(charts)
          height = local.dragon_dashboard_chart_height
          minW   = 8
          minH   = 6
        }
        data = {
          dataSource = "Monitoring"
          api = {
            type = "urlTemplate"
            variables = [{
              regionId      = { value = "ap-singapore-1" }
              compartmentId = { value = local.compartment_id }
              namespace     = { value = lookup(chart, "namespace", local.collector_namespace) }
              # The Console rejects a chart without this variable. An empty value sets no resource group.
              resourceGroup = { value = "" }
              # The Console replaces ${interval} with the interval for the selected time range.
              query = { value = "${chart.metric}[$${interval}]{${local.dragon_metrics}}.groupBy(${lookup(chart, "dimension", "resourceDisplayName")}).${lookup(chart, "statistic", "mean()")}${can(chart.divisor) ? " / ${chart.divisor}" : ""}" }
            }]
          }
        }
      }
    ]
  ])

  # The script finds its dashboard and group through the tag, so a new display name does not make a second dashboard.
  dragon_dashboard_owner = {
    profile       = "DEFAULT"
    region        = "ap-singapore-1"
    compartmentId = local.compartment_id
    tag           = "dragon"
  }
}

# This resource never changes the dashboard. When OpenTofu destroys it, the script deletes the dashboard.
resource "terraform_data" "dragon_dashboard_owner" {
  count = var.dragon_dashboard_enabled ? 1 : 0

  input = jsonencode(local.dragon_dashboard_owner)

  provisioner "local-exec" {
    when        = destroy
    command     = "bash ${path.module}/console-dashboard.sh delete"
    environment = { DASHBOARD = self.input }
  }
}

# A change to the content replaces only this record. The script then updates the same dashboard in place.
resource "terraform_data" "dragon_dashboard" {
  count = var.dragon_dashboard_enabled ? 1 : 0

  triggers_replace = jsonencode(merge(local.dragon_dashboard_owner, {
    group = {
      displayName = "Homelab"
      description = "OpenTofu manages this group. Do not edit it in the Console."
    }
    dashboard = {
      displayName = "Dragon"
      description = "OpenTofu manages this dashboard. Do not edit it in the Console."
      config      = {}
      widgets     = local.dragon_dashboard_widgets
    }
  }))

  provisioner "local-exec" {
    command     = "bash ${path.module}/console-dashboard.sh apply"
    environment = { DASHBOARD = self.triggers_replace }
  }

  depends_on = [terraform_data.dragon_dashboard_owner]
}

variable "dragon_dashboard_enabled" {
  description = "Create the Console dashboard. The value false deletes it (dashboard.md)."
  type        = bool
  default     = true
}

output "dragon_dashboard" {
  description = "The planned dashboard, for the drift check in dashboard.md."
  value       = one(terraform_data.dragon_dashboard[*].triggers_replace)
}
