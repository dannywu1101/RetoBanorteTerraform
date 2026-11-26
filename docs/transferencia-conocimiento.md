# Transferencia de conocimiento: temario de 3 sesiones de 2 horas

**NO IMPARTIDAS: temario propuesto, sin fecha ni asistentes registrados.**

El PDF del reto pide en "Documentación entregable": *"Sesiones de
transferencia de conocimiento: 3 sesiones de 2 horas"*. Este documento es la
propuesta de contenido. No hay registro de ninguna sesión: cuando se impartan,
agregar al final de cada una la fecha, quién la dio, quién asistió y qué
laboratorio se corrió.

Reglas para quien imparte:

- **Solo lo que existe en el repositorio.** Cada laboratorio apunta a un
  archivo real. Lo que nunca se ha ensayado se dice como tal (lista al final
  de cada sesión, sacada de `CLAUDE.md` §2 y de [ENTREGA.md](ENTREGA.md)).
- **Los asistentes no aplican ni aprueban nada.** Solo las cuentas de
  `apply_actors` pueden lanzar el Apply y solo `PROD_APPROVERS` aprueba prod
  (ADR 0006 y 0007). Los laboratorios son de dos tipos:
  - **Práctica local**: corre en la máquina del asistente, sin credenciales
    de GCP (pruebas con `mock_provider`, Conftest, lectura de corridas con
    `gh`).
  - **Demostración**: la corre quien imparte, con sus credenciales, en dev. Lo
    de prod, DR y acceso de emergencia se recorre **en papel** (sobre el
    runbook y su evidencia), porque prod normalmente está destruido.
- **Todo en el sandbox.** Un solo proyecto, sin organización
  ([ADR 0004](adr/0004-modo-sandbox.md), [ADR 0021](adr/0021-org-y-proyectos-sin-desplegar.md)).

Preparación común (una vez, antes de la sesión 1):

| Qué | Cómo |
|---|---|
| Acceso de lectura al repositorio | Invitación en GitHub (repo privado) |
| Herramientas | Terraform ≥ 1.9, tflint, checkov, conftest 0.71.1, `gh`, Python 3 (versiones en `README.md`, "Cómo desplegar desde cero", apartado "1. Requisitos") |
| Comprobar que todo corre | `./scripts/verificar.sh` en verde en la máquina del asistente |
| Material | [diagramas.md](diagramas.md), [red/diagrama-red.md](red/diagrama-red.md), [ENTREGA.md](ENTREGA.md) impresos o abiertos |

## Sesión 1: arquitectura, red y seguridad

**Objetivo:** que el asistente explique cómo está armada la plataforma y por
qué, y que sepa dónde vive en el código cada control de red y de seguridad.

**Audiencia:** redes y seguridad de Banorte; plataforma como oyente.

**Prerrequisitos:** leer [diagramas.md](diagramas.md) y la sección "Arquitectura en un minuto"
de `README.md`; tener el repositorio clonado y `./scripts/verificar.sh test`
corriendo.

### Agenda

