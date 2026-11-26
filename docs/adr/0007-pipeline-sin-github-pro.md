# ADR 0007 — Pipeline de CI/CD sin GitHub Pro

- **Estado:** aceptada (opción temporal hasta tener GitHub Pro de estudiante o una organización del Tec).
- **Fecha:** 2026-11-19

## Contexto

CLAUDE.md §3.6 pide: pull request con validaciones y plan → aprobación (dev
automático, qa tras pruebas, prod con 2 revisores) → el pipeline aplica.

El repositorio es **privado** y está en el **plan gratuito** de GitHub. Con ese
plan GitHub no ofrece (respuesta de la API: `403 Upgrade to GitHub Pro or make
this repository public`):

- protección de ramas ni rulesets;
- *environments* con revisores obligatorios.

El repo no puede hacerse público y el equipo no va a pagar una suscripción.

## Decisión

Cuatro workflows en `.github/workflows/`:

| Workflow | Cuándo | Qué hace | Cuenta de GCP |
|---|---|---|---|
| `ci.yml` | Cada pull request a `main` | `scripts/verificar.sh` y `terraform plan` de cada raíz, publicado como comentario | plan (solo lectura) |
| `apply.yml` | Push a `main` o a mano | shared → dev → qa → red de prod (plan → **2 aprobaciones** → apply) → cómputo y datos de prod (plan → **2 aprobaciones** → apply) | apply |
| `drift.yml` | Diario 7:00 (CDMX) o a mano | `plan -detailed-exitcode`; abre un issue si hay drift | plan |
| `push-directo.yml` | Push a `main` | Abre un issue si el commit no vino de un pull request | ninguna |
| `infracost.yml` | Cada pull request a `main` (agregado el 25 nov 2026) | Comenta la diferencia de costo de las raíces de `TF_ROOTS`; se salta sin el secreto `INFRACOST_API_KEY` (deuda 7) | ninguna |

Controles que reemplazan lo que GitHub no da gratis:

1. **Aprobación de prod con la acción `trstringer/manual-approval`:** abre un issue y espera 2 comentarios "approve" de `PROD_APPROVERS`. Quien hizo el merge no cuenta como aprobador. Prod va en **dos etapas** (red, y luego cómputo y datos), cada una con su plan y sus 2 aprobaciones; una etapa sin cambios no pide aprobación (ver "Cambio del 23 de noviembre").
2. **Restricción por usuario en GCP:** la cuenta de apply solo acepta tokens de `main` disparados por los usuarios de `apply_actors` (0-bootstrap). Un colaborador nuevo o un bot no puede aplicar aunque haga push.
3. **Alerta de push directo:** detecta, no bloquea.
4. **Interruptor `PIPELINE_ENABLED`:** nada toca GCP hasta que se migre el estado y se encienda a propósito.
5. **`TF_ROOTS`:** el pipeline solo maneja los entornos de la lista (por defecto `shared` y `dev`), para no crear qa y prod sin querer.

Otros detalles: todas las acciones están fijadas por SHA, cada job tiene solo
los permisos que usa, ningún job usa `environment:` (cambiaría el `sub` del
token y Workload Identity lo rechazaría) y el texto que viene de GitHub nunca
se interpola directo en los comandos.

## Deuda y riesgos (regla 6 de CLAUDE.md)

