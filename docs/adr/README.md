# Registro de decisiones de arquitectura (ADR)

Cada archivo documenta una decisión: el contexto, lo que se decidió, las
alternativas y sus consecuencias. Un ADR no se borra: si la decisión cambia, se
escribe uno nuevo que lo reemplaza.

| # | Decisión | Estado |
|---|---|---|
| [0001](0001-peering-vs-ncc.md) | Hub-and-spoke con VPC Network Peering, no NCC ni Shared VPC única | Aceptada por el equipo; pendiente de Banorte |
| [0002](0002-nat-por-spoke.md) | Cloud NAT en cada spoke, no en el hub | Aceptada; difiere del Diagrama 2 |
| [0003](0003-rangos-reservados.md) | Reservar desde ahora rangos de GKE, proxy-only y PSA | Propuesta; pendiente de Guillermo y Banorte |
| [0004](0004-modo-sandbox.md) | Dos modos: sandbox y landing zone | Aceptada |
| [0005](0005-secreto-vpn-en-estado.md) | La clave de la VPN queda en el estado de Terraform | Aceptada el 25 nov con deuda (opción 1); la cuenta de plan también lee el estado. Túneles de la oficina simulada aplicados una vez el 26 nov (PR #160, apagados en el #164): la clave quedó en el estado mientras existieron |
| [0006](0006-bootstrap-permanente-y-wif.md) | Bootstrap permanente: estado en bucket CMEK y pipeline con Workload Identity | Aceptada |
| [0007](0007-pipeline-sin-github-pro.md) | Pipeline de CI/CD sin GitHub Pro: aprobación con acción, restricción por usuario y alertas | Aceptada (temporal); probada a medias el 23 nov (prod en dos etapas), falta la ruta completa con aprobaciones |
| [0008](0008-llaves-y-secretos.md) | Llaves propias (CMEK) por entorno y servicio, y secreto de la VPN | Aceptada; VPC-SC bloqueado por falta de organización |
| [0009](0009-computo-y-datos.md) | Cómputo y datos: GKE Autopilot privado y Cloud SQL con HA y réplica en us-east4 | Aceptada |
| [0010](0010-observabilidad.md) | Observabilidad: logs centralizados con CMEK, 4 alertas y tablero | Aceptada |
| [0011](0011-binary-authorization.md) | Binary Authorization: solo imágenes firmadas en GKE (dev en auditoría, el resto bloquea) | Aceptada; aplicada en el sandbox (dev en auditoría; prod no está desplegado) |
| [0012](0012-artifact-registry-y-build.md) | Repositorio de imágenes con CMEK y pipeline de build que firma por digest | Aceptada; aplicada en el sandbox y probada de punta a punta en dev |
| [0013](0013-despliegue-por-endpoint-dns.md) | El pipeline despliega en dev por el endpoint DNS de GKE, autenticado con IAM | Aceptada para dev; prod abierto |
| [0014](0014-gitops-para-prod.md) | GitOps para prod: el clúster jala un paquete de manifiestos fijado por digest (Config Sync) | Aceptada por el equipo; probada en prod con Terraform local (23 nov) y por el pipeline (25-26 nov: paquete aplicado y cambio de digest en 37 s, PR #125 y #129, con aprobación reducida a 1 persona); pendiente de Banorte |
| [0015](0015-servidor-llm.md) | Servidor de modelos de lenguaje (LLM) privado en dev: VM con Ollama, sin IP pública y con CMEK | Aceptada para dev; probada en el sandbox el 23 nov, con token el 26 nov y re-probada en el ensayo del 26 nov (PR #165 y #166); apagada después |
| [0016](0016-borrar-la-red-default.md) | Borrar a mano la red `default` del proyecto: excepción documentada a "nada a mano" | Aceptada y ejecutada el 23 nov |
| [0017](0017-contrasena-de-redis-en-el-estado.md) | La contraseña de Redis (AUTH de Memorystore) queda en el estado de Terraform, como la clave de la VPN | Aceptada; Memorystore aplicado y probado en dev el 23 nov y re-probado el 26 nov (PR #157 y #158): permiso de la cuenta de plan arreglado y probado con el plan del CI y el Drift; apagado después |
| [0018](0018-alcance-de-la-fase-3.md) | Alcance de la Fase 3: Memorystore, Cloud Run e ILB se conectan en dev con interruptor apagado; Filestore sin desplegar; MIG no se construye | Aceptada por el equipo el 23 nov; sin respuesta de Banorte; los tres aplicados y probados en dev el 23 nov, re-probados el 26 nov (PR #157 y #158) y apagados después |
| [0019](0019-filestore-sin-desplegar.md) | Filestore queda como módulo con pruebas, sin desplegar, por costo (estimado, sin verificar) | Aceptada por el equipo el 23 nov; sin respuesta de Banorte; el módulo nunca se ha aplicado |
| [0020](0020-mig-no-se-construye.md) | No se construye un módulo de MIG: GKE Autopilot y Cloud Run cubren el cómputo de aplicación | Aceptada por el equipo el 23 nov; sin respuesta de Banorte |
| [0021](0021-org-y-proyectos-sin-desplegar.md) | `1-org`, `4-projects` y sus módulos (`folder`, `iam`, `org-policies`, `project`, `vpc-sc`) se entregan como código con pruebas simuladas, sin desplegar y fuera del pipeline: no hay organización de GCP | Aceptada por el equipo el 24 nov; sin respuesta de Banorte; nada aplicado contra GCP |
| [0022](0022-controles-cis-que-no-se-cierran.md) | Controles CIS que no se cierran: roles de administración de la cuenta de apply (1.5, 1.6, 1.8), sink de logs con filtro (2.2) y Confidential Computing (4.11); Bucket Lock (2.3) y logs de DNS de la red de simulación (2.12) quedan abiertos | Aceptada por el equipo el 24 nov; sin respuesta de Banorte; 2.3 abierto (decide el dueño) y 2.12 sin decidir; análisis estático, Security Command Center no se corrió |
| [0023](0023-backup-and-dr-para-cloud-sql.md) | Backup and DR para Cloud SQL de prod: módulo `backup-dr`, y la bóveda sin llave propia | Propuesta, a la espera de revisión del equipo; el módulo existe con pruebas simuladas y nunca se ha aplicado contra GCP; sin respuesta de Banorte |
| [0024](0024-acceso-de-emergencia-a-prod.md) | Acceso de emergencia a prod (break-glass) en el sandbox: primero por el pipeline; para entrar, rol predefinido con condición de tiempo; la persona con `owner` solo como último recurso | Propuesta por el equipo el 25 nov; sin respuesta de Banorte; nunca ensayado |
| [0025](0025-owner-personal-con-alerta.md) | El rol `owner` de una persona se queda como excepción (sin organización no hay grupos), con una alerta basada en logs cada vez que una persona hace una acción de administración | Aceptada por el equipo el 25 nov; sin respuesta de Banorte; alerta aplicada (habilitada en la lectura del 26 nov) y mandó correo durante el levantamiento de prod |
| [0026](0026-regiones.md) | Regiones: us-central1 primaria y us-east4 para DR; la residencia de datos (northamerica-south1, Querétaro) queda como pregunta sin responder | Aceptada por el equipo el 25 nov; no se preguntó a Banorte; `gcp.resourceLocations` en `1-org` sin aplicar; las validaciones de los módulos sí funcionan |
| [0027](0027-presupuesto-con-alertas-apagado.md) | Presupuesto mensual con alertas (50, 90 y 100 %) como código en `6-observability`, apagado: falta un permiso sobre la cuenta de facturación que las cuentas del pipeline no tienen | Propuesta por el equipo el 25 nov; sin respuesta de Banorte; deuda, nunca aplicado |
| [0028](0028-organizacion-de-prueba-nueva.md) | Organización de prueba nueva: proyecto semilla nuevo, orden de etapas (0 → 1 → 4 → 2 → 3 → 6 → 5) en local, políticas sin modo de prueba (GCP no lo admite con constraints heredadas) con interruptor, exclusiones e importación, y excepciones a mano | Propuesta por el equipo el 2 dic; sin respuesta de Banorte; nada aplicado |

Formato: contexto → decisión → alternativas → consecuencias.
