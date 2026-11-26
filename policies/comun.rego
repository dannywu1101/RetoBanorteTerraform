# Políticas como código sobre el plan de Terraform en JSON
# (terraform show -json <plan>). Las evalúa Conftest en el workflow
# "Políticas" y sus pruebas corren con `conftest verify -p policies`.
#
# Todas las reglas viven en el paquete main (el que Conftest evalúa por
# defecto) y producen mensajes `deny`. Los mensajes solo llevan la dirección
# del recurso en Terraform y el nombre de la regla: nunca el ID del proyecto,
# nombres de buckets ni cuentas.
package main

# Recursos que quedarán existiendo después del plan: administrados (no data
# sources) y que no se borran. Incluye los que no cambian ("no-op") para que
# también se revise lo que ya está desplegado.
recursos contains rc if {
	some rc in input.resource_changes
	rc.mode == "managed"
	rc.change.after != null
}

# Valores conocidos tras el plan y la lista de campos que se conocerán hasta
# el apply. after_unknown puede faltar en planes armados a mano.
despues(rc) := rc.change.after

desconocido(rc) := object.get(rc.change, "after_unknown", {})

# Primer elemento de una lista (los bloques anidados llegan como listas), o un
# objeto vacío si la lista está vacía o no es lista.
primero(lista) := x if {
	is_array(lista)
	x := lista[0]
} else := {}
