#!/usr/bin/env bash
# A stand-in for the OCI CLI. It keeps groups and dashboards in $FAKE_OCI/state.json and calls no network.
# It writes each change to $FAKE_OCI/changes. To make a command fail, put its name in $FAKE_OCI/fail.
set -euo pipefail

state=$FAKE_OCI/state.json
[[ $1 == dashboard-service ]] || { echo "unexpected service: $1" >&2; exit 2; }
kind=$2
command=$3
shift 3

declare -A option=()
while (($#)); do
  case $1 in
    --all | --force) shift ;;
    --*) option[${1#--}]=$2; shift 2 ;;
    *) echo "unexpected argument: $1" >&2; exit 2 ;;
  esac
done

if [[ -f $FAKE_OCI/fail && $(<"$FAKE_OCI/fail") == "$command" ]]; then
  echo "ServiceError: 500" >&2
  exit 1
fi

change() { # filter, jq arguments
  jq "${@:2}" "$1" "$state" >"$state.new"
  mv "$state.new" "$state"
  echo "$command" >>"$FAKE_OCI/changes"
}

show() { # id
  jq --arg id "$1" '{data: (.groups + .dashboards)[] | select(.id == $id), etag: "etag-\($id)"}' "$state"
}

input='{}'
[[ -z ${option[from-json]:-} ]] || input=${option[from-json]}
fields='{"display-name": $in.displayName, description: $in.description}
  + (if $in | has("freeformTags") then {"freeform-tags": $in.freeformTags} else {} end)
  + (if $in | has("widgets") then {widgets: $in.widgets, config: $in.config} else {} end)'

case "$kind $command" in
  "dashboard-group list-dashboard-groups")
    [[ -n ${option[compartment-id]} ]]
    jq '{data: {items: .groups}}' "$state"
    ;;
  "dashboard list-dashboards")
    jq --arg group "${option[dashboard-group-id]}" '{data: {items: [.dashboards[] | select(.group == $group) | del(.widgets, .config)]}}' "$state"
    ;;
  "dashboard-group get") show "${option[dashboard-group-id]}" ;;
  "dashboard get") show "${option[dashboard-id]}" ;;
  "dashboard-group create")
    id=group-$(jq '.next' "$state")
    change ".next += 1 | .groups += [{id: \$id, \"lifecycle-state\": \"ACTIVE\"} + $fields]" --arg id "$id" --argjson in "$input"
    show "$id"
    ;;
  "dashboard create-dashboard-v1")
    id=dashboard-$(jq '.next' "$state")
    change ".next += 1 | .dashboards += [{id: \$id, group: \$group, \"lifecycle-state\": \"ACTIVE\"} + $fields]" --arg id "$id" --arg group "${option[dashboard-group-id]}" --argjson in "$input"
    show "$id"
    ;;
  "dashboard-group update" | "dashboard update-dashboard-v1")
    id=${option[$kind-id]}
    [[ ${option[if-match]} == "etag-$id" ]]
    change "(.groups[], .dashboards[] | select(.id == \$id)) += ($fields)" --arg id "$id" --argjson in "$input"
    show "$id"
    ;;
  "dashboard-group delete" | "dashboard delete")
    id=${option[$kind-id]}
    change '.groups |= map(select(.id != $id)) | .dashboards |= map(select(.id != $id))' --arg id "$id"
    ;;
  *)
    echo "unexpected command: $kind $command" >&2
    exit 2
    ;;
esac
