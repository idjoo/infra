# Dragon monitoring plan

Use OpenTofu to manage Dragon's OCI alarms and dashboard in this repository. Keep generic OpenTofu examples in the public collector repository. Check the free allowances before deployment. Obtain approval before any change that adds recurring costs.

## Collector permissions

`collector-iam.tf` creates a dynamic group that contains only Dragon. Its policy grants `METRIC_WRITE` in the `homelab` compartment for the `linux_host` namespace. It grants no access to read or list metrics or to list other resources. IAM cannot restrict the dimensions that Dragon sends.

Run the offline tests with `tofu test` in `clouds/oci`. In a new checkout, run `tofu init -backend=false` first. The tests use mock providers and read no state.

### Free allowances

IAM dynamic groups and policies add no metered usage. OCI includes [500 million ingested data points, 1 billion retrieved data points and 1,000 emails per month](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier_topic-Always_Free_Resources.htm).

Six samples per minute for 50 metric streams equal about 13.4 million data points in a 31-day month. This is below 3% of the ingestion allowance.

One critical alarm that repeats every hour for a 31-day month sends about 744 emails. Two such alarms exceed the email allowance. Include this limit when you check the costs of the alarms.

## Initial alarm conditions

| Signal | Warning | Critical |
| --- | --- | --- |
| CPU utilization | Above 80% for 5 min | Above 95% for 3 min |
| Available RAM | Below 5 GiB for 3 min | Below 2 GiB for 1 min |
| Full memory pressure | Above 10% for 2 min | Above 30% for 1 min |
| Full I/O pressure | Above 35% for 15 min | Above 50% for 5 min |
| Filesystem utilization | Above 85% for 10 min | Above 95% for 5 min |
| Out-of-memory kills | Off | Any new kill |
| Missing heartbeat | Off | 3 min without a heartbeat |
| Instance inaccessible | Off | Any failed check in a 5-minute window, for 2 min |
| OCI infrastructure failure | Off | Any failed check in a 5-minute window, for 1 min |
| Dropped samples | Any new drop | Off |

The longer durations exclude short periods of high I/O pressure. A replay of the 24 hours that ended at 11:21 UTC on 2026-12-25 showed a decrease from 27 to 5 warning episodes and from 16 to 10 critical episodes. For sustained pressure above 50%, the critical alarm starts 3 minutes later.

