output "id" {
  description = "ID del servicio de Cloud Run."
  value       = google_cloud_run_v2_service.this.id
}

output "name" {
  description = "Nombre del servicio (bnt-<entorno>-run-<nombre>)."
  value       = google_cloud_run_v2_service.this.name
}

output "uri" {
  description = "URL *.run.app del servicio; con ingreso interno solo responde a quien llegue por la red privada."
  value       = google_cloud_run_v2_service.this.uri
}

output "service_account_email" {
  description = "Correo de la cuenta de servicio del servicio, para darle permisos sobre otros recursos."
  value       = google_service_account.this.email
}

output "latest_ready_revision" {
  description = "Última revisión lista del servicio."
  value       = google_cloud_run_v2_service.this.latest_ready_revision
}

# Las tres siguientes repiten entradas: sirven para que las raíces prueben que
# pasaron la imagen, la llave y los invocadores correctos.
output "image" {
  description = "Imagen que corre el servicio, por digest."
  value       = google_cloud_run_v2_service.this.template[0].containers[0].image
}

output "kms_key" {
  description = "Llave KMS que cifra la imagen del servicio."
  value       = google_cloud_run_v2_service.this.template[0].encryption_key
}

output "invokers" {
  description = "Quién puede invocar el servicio."
  value       = toset(keys(google_cloud_run_v2_service_iam_member.invoker))
}
