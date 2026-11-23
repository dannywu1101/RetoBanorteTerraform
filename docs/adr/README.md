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
| [0005](0005-secreto-vpn-en-estado.md) | La clave de la VPN queda en el estado de Terraform | **Abierta: decide el equipo** |
| [0006](0006-bootstrap-permanente-y-wif.md) | Bootstrap permanente: estado en bucket CMEK y pipeline con Workload Identity | Aceptada |
| [0007](0007-pipeline-sin-github-pro.md) | Pipeline de CI/CD sin GitHub Pro: aprobación con acción, restricción por usuario y alertas | Aceptada (temporal) |
| [0008](0008-llaves-y-secretos.md) | Llaves propias (CMEK) por entorno y servicio, y secreto de la VPN | Aceptada; VPC-SC bloqueado por falta de organización |
| [0009](0009-computo-y-datos.md) | Cómputo y datos: GKE Autopilot privado y Cloud SQL con HA y réplica en us-east4 | Aceptada; solo dev desplegado |
| [0010](0010-observabilidad.md) | Observabilidad: logs centralizados con CMEK, 4 alertas y tablero | Aceptada; aplicada en sandbox |
| [0011](0011-binary-authorization.md) | Binary Authorization: solo imágenes firmadas en GKE (dev en auditoría, el resto bloquea) | Aceptada; aplicada en sandbox (dev) |
| [0012](0012-artifact-registry-y-build.md) | Repositorio de imágenes con CMEK y pipeline de build que firma por digest | Aceptada; el pipeline no despliega |
| [0013](0013-despliegue-por-endpoint-dns.md) | El pipeline despliega en dev por el endpoint DNS de GKE, autenticado con IAM | Aceptada para dev; prod abierto |
| [0014](0014-gitops-para-prod.md) | GitOps para prod: el clúster jala un paquete de manifiestos fijado por digest (Config Sync) | Aceptada; probada en un clúster real de prod (23 nov); falta hacerlo por el pipeline |
| [0015](0015-servidor-llm.md) | Servidor de modelos de lenguaje (LLM) privado en dev: VM con Ollama, sin IP pública y con CMEK | Aceptada; probada en sandbox, hoy apagada |

Formato: contexto → decisión → alternativas → consecuencias.
