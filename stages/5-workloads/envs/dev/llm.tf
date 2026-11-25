# Servidor de modelos de lenguaje (LLM) de dev (ADR 0015): una VM privada con
# Ollama. Solo se alcanza desde la red de dev (pods de GKE incluidos), en
# http://<IP privada>:11434.
#
# Reusa la llave gke de dev: 2-security ya le da permiso al agente de Compute
# Engine sobre ella, porque cifra los discos de los nodos.
#
# Cuesta mientras existe, por eso llm_server_enabled es false por defecto. Se
# enciende o se apaga con un PR que cambie ese valor; el pipeline crea o borra
# la VM.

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

  # Tamaño ajustado a las cuotas del sandbox: 12 vCPU en total (el clúster usa
  # hasta 6) y 250 GB de SSD (los nodos usan 200).
  machine_type = var.llm_machine_type
  disk_size_gb = 30
}
