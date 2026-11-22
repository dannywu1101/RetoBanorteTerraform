# Evidencia — medición del pipeline (22 de noviembre de 2026)

Objetivo 1 de CLAUDE.md: desplegar la plataforma desde cero en **menos de 90 minutos** con un solo pipeline.

## Qué se midió

Se destruyó la capa de cómputo de dev (14 recursos: clúster GKE, bucket de datos, cuenta de la app y sus permisos) y se lanzó el workflow **Apply** a mano. El pipeline recorrió las 5 raíces y recreó lo destruido.

| Raíz | Inicio–fin (UTC) | Resultado |
|---|---|---|
| security | 23:34:00–23:34:23 | sin cambios |
| observability | 23:34:25–23:34:42 | sin cambios |
| shared | 23:34:25–23:34:41 | sin cambios |
| dev | 23:34:44–23:35:02 | sin cambios |
| workloads-dev | 23:35:04–23:39:38 | **recreó GKE, bucket y cuenta de la app** |

**Duración total del pipeline: 5 min 58 s.** Plan posterior: "No changes".

## Otras mediciones del mismo día

| Qué | Tiempo |
|---|---|
| Prod completo (red + GKE + Cloud SQL HA + réplica, 42 recursos) con Terraform | 15 min |
| Promoción de la réplica de DR | 36 s |

## Limitaciones (honestas)

- **No es un "desde cero" completo.** 0-bootstrap y 2-security no se recrean (las llaves de KMS no se pueden borrar), y Cloud SQL de dev no se destruyó: GCP no deja reusar el nombre de una instancia borrada durante unos 7 días.
- La red de dev no se recreó: al borrar Cloud SQL, Google tarda horas en liberar la conexión de Private Service Access.
- Estimación con lo medido: red (~2 min) + cómputo y datos de un entorno con HA y réplica (~15 min) + etapas sin cambios (~1 min) ≈ **20 min por entorno**; con dev, qa y prod en secuencia, del orden de 45–60 min, dentro de la meta de 90. No está medido de punta a punta.
