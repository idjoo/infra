#!/usr/bin/env bash
# Offline tests for console-dashboard.sh. They use fake-oci.sh, so they need no credentials and change nothing in OCI.
# Run them with: bash tests/console-dashboard-test.sh
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
work=$(mktemp -d)
echo "Test files: $work"

mkdir "$work/bin"
# Bash runs the fake command, because its file has no execute permission.
printf '#!/usr/bin/env bash\nexec bash %q "$@"\n' "$here/fake-oci.sh" >"$work/bin/oci"
chmod +x "$work/bin/oci"
export PATH="$work/bin:$PATH"

foreign_group='{"id": "group-foreign", "display-name": "Homelab", "description": "", "lifecycle-state": "ACTIVE", "freeform-tags": {}}'
foreign_dashboard='{"id": "dashboard-foreign", "group": "group-foreign", "display-name": "Dragon", "description": "", "lifecycle-state": "ACTIVE", "freeform-tags": {}, "widgets": [], "config": {}}'
failures=0

start() { # name
  test_name=$1
  export FAKE_OCI="$work/${1// /-}"
  mkdir "$FAKE_OCI"
  : >"$FAKE_OCI/changes"
  # A group and a dashboard with the same names, but without the tag, belong to a person.
  jq -n --argjson group "$foreign_group" --argjson dashboard "$foreign_dashboard" \
    '{next: 1, groups: [$group], dashboards: [$dashboard]}' >"$FAKE_OCI/state.json"
}

run() { # command, title of the chart
  DASHBOARD=$(jq -n --arg title "${2:-CPU}" '{
    profile: "DEFAULT", region: "ap-singapore-1", compartmentId: "compartment", tag: "dragon",
    group: {displayName: "Homelab", description: "Group"},
    dashboard: {displayName: "Dragon", description: "Dashboard", config: {}, widgets: [{id: "cpu", title: $title}]}
  }') bash "$here/../console-dashboard.sh" "$1" >"$FAKE_OCI/output" 2>&1
}

state() { # filter
  jq -c "$1" "$FAKE_OCI/state.json"
}

expect() { # expected, actual
  if [[ $1 == "$2" ]]; then
    echo "pass: $test_name"
  else
    echo "FAIL: $test_name"
    printf '  expected: %s\n  actual:   %s\n' "$1" "$2"
    sed 's/^/  output:   /' "$FAKE_OCI/output"
    failures=$((failures + 1))
  fi
}

changes() { paste -sd ' ' "$FAKE_OCI/changes"; }
status() { if "$@"; then echo 0; else echo "$?"; fi; }

start "apply creates one group and one dashboard"
run apply || true
expect '["group-1","Homelab",{"opentofu":"dragon"},"dashboard-2","Dragon",{"opentofu":"dragon"},[{"id":"cpu","title":"CPU"}]]' \
  "$(state '[(.groups[1] | .id, .["display-name"], .["freeform-tags"]), (.dashboards[1] | .id, .["display-name"], .["freeform-tags"], .widgets)]')"

start "a second apply changes nothing"
run apply && run apply || true
expect "create create-dashboard-v1" "$(changes)"

start "new content updates the same dashboard"
run apply CPU && run apply Memory || true
expect '[["dashboard-foreign",null],["dashboard-2","Memory"]] create create-dashboard-v1 update-dashboard-v1' \
  "$(state '[.dashboards[] | [.id, .widgets[0].title]]') $(changes)"

start "check accepts the planned content"
run apply || true
expect 0 "$(status run check)"

start "check finds a manual change and apply repairs it"
run apply || true
jq '.dashboards[1].widgets[0].title = "Edited"' "$FAKE_OCI/state.json" >"$FAKE_OCI/edited" && mv "$FAKE_OCI/edited" "$FAKE_OCI/state.json"
drift=$(status run check)
shown=$(grep -c Edited "$FAKE_OCI/output" || true)
run apply || true
expect "1 1 0" "$drift $shown $(status run check)"

start "check finds a deleted dashboard and changes nothing"
drift=$(status run check)
expect "1 " "$drift $(changes)"

start "delete removes only the tagged dashboard and group"
run apply && run delete || true
expect '["group-foreign","dashboard-foreign"] create create-dashboard-v1 delete delete' "$(state '[(.groups + .dashboards)[].id]') $(changes)"

start "a second delete succeeds"
run apply && run delete || true
expect 0 "$(status run delete)"

start "delete keeps a group that contains a different dashboard"
run apply || true
jq '.dashboards[0].group = "group-1"' "$FAKE_OCI/state.json" >"$FAKE_OCI/edited" && mv "$FAKE_OCI/edited" "$FAKE_OCI/state.json"
run delete || true
expect '["group-foreign","group-1","dashboard-foreign"]' "$(state '[(.groups + .dashboards)[].id]')"

start "two dashboards with the tag stop the script"
run apply || true
jq '.dashboards += [.dashboards[1] + {id: "dashboard-copy"}]' "$FAKE_OCI/state.json" >"$FAKE_OCI/edited" && mv "$FAKE_OCI/edited" "$FAKE_OCI/state.json"
: >"$FAKE_OCI/changes"
expect "1 1 1 " "$(status run apply Memory) $(status run check) $(status run delete) $(changes)"

start "a failed list request creates nothing"
echo list-dashboard-groups >"$FAKE_OCI/fail"
expect "1 1 " "$(status run apply) $(status run delete) $(changes)"

start "apply continues after a failed create"
echo create-dashboard-v1 >"$FAKE_OCI/fail"
first=$(status run apply)
: >"$FAKE_OCI/fail"
second=$(status run apply)
expect "1 0 create create-dashboard-v1" "$first $second $(changes)"

((failures == 0)) || { echo "$failures failed"; exit 1; }
echo "All tests passed."
