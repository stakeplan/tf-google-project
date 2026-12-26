# terraform-google-project

Creates one Google Cloud project with a locked audit-log archive, Data Access audit logging, baseline APIs, and project-level organization policies.

The module requires Terraform 1.17.0 or later, `hashicorp/google` 8.12.0 or later, `hashicorp/google-beta` 8.12.0 or later, and `hashicorp/random` 3.6.0 or later. The caller supplies Google credentials, a folder, and a billing account.

## Overview

Pass a display `name`, `folder_id`, `billing_account`, and `log_archive_location`. The module creates the project in that folder, attaches billing, and skips the default VPC network.

If `project_id` is empty, the project id is `stakeplan-`, the display name lowercased with characters other than `a-z`, `0-9`, and `-` removed, a hyphen, and four hex digits. The generated id must be 6 to 30 characters. Set `project_id` to choose the id yourself.

Except when `name` is `test-project`, the project uses deletion policy `PREVENT`, so Terraform will not destroy it. `test-project` uses `DELETE` so the integration test can shut the project down.

### Features

`features` lets you name the types of services this project will use. Internally this is translated into a list of APIs that will be enabled on the project.

The module always enables these APIs even `features` is empty:

- `monitoring.googleapis.com`
- `serviceusage.googleapis.com`
- `cloudresourcemanager.googleapis.com`
- `iam.googleapis.com`
- `logging.googleapis.com`
- `storage.googleapis.com`
- `orgpolicy.googleapis.com`


Each subsections below describes one feature.

#### artifact-registry

The `artifact-registry` feature adds the following API to the list of enabled services:
* `artifactregistry.googleapis.com`

#### workload-identity-federation

The `workload-identity-federation` feature adds the following APIs to the list of enabled services:
* `sts.googleapis.com`
* `iamcredentials.googleapis.com`
* `servicemanagement.googleapis.com`

#### project-factory

The `project-factory` feature adds the following API to the list of enabled services:
* `cloudbilling.googleapis.com`

### Audit Logs

Data Access audit logs are enabled for every service: `ADMIN_READ`, `DATA_READ`, and `DATA_WRITE`. `audit_log_exempted_members` can exempt principals. Exemptions are additive. A service-specific entry cannot turn off a log type that `allServices` already enables.

Cloud Audit Logs (`activity`, `data_access`, `system_event`, and `policy`) are exported to a Cloud Storage bucket named `{project_id}-audit-logs`. The bucket uses Archive storage, uniform bucket-level access, and public access prevention. Its retention policy is locked on the first apply. Retention defaults to 365 days, can be increased later, and cannot be shortened or removed. The location must be a single region such as `us-central1` and cannot change after the bucket exists. Archive storage bills each object for at least 365 days.

### Organization Policies

The module enforces these organization policies on the project:

- `iam.disableServiceAccountKeyCreation`
- `iam.automaticIamGrantsForDefaultServiceAccounts`
- `storage.publicAccessPrevention`
- `storage.uniformBucketLevelAccess`

### Essential Contacts

`essential_contacts` can list email addresses for the `SECURITY`, `TECHNICAL`, and `SUSPENSION` notification categories.

The module exports `project_id`, `number`, `name`, and `audit_log_bucket`.

## Usage

Pin the module to a release tag:

```hcl
module "project" {
  source = "git::https://github.com/stakeplan/tf-google-project.git?ref=v0.1.0"

  name                 = "example"
  folder_id            = var.folder_id
  billing_account      = var.billing_account
  log_archive_location = "us-central1"
  features             = ["artifact-registry"]

  essential_contacts = {
    security   = ["security@example.com"]
    technical  = ["technical@example.com"]
    suspension = ["suspension@example.com"]
  }
}
```

## Inputs

| Name | Description | Type | Default |
|---|---|---|---|
| `name` | Display name of the project. | `string` | required |
| `project_id` | Project id. Empty generates `stakeplan-{name}-{hex}`. | `string` | `""` |
| `folder_id` | Folder that will own the project. | `string` | required |
| `billing_account` | Billing account attached to the project. | `string` | required |
| `features` | Optional features that enable extra APIs. Supported value: `artifact-registry`. | `list(string)` | `[]` |
| `audit_log_exempted_members` | Principals exempt from Data Access audit logs, keyed by service and log type. | `map(map(list(string)))` | `{}` |
| `log_archive_location` | Single region of the audit log archive bucket. | `string` | required |
| `log_archive_retention_days` | Locked retention period for archive objects. Must be between 365 and 36500. | `number` | `365` |
| `essential_contacts` | Email addresses for `security`, `technical`, and `suspension`. | `object` | empty lists |

## Outputs

| Name | Description |
|---|---|
| `project_id` | Globally unique id of the project. |
| `number` | Numeric identifier of the project. |
| `name` | Display name of the project. |
| `audit_log_bucket` | Name of the locked Cloud Audit Log archive bucket. |

## Testing

`./scripts/test.sh` checks formatting, initializes providers, and validates the module. It then runs one or both Terraform test suites.

Validation tests are plan-only. They use a dummy access token and do not call Google. They cover the baseline project, the `artifact-registry` feature, essential contacts, and rejected values for retention, archive location, and audit log types.

```bash
./scripts/test.sh validation
```

Integration tests create a real project named `test-project` in the folder you name, apply the module with the `artifact-registry` feature, plan a second time to check that the configuration is stable, then destroy. The generated project id matches `stakeplan-test-project-` plus four hex digits.

A locked audit bucket cannot be deleted after Cloud Audit Logs land in it, and Cloud Storage places a lien that blocks project deletion. After the test, `scripts/shutdown-test-project.sh` removes liens on matching test projects in that folder and requests project deletion. Shutdown only acts on projects whose display name is `test-project` and whose id matches that pattern.

You need:

- Terraform 1.17.0 or later
- The `gcloud` CLI and `jq`
- Application Default Credentials
- A folder and billing account that can create projects
- Permission to create projects, enable APIs, set project IAM and organization policies, create the archive bucket and log sink, and delete the test project

```bash
gcloud auth application-default login

export TF_VAR_folder_id="$FOLDER_ID"
export TF_VAR_billing_account="$BILLING_ACCOUNT"
./scripts/test.sh
```

GitHub Actions runs the same script. The Test workflow runs on every pull request and push. Static checks run first. Integration then authenticates with Workload Identity Federation and needs repository variables `GCP_PROJECT_ID`, `GCP_FOLDER_ID`, and `GCP_BILLING_ACCOUNT`, plus secrets `GCP_SERVICE_ACCOUNT` and `GCP_WORKLOAD_IDENTITY_PROVIDER`. Integration jobs share one concurrency group so two runs do not create test projects in the same folder at once. The workflow always attempts shutdown, including after a failed test.

## Release

Releases are created by the Release workflow. Start it from the Actions tab on `main` and choose a version bump: `patch`, `minor`, or `major`. The workflow refuses any other branch.

Before it tags, the workflow requires that the Test workflow has already succeeded on `main` for the current commit. It then runs `scripts/next-version.sh`, which takes the highest existing `vMAJOR.MINOR.PATCH` tag, or `v0.0.0` if the repository has no tags, and applies the bump. The first minor release is therefore `v0.1.0`.

The workflow creates an annotated tag, pushes it, and opens a GitHub Release with generated notes. Pin module sources to that tag.
