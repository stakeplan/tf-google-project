# Creates one project named test-project. The module turns that into a project
# id of stakeplan-test-project- plus four hex digits, which is what the folder
# IAM condition must allow under projects/. Shutdown is
# scripts/shutdown-test-project.sh. Terraform destroy cannot delete the audit
# log bucket after Cloud Audit Logs land in it: the retention policy is locked
# for at least 365 days. Cloud Storage also places a lien that blocks project
# deletion until that lien is removed.

run "project" {
  command   = apply
  state_key = "project"

  variables {
    name                 = "test-project"
    log_archive_location = "us-central1"
    features             = ["artifact-registry", "workload-identity-federation", "project-factory"]
  }

  assert {
    condition     = google_project.this.name == "test-project"
    error_message = "Project display name was not test-project."
  }

  assert {
    condition     = can(regex("^stakeplan-test-project-[0-9a-f]{4}$", google_project.this.project_id))
    error_message = "Project id was not stakeplan-test-project- followed by four hex digits. The folder IAM condition has to allow resource names that start with projects/stakeplan-test-project-."
  }

  assert {
    condition     = google_project.this.auto_create_network == false && trimprefix(google_project.this.folder_id, "folders/") == trimprefix(var.folder_id, "folders/") && google_project.this.billing_account == var.billing_account
    error_message = "Project folder, billing account, or default network did not match the test inputs."
  }

  assert {
    condition     = google_storage_bucket.audit_logs.name == "${google_project.this.project_id}-audit-logs" && lower(google_storage_bucket.audit_logs.location) == "us-central1" && google_storage_bucket.audit_logs.storage_class == "ARCHIVE" && google_storage_bucket.audit_logs.public_access_prevention == "enforced" && google_storage_bucket.audit_logs.uniform_bucket_level_access == true && google_storage_bucket.audit_logs.force_destroy == false
    error_message = "Audit log bucket name or storage settings did not match."
  }

  assert {
    condition     = google_storage_bucket.audit_logs.retention_policy[0].is_locked == true && tonumber(google_storage_bucket.audit_logs.retention_policy[0].retention_period) == 365 * 24 * 60 * 60
    error_message = "Audit log bucket retention was not locked for 365 days."
  }

  assert {
    condition     = google_logging_project_sink.audit_logs.destination == "storage.googleapis.com/${google_storage_bucket.audit_logs.name}" && google_logging_project_sink.audit_logs.unique_writer_identity == true && google_storage_bucket_iam_member.audit_log_writer.role == "roles/storage.objectCreator" && google_storage_bucket_iam_member.audit_log_writer.member == google_logging_project_sink.audit_logs.writer_identity
    error_message = "Audit log sink was not wired to the archive bucket."
  }

  assert {
    condition = alltrue([
      for id in [
        "cloudaudit.googleapis.com/activity",
        "cloudaudit.googleapis.com/data_access",
        "cloudaudit.googleapis.com/system_event",
        "cloudaudit.googleapis.com/policy",
      ] : strcontains(google_logging_project_sink.audit_logs.filter, id)
    ])
    error_message = "Audit log sink filter did not include every audit log id."
  }

  assert {
    condition     = length(google_project_iam_audit_config.this["allServices"].audit_log_config) == 3
    error_message = "allServices Data Access audit config did not enable ADMIN_READ, DATA_READ, and DATA_WRITE."
  }

  assert {
    condition = alltrue([
      for service in [
        "monitoring.googleapis.com",
        "serviceusage.googleapis.com",
        "cloudresourcemanager.googleapis.com",
        "iam.googleapis.com",
        "logging.googleapis.com",
        "storage.googleapis.com",
        "orgpolicy.googleapis.com",
        "artifactregistry.googleapis.com",
        "sts.googleapis.com",
        "iamcredentials.googleapis.com",
        "servicemanagement.googleapis.com",
        "cloudbilling.googleapis.com",
      ] : google_project_service.this[service].service == service
    ])
    error_message = "A required API was not enabled."
  }

  assert {
    condition     = google_org_policy_policy.disable_service_account_key_creation.spec[0].rules[0].enforce == "TRUE" && google_org_policy_policy.disable_default_grand_service_account.spec[0].rules[0].enforce == "TRUE" && google_org_policy_policy.disable_storage_public_access.spec[0].rules[0].enforce == "TRUE" && google_org_policy_policy.disable_legacy_bucket_acl.spec[0].rules[0].enforce == "TRUE"
    error_message = "An organization policy was not enforced."
  }
}

run "project_idempotent" {
  command   = plan
  state_key = "project"

  variables {
    name                 = "test-project"
    log_archive_location = "us-central1"
    features             = ["artifact-registry", "workload-identity-federation", "project-factory"]
  }

  assert {
    condition     = google_project.this.name == "test-project" && can(regex("^stakeplan-test-project-[0-9a-f]{4}$", google_project.this.project_id))
    error_message = "Second plan changed the project name or id."
  }

  assert {
    condition     = google_storage_bucket.audit_logs.retention_policy[0].is_locked == true && tonumber(google_storage_bucket.audit_logs.retention_policy[0].retention_period) == 365 * 24 * 60 * 60
    error_message = "Second plan changed the locked audit log retention policy."
  }

  assert {
    condition     = google_logging_project_sink.audit_logs.destination == "storage.googleapis.com/${google_storage_bucket.audit_logs.name}"
    error_message = "Second plan changed the audit log sink destination."
  }
}

run "record" {
  command = apply

  module {
    source = "./tests/record"
  }

  variables {
    project_id = run.project.project_id
  }
}
