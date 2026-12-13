resource "google_org_policy_policy" "disable_service_account_key_creation" {
  name   = "projects/${google_project.this.number}/policies/iam.disableServiceAccountKeyCreation"
  parent = "projects/${google_project.this.number}"

  spec {
    rules {
      enforce = "TRUE"
    }
  }

  depends_on = [google_project_service.this]
}

resource "google_org_policy_policy" "disable_default_grand_service_account" {
  name   = "projects/${google_project.this.number}/policies/iam.automaticIamGrantsForDefaultServiceAccounts"
  parent = "projects/${google_project.this.number}"

  spec {
    rules {
      enforce = "TRUE"
    }
  }

  depends_on = [google_project_service.this]
}

resource "google_org_policy_policy" "disable_storage_public_access" {
  name   = "projects/${google_project.this.number}/policies/storage.publicAccessPrevention"
  parent = "projects/${google_project.this.number}"

  spec {
    rules {
      enforce = "TRUE"
    }
  }

  depends_on = [google_project_service.this]
}

resource "google_org_policy_policy" "disable_legacy_bucket_acl" {
  name   = "projects/${google_project.this.number}/policies/storage.uniformBucketLevelAccess"
  parent = "projects/${google_project.this.number}"

  spec {
    rules {
      enforce = "TRUE"
    }
  }

  depends_on = [google_project_service.this]
}
