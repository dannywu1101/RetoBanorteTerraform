# Regla etiquetas: todo recurso que admite etiquetas debe traer las 5 de la
# especificación de Banorte, con valor no vacío.
#
# Qué recursos "admiten etiquetas": los que tienen el atributo
# terraform_labels en el plan. El proveedor de Google lo agrega solo a los
# recursos con etiquetas de GCP (incluye GKE, que las llama resource_labels).
# No se usa el atributo labels porque algunos recursos lo usan para otra cosa:
# google_monitoring_notification_channel guarda ahí la configuración del canal
# (por ejemplo, el correo), no etiquetas.
#
# Caso aparte: Cloud SQL no tiene terraform_labels; sus etiquetas están en
# settings[0].user_labels.
package main

etiquetas_obligatorias := {"env", "app", "owner", "cost_center", "managed_by"}

# Claves de etiquetas presentes. Una clave cuyo valor se conocerá hasta el
# apply cuenta como presente (aparece en after_unknown).
claves_conocidas(etiquetas) := {k | some k, v in etiquetas; v != ""}

claves_por_conocer(marcas) := {k | some k, v in marcas; v == true} if is_object(marcas)

else := set()

etiquetas_de(rc) := claves if {
	"terraform_labels" in object.keys(despues(rc))
	object.get(desconocido(rc), "terraform_labels", false) != true
	conocidas := claves_conocidas(object.get(despues(rc), "terraform_labels", {}))
	claves := conocidas | claves_por_conocer(object.get(desconocido(rc), "terraform_labels", {}))
}

etiquetas_de(rc) := claves if {
	rc.type == "google_sql_database_instance"
	s := despues(rc).settings[0]
	conocidas := claves_conocidas(object.get(s, "user_labels", {}))
	marcas := object.get(primero(object.get(desconocido(rc), "settings", [])), "user_labels", {})
	claves := conocidas | claves_por_conocer(marcas)
}

deny contains msg if {
	some rc in recursos
	claves := etiquetas_de(rc)
	faltan := etiquetas_obligatorias - claves
	count(faltan) > 0
	msg := sprintf("%s: faltan etiquetas obligatorias: %s [etiquetas]", [rc.address, concat(", ", sort(faltan))])
}