| Min | Bloque | Material |
|---|---|---|
| 10 | Qué es el reto, qué se entrega (un repo de Terraform) y qué es el sandbox: un proyecto, sin organización, prod solo bajo demanda | [ADR 0004](adr/0004-modo-sandbox.md), [ADR 0021](adr/0021-org-y-proyectos-sin-desplegar.md), [ENTREGA.md](ENTREGA.md) "Resumen" |
| 15 | Etapas y estado: `0-bootstrap` → `2-security` → `3-networks` → `6-observability` → `5-workloads`; un prefijo de estado por raíz; `terraform_remote_state`; `1-org` y `4-projects` solo como código | `stages/`, [ADR 0006](adr/0006-bootstrap-permanente-y-wif.md), [migrar-estado.md](runbooks/migrar-estado.md) |
| 20 | Red: hub-and-spoke con peering (no Shared VPC), una VPC por entorno, NAT por spoke, plan IP y validación de solapamiento en el código | [ADR 0001](adr/0001-peering-vs-ncc.md), [ADR 0002](adr/0002-nat-por-spoke.md), [red/plan-ip.md](red/plan-ip.md), `modules/network-spoke/cidr.tf` |
| 15 | Firewall deny-all por defecto, dev/qa/prod negados entre sí, sin IP pública, DNS privado y reenvío a la oficina, HA VPN contra la oficina simulada | `modules/firewall/main.tf`, `modules/dns/main.tf`, `stages/3-networks/envs/shared/onprem-sim.tf`, [red/AVANCE.md](red/AVANCE.md) |
| 20 | Seguridad: CMEK con KMS (18 llaves, rotación de 90 días), Secret Manager, Workload Identity Federation sin llaves, Binary Authorization (firma y bloqueo), CIS: 44 / 4 / 27 | [ADR 0008](adr/0008-llaves-y-secretos.md), [ADR 0011](adr/0011-binary-authorization.md), [cis/controles.md](cis/controles.md), [prueba-binary-authorization-2026-11-22.md](runbooks/prueba-binary-authorization-2026-11-22.md) |
| 10 | Descanso | |
| 25 | Laboratorio (abajo) | |
| 5 | Preguntas y lo que no se ha probado | Lista al final de la sesión |
| **120** | | |

### Laboratorio (25 min)

1. **Práctica local, 10 min.** Correr las pruebas simuladas de la red y del
   firewall, sin credenciales:

   ```bash
   terraform -chdir=modules/network-spoke init -backend=false
   terraform -chdir=modules/network-spoke test
   terraform -chdir=modules/firewall init -backend=false
   terraform -chdir=modules/firewall test
   ```

   Leer en `modules/network-spoke/tests/network_spoke.tftest.hcl` los casos
   con `expect_failures` (solapamiento de rangos): cambiar un CIDR del caso
   bueno para que choque con `192.168.0.0/16` y ver que la prueba falla.
   Deshacer el cambio con `git checkout -- modules/network-spoke/tests`.
2. **Práctica local, 5 min.** Buscar en el código las reglas no negociables:
   `grep -rn 'access_config' modules/llm-server` (la única VM: el comentario
   dice por qué no lleva IP pública),
   `grep -rn 'ipv4_enabled' modules/cloud-sql` (base sin IP pública),
   `grep -rn 'encryption_key_name\|kms_key' modules/storage modules/cloud-sql`.
3. **Demostración, 10 min.** Quien imparte muestra, de solo lectura, la
   política de firewall de dev y las llaves:
   `gcloud compute network-firewall-policies list --project <proyecto>` y
   `gcloud kms keys list --keyring bnt-dev-sec-usc1-kr --location us-central1 --project <proyecto>`.
   Y la evidencia de una imagen sin firma rechazada en
   [prueba-binary-authorization-2026-11-22.md](runbooks/prueba-binary-authorization-2026-11-22.md).

### Al terminar, el asistente puede

- Dibujar el hub, los tres spokes y la oficina simulada con sus rangos.
- Decir en qué archivo se niega el tráfico entre entornos y cómo se valida
  que un rango nuevo no se solape.
- Explicar por qué no hay llaves JSON y cómo el pipeline se autentica.
- Explicar qué hace Binary Authorization en dev (`DRYRUN`) y en prod (bloquea).

### Evidencia y material para llevar

[diagramas.md](diagramas.md), [red/diagrama-red.md](red/diagrama-red.md),
[red/plan-ip.md](red/plan-ip.md), [cis/controles.md](cis/controles.md),
los ADR 0001, 0002, 0006, 0008 y 0011.

### Lo que no se ha probado (decirlo en la sesión)

- La HA VPN **nunca** se probó contra una oficina real (no hubo ventana con
  Banorte), y no hay evidencia de túneles arriba contra la simulada.
- Ninguna VM ha alcanzado un host de la oficina ni resuelto su DNS: la
  oficina simulada no tiene servidor DNS ni host de prueba.
- Sin organización no hay políticas heredadas, firewall jerárquico, VPC
  Service Controls ni Security Command Center: el objetivo 4 no es medible.
