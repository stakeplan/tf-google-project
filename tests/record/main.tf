resource "terraform_data" "project_id" {
  input = var.project_id

  provisioner "local-exec" {
    command = "bash ${path.module}/record.sh"
    environment = {
      PROJECT_ID  = var.project_id
      RECORD_PATH = "${path.module}/../.run/project_id"
    }
  }

  # Runs before the project run is destroyed. Removing the Cloud Storage lien
  # is what allows a later project delete to succeed. It does not make a
  # locked bucket deletable once audit log objects have landed in it.
  provisioner "local-exec" {
    when    = destroy
    command = "bash ${path.module}/../../scripts/release-liens.sh"
    environment = {
      PROJECT_ID = self.output
    }
  }
}