| # | Deuda | Impacto | Cómo se cierra |
|---|---|---|---|
| 1 | `main` no está protegida | Cualquier colaborador puede hacer push directo a `main` y el pipeline aplica (dev/qa sin aprobación) | GitHub Pro de estudiante u organización del Tec; activar protección de rama |
| 2 | La aprobación vive en un archivo del repo | Un colaborador con escritura puede editar `apply.yml` en `main` y quitar la aprobación | Igual que 1, más environments con revisores |
| 3 | La alerta de push directo solo detecta | El cambio ya se aplicó cuando llega el aviso | Igual que 1 |
| 4 | El plan guardado de prod viaja como artifact | Puede contener valores sensibles en claro (la clave de la VPN real); se borra en 1 día | Separar el estado de la VPN o usar environments |
| 5 | Minutos de Actions | Plan gratuito: 2,000 min/mes. Estimado: PR ≈ 10 min, apply ≈ 6 min, drift ≈ 4 min/día (≈ 120/mes), cada aprobación hasta 360 min (6 h, subido el 24 nov 2026; antes 60 min y dos corridas caducaron) | Vigilar el uso en Settings → Billing |
| 6 | "Plan con costo" de §3.6 | No implementado: Infracost necesita una API key | Crear la key gratuita y agregar un paso al CI |
| 7 | Costo de Infracost en el PR (25 nov 2026; avanza la deuda 6) | Workflow aparte `infracost.yml` (no toca `ci.yml`): en cada PR a `main` corre `infracost/actions/diff` v5.0.1 (fijada por SHA, imagen `ghcr.io/infracost/ci` v2.1.6 fijada por digest) sobre las raíces de `TF_ROOTS` en `main` y en el PR, y comenta la diferencia de costo mensual. Lee el código (sin plan y **sin credenciales de GCP**; permisos `contents: read` y `pull-requests: write`); los valores de `terraform_remote_state` quedan desconocidos, así que algunos costos pueden salir como "por uso" o en 0. El código se analiza en el runner; a Infracost Cloud solo suben la estimación y los metadatos del PR (según su documentación, sin verificar). **Sin el secreto `INFRACOST_API_KEY` el job se salta con un aviso y termina en verde.** Minutos: cada evento del PR (abrir o empujar) es una corrida; saltada tarda segundos pero GitHub cobra 1 min (redondea cada job al minuto); con la llave, ESTIMADO 2 a 3 min (bajar la imagen, ~685 MB sin comprimir, y escanear base y head), sin medir. Un PR típico con 3 empujes: ~3 min sin llave, ~6 a 9 min con llave, que se suman al presupuesto de Actions | Crear la llave: entrar a [dashboard.infracost.io](https://dashboard.infracost.io) (cuenta gratuita) → Organization settings → CLI tokens → **Create CLI v2 tokens**; copiar el token y guardarlo en GitHub → Settings → Secrets and variables → Actions → New repository secret, nombre `INFRACOST_API_KEY`. Debe ser un token **CLI v2**: una llave vieja `ico-…` no la acepta (https://github.com/infracost/ci#getting-started). Vigilar los minutos en Settings → Billing |
| 8 | Dueños de código por área (`.github/CODEOWNERS`, 25 nov 2026) | El archivo asigna dueños por área: red (`stages/3-networks/` y los módulos de red), seguridad (`stages/0-bootstrap/`, `1-org/`, `2-security/` y los módulos `kms`, `binary-authorization`, `vpc-sc`, `iam` y `org-policies`) y plataforma (el resto: `5-workloads`, `6-observability`, `.github/`, `app/`), con dos dueños por área tomados de `PROD_APPROVERS`. **Efecto real hoy: ninguno.** La página de planes de GitHub pone "Code owners" entre las herramientas para repositorios privados de GitHub Pro y Team, no de Free (https://docs.github.com/en/get-started/learning-about-github/githubs-plans). Con Pro, GitHub pide revisión automática a los dueños cuando un PR toca sus archivos (no en borradores), pero **no obliga** a que aprueben: eso solo pasa si una regla de protección de rama activa "Require review from Code Owners" (https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/about-code-owners), y la protección de rama tampoco está en Free (deuda 1). No se probó: GitHub lee el archivo de la rama base y no está en `main` | Igual que 1: con GitHub Pro el archivo empieza a pedir revisiones solo; con protección de rama y "Require review from Code Owners" la revisión del dueño pasa a ser obligatoria. Al tener organización, cambiar las personas por equipos de GitHub equivalentes a los grupos `gcp-*` (cada equipo debe tener permiso de escritura explícito en el repo) |

Con la aprobación excluyendo a quien hizo el merge, si Danny hace el merge
solo quedan `gmonmarr` y `mcardenas3` como aprobadores y **ambos** deben
aprobar. Fernando no es colaborador del repo todavía.

## Cambio del 23 de noviembre: prod en dos etapas

Al medir el despliegue completo (`docs/runbooks/medicion-completa-2026-11-23.md`)
se vio que el pipeline no podía levantar prod desde cero en una corrida: un
solo job planeaba la red de prod y `workloads-prod` juntos, y el plan de
`workloads-prod` necesita las salidas de una red que todavía no existía.

Ahora hay dos etapas en la misma corrida:

1. **Red de prod:** plan → 2 aprobaciones → apply.
2. **Cómputo y datos de prod:** plan (ya con la red creada) → 2 aprobaciones → apply.

Se conserva la garantía principal: lo que se aplica es exactamente el plan que
vieron los aprobadores. Cada etapa usa `plan -detailed-exitcode`; si no hay
cambios, no pide aprobación ni aplica. Un cambio normal toca una sola etapa y
pide 2 aprobaciones, como antes; levantar prod desde cero pide 4.

Si la aprobación de la red se niega o vence, la segunda etapa no corre.

Alternativa descartada: una sola aprobación y planear `workloads-prod` después
de aplicar la red. Es más cómodo, pero el cómputo y la base de prod se
aplicarían sin que nadie viera su plan.

**Estado:** probado a medias el 23 de noviembre (corrida 45207303782), con la
red de prod ya creada y `prod` y `workloads-prod` en `TF_ROOTS`:

| Paso | Resultado |
|---|---|
| Plan de la red de prod | "No changes" |
| Aprobación y apply de la red | Saltados, como debe ser sin cambios |
| Plan de `workloads-prod` | Correcto: 18 por crear. Antes del cambio este plan no se podía calcular en la misma corrida que crea la red |
| Aprobación de `workloads-prod` | Quedó esperando; la corrida se canceló ahí |

**No probado:** la ruta completa desde cero, con la red creada por el propio
pipeline y las 4 aprobaciones de dos personas distintas a quien lanza.

### Excepción para mediciones en el sandbox

Dos variables del repositorio relajan la aprobación sin tocar el código:

| Variable | Por defecto | Para medir |
|---|---|---|
| `PROD_MIN_APPROVALS` | 2 (si no existe) | `1` |
| `PROD_ALLOW_SELF_APPROVAL` | apagada: quien lanza no aprueba | `true` |

Con las dos puestas, una sola persona lanza la corrida y la aprueba. Se usa
solo para medir el pipeline o hacer simulacros en el sandbox, cuando el resto
del equipo no está; se borran al terminar y la evidencia debe decir que se
midió con la aprobación reducida.

Riesgo aceptado: cualquier colaborador con permiso para editar variables del
repo puede activarlas. Es la misma debilidad de la deuda 2 (la aprobación vive
en el repo) y se cierra igual, con environments de GitHub. En la organización
de Banorte estas variables no deben existir.

**Estado de la excepción:** validada con `actionlint`; sin ejecutar.

## Alternativas consideradas

| Opción | Por qué no (por ahora) |
|---|---|
| GitHub Pro (Student Developer Pack, gratis) | Es la mejor; queda pendiente de que el equipo lo solicite |
| Hacer el repo público | No permitido |
| Cloud Build con aprobación por IAM | Solo 1 aprobación, requiere instalar su app de GitHub a mano y suma otro sistema |
| Aplicar prod a mano | Viola "nada se aplica a mano en prod" |

## Consecuencias

- Cuando haya GitHub Pro: activar protección de `main`, crear environments `qa`/`prod` con revisores, quitar la acción de aprobación y ampliar la condición de Workload Identity con `repo:<repo>:environment:<nombre>`.
- Los workflows están escritos y validados con `actionlint`, pero **no se han ejecutado**: la primera corrida real dirá si los roles de lectura de la cuenta de plan alcanzan.