- La rotación de la llave de firma (asimétrica) no se ha ensayado de punta a
  punta ([rotar-llave-firma.md](runbooks/rotar-llave-firma.md)).

## Sesión 2: pipeline y operación diaria

**Objetivo:** que el asistente lleve un cambio de un pull request hasta dev y
sepa leer cada workflow, el drift, la aprobación de prod, el Build con firma y
el inventario.

**Audiencia:** plataforma y operación; seguridad para la parte de políticas.

**Prerrequisitos:** sesión 1; acceso de lectura a las corridas de Actions
(`gh auth login`).

### Agenda

| Min | Bloque | Material |
|---|---|---|
| 10 | Repaso y cómo se decide qué raíces maneja el pipeline (`TF_ROOTS`, `PIPELINE_ENABLED`) | `.github/workflows/apply.yml` (cabecera), [ADR 0007](adr/0007-pipeline-sin-github-pro.md) |
| 20 | Pull request: `verificar` (fmt, validate, tflint, checkov, `terraform test`), plan comentado, Políticas (Conftest sobre el plan en JSON), Infracost (se salta sin su secreto) | `.github/workflows/ci.yml`, `politicas.yml`, `infracost.yml`, `scripts/verificar.sh`, `policies/`, [politicas-como-codigo.md](runbooks/politicas-como-codigo.md) |
| 15 | Merge y Apply: orden de las raíces, dev automático, prod en dos etapas con aprobación por issue (2 aprobaciones, espera de 6 h), alerta de push directo | `.github/workflows/apply.yml`, `push-directo.yml`, `.github/CODEOWNERS` |
| 15 | Drift diario y cómo responder | `.github/workflows/drift.yml`, [respuesta-a-drift.md](runbooks/respuesta-a-drift.md) |
| 15 | Build: imagen, escaneo Trivy, firma, despliegue en dev por digest y paquete para prod; GitOps en prod con Config Sync | `.github/workflows/build.yml`, [ADR 0012](adr/0012-artifact-registry-y-build.md), [ADR 0013](adr/0013-despliegue-por-endpoint-dns.md), [ADR 0014](adr/0014-gitops-para-prod.md) |
| 10 | Descanso | |
| 30 | Laboratorio (abajo) | |
| 5 | Preguntas y lo que no se ha probado | |
| **120** | | |

### Laboratorio (30 min)

1. **Práctica local, 10 min.** Las reglas de Conftest y el lint:

   ```bash
   ./scripts/verificar.sh politicas
   ./scripts/verificar.sh lint
   ```

   Abrir `policies/bucket_publico.rego` y `policies/politicas_test.rego` y
   agregar (sin subir) un caso de prueba con un bucket `allUsers`; ver que
   `./scripts/verificar.sh politicas` lo marca.
2. **Práctica local, 10 min.** Leer un PR bloqueado y un drift reales:

   ```bash
   gh pr view 143 --comments
   gh run view 45749979943 --log-failed
   gh run list --workflow=drift.yml --limit 5
   ```

   El PR #143 metió un bucket público en dev y lo frenaron Conftest y checkov;
   se cerró sin fusionar. Explicar por qué, sin protección de rama, un PR en
   rojo **no impide** pulsar "fusionar".
3. **Demostración, 10 min.** Quien imparte:
   - `./scripts/demo-build.sh` (**despliega de verdad** en dev: construye,
     firma y despliega `demo`; los tres jobs sumaron unos 1.5 min el 25 nov).
   - `./scripts/inventario-activos.sh`: lo que existe contra el estado de
     Terraform (objetivo 2), y por qué los "sin administrar" de hoy no son
     recursos creados a mano ([ENTREGA.md](ENTREGA.md), «Objetivo 2»).
   - Opcional, si el servidor LLM está encendido (cuesta; se enciende por PR
     en `stages/5-workloads/envs/dev/llm.tf`): `./scripts/llm-explicar-plan.sh`
     sobre un plan. Mostrar el hallazgo de
     [prueba-llm-token-2026-11-26.md](runbooks/prueba-llm-token-2026-11-26.md):
     sirve para explicar, no para decidir.

### Al terminar, el asistente puede

