output "policy_names" {
  description = "Nombre completo de cada política creada (<parent>/policies/<constraint>), por constraint."
  value = merge(
    { for k, v in google_org_policy_policy.boolean : k => v.name },
    { for k, v in google_org_policy_policy.deny_all : k => v.name },
    { for v in google_org_policy_policy.locations : "gcp.resourceLocations" => v.name },
  )
}
