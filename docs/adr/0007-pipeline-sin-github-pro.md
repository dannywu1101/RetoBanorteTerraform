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
| `apply.yml` | Push a `main` o a mano | shared → dev → qa → plan de prod → **2 aprobaciones** → apply de prod | apply |
| `drift.yml` | Diario 7:00 (CDMX) o a mano | `plan -detailed-exitcode`; abre un issue si hay drift | plan |
| `push-directo.yml` | Push a `main` | Abre un issue si el commit no vino de un pull request | ninguna |

Controles que reemplazan lo que GitHub no da gratis:

1. **Aprobación de prod con la acción `trstringer/manual-approval`:** abre un issue y espera 2 comentarios "approve" de `PROD_APPROVERS`. Quien hizo el merge no cuenta como aprobador.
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
| 5 | Minutos de Actions | Plan gratuito: 2,000 min/mes. Estimado: PR ≈ 10 min, apply ≈ 6 min, drift ≈ 4 min/día (≈ 120/mes), cada aprobación hasta 60 min | Vigilar el uso en Settings → Billing |
| 6 | "Plan con costo" de §3.6 | No implementado: Infracost necesita una API key | Crear la key gratuita y agregar un paso al CI |

Con la aprobación excluyendo a quien hizo el merge, si Danny hace el merge
solo quedan `gmonmarr` y `mcardenas3` como aprobadores y **ambos** deben
aprobar. Fernando no es colaborador del repo todavía.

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
