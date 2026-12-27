# Dragon dashboard

OpenTofu manages the dashboard `Dragon` in the group `Homelab`. To open it in the OCI Console, go to **Dashboards** and select the compartment `homelab`. The dashboard is free. Only very frequent use of long time ranges can cost money, see [Costs](#costs).

## Charts

Each chart shows only Dragon. The title contains the unit.

| Row | Charts | Dimension in the legend |
| --- | --- | --- |
| Availability | Instance not accessible, OCI infrastructure status, collector heartbeat missing | Host |
| CPU | Utilization, load average | Host |
| Memory | Utilization, available memory, out-of-memory kills | Host |
| Pressure | CPU (some), memory (full), I/O (full) | Host |
| Disk use | Filesystem utilization, bytes read, bytes written | `mountPoint` or `device` |
| Disk operations | Reads, writes | `device` |
| Network | Bytes received, bytes transmitted | `interface` |
| Collector health | Failed uploads, dropped samples | Host |

- In the first row, the value 1 is a failure. The three signals are independent. OCI measures the first two outside Dragon.
- The Console selects the interval of a point from the time range: one minute for up to six hours, then five minutes, one hour, six hours or one day.
- A platform chart shows 1 if one check in the interval failed. The heartbeat chart shows 1 only if the full interval has no heartbeat, so use a short time range to find short gaps.
- The collector counts bytes for each 10-second sample. The queries divide the average by 10, so the unit is bytes per second for each interval. If you change the sample interval of the collector, change `dragon_sample_seconds` too.
- The charts for kills, uploads and dropped samples show the sum for each point, so a longer interval gives a larger number.
- A dashboard can have 20 charts at most, and all are in use. Find the other metrics in Metrics Explorer. Dragon has no swap metrics, because it has no swap.

## How OpenTofu manages the dashboard

The OCI provider 10.0.0 has no resource for Console Dashboards. Its resource `oci_management_dashboard_management_dashboards_import` is for a different service. That resource does not find drift and deletes nothing.

Thus `dragon-dashboard.tf` calls `console-dashboard.sh`, which uses the OCI CLI. `tofu apply` needs `bash`, `jq` and `oci` in `PATH`. The shell alias for `oci` in `flake.nix` is not sufficient, because scripts do not use aliases.

| Event | Result |
| --- | --- |
| First apply | The script creates the group and the dashboard. |
| Changed content | The plan replaces `terraform_data.dragon_dashboard`. This is only a record. The script updates the same dashboard in place, and its OCID stays the same. |
| Apply fails | The next apply continues. It does not make a second dashboard. |
| `dragon_dashboard_enabled = false` | The script deletes the dashboard. It deletes the group only if the group is empty. |

The script finds its resources through the freeform tag `opentofu = dragon`. It does not change resources without this tag. If more than one resource has the tag, it stops. If a person changes the dashboard during an apply, OCI rejects the update.

Do not remove `dragon-dashboard.tf` while the dashboard exists, because OpenTofu then forgets the dashboard and does not delete it. Set the switch to `false` and apply first.

### Drift

`tofu plan` cannot see manual changes in the Console. Run this read-only check in `clouds/oci`. It shows the differences and exits with status 1 if there are any.

```bash
DASHBOARD=$(tofu output -raw dragon_dashboard) bash console-dashboard.sh check
```

To repair the dashboard, apply again. This does not delete the dashboard.

```bash
tofu apply -replace='terraform_data.dragon_dashboard[0]'
```

### Rollout

1. Run the [tests](#tests).
2. Examine the plan. It must add `terraform_data.dragon_dashboard_owner[0]`, `terraform_data.dragon_dashboard[0]` and the output, and nothing else.
3. Apply, and then run the drift check. If it finds a difference immediately after the apply, OCI changed the format of the content. Correct the comparison in the script before you continue.
4. Open the dashboard. All 20 charts must show data for the past hour.

### Rollback

- **To an earlier version:** Revert the commit and apply. The script updates the same dashboard.
- **To no dashboard:** Set `dragon_dashboard_enabled = false` and apply. The plan must destroy only the two `terraform_data` records. The metrics and the alarms do not change.

## Costs

Console Dashboards have no charge. The charts retrieve metrics, and OCI includes [1 billion retrieved data points each month](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier_topic-Always_Free_Resources.htm). After that, the price on December 24, 2026 is USD 0.0015 per million. The alarms use 27 million at most ([monitoring plan](monitoring.md#costs)).

The charts read 21 streams: 16 with six data points in each minute, and five with one at most. This is 101 data points for each minute of the time range. A month has 31 days here.

| Time range | Data points for each load | Loads each month in the free allowance |
| --- | --- | --- |
| 1 hour, the default | 6,060 | About 160,000 |
| 6 hours | 36,360 | About 26,700 |
| 7 days | 1.02 million | About 955 |
| 30 days | 4.36 million | About 223 |

Auto-refresh is off by default. If you turn it on, the Console loads the charts every five minutes, or 8,928 times in a full month in one browser tab.

- With a range of one hour, this is 54 million data points and is free.
- With a range of six hours, this is 325 million data points and is free.
- With a range of seven days, this is 9.1 billion data points and costs about USD 12. Do not leave auto-refresh on with a range above six hours.

These values are estimates. Confirm the retrieved data points in the OCI cost report after the first month.

## Tests

The tests use no credentials and change nothing in OCI. In a new checkout, run `tofu init -backend=false` first.

```bash
tofu test -filter=tests/dragon_dashboard.tftest.hcl
bash tests/console-dashboard-test.sh
```

## Evidence

All checks are from December 24, 2026. Only the first apply wrote to OCI.

| Check | Result |
| --- | --- |
| Chart format | Oracle does not document the format of Console charts. The format here comes from the public JavaScript code of the Console, version 4.26.11. That code defines the variables, the 24-column grid and the default chart height. |
| Queries | The Console's own code filled in the 20 queries at its five intervals. Each of the 100 read-only requests returned the expected streams. |
| Heartbeat chart | The query returned 1 for 09:24 to 09:30 UTC. The heartbeat count has no data for exactly these seven minutes. |
| Lifecycle | OpenTofu 1.13.11 and OCI CLI 3.98.0 used a local server in place of OCI. Create, a second plan without changes, an update in place, the drift check, repair and delete passed. |
| First apply | Passed. The apply ran from 09:39:26 to 09:39:34 UTC. It added the two `terraform_data` records, and it changed and destroyed nothing. OCI accepted the dashboard, and the drift check passed. |
| Data in OCI | Passed. All 20 queries from the dashboard in OCI returned data for 08:39 to 09:39 UTC. This time includes the gap from the [heartbeat test](monitoring.md#heartbeat-test-results). |
| After the alarm cutover | Passed. The [cutover](monitoring.md#cutover-results) was complete at 09:42:10 UTC. The drift check then passed again, and a new plan showed no changes. |
| Charts in the Console | Not verified. Open the dashboard and make sure that the Console shows all 20 charts. |
