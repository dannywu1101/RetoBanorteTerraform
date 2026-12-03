output "name" {
  description = "Nombre del administrador regional del grupo."
  value       = google_compute_region_instance_group_manager.this.name
}
