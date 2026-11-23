output "name" {
  description = "Nombre de la instancia."
  value       = google_filestore_instance.this.name
}

output "id" {
  description = "ID completo de la instancia."
  value       = google_filestore_instance.this.id
}

output "ip_address" {
  description = "IP privada de la instancia (se conoce al crearla)."
  value       = google_filestore_instance.this.networks[0].ip_addresses[0]
}

output "file_share_name" {
  description = "Nombre del recurso compartido NFS."
  value       = google_filestore_instance.this.file_shares[0].name
}

output "export_path" {
  description = "Ruta para montar por NFS: <ip>:/<recurso compartido> (se conoce al crear la instancia)."
  value       = "${google_filestore_instance.this.networks[0].ip_addresses[0]}:/${google_filestore_instance.this.file_shares[0].name}"
}
