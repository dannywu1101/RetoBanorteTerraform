# Regla bucket_publico: ningún bucket de Cloud Storage puede ser público.
#   1. Ningún permiso, ACL ni política de un bucket o de sus objetos puede
#      darse a allUsers o allAuthenticatedUsers.
#   2. Todo google_storage_bucket debe declarar
#      public_access_prevention = "enforced". Si no se declara, GCP usa
#      "inherited", que permite hacerlo público después.
package main

miembros_publicos := {"allUsers", "allAuthenticatedUsers"}

# Variantes de ACL: la entidad viene como "allUsers" o "READER:allUsers".
es_publico(entidad) if entidad in miembros_publicos

es_publico(entidad) if {
	some m in miembros_publicos
	endswith(entidad, sprintf(":%s", [m]))
}

# Pares [dirección, miembro público] según el tipo de recurso.
acceso_publico contains [rc.address, m] if {
	some rc in recursos
	rc.type in {"google_storage_bucket_iam_member", "google_storage_bucket_iam_binding"}
	some m in object.get(despues(rc), "members", [object.get(despues(rc), "member", "")])
	es_publico(m)
}

acceso_publico contains [rc.address, m] if {
	some rc in recursos
	rc.type == "google_storage_bucket_iam_policy"
	politica := json.unmarshal(despues(rc).policy_data)
	some b in politica.bindings
	some m in b.members
	es_publico(m)
}

acceso_publico contains [rc.address, e] if {
	some rc in recursos
	rc.type in {
		"google_storage_bucket_access_control",
		"google_storage_default_object_access_control",
		"google_storage_object_access_control",
	}
	e := despues(rc).entity
	es_publico(e)
}

acceso_publico contains [rc.address, e] if {
	some rc in recursos
	rc.type in {"google_storage_bucket_acl", "google_storage_default_object_acl", "google_storage_object_acl"}
	some e in object.get(despues(rc), "role_entity", [])
	es_publico(e)
}

deny contains msg if {
	some [direccion, m] in acceso_publico
	msg := sprintf("%s: da acceso público (%s) a un bucket de Cloud Storage [bucket_publico]", [direccion, m])
}

deny contains msg if {
	some rc in recursos
	rc.type == "google_storage_bucket"
	object.get(despues(rc), "public_access_prevention", null) != "enforced"
	msg := sprintf("%s: el bucket debe declarar public_access_prevention = \"enforced\" [bucket_publico]", [rc.address])
}
