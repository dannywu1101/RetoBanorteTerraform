output "folder_ids" {
  description = "ID de cada carpeta por clave, con la forma folders/<n>."
  value       = { for k, f in google_folder.this : k => f.name }
}

output "folder_numbers" {
  description = "Número de cada carpeta por clave (sin el prefijo folders/)."
  value       = { for k, f in google_folder.this : k => f.folder_id }
}