- Decir qué workflow corre en cada evento y qué lo hace fallar.
- Leer el comentario del plan de un PR y la salida de Conftest.
- Abrir un issue de drift y decidir entre revertir con Apply o reflejar en el
  código, con [respuesta-a-drift.md](runbooks/respuesta-a-drift.md).
- Explicar cómo llega una imagen firmada a dev y a prod.

### Evidencia y material para llevar

[politicas-como-codigo.md](runbooks/politicas-como-codigo.md),
[medicion-una-corrida-2026-11-24.md](runbooks/medicion-una-corrida-2026-11-24.md)
(73 recursos en 22 min 32 s, con sus límites),
[levantamiento-prod-2026-11-25.md](runbooks/levantamiento-prod-2026-11-25.md)
(GitOps: 37 s del Apply al pod nuevo), ADR 0007, 0012, 0013 y 0014.

### Lo que no se ha probado (decirlo en la sesión)

- La aprobación de prod con **2 personas distintas** de quien lanza: siempre
  se usó 1 persona que además lanzó la corrida.
- La espera de 6 h de la aprobación: las esperas reales fueron de 51 s a
  10 min.
- La ruta "revertir con Apply" de un drift real (no ha habido un cambio a
  mano detectado).
- Infracost nunca ha comentado un costo (falta el secreto `INFRACOST_API_KEY`).
- Redis encendido contra el plan del CI (el rol de la cuenta de plan ya está
  aplicado; falta la prueba).
- La alerta de push directo con un push directo real.
- La demo en vivo completa (paso del LLM, Build en frío y lectura de
  corridas juntos).

## Sesión 3: recuperación y continuidad

**Objetivo:** que el asistente sepa conmutar a us-east4 con el runbook,
interpretar las cifras del simulacro, restaurar un respaldo, usar el acceso
de emergencia y dar de alta una aplicación, y que conozca lo que falta para
producción real.

**Audiencia:** operación y plataforma; seguridad para el acceso de emergencia
y la rotación de llaves; líderes para el bloque final.

**Prerrequisitos:** sesiones 1 y 2; leer [conmutacion-dr.md](runbooks/conmutacion-dr.md).

### Agenda

| Min | Bloque | Material |
|---|---|---|
| 10 | Repaso: metas de RPO ≤ 15 min y RTO ≤ 4 h, y qué es prod en el sandbox (se levanta para medir y se destruye) | [ADR 0009](adr/0009-computo-y-datos.md), [disponibilidad.md](disponibilidad.md) |
| 25 | Conmutación a DR: réplica de Cloud SQL en us-east4, clúster de DR, promoción; resultados del simulacro con carga (RTO 87.7 s la app y 93.6 s los datos; 9.73 % de solicitudes fallidas; **RPO no válido** y por qué) | [conmutacion-dr.md](runbooks/conmutacion-dr.md), [simulacro-dr-con-carga.md](runbooks/simulacro-dr-con-carga.md), [simulacro-dr-2026-11-22.md](runbooks/simulacro-dr-2026-11-22.md), `docs/runbooks/evidencia-2026-11-26/` |
| 15 | Respaldos: respaldo nativo de Cloud SQL y restauración medida (15 min 34 s en dev); Backup and DR escrito y nunca encendido | [prueba-restauracion-respaldo-2026-11-26.md](runbooks/prueba-restauracion-respaldo-2026-11-26.md), [ADR 0023](adr/0023-backup-and-dr-para-cloud-sql.md) |
| 15 | Acceso de emergencia, rotación de la llave de firma y alta de una aplicación nueva | [acceso-emergencia-prod.md](runbooks/acceso-emergencia-prod.md), [rotar-llave-firma.md](runbooks/rotar-llave-firma.md), [alta-proyecto-aplicacion.md](runbooks/alta-proyecto-aplicacion.md) |
| 10 | Descanso | |
| 30 | Laboratorio (abajo) | |
| 15 | Deuda y lo que falta para producción real | [ENTREGA.md](ENTREGA.md) «Deuda», [ADR 0021](adr/0021-org-y-proyectos-sin-desplegar.md), [ADR 0022](adr/0022-controles-cis-que-no-se-cierran.md), [aplicar-org-y-proyectos.md](runbooks/aplicar-org-y-proyectos.md) |
| **120** | | |

