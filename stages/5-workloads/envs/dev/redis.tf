# Memorystore (Redis) de dev: caché privado, alcanzable solo desde la red de
# dev por Private Service Access, con TLS (puerto 6378) y contraseña (AUTH).
# Aplicado y probado el 23 nov 2026; ver el ADR 0017.
#
# Se cifra con la llave redis de dev (2-security), no con la de otro servicio.
#
# OJO, ADR 0017: con AUTH activo, Google genera una contraseña que queda en el
# estado de esta raíz. El módulo no la expone como salida.
#
# Cuesta mientras existe (ESTIMADO, sin verificar: unos 0.05 USD por hora con
# 1 GB en el nivel básico), por eso redis_enabled es false por defecto. Se
# enciende o se apaga con un PR que cambie ese valor.
#
# Contraseña para la aplicación (ADR 0017): el módulo la copia al secreto
# bnt-dev-app-redis-auth (CMEK con la llave secrets de dev) y solo la cuenta de
# la app (bnt-dev-app, por Workload Identity) puede leerlo.
#
# ORDEN: antes de encender Redis hay que aplicar 0-bootstrap en local
# (redis-auth.tf da a la cuenta de plan redis.instances.getAuthString). Sin
# eso, con la instancia encendida el plan del CI y el drift de esta raíz fallan
# con "Permission 'redis.instances.getAuthString' denied".

module "redis" {
  source = "../../../../modules/memorystore"
  count  = var.redis_enabled ? 1 : 0

  project_id     = local.project_id
  env            = local.env
  region         = local.region
  network_id     = local.network.network_id
  psa_connection = local.network.psa_connection_peering
  kms_key        = local.keys["redis"]
  labels         = local.labels

  auth_secret_kms_key   = local.keys["secrets"]
  auth_secret_accessors = { app = "serviceAccount:${google_service_account.app.email}" }
}
