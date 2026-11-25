# Métricas de logs y alertas de auditoría: CIS GCP Foundations v2.0.0,
# controles 2.4 a 2.11 (docs/cis/controles.md). Una métrica que cuenta cada
# tipo de cambio en los logs de auditoría y una alerta que se dispara con el
# primer evento.
#
# FILTROS SIN CONFIRMAR CONTRA GCP: los filtros de logs salen del texto del
# benchmark, escritos de memoria. Las pruebas usan un proveedor simulado, que
# no los valida, y nadie ha provocado cada cambio para ver que la métrica
# cuente. Tampoco está confirmado el tipo de recurso con el que llegan a
# Monitoring los logs de las network firewall policies.

locals {
  # clave => filtro de logs, tipo de recurso en Monitoring y descripción.
  #
  # `resource`: el filtro de una alerta exige resource.type, y la serie de una
  # métrica de logs hereda el recurso de la entrada de log. Los recursos que
  # solo existen en Logging (project, iam_role, gce_firewall_rule, gce_route,
  # gce_network) llegan a Monitoring como "global" (tabla "Mappings for
  # Logging-only resources" de la documentación de Logging); gcs_bucket y
  # cloudsql_database existen en los dos lados.
  audit_changes = {
    iam-propietario = {
      control  = "2.4"
      resource = "global"
      doc      = "Cambió quién es propietario del proyecto (roles/owner)."
      filter   = <<-EOT
        (protoPayload.serviceName="cloudresourcemanager.googleapis.com")
        AND (ProjectOwnership OR projectOwnerInvitee)
        OR (protoPayload.serviceData.policyDelta.bindingDeltas.action="REMOVE"
        AND protoPayload.serviceData.policyDelta.bindingDeltas.role="roles/owner")
        OR (protoPayload.serviceData.policyDelta.bindingDeltas.action="ADD"
        AND protoPayload.serviceData.policyDelta.bindingDeltas.role="roles/owner")
      EOT
    }
    auditoria-config = {
      control  = "2.5"
      resource = "global"
      doc      = "Cambió la configuración de auditoría (qué accesos se registran)."
      filter   = <<-EOT
        protoPayload.methodName="SetIamPolicy"
        AND protoPayload.serviceData.policyDelta.auditConfigDeltas:*
      EOT
    }
    roles-personalizados = {
      control  = "2.6"
      resource = "global"
      doc      = "Se creó, cambió o borró un rol personalizado de IAM."
      filter   = <<-EOT
        resource.type="iam_role"
        AND (protoPayload.methodName="google.iam.admin.v1.CreateRole"
        OR protoPayload.methodName="google.iam.admin.v1.DeleteRole"
        OR protoPayload.methodName="google.iam.admin.v1.UpdateRole")
      EOT
    }
    # El benchmark solo pide las reglas clásicas (gce_firewall_rule). Este repo
    # no las usa: modules/firewall crea network firewall policies, así que se
    # agregan sus métodos (crear, cambiar, borrar, asociar y sus reglas) sin
    # restringir resource.type, que para esos logs no está confirmado.
    firewall = {
      control  = "2.7"
      resource = "global"
      doc      = "Cambió una regla de firewall o una network firewall policy."
      filter   = <<-EOT
        (resource.type="gce_firewall_rule"
        AND (protoPayload.methodName:"compute.firewalls.insert"
        OR protoPayload.methodName:"compute.firewalls.patch"
        OR protoPayload.methodName:"compute.firewalls.update"
        OR protoPayload.methodName:"compute.firewalls.delete"))
        OR protoPayload.methodName:"compute.networkFirewallPolicies."
        OR protoPayload.methodName:"compute.regionNetworkFirewallPolicies."
      EOT
    }
    rutas = {
      control  = "2.8"
      resource = "global"
      doc      = "Se creó o borró una ruta de la VPC."
      filter   = <<-EOT
        resource.type="gce_route"
        AND (protoPayload.methodName:"compute.routes.delete"
        OR protoPayload.methodName:"compute.routes.insert")
      EOT
    }
    redes-vpc = {
      control  = "2.9"
      resource = "global"
      doc      = "Se creó, cambió o borró una red VPC o uno de sus peerings."
      filter   = <<-EOT
        resource.type="gce_network"
        AND (protoPayload.methodName:"compute.networks.insert"
        OR protoPayload.methodName:"compute.networks.patch"
        OR protoPayload.methodName:"compute.networks.delete"
        OR protoPayload.methodName:"compute.networks.removePeering"
        OR protoPayload.methodName:"compute.networks.addPeering")
      EOT
    }
    storage-iam = {
      control  = "2.10"
      resource = "gcs_bucket"
      doc      = "Cambiaron los permisos de un bucket de Cloud Storage."
      filter   = <<-EOT
        resource.type="gcs_bucket"
        AND protoPayload.methodName="storage.setIamPermissions"
      EOT
    }
    sql-config = {
      control  = "2.11"
      resource = "cloudsql_database"
      doc      = "Cambió la configuración de una instancia de Cloud SQL."
      filter   = <<-EOT
        resource.type="cloudsql_database"
        AND protoPayload.methodName="cloudsql.instances.update"
      EOT
    }
  }
}

# Las métricas de logs no admiten etiquetas.
resource "google_logging_metric" "audit" {
  for_each = local.audit_changes

  project     = var.project_id
  name        = "bnt-audit-${each.key}"
  description = "CIS ${each.value.control}: ${each.value.doc}"
  filter      = trimspace(each.value.filter)

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"
  }
}

# Se disparan con el primer evento en una ventana de 5 minutos. Varios de estos
# cambios los hace el propio pipeline (un PR que toca el firewall o los
# permisos de un bucket): la alerta sonará también entonces, y es lo esperado.
resource "google_monitoring_alert_policy" "audit" {
  for_each = local.audit_changes

  project               = var.project_id
  display_name          = "bnt-audit-${each.key}"
  combiner              = "OR"
  notification_channels = local.channels
  user_labels           = local.labels

  documentation {
    content   = "CIS ${each.value.control}. ${each.value.doc} Revisar en los logs de auditoría quién lo hizo y si salió de un PR aprobado."
    mime_type = "text/markdown"
  }

  conditions {
    display_name = each.value.doc
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.audit[each.key].name}\" AND resource.type=\"${each.value.resource}\""
      comparison      = "COMPARISON_GT"
      threshold_value = 0
      duration        = "0s"

      aggregations {
        alignment_period     = "300s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
      }
    }
  }
}
