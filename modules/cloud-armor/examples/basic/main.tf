# Ejemplo: política de prod con un conjunto WAF extra y el WAF en preview.
# En el sprint 6 su self-link se asigna al backend service del balanceador:
#   resource "google_compute_backend_service" "app" {
#     security_policy = module.armor_prod.policy_self_link
#     ...
#   }

terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

module "armor_prod" {
  source = "../.."

  project_id = "bnt-sandbox-ejemplo"
  env        = "prod"

  waf_rules = {
    sqli = { rule_set = "sqli-v33-stable", sensitivity = 2 }
    xss  = { rule_set = "xss-v33-stable" }
    lfi  = { rule_set = "lfi-v33-stable" } # inclusión de archivos locales
  }

  # Primera semana: solo registrar, para encontrar falsos positivos.
  waf_preview = true

  rate_limit = { count = 300, interval_sec = 60 }
}

output "policy" {
  description = "Self-link de la política."
  value       = module.armor_prod.policy_self_link
}
