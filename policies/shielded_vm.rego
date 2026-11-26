# Regla shielded_vm: toda VM y toda plantilla de VM debe ser Shielded VM con
# las tres protecciones encendidas: secure boot, vTPM e integrity monitoring.
# Si el bloque shielded_instance_config no se declara, el proveedor deja
# secure boot apagado; por eso se exige declararlo.
package main

tipos_vm := {
	"google_compute_instance",
	"google_compute_instance_template",
	"google_compute_region_instance_template",
}

banderas_shielded := ["enable_secure_boot", "enable_vtpm", "enable_integrity_monitoring"]

config_shielded(rc) := primero(object.get(despues(rc), "shielded_instance_config", []))

deny contains msg if {
	some rc in recursos
	rc.type in tipos_vm
	cfg := config_shielded(rc)
	faltan := [f | some f in banderas_shielded; object.get(cfg, f, false) != true]
	count(faltan) > 0
	msg := sprintf("%s: Shielded VM incompleta, falta encender %s [shielded_vm]", [rc.address, concat(", ", faltan)])
}
