# Evidencia — segunda medición del pipeline (23 de noviembre de 2026)

Objetivo 1 de CLAUDE.md: desplegar la plataforma desde cero en **menos de 90 minutos** con un solo pipeline.

Segunda medición, después de la del 22 de noviembre (`medicion-pipeline-2026-11-22.md`). Cambia una cosa: dev ahora incluye el servidor LLM (ADR 0015).

**Resultado medido: el workflow Apply recreó la capa de cómputo de dev (18 recursos) en 9 min 15 s.** No es un "desde cero" completo; ver las limitaciones al final.

## Antes de destruir

| Comprobación | Resultado |
|---|---|
| `main` limpio y al día | Sí (merge del PR #23) |
| Último workflow Apply | Verde, sin cambios (1 min 31 s) |
| `terraform plan` en las 6 raíces | "No changes" en todas (61 s en total, en local) |

## Qué se destruyó

18 recursos de `5-workloads/dev`, con `terraform destroy` en local. Tardó **5 min 30 s**.

| Grupo | Recursos |
|---|---|
| GKE | Clúster `bnt-dev-app-gke`, cuenta de los nodos y sus 5 permisos (7) |
| Servidor LLM | VM `bnt-dev-app-llm`, su cuenta y sus 2 permisos (4) |
| Bucket | Bucket de datos (vacío) y el permiso de la app sobre él (2) |
| Cuenta de la app | Cuenta `bnt-dev-app`, sus 2 permisos de Cloud SQL y el de Workload Identity (4) |
| Cloud SQL | Solo el usuario IAM `app` de la base (1) |

## Qué no se destruyó y por qué

| Qué | Por qué |
|---|---|
| Instancia `bnt-dev-app-sql` y su base `app` | GCP no deja reusar el nombre de una instancia borrada durante unos 7 días |
| `0-bootstrap` y `2-security` | Las llaves de KMS no se pueden borrar nunca |
| `3-networks` (shared y dev) | Mientras exista Cloud SQL, la conexión de Private Service Access no se puede borrar; y al borrarlo tarda horas en liberarse |
| `6-observability` | No es parte del cómputo de dev |

Cómo se dejó fuera Cloud SQL: el `destroy` se hizo con `-target` sobre todo menos `module.sql`. El usuario IAM de la base sí entró, porque depende de la cuenta de la app y Terraform arrastra los dependientes de un `-target`.

## Medición del workflow Apply

Lanzado a mano desde GitHub (`workflow_dispatch`) sobre `main`. Corrida 45188539792. Horas en UTC.

| Job | Inicio–fin | Duración | Resultado |
|---|---|---|---|
| security | 13:54:18–13:54:46 | 28 s | sin cambios |
| observability | 13:54:48–13:55:04 | 16 s | sin cambios |
| shared | 13:54:49–13:55:09 | 20 s | sin cambios |
| dev | 13:55:11–13:55:25 | 14 s | sin cambios |
| workloads-dev | 13:55:27–14:03:28 | 8 min 1 s | **18 recursos creados** |

**Duración total del pipeline (13:54:14–14:03:29): 9 min 15 s.**

Dentro de `workloads-dev`, lo que más pesa:

| Recurso | Tiempo de creación |
|---|---|
| Clúster GKE Autopilot | 7 min 19 s |
| VM del servidor LLM | 27 s |
| Cuentas, permisos, bucket y usuario de la base | menos de 30 s cada uno |

El 22 de noviembre el mismo pipeline tardó 5 min 58 s. La diferencia está en el clúster: esta vez GKE tardó 7 min 19 s en crearlo. El servidor LLM no alargó el pipeline, porque se crea en paralelo con el clúster.

## Después del pipeline

| Comprobación | Resultado medido |
|---|---|
| `terraform plan` en las 6 raíces | "No changes" en todas (59 s en total, en local) |
| El clúster responde | Sí, por el endpoint DNS; un nodo `Ready` |
| La VM del LLM queda lista sola | A las 13:59:44, 3 min 33 s después de creada (instala Ollama y baja el modelo). Terminó antes que el pipeline |
| Pod `demo` con la imagen firmada | `1/1 Running`, desplegado por digest por el workflow Build |
| El modelo contesta desde un pod | Sí: 46 tokens a 7.1 tokens por segundo, 12.9 s en total |

El workflow Apply **no** despliega la aplicación: eso lo hace el workflow Build (ADR 0013). Se lanzó aparte:

| Job de Build | Duración |
|---|---|
| construir y firmar | 21 s |
| desplegar en dev | 3 min 32 s (casi todo, esperar a que Autopilot levante un nodo) |
| publicar paquete para prod | 15 s |
| **Total (14:03:57–14:07:57)** | **4 min 0 s** |

Del lanzamiento del Apply al pod firmado corriendo: **13 min 43 s** (13:54:14–14:07:57), contando los 28 s que pasaron entre un workflow y el otro, que se lanzó a mano.

## Qué falta para un "desde cero" completo

Lo de arriba es **medido**. Lo de esta tabla **no está medido** en esta corrida.

| Pieza | Estado | Dato disponible |
|---|---|---|
| KMS (`2-security`) y `0-bootstrap` | No se puede repetir en este proyecto: las llaves no se borran | Sin medición desde cero. Haría falta un proyecto nuevo |
| Cloud SQL de dev | No se recreó (nombre bloqueado 7 días) | Medido el 22 nov, en prod: red + GKE + Cloud SQL con HA y réplica en 15 min con Terraform local |
| Red (`3-networks`) | No se recreó | Estimado en unos 2 min; sin medición aislada |
| qa | Nunca se ha desplegado | Sin dato |
| prod por el pipeline | No se ha hecho: pide 2 aprobaciones y la cuota de SSD no alcanza para dev y prod a la vez | Solo la medición local del 22 nov |
| Dos workflows, no uno | Apply crea la infraestructura y Build despliega la app | La meta dice "un solo pipeline"; hoy son dos lanzamientos |

**Estimación** (no medición): unos 20 min por entorno con Cloud SQL (red ~2 min, cómputo y datos con HA ~15 min, etapas sin cambios ~1 min). Con dev, qa y prod en secuencia, del orden de 45 a 60 min, dentro de la meta de 90. Sigue sin estar medido de punta a punta.

## Nota sobre la medición

El primer intento de seguir la corrida tomó por error la corrida manual del 22 de noviembre (el script buscó "la última corrida manual" antes de que GitHub registrara la nueva). Se detectó porque las horas eran de ayer. Los tiempos de esta página salen de la corrida 45188539792, consultada con `gh run view`.
