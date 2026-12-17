#!/usr/bin/env bash
# Delete every lien on PROJECT_ID. Cloud Storage places one when the audit log
# bucket's retention policy is locked, and that lien blocks project deletion.

set -euo pipefail

if [[ -z "${PROJECT_ID:-}" ]]; then
  echo "PROJECT_ID is required." >&2
  exit 1
fi

if ! command -v curl >/dev/null || ! command -v jq >/dev/null || ! command -v gcloud >/dev/null; then
  echo "curl, jq, and gcloud are required to release project liens." >&2
  exit 1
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

token="$(access_token)"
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

parent="projects/${PROJECT_ID}"
code="$(curl_api GET "https://cloudresourcemanager.googleapis.com/v1/projects/${PROJECT_ID}" "$workdir/project.json")"
if [[ "$code" == "200" ]]; then
  project_number="$(jq -r '.projectNumber // empty' "$workdir/project.json")"
  if [[ -n "$project_number" ]]; then
    parent="projects/${project_number}"
  fi
fi

page_token=""
while true; do
  url="https://cloudresourcemanager.googleapis.com/v1/liens?parent=${parent}"
  if [[ -n "$page_token" ]]; then
    encoded="$(jq -rn --arg value "$page_token" '$value|@uri')"
    url="${url}&pageToken=${encoded}"
  fi

  code="$(curl_api GET "$url" "$workdir/liens.json")"
  if [[ "$code" != "200" ]]; then
    echo "Listing liens on ${PROJECT_ID} failed (${code}): $(cat "$workdir/liens.json")" >&2
    exit 1
  fi

  while IFS= read -r name; do
    [[ -z "$name" ]] && continue
    delete_code="$(curl_api DELETE "https://cloudresourcemanager.googleapis.com/v1/${name}" "$workdir/delete.json")"
    if [[ "$delete_code" != "200" && "$delete_code" != "204" && "$delete_code" != "404" ]]; then
      echo "Deleting lien ${name} on ${PROJECT_ID} failed (${delete_code}): $(cat "$workdir/delete.json")" >&2
      exit 1
    fi
    echo "Removed lien ${name} from ${PROJECT_ID}"
  done < <(jq -r '(.liens // [])[].name' "$workdir/liens.json")

  page_token="$(jq -r '.nextPageToken // empty' "$workdir/liens.json")"
  [[ -z "$page_token" ]] && break
done
