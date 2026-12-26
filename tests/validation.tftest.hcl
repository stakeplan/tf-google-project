# Plan-only checks. The token is not sent to Google; it stops the provider
# from requiring Application Default Credentials during configuration.
provider "google" {
  project      = "stakeplan-test-project-0000"
  region       = "us-central1"
  access_token = "validation-only"
}

provider "google-beta" {
  project      = "stakeplan-test-project-0000"
  region       = "us-central1"
  access_token = "validation-only"
}

run "baseline" {
  command = plan

  variables {
    name                 = "example"
    folder_id            = "0"
    billing_account      = "000000-000000-000000"
    log_archive_location = "us-central1"
  }

  assert {
    condition     = google_project.this.name == "example"
    error_message = "Project display name was not example."
  }

  assert {
    condition     = google_project.this.auto_create_network == false
    error_message = "Project would have created the default network."
  }

  assert {
    condition     = lower(google_storage_bucket.audit_logs.location) == "us-central1"
    error_message = "Audit log bucket location was not us-central1."
  }

  assert {
    condition     = google_storage_bucket.audit_logs.storage_class == "ARCHIVE"
    error_message = "Audit log bucket storage class was not ARCHIVE."
  }

  assert {
    condition     = google_storage_bucket.audit_logs.public_access_prevention == "enforced"
    error_message = "Audit log bucket public access prevention was not enforced."
  }

  assert {
    condition     = google_storage_bucket.audit_logs.uniform_bucket_level_access == true
    error_message = "Audit log bucket did not use uniform bucket-level access."
  }

  assert {
    condition     = google_storage_bucket.audit_logs.force_destroy == false
    error_message = "Audit log bucket force_destroy was not false."
  }

  assert {
    condition     = google_storage_bucket.audit_logs.retention_policy[0].is_locked == true && tonumber(google_storage_bucket.audit_logs.retention_policy[0].retention_period) == 365 * 24 * 60 * 60
    error_message = "Audit log bucket retention was not locked for 365 days."
  }

  assert {
    condition     = google_logging_project_sink.audit_logs.unique_writer_identity == true && google_storage_bucket_iam_member.audit_log_writer.role == "roles/storage.objectCreator"
    error_message = "Audit log sink did not get a unique writer with objectCreator."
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
    condition = alltrue([
      for service in [
        "monitoring.googleapis.com",
        "serviceusage.googleapis.com",
        "cloudresourcemanager.googleapis.com",
        "iam.googleapis.com",
        "logging.googleapis.com",
        "storage.googleapis.com",
        "orgpolicy.googleapis.com",
      ] : google_project_service.this[service].service == service
    ])
    error_message = "A baseline API was not enabled."
  }

  assert {
    condition = alltrue([
      for service in [
        "artifactregistry.googleapis.com",
        "sts.googleapis.com",
        "iamcredentials.googleapis.com",
        "servicemanagement.googleapis.com",
        "cloudbilling.googleapis.com",
      ] : !contains(keys(google_project_service.this), service)
    ])
    error_message = "A feature API was enabled when features was empty."
  }

  assert {
    condition     = google_org_policy_policy.disable_service_account_key_creation.spec[0].rules[0].enforce == "TRUE" && google_org_policy_policy.disable_default_grand_service_account.spec[0].rules[0].enforce == "TRUE" && google_org_policy_policy.disable_storage_public_access.spec[0].rules[0].enforce == "TRUE" && google_org_policy_policy.disable_legacy_bucket_acl.spec[0].rules[0].enforce == "TRUE"
    error_message = "An organization policy was not enforced."
  }
}

run "artifact_registry_feature" {
  command = plan

  variables {
    name                 = "example"
    folder_id            = "0"
    billing_account      = "000000-000000-000000"
    log_archive_location = "us-central1"
    features             = ["artifact-registry"]
  }

  assert {
    condition     = google_project_service.this["artifactregistry.googleapis.com"].service == "artifactregistry.googleapis.com"
    error_message = "The artifact-registry feature did not enable artifactregistry.googleapis.com."
  }

  assert {
    condition = alltrue([
      for service in [
        "sts.googleapis.com",
        "iamcredentials.googleapis.com",
        "servicemanagement.googleapis.com",
        "cloudbilling.googleapis.com",
      ] : !contains(keys(google_project_service.this), service)
    ])
    error_message = "The artifact-registry feature enabled an API that belongs to another feature."
  }
}

