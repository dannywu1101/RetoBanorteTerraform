# Pruebas de las reglas. Correr con: conftest verify -p policies
# Cada caso arma un plan mínimo con la misma forma que `terraform show -json`.
package main

# --- Ayudantes ---------------------------------------------------------------

etiquetas_ok := {
	"env": "dev",
	"app": "workloads",
	"owner": "gcp-desarrolladores",
	"cost_center": "tec-reto",
	"managed_by": "terraform",
	"goog-terraform-provisioned": "true",
}

shielded_ok := [{"enable_secure_boot": true, "enable_vtpm": true, "enable_integrity_monitoring": true}]

cambio(tipo, after) := cambio_con(tipo, after, {}, ["create"])

cambio_con(tipo, after, desconocidos, acciones) := {
	"address": sprintf("%s.prueba", [tipo]),
	"mode": "managed",
	"type": tipo,
	"change": {"actions": acciones, "after": after, "after_unknown": desconocidos},
}

plan(cambios) := {"resource_changes": cambios}

bucket_ok := cambio("google_storage_bucket", {
	"public_access_prevention": "enforced",
	"terraform_labels": etiquetas_ok,
})

# Cuántos mensajes deny llevan la etiqueta de la regla.
fallas(regla, entrada) := count([m |
	some m in deny with input as entrada
	contains(m, sprintf("[%s]", [regla]))
])

# --- bucket_publico ----------------------------------------------------------

test_bucket_privado_pasa if {
	entrada := plan([
		bucket_ok,
		cambio("google_storage_bucket_iam_member", {"member": "serviceAccount:app@ejemplo.iam.gserviceaccount.com", "role": "roles/storage.objectUser"}),
	])
	count(deny) == 0 with input as entrada
}

test_iam_member_allusers_falla if {
	entrada := plan([bucket_ok, cambio("google_storage_bucket_iam_member", {"member": "allUsers", "role": "roles/storage.objectViewer"})])
	fallas("bucket_publico", entrada) == 1
}

test_iam_member_allauthenticated_falla if {
	entrada := plan([cambio("google_storage_bucket_iam_member", {"member": "allAuthenticatedUsers", "role": "roles/storage.objectViewer"})])
	fallas("bucket_publico", entrada) == 1
}

test_iam_binding_con_publico_falla if {
	entrada := plan([cambio("google_storage_bucket_iam_binding", {"members": ["group:equipo@ejemplo.com", "allUsers"], "role": "roles/storage.objectViewer"})])
	fallas("bucket_publico", entrada) == 1
}

test_iam_policy_con_publico_falla if {
	politica := json.marshal({"bindings": [{"role": "roles/storage.objectViewer", "members": ["allAuthenticatedUsers"]}]})
	entrada := plan([cambio("google_storage_bucket_iam_policy", {"policy_data": politica})])
	fallas("bucket_publico", entrada) == 1
}

test_acl_publica_falla if {
	entrada := plan([
		cambio("google_storage_bucket_acl", {"role_entity": ["OWNER:project-owners-1", "READER:allUsers"]}),
		cambio("google_storage_default_object_access_control", {"entity": "allUsers", "role": "READER"}),
	])
	fallas("bucket_publico", entrada) == 2
}

test_bucket_sin_prevencion_falla if {
	entrada := plan([cambio("google_storage_bucket", {"terraform_labels": etiquetas_ok})])
	fallas("bucket_publico", entrada) == 1
}

test_bucket_prevencion_inherited_falla if {
	entrada := plan([cambio("google_storage_bucket", {"public_access_prevention": "inherited", "terraform_labels": etiquetas_ok})])
	fallas("bucket_publico", entrada) == 1
}

test_bucket_que_se_borra_no_cuenta if {
	entrada := plan([cambio_con("google_storage_bucket_iam_member", null, {}, ["delete"])])
	count(deny) == 0 with input as entrada
}

test_data_source_no_cuenta if {
	fuente := object.union(cambio("google_storage_bucket", {"public_access_prevention": "inherited"}), {"mode": "data"})
	count(deny) == 0 with input as plan([fuente])
}

# --- shielded_vm -------------------------------------------------------------

test_vm_shielded_pasa if {
	entrada := plan([cambio("google_compute_instance", {"shielded_instance_config": shielded_ok, "terraform_labels": etiquetas_ok})])
	count(deny) == 0 with input as entrada
}

test_vm_sin_bloque_shielded_falla if {
	entrada := plan([cambio("google_compute_instance", {"shielded_instance_config": [], "terraform_labels": etiquetas_ok})])
	fallas("shielded_vm", entrada) == 1
}

