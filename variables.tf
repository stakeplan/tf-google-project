variable "name" {
  description = "The name of the project"
  type        = string
}

variable "project_id" {
  description = "If specified, sets the project ID to this value, otherwise the project ID is `stakeplan-`, the project name lowercased, a hyphen, and a random ID."
  type        = string
  default     = ""
}

variable "folder_id" {
  description = "The ID of the folder to create the project in"
  type        = string
}

variable "billing_account" {
  description = "The ID of the billing account to associate with the project"
  type        = string
}

variable "features" {
  description = "A list of features used in this project that the module will translated into Service APIs and resources that it must enable."
  type        = list(string)
  default     = []
}

variable "audit_log_exempted_members" {
  description = "Principals exempt from Data Access audit logs, keyed by service and log type (ADMIN_READ, DATA_READ, DATA_WRITE). allServices applies to every service. The module always enables all three log types for allServices. Exemptions are additive: a service such as storage.googleapis.com or bigquery.googleapis.com can exempt high-volume readers, and cannot turn a log type off."
  type        = map(map(list(string)))
  default     = {}

  validation {
    condition = alltrue([
      for log_types in values(var.audit_log_exempted_members) : alltrue([
        for log_type in keys(log_types) : contains(["ADMIN_READ", "DATA_READ", "DATA_WRITE"], log_type)
      ])
    ])
    error_message = "Audit log types must be ADMIN_READ, DATA_READ, or DATA_WRITE."
  }
}

variable "log_archive_location" {
  description = "Regional location of the audit log archive bucket, for example us-central1. The location cannot be changed after the bucket is created. Use a single region, such as us-central1, rather than a multi-region such as US."
  type        = string

  validation {
    condition     = can(regex("^[a-z]+(-[a-z0-9]+)+$", var.log_archive_location))
    error_message = "log_archive_location must be a single region, for example us-central1."
  }
}

variable "log_archive_retention_days" {
  description = "Days Cloud Audit Log objects in the archive bucket must be kept before anyone can delete or replace them. The first apply locks this policy. It can be increased later and cannot be shortened or removed. Archive storage also bills each object for at least 365 days."
  type        = number
  default     = 365

  validation {
    condition     = var.log_archive_retention_days >= 365 && var.log_archive_retention_days <= 36500
    error_message = "log_archive_retention_days must be between 365 and 36500."
  }
}

variable "essential_contacts" {
  description = "A map of essential contacts for the project for SECURITY, TECHNICAL, and SUSPENSION roles."
  type = object({
    security   = list(string)
    technical  = list(string)
    suspension = list(string)
  })
  default = {
    security   = []
    technical  = []
    suspension = []
  }
}
