# Dragon monitoring plan

Use OpenTofu to manage Dragon's OCI alarms and dashboard in this repository. Keep generic OpenTofu examples in the public collector repository. Check the free allowances before deployment. Obtain approval before any change that adds recurring costs.

## Collector permissions

`collector-iam.tf` creates a dynamic group that contains only Dragon. Its policy grants `METRIC_WRITE` in the `homelab` compartment for the `linux_host` namespace. It grants no access to read or list metrics or to list other resources. IAM cannot restrict the dimensions that Dragon sends.

Run the offline tests with `tofu test` in `clouds/oci`. The tests use mock providers and read no state.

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