test_vm_sin_secure_boot_falla if {
	cfg := [{"enable_secure_boot": false, "enable_vtpm": true, "enable_integrity_monitoring": true}]
	entrada := plan([cambio("google_compute_instance", {"shielded_instance_config": cfg, "terraform_labels": etiquetas_ok})])
	fallas("shielded_vm", entrada) == 1
	some m in deny with input as entrada
	contains(m, "enable_secure_boot")
}

test_plantilla_sin_vtpm_falla if {
	cfg := [{"enable_secure_boot": true, "enable_vtpm": false, "enable_integrity_monitoring": true}]
	entrada := plan([
		cambio("google_compute_instance_template", {"shielded_instance_config": cfg, "terraform_labels": etiquetas_ok}),
		cambio("google_compute_region_instance_template", {"terraform_labels": etiquetas_ok}),
	])
	fallas("shielded_vm", entrada) == 2
}

# --- etiquetas ---------------------------------------------------------------

test_etiquetas_completas_pasa if {
	count(deny) == 0 with input as plan([bucket_ok])
}

test_falta_una_etiqueta_falla if {
	etiquetas := object.remove(etiquetas_ok, ["owner"])
	entrada := plan([cambio("google_kms_crypto_key", {"terraform_labels": etiquetas})])
	fallas("etiquetas", entrada) == 1
	some m in deny with input as entrada
	contains(m, "owner")
}

test_etiqueta_vacia_falla if {
	etiquetas := object.union(etiquetas_ok, {"app": ""})
	entrada := plan([cambio("google_kms_crypto_key", {"terraform_labels": etiquetas})])
	fallas("etiquetas", entrada) == 1
}

test_recurso_sin_etiquetas_tambien_se_revisa_en_no_op if {
	entrada := plan([cambio_con("google_container_cluster", {"terraform_labels": {"env": "dev"}}, {}, ["no-op"])])
	fallas("etiquetas", entrada) == 1
}

test_etiqueta_por_conocer_cuenta if {
	etiquetas := object.remove(etiquetas_ok, ["owner"])
	entrada := plan([cambio_con("google_kms_crypto_key", {"terraform_labels": etiquetas}, {"terraform_labels": {"owner": true}}, ["create"])])
	count(deny) == 0 with input as entrada
}

test_etiquetas_desconocidas_no_se_juzgan if {
	entrada := plan([cambio_con("google_kms_crypto_key", {}, {"terraform_labels": true}, ["create"])])
	count(deny) == 0 with input as entrada
}

# Recursos sin etiquetas de GCP no se revisan aunque no traigan ninguna.
test_recurso_sin_soporte_de_etiquetas_pasa if {
	entrada := plan([
		cambio("google_compute_network", {"name": "red"}),
		cambio("google_kms_key_ring", {"name": "llavero"}),
	])
	count(deny) == 0 with input as entrada
}

# Falso positivo evitado: el canal de notificación usa "labels" para su
# configuración (el correo), no para etiquetas, y no tiene terraform_labels.
test_canal_de_notificacion_no_se_revisa if {
	entrada := plan([cambio("google_monitoring_notification_channel", {"labels": {"email_address": "equipo@ejemplo.com"}, "type": "email"})])
	count(deny) == 0 with input as entrada
}

test_cloud_sql_con_etiquetas_pasa if {
	entrada := plan([cambio("google_sql_database_instance", {"settings": [{"user_labels": object.remove(etiquetas_ok, ["goog-terraform-provisioned"])}]})])
	count(deny) == 0 with input as entrada
}

test_cloud_sql_sin_etiquetas_falla if {
	entrada := plan([cambio("google_sql_database_instance", {"settings": [{"user_labels": {"env": "dev"}}]})])
	fallas("etiquetas", entrada) == 1
}

test_managed_by_distinto_de_terraform_falla if {
	etiquetas := object.union(etiquetas_ok, {"managed_by": "manual"})
	entrada := plan([
		cambio("google_kms_crypto_key", {"terraform_labels": etiquetas}),
		cambio("google_sql_database_instance", {"settings": [{"user_labels": etiquetas}]}),
	])
	fallas("etiquetas", entrada) == 2
}

test_etiqueta_con_solo_espacios_falla if {
	etiquetas := object.union(etiquetas_ok, {"owner": "   "})
	entrada := plan([cambio("google_kms_crypto_key", {"terraform_labels": etiquetas})])
	fallas("etiquetas", entrada) == 1
}