run "workload_identity_federation_feature" {
  command = plan

  variables {
    name                 = "example"
    folder_id            = "0"
    billing_account      = "000000-000000-000000"
    log_archive_location = "us-central1"
    features             = ["workload-identity-federation"]
  }

  assert {
    condition = alltrue([
      for service in [
        "sts.googleapis.com",
        "iamcredentials.googleapis.com",
        "servicemanagement.googleapis.com",
      ] : google_project_service.this[service].service == service
    ])
    error_message = "The workload-identity-federation feature did not enable its APIs."
  }

  assert {
    condition = alltrue([
      for service in [
        "artifactregistry.googleapis.com",
        "cloudbilling.googleapis.com",
      ] : !contains(keys(google_project_service.this), service)
    ])
    error_message = "The workload-identity-federation feature enabled an API that belongs to another feature."
  }
}

run "project_factory_feature" {
  command = plan

  variables {
    name                 = "example"
    folder_id            = "0"
    billing_account      = "000000-000000-000000"
    log_archive_location = "us-central1"
    features             = ["project-factory"]
  }

  assert {
    condition     = google_project_service.this["cloudbilling.googleapis.com"].service == "cloudbilling.googleapis.com"
    error_message = "The project-factory feature did not enable cloudbilling.googleapis.com."
  }

  assert {
    condition = alltrue([
      for service in [
        "artifactregistry.googleapis.com",
        "sts.googleapis.com",
        "iamcredentials.googleapis.com",
        "servicemanagement.googleapis.com",
      ] : !contains(keys(google_project_service.this), service)
    ])
    error_message = "The project-factory feature enabled an API that belongs to another feature."
  }
}

run "essential_contacts" {
  command = plan

  variables {
    name                 = "example"
    folder_id            = "0"
    billing_account      = "000000-000000-000000"
    log_archive_location = "us-central1"
    essential_contacts = {
      security   = ["security@example.com"]
      technical  = ["technical@example.com"]
      suspension = ["suspension@example.com"]
    }
  }

  assert {
    condition     = google_essential_contacts_contact.security["security@example.com"].email == "security@example.com" && contains(google_essential_contacts_contact.security["security@example.com"].notification_category_subscriptions, "SECURITY")
    error_message = "Security essential contact was not subscribed to SECURITY."
  }

  assert {
    condition     = google_essential_contacts_contact.technical["technical@example.com"].email == "technical@example.com" && contains(google_essential_contacts_contact.technical["technical@example.com"].notification_category_subscriptions, "TECHNICAL")
    error_message = "Technical essential contact was not subscribed to TECHNICAL."
  }

  assert {
    condition     = google_essential_contacts_contact.suspension["suspension@example.com"].email == "suspension@example.com" && contains(google_essential_contacts_contact.suspension["suspension@example.com"].notification_category_subscriptions, "SUSPENSION")
    error_message = "Suspension essential contact was not subscribed to SUSPENSION."
  }
}

run "retention_too_short" {
  command = plan

  variables {
    name                       = "example"
    folder_id                  = "0"
    billing_account            = "000000-000000-000000"
    log_archive_location       = "us-central1"
    log_archive_retention_days = 364
  }

  expect_failures = [
    var.log_archive_retention_days,
  ]
}

run "retention_too_long" {
  command = plan

  variables {
    name                       = "example"
    folder_id                  = "0"
    billing_account            = "000000-000000-000000"
    log_archive_location       = "us-central1"
    log_archive_retention_days = 36501
  }

  expect_failures = [
    var.log_archive_retention_days,
  ]
}

run "multi_region_location" {
  command = plan

  variables {
    name                 = "example"
    folder_id            = "0"
    billing_account      = "000000-000000-000000"
    log_archive_location = "US"
  }

  expect_failures = [
    var.log_archive_location,
  ]
}

run "location_without_region" {
  command = plan

  variables {
    name                 = "example"
    folder_id            = "0"
    billing_account      = "000000-000000-000000"
    log_archive_location = "us"
  }

  expect_failures = [
    var.log_archive_location,
  ]
}

run "invalid_audit_log_type" {
  command = plan

  variables {
    name                 = "example"
    folder_id            = "0"
    billing_account      = "000000-000000-000000"
    log_archive_location = "us-central1"
    audit_log_exempted_members = {
      allServices = {
        READ = ["user:nobody@example.com"]
      }
    }
  }

  expect_failures = [
    var.audit_log_exempted_members,
  ]
}
