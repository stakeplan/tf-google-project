output "project_id" {
  description = "Globally unique id of the project."
  value       = google_project.this.project_id
}

output "number" {
  description = "Numeric identifier of the project."
  value       = google_project.this.number
}

output "name" {
  description = "Display name of the project."
  value       = google_project.this.name
}

output "audit_log_bucket" {
  description = "Name of the locked Cloud Audit Log archive bucket."
  value       = google_storage_bucket.audit_logs.name
}
