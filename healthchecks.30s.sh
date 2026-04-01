#!/usr/bin/env bash

# <swiftbar.hideAbout>true</swiftbar.hideAbout>
# <swiftbar.hideRunInTerminal>true</swiftbar.hideRunInTerminal>
# <swiftbar.hideSwiftBar>true</swiftbar.hideSwiftBar>
# <swiftbar.hideDisablePlugin>true</swiftbar.hideDisablePlugin>

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Resolve symlinks so config.json is found next to the real script
if [[ -L "${BASH_SOURCE[0]}" ]]; then
  SCRIPT_DIR="$(cd "$(dirname "$(readlink "${BASH_SOURCE[0]}")")" && pwd)"
fi
CONFIG_FILE="${SCRIPT_DIR}/config.json"
CACHE_DIR="${TMPDIR:-/tmp}/healthchecks-swiftbar"
CACHE_TTL=25  # seconds — slightly less than the 30s refresh

mkdir -p "$CACHE_DIR"

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

fetch_project() {
  local url="$1" key="$2" cache_key="$3"
  local cache_file="${CACHE_DIR}/${cache_key}.json"

  # Use cache if fresh enough
  if [[ -f "$cache_file" ]]; then
    local age=$(( $(date +%s) - $(stat -f %m "$cache_file") ))
    if (( age < CACHE_TTL )); then
      cat "$cache_file"
      return
    fi
  fi

  local response
  response=$(curl -sf --max-time 10 \
    -H "X-Api-Key: ${key}" \
    "${url}/api/v1/checks/" 2>/dev/null) || true

  if [[ -n "$response" ]]; then
    echo "$response" > "$cache_file"
    echo "$response"
  elif [[ -f "$cache_file" ]]; then
    cat "$cache_file"
  else
    echo '{"checks":[]}'
  fi
}


# ---------------------------------------------------------------------------
# Gather data
# ---------------------------------------------------------------------------

if [[ ! -f "$CONFIG_FILE" ]]; then
  echo "⚠️ No config"
  echo "---"
  echo "Config file not found | color=red"
  echo "${CONFIG_FILE}"
  exit 0
fi

num_instances=$(jq '.instances | length' "$CONFIG_FILE")

declare -a fail_lines=()
declare -a ok_lines=()
total_failures=0

for (( i=0; i<num_instances; i++ )); do
  instance_name=$(jq -r ".instances[$i].name" "$CONFIG_FILE")
  instance_url=$(jq -r ".instances[$i].url" "$CONFIG_FILE")
  num_projects=$(jq ".instances[$i].projects | length" "$CONFIG_FILE")

  for (( p=0; p<num_projects; p++ )); do
    project_name=$(jq -r ".instances[$i].projects[$p].name" "$CONFIG_FILE")
    project_key=$(jq -r ".instances[$i].projects[$p].key" "$CONFIG_FILE")
    project_slug=$(jq -r ".instances[$i].projects[$p].slug // \"\"" "$CONFIG_FILE")

    if [[ "$project_key" == "READ_ONLY_API_KEY" ]]; then
      continue
    fi

    cache_key="${instance_name//[^a-zA-Z0-9]/_}_${project_name//[^a-zA-Z0-9]/_}"
    data=$(fetch_project "$instance_url" "$project_key" "$cache_key")

    # Extract failing checks (down or grace)
    failing=$(echo "$data" | jq -r '
      [.checks[] | select(.status == "down" or .status == "grace")] |
      .[] | "\(.name)\t\(.status)\t\(.ping_url // "")"
    ' 2>/dev/null) || failing=""

    total_checks=$(echo "$data" | jq '.checks | length' 2>/dev/null) || total_checks=0

    # Build check URL: use UUID from ping_url (read-write key) or fall back to project page
    if [[ -n "$project_slug" ]]; then
      project_url="${instance_url}/projects/${project_slug}/checks/"
    else
      project_url="${instance_url}/"
    fi

    if [[ -n "$failing" ]]; then
      while IFS=$'\t' read -r check_name check_status ping_url; do
        if [[ -n "$ping_url" && "$ping_url" != "null" ]]; then
          check_uuid=$(echo "$ping_url" | awk -F/ '{print $(NF-1)}')
          check_url="${instance_url}/checks/${check_uuid}/details/"
        else
          check_url="$project_url"
        fi
        status_upper=$(echo "$check_status" | tr '[:lower:]' '[:upper:]')
        fail_lines+=("${instance_name}|${project_name}|${check_name} (${status_upper})|${check_url}")
        total_failures=$((total_failures + 1))
      done <<< "$failing"
    fi

    ok_lines+=("${instance_name}|${instance_url}|${project_name}|${total_checks}|${project_slug}")
  done
done

# ---------------------------------------------------------------------------
# Render SwiftBar output
# ---------------------------------------------------------------------------

FONT="font=SFMono-Regular size=13"
HEADER_FONT="font=SFMono-Bold size=13"

if (( total_failures > 0 )); then
  echo "🔴 ${total_failures}"
  echo "---"

  current_instance=""
  current_project=""

  IFS=$'\n' sorted_fails=($(printf '%s\n' "${fail_lines[@]}" | sort))
  unset IFS

  for line in "${sorted_fails[@]}"; do
    IFS='|' read -r inst proj check url <<< "$line"

    if [[ "$inst" != "$current_instance" ]]; then
      current_instance="$inst"
      current_project=""
      echo "${inst} | ${HEADER_FONT}"
    fi

    if [[ "$proj" != "$current_project" ]]; then
      current_project="$proj"
      echo "--${proj} | ${FONT} color=#999999"
    fi

    echo "--${check} | ${FONT} color=red href=${url}"
  done

  echo "---"

  # Dashboard links
  seen_instances=""
  for line in "${ok_lines[@]}"; do
    IFS='|' read -r inst inst_url proj total slug <<< "$line"
    if [[ "$seen_instances" != *"|${inst}|"* ]]; then
      echo "Open ${inst} Dashboard | href=${inst_url}/ ${FONT}"
      seen_instances="${seen_instances}|${inst}|"
    fi
  done

else
  echo "🟢"
  echo "---"

  current_instance=""

  for line in "${ok_lines[@]}"; do
    IFS='|' read -r inst inst_url proj total slug <<< "$line"

    if [[ "$inst" != "$current_instance" ]]; then
      current_instance="$inst"
      echo "${inst} | ${HEADER_FONT} href=${inst_url}/"
    fi

    if [[ -n "$slug" ]]; then
      echo "--${proj} (${total} checks) | ${FONT} href=${inst_url}/projects/${slug}/checks/"
    else
      echo "--${proj} (${total} checks) | ${FONT} href=${inst_url}/"
    fi
  done
fi

echo "---"
echo "Refresh | refresh=true ${FONT}"
