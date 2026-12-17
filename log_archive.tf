locals {
  audit_log_ids = [
    "cloudaudit.googleapis.com/activity",
    "cloudaudit.googleapis.com/data_access",
    "cloudaudit.googleapis.com/system_event",
    "cloudaudit.googleapis.com/policy",
  ]

  audit_log_filter = join(" OR ", [
    for id in local.audit_log_ids : "log_id(\"${id}\")"
  ])
}

resource "google_storage_bucket" "audit_logs" {
  name     = "${google_project.this.project_id}-audit-logs"
  project  = google_project.this.project_id
  location = var.log_archive_location

  storage_class               = "ARCHIVE"
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = false

  # Bucket Lock. While an object is younger than this period, no principal
  # can delete or replace it, and the period cannot be shortened or removed.
  retention_policy {
    retention_period = var.log_archive_retention_days * 24 * 60 * 60
    is_locked        = true
  }

  soft_delete_policy {
    retention_duration_seconds = 604800
  }

  depends_on = [google_project_service.this]
}

# The sink reports this service agent as its writer before the account exists.
# Creating the identity first gives the bucket IAM binding a real member.
resource "google_project_service_identity" "logging" {
  provider = google-beta

  project = google_project.this.project_id
  service = "logging.googleapis.com"

  depends_on = [google_project_service.this]
}

resource "google_logging_project_sink" "audit_logs" {
  name        = "audit-logs"
  project     = google_project.this.project_id
  destination = "storage.googleapis.com/${google_storage_bucket.audit_logs.name}"
  filter      = local.audit_log_filter

  unique_writer_identity = true

  depends_on = [google_project_service_identity.logging]
}

resource "google_storage_bucket_iam_member" "audit_log_writer" {
  bucket = google_storage_bucket.audit_logs.name
  role   = "roles/storage.objectCreator"
  member = google_logging_project_sink.audit_logs.writer_identity

  depends_on = [google_project_service_identity.logging]
}
