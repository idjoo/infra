#!/usr/bin/env bash
# Manages one OCI Console dashboard and its group with the OCI CLI (dashboard.md).
# Usage: DASHBOARD=<JSON from dragon-dashboard.tf> console-dashboard.sh apply|check|delete
#
#   apply   Create the dashboard, or update it in place. Change nothing if it is correct.
#   check   Compare the dashboard with the plan. Change nothing. Exit with 1 if they differ.
#   delete  Delete the dashboard. Then delete the group if it is empty.
#
# The script finds its resources through the tag "opentofu". It never changes a resource without this tag.
set -euo pipefail
shopt -s inherit_errexit

fail() {
  echo "console-dashboard: $*" >&2
  exit 1
}

for tool in oci jq; do
  command -v "$tool" >/dev/null || fail "install $tool first"
done

wanted() { # jq arguments
  jq "$@" <<<"${DASHBOARD:?Set DASHBOARD to the JSON from dragon-dashboard.tf}"
}

compartment=$(wanted -er .compartmentId)
profile=$(wanted -er .profile)
region=$(wanted -er .region)
tags=$(wanted -ec '{opentofu: (.tag | strings)}')

dashboards() { # kind, command, options
  oci dashboard-service "$@" --profile "$profile" --region "$region"
}

# Prints the OCID of the resource with the tag, or nothing. More than one match is an error.
find_tagged() { # kind, list command, options
  local ids
  ids=$(dashboards "$@" --all | jq -r --argjson tags "$tags" '
    .data.items[]?
    | select(.["lifecycle-state"] | IN("DELETING", "DELETED", "FAILED") | not)
    | select(.["freeform-tags"].opentofu == $tags.opentofu)
    | .id')
  [[ $ids != *$'\n'* ]] || fail "more than one $1 has the tag $tags. Delete the wrong one in the Console"
  echo "$ids"
}

find_group() {
  find_tagged dashboard-group list-dashboard-groups --compartment-id "$compartment"
}

find_dashboard() { # group
  find_tagged dashboard list-dashboards --dashboard-group-id "$1"
}

# Prints the managed fields of a response from OCI in the format of the plan.
managed_fields() {
  jq -S '.data
    | {displayName: .["display-name"], description}
      + (if has("widgets") then {config: (.config // {}), widgets} else {} end)'
}

update() { # kind, update command, OCID, planned fields
  local response etag
  response=$(dashboards "$1" get "--$1-id" "$3")
  if [[ $(managed_fields <<<"$response") == "$4" ]]; then
    echo "The $1 is correct."
    return
  fi
  # OCI rejects the update if a person changed the resource after this read.
  etag=$(jq -er .etag <<<"$response")
  dashboards "$1" "$2" "--$1-id" "$3" --if-match "$etag" --from-json "$4" --force --wait-for-state ACTIVE >/dev/null
  echo "Updated the $1."
}

apply() {
  local group dashboard planned
  planned=$(wanted -eS .group)
  group=$(find_group)
  if [[ -z $group ]]; then
    group=$(dashboards dashboard-group create --compartment-id "$compartment" --wait-for-state ACTIVE \
      --from-json "$(jq -c --argjson tags "$tags" '. + {freeformTags: $tags}' <<<"$planned")" | jq -er .data.id)
    echo "Created the dashboard-group."
  else
    update dashboard-group update "$group" "$planned"
  fi

  planned=$(wanted -eS .dashboard)
  dashboard=$(find_dashboard "$group")
  if [[ -z $dashboard ]]; then
    dashboards dashboard create-dashboard-v1 --dashboard-group-id "$group" --wait-for-state ACTIVE \
      --from-json "$(jq -c --argjson tags "$tags" '. + {freeformTags: $tags}' <<<"$planned")" >/dev/null
    echo "Created the dashboard."
  else
    update dashboard update-dashboard-v1 "$dashboard" "$planned"
  fi
}

check() {
  local group dashboard planned live
  group=$(find_group)
  [[ -n $group ]] || fail "the group does not exist"
  dashboard=$(find_dashboard "$group")
  [[ -n $dashboard ]] || fail "the dashboard does not exist"

  planned=$(wanted -eS '{group, dashboard}')
  live=$(jq -nS --argjson group "$(dashboards dashboard-group get --dashboard-group-id "$group" | managed_fields)" \
    --argjson dashboard "$(dashboards dashboard get --dashboard-id "$dashboard" | managed_fields)" '{$group, $dashboard}')
  if [[ $live != "$planned" ]]; then
    diff -u --label planned --label live <(echo "$planned") <(echo "$live") || true
    fail "the dashboard is different from the plan"
  fi
  echo "The dashboard is correct."
}

delete() {
  local group dashboard others
  group=$(find_group)
  if [[ -z $group ]]; then
    echo "The group does not exist."
    return
  fi
  dashboard=$(find_dashboard "$group")
  if [[ -n $dashboard ]]; then
    dashboards dashboard delete --dashboard-id "$dashboard" --force --wait-for-state DELETED >/dev/null
    echo "Deleted the dashboard."
  fi

  others=$(dashboards dashboard list-dashboards --dashboard-group-id "$group" --all |
    jq '[.data.items[]? | select(.["lifecycle-state"] | IN("DELETING", "DELETED") | not)] | length')
  if ((others > 0)); then
    echo "Kept the group, because it contains a different dashboard."
    return
  fi
  dashboards dashboard-group delete --dashboard-group-id "$group" --force --wait-for-state DELETED >/dev/null
  echo "Deleted the group."
}

case ${1:-} in
  apply | check | delete) "$1" ;;
  *) fail "use apply, check or delete" ;;
esac