Use the [minimum OCI evaluation delay](https://docs.oracle.com/en-us/iaas/tools/terraform-provider-oci/latest/docs/r/monitoring_alarm.html) of three minutes. This delay is separate from the condition duration and email delivery time.

## Email notifications

Use the existing OCI topic and email subscription. Send one email when a warning starts. Send an email when a critical alarm starts and every hour while it remains active. Send one recovery email when the condition clears. An alarm reset due to missing data does not confirm recovery.

OCI sends these emails separately for each alarm. If a critical condition starts, the warning for the same signal is usually active too. Each filesystem has its own emails.

## How the alarms work

`dragon-alarms.tf` contains one alarm for each cell with a condition in the table. OCI evaluates each alarm every minute. The first email arrives after the condition duration, the three-minute evaluation delay and the delivery time.

| Behavior | Reason |
| --- | --- |
| For CPU, memory, pressure and filesystems, each minute in the duration must meet the condition. OCI uses the average of the samples in that minute. | One short peak does not start an alarm. |
| For the two platform alarms, one failed check can start an alarm. See [Platform signals](#platform-signals). | OCI does not send these values each minute. |
| The alarms for out-of-memory kills and dropped samples examine the last 15 minutes. They clear 15 minutes after the last event. | The collector can send samples up to 15 minutes late. Repeated events become one incident. |
| Other alarms ignore samples that arrive after the evaluation delay. | The heartbeat alarm covers this time, because the collector never sends an old heartbeat again. |
| The heartbeat alarm stays active for three days at most. OCI then resets it and the hourly emails stop. | Three days is the [maximum absence detection period](https://docs.oracle.com/en-us/iaas/Content/Monitoring/Reference/mql.htm). |
| If the data for a different active alarm stops, OCI resets that alarm after about 13 minutes. For the platform alarms, add up to five minutes. | This is the fixed [internal reset period](https://docs.oracle.com/en-us/iaas/Content/Monitoring/Concepts/monitoringoverview.htm) of 10 minutes and the evaluation delay. The five-minute window must be empty first. |

Read the type in the email. `FIRING_TO_OK` means that the condition cleared. `RESET` means that OCI has no data. After a `RESET`, check Dragon.

### Platform signals

These two alarms do not use the collector, and each has its own OCI metric. In both metrics, the value 1 is a failure and a stopped instance has no value.

- [`InstanceAccessibilityStatus`](https://docs.oracle.com/en-us/iaas/Content/Compute/References/compute-health-metrics.htm) shows that the network interface does not answer an ARP request. The cause can be the infrastructure or Dragon.
- [`instance_status`](https://docs.oracle.com/en-us/iaas/Content/Compute/References/infrastructurehealthmetrics.htm) shows an OCI infrastructure failure only.

The Oracle page uses the name `instance_accessibility_status`, but that name has no data for Dragon. Use `InstanceAccessibilityStatus`.

On December 24, 2026, each metric had 692 values in 1,441 minutes, with gaps of up to four minutes. Thus, the queries use the maximum value in a five-minute window. OCI evaluates a new window each minute, and the windows overlap:

- One failed check stays in the window for up to five evaluations. It can meet the two-minute or the one-minute duration alone.
- The duration counts evaluations of overlapping windows. It does not prove a continuous failure.
- The alarm clears only when no failed check is in the window. This can occur up to five minutes after the last failed check, plus the evaluation delay.

### Missing data and failure values

The old `alarm-instance-down`, which the cutover removed, and the new alarm `dragon-infrastructure-critical` both use `instance_status`, but they find opposite conditions. The new alarm is not a direct replacement.

| Alarm | Starts when | Does not find |
| --- | --- | --- |
| Old `alarm-instance-down` | OCI has no `instance_status` value. A stopped instance is one cause. | The value 1, a stopped collector or a network failure in Dragon |
| `dragon-heartbeat-critical` | OCI has no `Heartbeat` value from the collector. Dragon, its network or the collector can be the cause. | The cause of the missing heartbeat |
| `dragon-infrastructure-critical` | `instance_status` has the value 1. | A stopped instance, because it has no value |
| `dragon-inaccessible-critical` | `InstanceAccessibilityStatus` has the value 1. | A stopped instance, because it has no value |

Only the heartbeat alarm finds a stopped Dragon. The two platform alarms then stay `OK`, so `OK` does not prove that Dragon runs. If the heartbeat alarm starts, examine the instance state in the OCI Console first. Then examine the network and the collector.

## Costs

These projections are for a 31-day month with two filesystems. The [prices](https://www.oracle.com/cloud/price-list/) are from December 24, 2026.

| Item | Projection | Free each month | Price after that |
| --- | --- | --- | --- |
| Ingested data points | 6.8 million for about 28 streams | 500 million | USD 0.0025 per million |
| Data points that the new alarms retrieve | 30.3 million at most | 1 billion | USD 0.0015 per million |
| Emails, one critical alarm active all month | 744 | 1,000 | USD 0.02 per 1,000 |
| Emails, all critical alarms active all month | 7,440 | 1,000 | USD 0.02 per 1,000, about USD 0.13 in total |

The retrieval value uses the [OCI formula](https://docs.oracle.com/en-us/iaas/Content/Monitoring/Concepts/monitoringoverview.htm), interval multiplied by duration. The alarms analyze 113 stream minutes in each evaluation, with six data points in each minute at most. The two platform alarms use 15 of these stream minutes.

Normal operation costs nothing. More than one critical alarm that stays active for weeks can exceed the email allowance. The heartbeat alarm sends about 72 emails for each outage at most, because of the three-day limit. The 15 alarms and the two test alarms are below the [limit of 50 alarms](https://docs.oracle.com/en-us/iaas/Content/General/service-limits/default.htm) in a region.

## Rollout

Hourly emails for critical alarms and the live email tests are approved. Get approval again only for a change outside this plan or a change that adds costs.

Change a switch through its default value in `dragon-alarms.tf`, commit it, and examine the plan before you apply it. Stop if a plan destroys or replaces a resource that the step does not name.

1. **Create the alarms.** Keep both switches `false`. The plan adds 15 disabled alarms and does not change the four old alarms.
2. **Verify the data.** Start the collector. In Metrics Explorer, run each query from `dragon-alarms.tf` without its threshold or `absent(3d)`. Use `mean()` for the heartbeat. Each query must return one stream, or one for each filesystem. For the two platform metrics, set the resolution to one minute and examine 24 hours. The raw data has gaps, but the five-minute query must return a value for each minute while Dragon runs. If it does not, change the interval before you continue.
3. **Test the emails.** Follow the [email test](#email-test).
4. **Enable the alarms.** Set `dragon_alarms_enabled = true`. The plan changes only `is_enabled` on 15 alarms. Then follow the [heartbeat test](#heartbeat-test).
5. **Cut over.** When all tests pass, remove the four old alarms from `monitoring.tf` and their check from the tests in a separate commit. Keep the topic, the subscription and `dragon_metrics`. The plan must destroy exactly four alarms.
6. **Review.** Examine the thresholds after seven days of normal operation.

The [dashboard](dashboard.md) is a separate change. It includes CPU, memory, pressure, disk, network and collector health.

### Email test

This test uses the metric `CollectorTest`. It puts no load on Dragon and changes no real alarm. It sends about nine emails.

1. Set `dragon_test_alarms_enabled = true` and apply. The plan adds two alarms. Wait five minutes, because OCI can need this time to update an alarm.
2. On Dragon, define this function in Bash. It needs `curl`, `jq` and the OCI CLI. It sends one value each minute. `ATOMIC` makes the command fail if OCI rejects the value.

   ```bash
   send_test() { # value, minutes
     local instance
     instance=$(curl -sf -H 'Authorization: Bearer Oracle' http://169.254.169.254/opc/v2/instance/) || return 1
     for _ in $(seq "$2"); do
       oci monitoring metric-data post --auth instance_principal --batch-atomicity ATOMIC \
         --endpoint https://telemetry-ingestion.ap-singapore-1.oraclecloud.com \
         --metric-data "$(jq -c --argjson value "$1" '[{
           namespace: "linux_host", compartmentId, name: "CollectorTest",
           dimensions: {resourceId: .id},
           datapoints: [{timestamp: (now | todate), value: $value}]
         }]' <<<"$instance")" || return 1
       sleep $((60 - $(date +%s) % 60)) # Start of the next minute, so that no minute is empty.
     done
   }
   ```

3. Run these commands in one shell, one after the other and without a pause. Compare the emails.

   Do not run two commands at the same time, and do not change the dimensions. All values must go to one stream that has only `resourceId`. A second stream can hide the value 0, because the alarms use the maximum value.

   | Command | Expected result |
   | --- | --- |
   | `send_test 1 10` | One warning email |
   | `send_test 2 75` | One critical email, then one repeat after an hour. The warning does not repeat. |
   | `send_test 0 10` | One `FIRING_TO_OK` email for each alarm |
   | `send_test 2 10` | One email for each alarm |
   | Send nothing for 20 minutes | One `RESET` email for each alarm, and no `FIRING_TO_OK` email |

4. Set `dragon_test_alarms_enabled = false` and apply. The plan destroys only the two test alarms.

### Heartbeat test

1. Stop only the collector with `sudo systemctl stop oci-metrics`.
2. Wait about eight minutes. `dragon-heartbeat-critical` must send one email. The two platform alarms must stay `OK`.
3. Start the collector with `sudo systemctl start oci-metrics`. One `FIRING_TO_OK` email must arrive.

### Results

Record the time, alarm name, type and delivery delay of each email here. Remove OCIDs, email addresses and links to alarms.

All times are on December 24, 2026, in UTC.

| Rollout step | Result |
| --- | --- |
| 1. Create the alarms | Passed. The apply added 15 disabled alarms. |
| 2. Verify the data | Passed. For each of the two platform metrics, the five-minute query returned a value for 1,441 of 1,441 minutes. |
| 3. Test the emails | Passed. OCI accepted all 105 test values. All nine expected emails arrived. The apply after the test removed only the two test alarms. |
| 4. Enable the alarms | Passed. The apply ran from 03:07:22 to 03:07:25. It enabled the 15 alarms and changed nothing else. The [heartbeat test](#heartbeat-test-results) passed. |
| 5. Cut over | Passed. The cutover was complete at 09:42:10. The apply removed the four old alarms and changed nothing else. See the [cutover results](#cutover-results). |

#### Email test results

The alarm time is the time in the email subject, which has no seconds. The delay is the time from the alarm time to the arrival in the mailbox.

| Alarm | Type | Alarm time | Arrival | Delay |
| --- | --- | --- | --- | --- |
| `dragon-test-warning` | `OK_TO_FIRING` | 00:58 | 01:01:20 | 3 min 20 s |
| `dragon-test-critical` | `OK_TO_FIRING` | 01:07 | 01:10:05 | 3 min 5 s |
| `dragon-test-critical` | `REPEAT` | 02:07 | 02:10:03 | 3 min 3 s |
| `dragon-test-critical` | `FIRING_TO_OK` | 02:22 | 02:25:03 | 3 min 3 s |
| `dragon-test-warning` | `FIRING_TO_OK` | 02:22 | 02:25:33 | 3 min 33 s |
| `dragon-test-critical` | `OK_TO_FIRING` | 02:32 | 02:35:05 | 3 min 5 s |
| `dragon-test-warning` | `OK_TO_FIRING` | 02:32 | 02:35:30 | 3 min 30 s |
| `dragon-test-critical` | `RESET` | 02:51 | 02:54:04 | 3 min 4 s |
| `dragon-test-warning` | `RESET` | 02:51 | 02:54:39 | 3 min 39 s |

The warning did not repeat. The test values stopped at 02:42, and the `RESET` emails arrived about 12 minutes later.

#### Heartbeat test results

Only the collector stopped. A safety timer was set before the stop to start the collector again if the test failed. The timer was not necessary and was removed.

| Time | Event |
| --- | --- |
| 09:23:27 | The collector stopped. |
| 09:26 | Alarm time of `dragon-heartbeat-critical` |
| 09:29:15 | OCI showed the alarm as `FIRING`. |
| 09:29:16 | The `OK_TO_FIRING` email arrived, 3 min 16 s after the alarm time. |
| 09:29:32 | The collector was started manually, after the alarm started. |
| 09:31 | First new heartbeat |
| 09:34:11 | OCI showed the alarm as `OK`. |
| 09:34:12 | The `FIRING_TO_OK` email arrived. |

The heartbeat has no values from 09:24 through 09:30. This gap is expected, because the collector never sends an old heartbeat again. The two platform alarms stayed `OK` during the full test. After the test, the collector sent data again and all 19 alarms were healthy: the 15 new alarms and the four old alarms.

#### Cutover results

| Time | Event |
| --- | --- |
| 09:41:35 | Start of the checks before the apply. All 19 alarms were enabled and `OK`. No test alarm existed. The one email subscription was active, and the dashboard check passed. |
| 09:42:07 | The apply of the examined plan started. The plan destroyed exactly four alarms and had no other change. |
| 09:42:10 | OCI deleted `alarm-cpu-high`, `alarm-memory-high`, `alarm-disk-high` and `alarm-instance-down`. The apply ended. |
| 09:42:36 | End of the checks after the apply. |

After the apply, the 15 new alarms had the same OCIDs and were enabled and `OK`. The topic and the subscription did not change. No other resource in the OpenTofu state changed. A new plan showed no changes, and the dashboard check passed.

### Rollback

The cutover is complete. To restore the old alarms, always revert the cutover commit first. If you restore them without this revert, the next apply destroys them again. The cutover commit is `5322639`, `refactor(oci): remove the four old alarms`. The revert does not change the [dashboard](dashboard.md).

- **To restore the old alarms:**
  1. Revert the cutover commit. Do not change a switch. The plan must add exactly four alarms and change nothing else. Then apply. OpenTofu creates the old alarms with new OCIDs and no history.
  2. In the OCI Console, make sure that the four alarms are enabled and use the existing topic.
  3. Only if the new alarms are the problem, set `dragon_alarms_enabled = false`. The plan must change only `is_enabled` on the 15 new alarms. Then apply. Without the new alarms, no alarm finds a stopped collector or the value 1 in the platform metrics.
- **To stop emails immediately:** Suppress the alarm in the OCI Console. Do not delete the topic or the subscription, because a new subscription needs a new confirmation.