### Laboratorio (30 min)

1. **Práctica local, 10 min.** Las cifras del simulacro salen de un script
   con pruebas; correrlas y leer el resultado guardado:

   ```bash
   python3 -m unittest scripts/test_simulacro_medir.py -v
   python3 -m json.tool docs/runbooks/evidencia-2026-11-26/simulacro-resultado.json | head -60
   ```

   Ubicar en el JSON el RTO de la aplicación, el de los datos y el conteo de
   fallas, y explicar por qué el "0 perdidas" no vale como RPO
   ([simulacro-dr-con-carga.md](runbooks/simulacro-dr-con-carga.md)).
2. **En papel, 15 min, por equipos.** Tres escenarios sobre el runbook, sin
   tocar la nube:
   - *Cae us-central1 a las 3:00*: recorrer [conmutacion-dr.md](runbooks/conmutacion-dr.md)
     paso por paso; quién aprueba, qué comando, qué se comprueba, qué pasa con
     el estado de Terraform después de promover.
   - *Hay que entrar a prod fuera del pipeline*: recorrer
     [acceso-emergencia-prod.md](runbooks/acceso-emergencia-prod.md); qué
     alerta suena y cómo se cierra.
   - *Llega una segunda aplicación*: recorrer la parte A de
     [alta-proyecto-aplicacion.md](runbooks/alta-proyecto-aplicacion.md) y
     listar los archivos que tocaría el pull request.
3. **Puesta en común, 5 min.** Cada equipo dice un paso del runbook que no
   entendió o que no funcionaría; se anota como issue.

### Al terminar, el asistente puede

- Conmutar a us-east4 siguiendo el runbook y decir cuánto tardó cada parte
  en el simulacro.
- Explicar qué falta para que el RPO medido sea válido.
- Restaurar un respaldo nativo a una instancia nueva.
- Decir cuándo se usa el acceso de emergencia y qué deja registrado.
- Nombrar los huecos que impiden llamar "producción" al sandbox.

### Evidencia y material para llevar

[simulacro-dr-con-carga.md](runbooks/simulacro-dr-con-carga.md),
`docs/runbooks/evidencia-2026-11-26/`,
[prueba-restauracion-respaldo-2026-11-26.md](runbooks/prueba-restauracion-respaldo-2026-11-26.md),
[disponibilidad.md](disponibilidad.md) (99.74 % por cálculo, por debajo de
99.9 %), ADR 0021 a 0025.

### Lo que no se ha probado (decirlo en la sesión)

- **RPO válido:** no se ha cortado la red de la réplica ni detenido la
  primaria; el RPO con carga del 26 nov no vale. El de 4.5 s del 22 nov fue
  sin carga.
- No hay entrada común a las dos regiones (sin dominio ni balanceador
  global); la réplica promovida queda sin HA; las imágenes y el keyring de
  DR solo están en us-central1.
- **Backup and DR** nunca se encendió; tampoco PITR, restaurar en us-east4,
  restaurar en prod ni restaurar con filas.
- El **acceso de emergencia** nunca se ha ensayado (ADR 0024, propuesta).
- **Dar de alta una segunda aplicación** nunca se ha ensayado.
- La **rotación** de la llave de firma no se ha ensayado de punta a punta.
- `terraform destroy` en dev completo no se ha corrido (análisis y
  procedimiento en `docs/runbooks/analisis-destroy-dev.md`, rama
  `docs/analisis-destroy-dev`, todavía sin fusionar).
- `1-org` y `4-projects` nunca se aplicaron; la migración del sandbox a una
  organización no está diseñada.

## Registro de sesiones

| Sesión | Fecha | Imparte | Asistentes | Laboratorio corrido | Notas |
|---|---|---|---|---|---|
| 1 | — | — | — | — | No impartida |
| 2 | — | — | — | — | No impartida |
| 3 | — | — | — | — | No impartida |
