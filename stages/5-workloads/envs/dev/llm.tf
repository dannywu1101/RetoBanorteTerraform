# Servidor de modelos de lenguaje (LLM) de dev (ADR 0015): una VM privada con
# Ollama detrás de nginx. Se llama a http://<IP privada>:11434 con
# "Authorization: Bearer <token>"; el token está en el secreto
# bnt-dev-llm-token (salida llm_token_secret).
#
# Solo entran los pods de GKE de dev: el firewall abre el puerto únicamente al
# rango de pods del clúster y lo niega al resto de la red de dev.
#
# Reusa la llave gke de dev para el disco (2-security ya le da permiso al
# agente de Compute Engine, porque cifra los discos de los nodos) y la llave
# secrets de dev para el token (ya la usa el agente de Secret Manager).
#
# Cuesta mientras existe, por eso llm_server_enabled es false por defecto. Se
# enciende o se apaga con un PR que cambie ese valor; el pipeline crea o borra
# la VM, su secreto y sus reglas de firewall.

module "llm" {
  source = "../../../../modules/llm-server"
  count  = var.llm_server_enabled ? 1 : 0

  apply_service_account = local.apply_sa

  project_id = local.project_id
  env        = local.env
  zone       = "${local.region}-a"
  subnetwork = local.network.subnets["usc1"].self_link
  kms_key    = local.keys["gke"]
  model      = var.llm_model
  labels     = local.labels

  # Acceso: token en Secret Manager; la app de dev puede leerlo.
  token_kms_key = local.keys["secrets"]
  token_readers = { app = "serviceAccount:${google_service_account.app.email}" }

  # Firewall: solo el rango de pods del clúster, en la política de dev.
  firewall_policy = local.network.firewall_policy_name
  client_cidrs    = [module.gke.pods_cidr]

  # Tamaño ajustado a las cuotas del sandbox: 12 vCPU en total (el clúster usa
  # hasta 6) y 250 GB de SSD (los nodos usan 200).
  machine_type = var.llm_machine_type
  disk_size_gb = 30
}
