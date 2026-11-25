# Pruebas de la raíz envs/prod. El estado de envs/shared se simula con
# override_data, así que no hace falta haber aplicado el hub ni tener credenciales.

mock_provider "google" {}

override_data {
  target = data.terraform_remote_state.shared
  values = {
    outputs = {
      mode                  = "sandbox"
      hub_project_id        = "bnt-sandbox-test"
      hub_network_id        = "projects/bnt-sandbox-test/global/networks/bnt-common-net-hub-vpc"
      hub_network_self_link = "https://www.googleapis.com/compute/v1/projects/bnt-sandbox-test/global/networks/bnt-common-net-hub-vpc"
      hub_network_name      = "bnt-common-net-hub-vpc"
      hub_cidr              = "10.0.0.0/16"
      onprem_cidrs          = ["192.168.0.0/16"]
      # onprem_dns_domain no aparece: Terraform no guarda en el estado las salidas null.
      googleapis_vip = "restricted"
      environment_cidrs = {
        dev  = "10.10.0.0/16"
        qa   = "10.20.0.0/16"
        prod = "10.30.0.0/16"
      }
    }
  }
}

variables {
  cost_center = "test"
}

run "spoke_en_el_proyecto_del_hub_en_sandbox" {
  command = plan

  assert {
    condition     = local.project_id == "bnt-sandbox-test"
    error_message = "En sandbox el spoke debe usar el proyecto del hub."
  }

  assert {
    condition     = module.spoke.shared_vpc_host_enabled == false
    error_message = "En sandbox no se activa Shared VPC."
  }
}

run "subredes_y_nat_por_region" {
  command = plan

  assert {
    condition     = toset([for s in module.spoke.subnets : s.region]) == toset(["us-central1", "us-east4"])
    error_message = "prod debe tener subredes en: us-central1 y us-east4."
  }

  assert {
    condition     = toset(keys(module.spoke.nat_names)) == toset(["us-central1", "us-east4"])
    error_message = "Debe existir un Cloud NAT por cada región de prod."
  }

  assert {
    condition     = module.spoke.subnets["usc1"].cidr == "10.30.0.0/20"
    error_message = "La subred principal no coincide con el plan de IPs."
  }

  assert {
    condition     = toset(module.spoke.subnets["usc1"].secondary_range_names) == toset(["gke-pods", "gke-services"])
    error_message = "La subred principal debe reservar los rangos de GKE."
  }
}

run "aislado_de_los_otros_entornos" {
  command = plan

  assert {
    condition     = toset(local.other_env_cidrs) == toset(["10.10.0.0/16", "10.20.0.0/16"])
    error_message = "prod debe negar los /16 de los otros dos entornos."
  }

  assert {
    condition     = contains(keys(module.firewall.rule_priorities), "deny-other-envs") && contains(keys(module.firewall.rule_priorities), "deny-all-ingress")
    error_message = "El firewall de prod debe tener deny-other-envs y deny-all."
  }

  assert {
    condition     = module.spoke.peering_names.hub_to_spoke == "bnt-common-net-hub-to-prod-peer"
    error_message = "El peering con el hub no sigue la convención."
  }
}

run "dns_del_entorno" {
  command = plan

  # Control CIS 2.12: el spoke registra sus consultas DNS.
  assert {
    condition     = module.spoke.dns_logging_policy_name == "bnt-prod-net-spoke-dns-logging-policy"
    error_message = "El spoke de prod debe tener la política que registra las consultas DNS."
  }

  assert {
    condition     = module.dns.private_zone_dns_name == "prod.gcp.bnt.internal."
    error_message = "La zona privada debe ser prod.gcp.bnt.internal."
  }

  assert {
    condition     = module.dns.onprem_peering_zone_name == null
    error_message = "Sin dominio on-prem en el hub no debe haber zona de peering."
  }
}

run "shared_vpc_en_landing_zone" {
  command = plan

  variables {
    project_id = "bnt-prod-net-host-01"
  }

  override_data {
    target = data.terraform_remote_state.shared
    values = {
      outputs = {
        mode                  = "landing_zone"
        hub_project_id        = "bnt-common-net-hub"
        hub_network_id        = "projects/bnt-common-net-hub/global/networks/bnt-common-net-hub-vpc"
        hub_network_self_link = "https://www.googleapis.com/compute/v1/projects/bnt-common-net-hub/global/networks/bnt-common-net-hub-vpc"
        hub_network_name      = "bnt-common-net-hub-vpc"
        hub_cidr              = "10.0.0.0/16"
        onprem_cidrs          = ["192.168.0.0/16"]
        onprem_dns_domain     = "banorte.onprem."
        googleapis_vip        = "restricted"
        environment_cidrs = {
          dev  = "10.10.0.0/16"
          qa   = "10.20.0.0/16"
          prod = "10.30.0.0/16"
        }
      }
    }
  }

  assert {
    condition     = local.project_id == "bnt-prod-net-host-01" && module.spoke.shared_vpc_host_enabled
    error_message = "En landing zone el spoke usa su propio proyecto como host de Shared VPC."
  }

  assert {
    condition     = module.dns.onprem_peering_zone_name != null
    error_message = "Con dominio on-prem debe crearse la zona de peering hacia el hub."
  }
}
