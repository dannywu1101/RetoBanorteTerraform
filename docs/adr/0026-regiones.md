# ADR 0026 — Regiones: us-central1 como primaria y us-east4 para DR

- **Estado:** aceptada por el equipo el 25 de noviembre de 2026; sin respuesta de Banorte. La residencia de datos (y con ella northamerica-south1, Querétaro) es una **pregunta sin responder**: no se le ha preguntado a Banorte (pendiente 6 de la sección 7 de `CLAUDE.md`).
- **Fecha:** 2026-11-25

## Contexto

`CLAUDE.md` fija dos regiones (§3.3 y regla 5 de §6): **us-central1** y
**us-east4**. El código ya las usa en todas partes, pero la razón no estaba
escrita en un ADR. Este ADR la deja por escrito y separa lo decidido de lo que
sigue abierto.

Ubicación de cada región según la documentación de Google
(https://docs.cloud.google.com/storage/docs/locations):

| Región | Ubicación | Papel |
|---|---|---|
| us-central1 | Council Bluffs, Iowa | Primaria: dev, qa, prod |
| us-east4 | Ashburn, Virginia | DR de prod (réplica de Cloud SQL, subred de prod, keyring de prod-DR) |
| northamerica-south1 | Querétaro, México | No se usa (ver "Pregunta abierta") |

## Decisión

1. **us-central1 es la región primaria** de los tres entornos. Razones:
   - **Catálogo:** todos los servicios que el equipo aplicó en el sandbox
     (GKE Autopilot, Cloud SQL con HA, Cloud Run, Memorystore, Binary
     Authorization, Config Sync, entre otros) se crearon y probaron en
     us-central1. No se revisó servicio por servicio contra la página de
     ubicaciones de Google: la prueba es que se aplicaron ahí.
   - **Latencia a México:** está en el centro de Estados Unidos,
     geográficamente más cerca de México que las regiones de la costa oeste o
     del noreste. **No se midió**: no hay cifra de latencia desde las oficinas
     de Banorte.
2. **us-east4 es la región de DR** de prod: está lejos de us-central1 (otra
   zona de falla geográfica) y el equipo ya creó ahí la réplica de Cloud SQL y
   la promovió en el simulacro del 22 de noviembre
   (`docs/runbooks/simulacro-dr-2026-11-22.md`). dev y qa no tienen DR.
3. **Cómo se hace cumplir, en dos capas:**
   - **Política de organización `gcp.resourceLocations`** en `stages/1-org`
     (`policies.tf`, `allowed_locations = ["us-central1", "us-east4"]`). El
     módulo `org-policies` la escribe con los grupos de valores
     `in:us-central1-locations` e `in:us-east4-locations`
     (`modules/org-policies/main.tf`), que según el nombre del grupo incluyen
     la región y sus zonas. **No está aplicada:** `1-org` es código sin
     desplegar porque no hay organización (ADR 0021).
   - **Validaciones en los módulos:** 17 módulos rechazan cualquier otra
     región en sus variables (26 validaciones `contains([...])` o `regex`),
     incluida la del propio `org-policies`, que no acepta otras regiones en
     `allowed_locations`. Esta capa sí funciona hoy en el sandbox: un plan con
     otra región falla antes de llegar a GCP.

## Pregunta abierta: residencia de datos y Querétaro

**No se le ha preguntado a Banorte** si hay un requisito de residencia de
datos (que los datos de clientes no salgan de México). Si lo hay, las regiones
cambiarían hacia **northamerica-south1 (Querétaro)**. Es una decisión del
equipo dejarla abierta, no una respuesta de Banorte.

Lo que dice la documentación oficial sobre northamerica-south1 (revisado el 25
de noviembre de 2026):

| Servicio que usa el repo | ¿Está en northamerica-south1? | Fuente |
|---|---|---|
| Compute Engine | Sí | https://docs.cloud.google.com/compute/docs/regions-zones |
| Cloud SQL para PostgreSQL | Sí | https://docs.cloud.google.com/sql/docs/postgres/locations |
| Cloud Storage | Sí (región "Querétaro") | https://docs.cloud.google.com/storage/docs/locations |
| Cloud KMS | Sí (Cloud HSM solo multi-tenant; sin Cloud EKM) | https://docs.cloud.google.com/kms/docs/locations |
| Artifact Registry | Sí | https://docs.cloud.google.com/artifact-registry/docs/repositories/repo-locations |
| Cloud Run | Sí | https://docs.cloud.google.com/run/docs/locations |
| Filestore | Sí (zonas a, b y c) | https://docs.cloud.google.com/filestore/docs/regions |
| GKE (Autopilot) | **No verificado** | — |
| Memorystore para Redis | **No verificado** (la página de ubicaciones no cargó) | — |
| Secret Manager | **No verificado** | — |
| Cloud Logging (buckets) | **No verificado** | — |
| Binary Authorization | **No verificado** | — |
| Backup and DR | **No verificado** (la página de regiones no cargó) | — |
| HA VPN, Cloud Router, Cloud NAT | **No verificado** | — |

Que Compute Engine exista **no** se tomó como prueba de que exista GKE.

Dato de la misma página de Cloud Storage que importa para DR: Querétaro tiene
tres zonas alojadas en uno o dos centros de datos físicos, y Google avisa que
en un desastre poco probable los datos de esa región pueden perderse. Una
región en México sería primaria; la región de DR tendría que seguir fuera de
Querétaro (y entonces fuera de México) o aceptar ese riesgo. **Sin decidir.**

### Qué habría que cambiar si la respuesta es "sí, residencia en México"

- La lista de `allowed_locations` en `stages/1-org` y la validación de
  `modules/org-policies`.
- Las 26 validaciones de región en los 17 módulos.
- Los valores de región en 23 archivos `.tf` de `stages/` (sin contar
  pruebas), los workflows (`build.yml`) y varios scripts.
- Los keyrings y llaves de KMS: las llaves no se borran (ADR 0008), así que
  se crearían otras en la región nueva.
- Recrear lo desplegado: Cloud SQL, GKE, buckets y repositorios no se mueven
  de región; se crean de nuevo y se migran los datos.
- Revisar uno por uno los servicios marcados "No verificado" arriba antes de
  decidir.

## Alternativas consideradas

| Opción | Por qué no (por ahora) |
|---|---|
| northamerica-south1 como primaria | Depende de la pregunta de residencia, sin respuesta; varios servicios del repo sin verificar ahí |
| Una sola región | No protege contra la caída de una región completa; el RTO ≤ 4 h depende de tener a dónde conmutar |
| us-west* como DR | Más lejos de México; us-east4 ya está probada en el simulacro |

## Consecuencias

- Las dos regiones quedan fijas en el código y en la política (cuando exista
  la organización).
- La pregunta de residencia sigue en la sección 7 de `CLAUDE.md`; si Banorte
  responde, se escribe un ADR nuevo que reemplace a este.
- Riesgo conocido de la política, sin confirmar contra GCP: los buckets
  `_Default` de Cloud Logging son globales y `gcp.resourceLocations` podría
  impedir crearlos en proyectos nuevos (ver la sección "Sin confirmar contra
  GCP" de `stages/1-org/README.md`).
