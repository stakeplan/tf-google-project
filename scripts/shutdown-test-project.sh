#!/usr/bin/env bash
# Shut down test projects by removing Cloud Storage bucket-lock liens and
# requesting project deletion. Deletion moves the project to DELETE_REQUESTED.
# A locked audit bucket cannot be deleted while retained objects are in it, so
# this does not try to empty the bucket. Project deletion is what removes it.

set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"

id_pattern='^stakeplan-test-project-[0-9a-f]{4}$'
display_name='test-project'
folder_id="${GCP_FOLDER_ID:-${TF_VAR_folder_id:-}}"
folder_id="${folder_id#folders/}"
recorded="${root}/tests/.run/project_id"

if ! command -v curl >/dev/null || ! command -v jq >/dev/null || ! command -v gcloud >/dev/null; then
  if [[ -f "$recorded" ]]; then
    echo "curl, jq, and gcloud are required to shut down $(cat "$recorded")." >&2
    exit 1
  fi
  echo "No recorded test project, and curl, jq, or gcloud is unavailable."
  exit 0
fi

access_token() {
  local token=""
  if [[ -n "${CLOUDSDK_AUTH_ACCESS_TOKEN:-}" ]]; then
    printf '%s' "$CLOUDSDK_AUTH_ACCESS_TOKEN"
    return
  fi
  if token="$(gcloud auth application-default print-access-token 2>/dev/null)"; then
    printf '%s' "$token"
    return
  fi
  gcloud auth print-access-token
}

if ! token="$(access_token 2>/dev/null)"; then
  if [[ -f "$recorded" ]]; then
    echo "Could not obtain a Google Cloud access token to shut down the test project." >&2
    exit 1
  fi
  echo "No recorded test project, and Google Cloud credentials are unavailable."
  exit 0
fi
token="${token//$'\n'/}"

workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT

curl_api() {
  local method="$1"
  local url="$2"
  local body_file="$3"
  local -a headers=(-H "Authorization: Bearer ${token}" -H "Accept: application/json")
  if [[ -n "${GCP_PROJECT_ID:-}" ]]; then
    headers+=(-H "X-Goog-User-Project: ${GCP_PROJECT_ID}")
  fi
  curl -sS -o "$body_file" -w '%{http_code}' -X "$method" "${headers[@]}" "$url"
}

shutdown_project() {
  local project_id="$1"
  local code state name parent_type parent_id

  code="$(curl_api GET "https://cloudresourcemanager.googleapis.com/v1/projects/${project_id}" "$workdir/project.json")"
  if [[ "$code" == "404" ]]; then
    echo "Project ${project_id} is already gone."
    return 0
  fi
  if [[ "$code" != "200" ]]; then
    echo "Reading project ${project_id} failed (${code}): $(cat "$workdir/project.json")" >&2
    return 1
  fi

  state="$(jq -r '.lifecycleState // empty' "$workdir/project.json")"
  if [[ "$state" == "DELETE_REQUESTED" || "$state" == "DELETE_IN_PROGRESS" ]]; then
    echo "Project ${project_id} is already ${state}."
    return 0
  fi

  name="$(jq -r '.name // empty' "$workdir/project.json")"
  parent_type="$(jq -r '.parent.type // empty' "$workdir/project.json")"
  parent_id="$(jq -r '.parent.id // empty' "$workdir/project.json")"
  if [[ ! "$project_id" =~ $id_pattern || "$name" != "$display_name" ]]; then
    echo "Refusing to delete ${project_id}: display name is \"${name}\". Test projects are named ${display_name} and use a project id of stakeplan-test-project- plus four hex digits." >&2
    return 1
  fi
  if [[ -n "$folder_id" && ("$parent_type" != "folder" || "$parent_id" != "$folder_id") ]]; then
    echo "Refusing to delete ${project_id}: it is in ${parent_type} ${parent_id}, not folder ${folder_id}." >&2
    return 1
  fi

  PROJECT_ID="$project_id" bash "${root}/scripts/release-liens.sh"

  code="$(curl_api POST "https://cloudresourcemanager.googleapis.com/v1/projects/${project_id}:delete" "$workdir/delete.json")"
  if [[ "$code" != "200" && "$code" != "204" ]]; then
    PROJECT_ID="$project_id" bash "${root}/scripts/release-liens.sh"
    code="$(curl_api POST "https://cloudresourcemanager.googleapis.com/v1/projects/${project_id}:delete" "$workdir/delete.json")"
  fi
  if [[ "$code" != "200" && "$code" != "204" ]]; then
    echo "Deleting project ${project_id} failed (${code}): $(cat "$workdir/delete.json")" >&2
    return 1
  fi

  for _ in 1 2 3 4 5; do
    code="$(curl_api GET "https://cloudresourcemanager.googleapis.com/v1/projects/${project_id}" "$workdir/project.json")"
    state="$(jq -r '.lifecycleState // empty' "$workdir/project.json")"
    if [[ "$code" == "404" || "$state" == "DELETE_REQUESTED" || "$state" == "DELETE_IN_PROGRESS" ]]; then
      echo "Project ${project_id} is shut down (${state:-gone})."
      return 0
    fi
    sleep 2
  done

  echo "Project ${project_id} is still ${state:-unknown} after delete was requested." >&2
  return 1
}

status=0
seen=" "

if [[ -f "$recorded" ]]; then
  project_id="$(tr -d '[:space:]' <"$recorded")"
  if [[ -n "$project_id" ]]; then
    shutdown_project "$project_id" || status=1
    seen="${seen}${project_id} "
  fi
fi

if [[ -z "$folder_id" ]]; then
  echo "TF_VAR_folder_id is unset, so leftover test projects were not listed."
  exit "$status"
fi

if ! gcloud projects list --filter="lifecycleState:ACTIVE" --format='json(projectId,name,lifecycleState,parent)' >"$workdir/list.json"; then
  echo "Could not list projects. Leftover test projects in folder ${folder_id} were not swept." >&2
  exit 1
fi

while IFS= read -r project_id; do
  [[ -z "$project_id" ]] && continue
  if [[ "$seen" == *" ${project_id} "* ]]; then
    continue
  fi
  shutdown_project "$project_id" || status=1
  seen="${seen}${project_id} "
done < <(jq -r --arg folder "$folder_id" --arg id_pattern "$id_pattern" --arg display_name "$display_name" '
  .[]
  | select(.projectId | test($id_pattern))
  | select(.name == $display_name)
  | select(.parent.type == "folder" and .parent.id == $folder)
  | .projectId
' "$workdir/list.json")

exit "$status"
