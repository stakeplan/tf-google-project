terraform {
  required_version = ">= 1.17.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 8.12.0"
    }
    google-beta = {
      source  = "hashicorp/google-beta"
      version = ">= 8.12.0"
    }
    random = {
      source  = "hashicorp/random"
      version = ">= 3.6.0"
    }
  }
}

resource "random_id" "this" {
  byte_length = 2

  keepers = {
    name = var.name
  }
}

locals {
  project_id = var.project_id != "" ? var.project_id : "stakeplan-${replace(lower(var.name), "/[^a-z0-9-]/", "")}-${random_id.this.hex}"

  features_to_service_apis = {
    "artifact-registry" = [
      "artifactregistry.googleapis.com",
    ]
    "workload-identity-federation" = [
      "iamcredentials.googleapis.com",
      "sts.googleapis.com",
      "servicemanagement.googleapis.com",
    ]
    "project-factory" = [
      "cloudbilling.googleapis.com",
    ]
  }

  # Always enabled. Logging serves the project's audit logs, Storage holds
  # the locked archive copy, and Organization Policy enforces project constraints.
  baseline_service_apis = [
    "monitoring.googleapis.com",
    "serviceusage.googleapis.com",
    "cloudresourcemanager.googleapis.com",
    "iam.googleapis.com",
    "logging.googleapis.com",
    "storage.googleapis.com",
    "orgpolicy.googleapis.com",
  ]

  service_apis = distinct(concat(
    local.baseline_service_apis,
    flatten([
      for feature, services in local.features_to_service_apis : services
      if contains(var.features, feature)
    ]),
  ))

  # allServices always enables every Data Access log type. Caller exemptions are
  # additive. A service-specific entry cannot turn off a log type enabled here,
  # because GCP unions it with allServices.
  audit_configs = merge(
    {
      allServices = {
        for log_type in ["ADMIN_READ", "DATA_READ", "DATA_WRITE"] : log_type => lookup(
          lookup(var.audit_log_exempted_members, "allServices", {}),
          log_type,
          []
        )
      }
    },
    {
      for service, log_types in var.audit_log_exempted_members : service => log_types
      if service != "allServices"
    }
  )

  # For now, the only legitimate use case for deleting a project is during testing
  # of this module.
  project_deletion_policy = var.name == "test-project" ? "DELETE" : "PREVENT"
}

resource "google_project" "this" {
  name                = var.name
  project_id          = local.project_id
  folder_id           = var.folder_id
  billing_account     = var.billing_account
  auto_create_network = false
  deletion_policy     = local.project_deletion_policy

  lifecycle {
    precondition {
      condition     = length(local.project_id) >= 6 && length(local.project_id) <= 30
      error_message = "Generated project id \"${local.project_id}\" is ${length(local.project_id)} characters. Project ids must be 6 to 30 characters."
    }
  }
}

resource "google_project_service" "this" {
  for_each = toset(local.service_apis)

  project                    = google_project.this.project_id
  service                    = each.value
  disable_on_destroy         = true
  disable_dependent_services = true
}

resource "google_project_iam_audit_config" "this" {
  for_each = local.audit_configs

  project = google_project.this.project_id
  service = each.key

  dynamic "audit_log_config" {
    for_each = each.value

    content {
      log_type         = audit_log_config.key
      exempted_members = audit_log_config.value
    }
  }

  depends_on = [google_project_service.this]
}
