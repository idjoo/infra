# Dragon monitoring plan

Use OpenTofu to manage Dragon's OCI alarms and dashboard in this repository. Keep generic OpenTofu examples in the public collector repository. Check the free allowances before deployment. Obtain approval before any change that adds recurring costs.

## Initial alarm conditions

| Signal | Warning | Critical |
| --- | --- | --- |
| CPU utilization | Above 80% for 5 min | Above 95% for 3 min |
| Available RAM | Below 5 GiB for 3 min | Below 2 GiB for 1 min |
| Full memory pressure | Above 10% for 2 min | Above 30% for 1 min |
| Full I/O pressure | Above 20% for 5 min | Above 50% for 2 min |
| Filesystem utilization | Above 85% for 10 min | Above 95% for 5 min |
| Out-of-memory kills | Off | Any new kill |
| Missing heartbeat | Off | 3 min without a heartbeat |
| Instance inaccessible | Off | 2 min |
| OCI infrastructure failure | Off | 1 min |
| Dropped samples | Any new drop | Off |

Use the [minimum OCI evaluation delay](https://docs.oracle.com/en-us/iaas/tools/terraform-provider-oci/latest/docs/r/monitoring_alarm.html) of three minutes. This delay is separate from the condition duration and email delivery time.

## Email notifications

Use the existing OCI topic and email subscription. Send one email when a warning starts. Send an email when a critical alarm starts and every hour while it remains active. Send one recovery email when the condition clears. An alarm reset due to missing data does not confirm recovery.

## Rollout

1. Verify metric ingestion and the replacement alarms before removing the old alarms through OpenTofu.
2. Include CPU, memory, pressure, disk, network and collector health in the dashboard.
3. Review the thresholds after seven days of normal operation.
