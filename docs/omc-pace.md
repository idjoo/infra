# Quota pace

## Account readings

Calculate the expected remaining percentage for each account. Divide the time until reset by the duration of the quota window and multiply by 100. Put the pace marker at this percentage on the account bar.

Subtract the expected percentage from the actual remaining percentage. Use the full precision of the readings to select the status.

| Difference in percentage points | Status |
| --- | --- |
| Less than −5 | Ahead of pace |
| −5 to +5 inclusive | On pace |
| More than +5 | Under pace |

If a required value is missing, show the available readings and “Pace unavailable”. Omit the marker.

## Provider readings

Group accounts by provider and quota pool. Keep session, weekly, and model limits separate. Give each account equal weight. Calculate the expected percentage for each account from its own reset time. Compare the mean actual percentage with the mean expected percentage.

For example, two weekly accounts with 74% and 88% remaining have an average of 81%. If the second account resets first, its remaining quota increases by 12 percentage points. The provider average increases by 6 percentage points to 87% if neither account uses more quota. Show the increase and the time until that reset.

## Reading status

Read stored quota data from Oh My CPA every 60 seconds while the page is visible. Pause requests when the page is hidden. Update countdowns locally. Leave provider requests to Oh My CPA.

| Condition | Display and calculation |
| --- | --- |
| Disabled account | Exclude the account from averages. |
| Authentication required | Show the error and exclude the account from averages. |
| Temporary cooldown | Include the account if the quota reading is valid. |
| Exhausted quota | Include 0% until the reset. |
| Failed refresh before reset | Mark the last reading as stale and show the time of the last successful update. |
| Reset time reached without a new reading | Show “Awaiting refresh”. Do not assume the account has recovered. |

## Pace page

Use one column on phones and multiple columns when space permits. Each provider card contains a segmented bar for each quota pool. Show a pace marker for each account with sufficient data.

Use the account display name from Oh My CPA. If it is absent, use a masked email address. If neither is available, use an account number.

Let users filter by provider, account, and quota window. Save the selections in the browser. Follow the Oh My CPA language setting for English and Simplified Chinese. Use English for other languages.

## First release

Build and test Linux packages for ARM64 and AMD64. See [the plugin decision](adr/0002-maintain-quota-pace-as-a-plugin.md) for repository ownership and installation.

## Partial readings and resets

Use the same accounts for the actual and expected averages. Show how many accounts contributed when some readings are incomplete. Include stale readings until reset. Combine the recovery amounts for all accounts that reset at the same time.

## Release process

A version tag on Gitea starts the Woodpecker workflow. Run tests, build both packages, generate checksums, publish the GitHub release, and update the registry. Verify installation through the Store before requesting approval to submit the community entry.
