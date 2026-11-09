# Verificación de no solapamiento entre las subredes del hub y on-prem.
# Terraform no trae una función de "¿se solapan estos CIDR?", así que cada bloque
# se convierte a un par de enteros (primera y última IP) y se comparan intervalos.
# El resultado (local.cidr_conflicts) se exige vacío con una precondición en la VPC:
# no puede ir en el bloque validation de la variable porque ahí Terraform no
# permite usar locals que dependan de la misma variable (forma un ciclo).

locals {
  own_cidrs     = { for k, s in var.subnets : "subred:${k}" => s.cidr }
  foreign_cidrs = { for c in var.onprem_cidrs : "onprem:${c}" => c }

  # IP "a.b.c.d" -> a*256^3 + b*256^2 + c*256 + d. cidrhost(c, 0) es la primera IP
  # del bloque y cidrhost(c, -1) la última. Los CIDR inválidos se omiten aquí
  # porque ya los reporta su propia validación.
  cidr_ranges = {
    for k, c in merge(local.own_cidrs, local.foreign_cidrs) : k => {
      start = sum([for i, o in split(".", cidrhost(c, 0)) : tonumber(o) * pow(256, 3 - i)])
      end   = sum([for i, o in split(".", cidrhost(c, -1)) : tonumber(o) * pow(256, 3 - i)])
    } if can(cidrhost(c, 0))
  }

  own_keys     = [for k in keys(local.own_cidrs) : k if contains(keys(local.cidr_ranges), k)]
  foreign_keys = [for k in keys(local.foreign_cidrs) : k if contains(keys(local.cidr_ranges), k)]

  # Dos intervalos [a1,a2] y [b1,b2] se solapan si a1 <= b2 y b1 <= a2.
  cidr_conflicts = concat(
    # propios contra ajenos (on-prem)
    [
      for p in setproduct(local.own_keys, local.foreign_keys) : "${p[0]} <-> ${p[1]}"
      if local.cidr_ranges[p[0]].start <= local.cidr_ranges[p[1]].end && local.cidr_ranges[p[1]].start <= local.cidr_ranges[p[0]].end
    ],
    # propios entre sí (i < j evita comparar un rango consigo mismo y duplicar pares)
    flatten([
      for i, a in local.own_keys : [
        for j, b in local.own_keys : "${a} <-> ${b}"
        if i < j && local.cidr_ranges[a].start <= local.cidr_ranges[b].end && local.cidr_ranges[b].start <= local.cidr_ranges[a].end
      ]
    ]),
  )
}
