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
# OJO: mientras exista, el plan del CI de esta raíz falla (a la cuenta de plan
# le falta redis.instances.getAuthString). Ver la deuda del ADR 0017.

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
}
