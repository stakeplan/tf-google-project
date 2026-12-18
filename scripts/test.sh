#!/usr/bin/env bash
# Run formatting, validation, and the GCP integration test.
# Integration requires TF_VAR_folder_id, TF_VAR_billing_account, jq, gcloud,
# and Application Default Credentials. Extra arguments after the mode are
# forwarded to terraform test.
#
#   ./scripts/test.sh                # validation and integration
#   ./scripts/test.sh validation
#   ./scripts/test.sh integration

set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"

mode="all"
if [[ $# -gt 0 && "$1" != -* ]]; then
  mode="$1"
  shift
fi

case "$mode" in
  all | validation | integration) ;;
  *)
    echo "Usage: $0 [all|validation|integration] [terraform test arguments...]" >&2
    exit 1
    ;;
esac

terraform fmt -check -recursive
terraform init -backend=false
terraform validate

if [[ "$mode" == "all" || "$mode" == "validation" ]]; then
  terraform test -filter=tests/validation.tftest.hcl "$@"
fi

if [[ "$mode" != "all" && "$mode" != "integration" ]]; then
  exit 0
fi

if [[ -z "${TF_VAR_folder_id:-}" || -z "${TF_VAR_billing_account:-}" ]]; then
  echo "TF_VAR_folder_id and TF_VAR_billing_account are required for the integration test." >&2
  exit 1
fi

if ! command -v jq >/dev/null || ! command -v gcloud >/dev/null; then
  echo "jq and gcloud are required for the integration test." >&2
  exit 1
fi

if ! gcloud auth application-default print-access-token >/dev/null; then
  echo "Application Default Credentials are unavailable. Run 'gcloud auth application-default login' and try again." >&2
  exit 1
fi

mkdir -p tests/.run
log="tests/.run/integration.log"

trap 'bash "${root}/scripts/shutdown-test-project.sh" || true' EXIT

set +e
terraform test -filter=tests/integration.tftest.hcl "$@" >"$log" 2>&1
test_status=$?
set -e
cat "$log"

set +e
bash "${root}/scripts/shutdown-test-project.sh"
shutdown_status=$?
set -e

tests_passed=0
if grep -Eq 'Success! [0-9]+ passed, 0 failed\.' "$log"; then
  tests_passed=1
fi

if [[ "$tests_passed" -eq 1 && "$test_status" -ne 0 ]]; then
  echo "Test assertions passed. Terraform could not destroy the project while the audit bucket lien or locked objects remained. Shutdown requested project deletion."
fi

if [[ "$tests_passed" -ne 1 ]]; then
  exit "$test_status"
fi

if [[ "$shutdown_status" -ne 0 ]]; then
  exit "$shutdown_status"
fi
