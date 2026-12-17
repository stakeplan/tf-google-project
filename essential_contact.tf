resource "google_essential_contacts_contact" "security" {
  for_each = toset(var.essential_contacts.security)

  parent                              = "projects/${google_project.this.number}"
  email                               = each.value
  language_tag                        = "en"
  notification_category_subscriptions = ["SECURITY"]
}

resource "google_essential_contacts_contact" "technical" {
  for_each = toset(var.essential_contacts.technical)

  parent                              = "projects/${google_project.this.number}"
  email                               = each.value
  language_tag                        = "en"
  notification_category_subscriptions = ["TECHNICAL"]
}

resource "google_essential_contacts_contact" "suspension" {
  for_each = toset(var.essential_contacts.suspension)

  parent                              = "projects/${google_project.this.number}"
  email                               = each.value
  language_tag                        = "en"
  notification_category_subscriptions = ["SUSPENSION"]
}
