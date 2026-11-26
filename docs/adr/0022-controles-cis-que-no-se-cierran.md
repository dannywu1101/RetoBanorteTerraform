# ADR 0022 — Controles CIS que no se cierran

- **Estado:** aceptada por el equipo el 24 de noviembre de 2026, **sin respuesta de Banorte** (no se le preguntó). Revisada el 25 de noviembre de 2026 contra `main` (`f59d13b`). **Una fila queda abierta:** la retención con Bucket Lock (control 2.3), ya escrita y apagada (PR #98), que decide el dueño del proyecto. El control 2.12 salió de este ADR: lo cerró en el código el PR #101. **1.6 y 1.8 salen al fusionar el PR #121**, que los cierra en el código; con él quedan 4: 1.5, 2.2, 2.3 y 4.11.
- **Fecha:** 2026-11-24

## Contexto

`docs/cis/controles.md` compara 75 controles del CIS Google Cloud Platform
Foundation Benchmark v2.0.0 contra el código de Terraform.

- En `main` hay 18 controles en "no cumple".
- Seis pull requests cerraron 12 de ellos **en el código**: #88 (2.1), #89
  (2.4 a 2.11), #91 (3.8) y #92 (4.4). El 2.12 lo cerraron entre dos: el #90
  (spokes) y el #101 (red de simulación de la oficina).
- Esos pull requests **se fusionaron el 25 de noviembre de 2026**. No se
  comprobó en GCP que estén aplicados (el #88 va en `0-bootstrap`, en local).
- En `main` quedan **6 controles en "no cumple"**: 1.5, 1.6, 1.8, 2.2, 2.3 y
  4.11. El PR #121 (sin fusionar al escribir; fusionado el 25 nov 2026, falta aplicar `0-bootstrap` en local) cierra 1.6 y 1.8 en el código;
  tras fusionarlo quedan 4.

Límites de todo lo que sigue:

- Es **análisis estático** del código. No se consultó el proyecto de GCP.
- **Security Command Center no se corrió**: exige organización y el sandbox
  no la tiene (ADR 0010 y ADR 0021).
- El PDF oficial del benchmark no se leyó. Los números se cotejaron contra la
  documentación de Security Command Center de Google.

Este ADR registra por qué no se cierra cada uno de los 4, y cómo se cierran 1.6 y 1.8. Los motivos de 2.2 y
4.11 se apoyan en documentación oficial de Google Cloud consultada el
2026-11-24 (URL en la sección "Fuentes"). Lo que esas páginas no dicen se
marca "sin verificar".

## Decisión

Es una decisión **del equipo**, no de Banorte. Un control por fila.

| Control | Qué hay en el código | Qué se decide | Motivo |
|---|---|---|---|
| 1.5 Cuentas de servicio sin privilegios de administrador | La cuenta de apply del pipeline tiene 24 roles de proyecto en `main` (23 tras el PR #121); 18 llevan `admin` en el nombre (`stages/0-bootstrap/variables.tf:120-149`, aplicados en `iam.tf:76-92`; líneas tras el PR #121), más `resourcemanager.projectIamAdmin` limitado por condición a 7 roles (`iam.tf:139-161`) | **No se cierra.** Riesgo aceptado | Una sola cuenta aplica todas las etapas y necesita crear llaves, redes, clústeres, bases y cuentas (ADR 0006; cada rol lleva su razón en un comentario de `variables.tf`). Cambiar los 18 roles por roles propios solo cambia el nombre del problema si se copian sus permisos, y si se recortan, un permiso faltante solo se descubre al aplicar (y `0-bootstrap` se aplica en local). Mitigaciones: ver la tabla siguiente |
| 1.6 Sin Service Account User a nivel de proyecto | En `main`: `roles/iam.serviceAccountUser` de proyecto para la cuenta de apply (`variables.tf:141`), suprimido con `CKV_GCP_41` (`iam.tf:81`) | **Se cierra en el código con el PR #121** (sin fusionar al escribir). Sale de este ADR al fusionarlo | El motivo que daba este ADR ("darlo por cuenta exigiría que las cuentas existan antes que el pipeline que las crea") **no se sostenía**: la cuenta de apply tiene `serviceAccountAdmin`, que incluye `iam.serviceAccounts.setIamPolicy` (leído con `gcloud iam roles describe`), así que en el mismo apply crea la cuenta y se da Service Account User solo sobre ella. El #121 lo hace en `modules/gke`, `llm-server` y `cloud-run` (`google_service_account_iam_member.apply_act_as`, con `depends_on` del recurso que la usa), quita el rol de `apply_sa_roles` y lo rechaza con una validación. **Orden:** fusionar, dejar que el Apply cree el permiso por cuenta y solo después aplicar `0-bootstrap` en local. **Sin medir:** la propagación de IAM al crear un clúster desde cero (qa, prod, DR) |
| 1.8 Separación de funciones en roles de cuentas de servicio | En `main`, la misma cuenta tiene `iam.serviceAccountAdmin` e `iam.serviceAccountUser` de proyecto (`variables.tf:140-141`). Suprimido con `CKV_GCP_49` (`iam.tf:82`) | **Se cierra en el código con el PR #121**, con un límite | Tras el #121 nadie tiene los dos roles de proyecto: se cumple la condición del detector. **El riesgo no desaparece:** con `serviceAccountAdmin` la cuenta de apply puede darse Service Account User sobre cualquier cuenta del proyecto. Lo mitiga lo mismo que a 1.5 (tabla siguiente). `CKV_GCP_49` sigue suprimido porque checkov también lo dispara con `serviceAccountAdmin` |
| 2.2 Sink para todas las entradas de log | El sink `bnt-common-central-sink` tiene filtro (`stages/6-observability/main.tf:47-59`). Solo envía: logs de auditoría, logs de firewall, flow logs de las VPC y logs del recurso `k8s_cluster` | **No se cierra por ahora.** Decisión del equipo, por costo | **Costo sin medir.** Quitar el filtro mandaría todos los logs del proyecto al bucket con CMEK, y nadie ha medido cuántos son. Lo que se cobra, según las páginas de precios (2026-11-24): Cloud Logging no cobra el enrutamiento por sinks; lo que llega a Cloud Storage paga la tarifa de almacenamiento de Cloud Storage (por GB al mes, según clase y ubicación) y no paga operaciones clase A, porque Logging escribe por APIs internas. La ingesta de Logging (0.50 USD por GiB después de 50 GiB por proyecto al mes) se cobra por lo que guardan los buckets de log (`_Default` y los creados por el usuario), no por el sink: el filtro no la cambia. Entonces el costo nuevo sería **almacenamiento en Cloud Storage** de un volumen desconocido durante los 30 días de retención (ADR 0010). El volumen ya sube sin quitar el filtro: el PR #88 (fusionado el 25 nov 2026) activa la auditoría de acceso a datos de todos los servicios, y esos logs (`cloudaudit.googleapis.com/data_access`) entran por el filtro actual. El #88 vive en `0-bootstrap`, que se aplica en local: **no se sabe si ya se aplicó**. Un segundo sink sin filtro apagado por defecto no cambiaría el estado del control, por eso no se escribe. **Para cerrarlo:** aplicar `0-bootstrap`, medir un día el volumen de logs del proyecto por tipo, multiplicarlo por la tarifa de Cloud Storage y decidir entre quitar el filtro o añadir un segundo sink sin filtro. Falta además saber qué exige el control: ver "Dudas" |
| 2.3 Retención con Bucket Lock en el bucket de logs | **Escrito y apagado (PR #98):** `modules/storage/main.tf:50-56` acepta `retention_policy` con `is_locked`, y `stages/6-observability/main.tf:43` lo pide solo si `log_retention_locked = true` (`variables.tf:47-51`, `false` por defecto). Con el valor por defecto el bucket no tiene retención ni candado; el ciclo de vida borra objetos a los `retention_days` (30, ADR 0010) | **ABIERTO. Sin decidir.** Decide el dueño del proyecto. No se enciende en esta revisión | Es **irreversible**: un bucket con la política bloqueada no se puede borrar mientras tenga objetos retenidos, y la retención no se puede acortar ni quitar. Volver a `false` en el código no lo deshace. Rompe `terraform destroy` de `6-observability`. **Cómo se encendería:** un PR que ponga `log_retention_locked = true`; `observability` está en `TF_ROOTS`, así que el Apply del pipeline lo aplica al fusionar, sin paso en local |
| 4.11 Confidential Computing | La única VM del código es el servidor LLM (`modules/llm-server`, encendida desde `stages/5-workloads/envs/dev/llm.tf`; hoy apagada). No tiene `confidential_instance_config`. Usa `e2-standard-4` en dev y `e2-standard-8` por defecto (`stages/5-workloads/envs/dev/variables.tf:82-85`, `modules/llm-server/variables.tf:51-54`). Los nodos de GKE Autopilot (`modules/gke`) tampoco piden nodos confidenciales | **No se cierra.** Decisión del equipo | **Verificado en la documentación de Google (2026-11-24):** la serie E2 no admite Confidential VM; la admiten N2D, C2D, C3D y C4D (AMD SEV), solo N2D (AMD SEV-SNP) y C3 y C4 (Intel TDX). Exige discos NVMe, una imagen de sistema admitida y una VM nueva: no se convierte la existente. La imagen por defecto del módulo es Debian 12 (`modules/llm-server/variables.tf:68-72`), y según la misma página Debian 12 no admite la atestación de SEV ni de SEV-SNP: habría que cambiar también la imagen. **Sí se podría** con `n2d-standard-4` (4 vCPU y 16 GB, el más chico de 4 vCPU de N2D; el más chico de la serie es de 2) o `c3-standard-4` (el más chico de C3). Ocupan los mismos 4 vCPU de la cuota global (12) que hoy. Recargo publicado, encima del precio de la máquina: SEV, 0.005479 USD por vCPU-hora y 0.0007342 USD por GiB-hora (unos 0.034 USD por hora, unos 25 USD al mes encendida todo el mes, para `n2d-standard-4`); TDX, 0.0033982 y 0.0004555 (unos 0.021 USD por hora para `c3-standard-4`). La diferencia entre el precio base de N2D o C3 y el de E2 no se leyó. Tampoco se midió la cuota por familia (N2D o C3) del sandbox. **GKE Autopilot sí admite nodos confidenciales:** para todo el clúster solo al crearlo (irreversible; SEV desde 1.30.2, SEV-SNP y TDX desde 1.35.2-gke.1485000), o por carga con una ComputeClass (`confidentialNodeType`, desde 1.33.3-gke.1392000). Se cobra la clase de cómputo que resulte (N2D o C3 en vez de la general) más el recargo. A nivel de clúster obliga a recrear los clústeres de dev, qa y prod, y el de DR de prod (PR #99, apagado por defecto). **Por qué el equipo no lo hace:** la VM es un extra fuera del alcance y apagado (ADR 0015); en los nodos, el cambio es recrear clústeres o mover cargas a otra clase de cómputo, con recargo en cada nodo, sin probar, a nueve días de la entrega y con la cuota de SSD (250 GB, 100 GB por nodo) que ya obligó a apagar dev para probar prod. No se comprobó si un nodo confidencial usa un disco distinto ni la versión de GKE del clúster |

### Qué mitiga el riesgo de la cuenta de apply (1.5, 1.6 y 1.8)

Todo sale del ADR 0006 y del código de `stages/0-bootstrap`. Está escrito y
aplicado en el sandbox según `CLAUDE.md`; no se volvió a comprobar aquí.

| Mitigación | Dónde |
|---|---|
| La cuenta no tiene llaves. Se entra por Workload Identity Federation | `wif.tf`; control 1.4 |
| Solo la obtienen tokens de `main` disparados por los usuarios de `apply_actors` | `variables.tf:104-113`, ADR 0006 |
| Los pull requests usan otra cuenta, de solo lectura (`bnt-common-tf-plan`) | `iam.tf`, ADR 0006 |
| Una validación rechaza `owner`, `editor` y `viewer`; otra (PR #121) rechaza `serviceAccountUser` y `serviceAccountTokenCreator` de proyecto | `variables.tf:151-161` (tras el PR #121) |
| `resourcemanager.projectIamAdmin` va con condición de IAM: solo puede dar o quitar 7 roles | `iam.tf:139-161` (tras el PR #121). No incluye `serviceAccountUser`: no puede devolverse el rol de proyecto |

Lo que **no** mitiga: "apply solo desde `main`" depende de proteger la rama
`main`, y el repo no tiene protección de rama (plan gratuito, ADR 0007). El
ADR 0006 lo deja como deuda manual.

### Los que necesitan organización

No están en "no cumple": están en "no aplica o no verificable en el sandbox".
Tampoco se pueden cerrar aquí. El motivo es el del ADR 0021: no hay
organización de GCP. Ese ADR no nombra estos controles uno por uno.

| Control | Por qué necesita organización |
|---|---|
| 1.3 Llaves de seguridad para administradores | Se configura en Cloud Identity o Workspace |
| 1.16 Contactos esenciales | Se definen en la organización. `1-org` no está desplegado |
| 2.14 Access Transparency | Se activa en la organización |
| 2.15 Access Approval | Se asume que depende de Access Transparency (**sin confirmar**) |
| 3.1 Sin red `default` | La red se borró a mano (ADR 0016). La política que evita que reaparezca (`compute.skipDefaultNetworkCreation`) va en `1-org` |
| 1.1 y 1.2 Credenciales corporativas y MFA | Sin organización no hay grupos ni dominio. Hay un rol `owner` dado a una persona |

Mismo límite para la medición: el objetivo 4 del reto se mide con Security
Command Center, que exige organización (ADR 0021, "Security Command Center sin
medir").

### Dudas que cambiarían una fila

| Control | Duda | Estado |
|---|---|---|
| 1.6 y 1.8 | El detector de Google habla de "un usuario" con esos roles. Aquí es una cuenta de servicio | Sin resolver, pero con el PR #121 deja de cambiar la fila: la cuenta de apply ya no tiene el rol de proyecto |
| 2.2 | El detector de Google para 2.2 es `LOG_NOT_EXPORTED` ("un recurso no tiene un sink de logs apropiado"; nivel Premium; activo de tipo proyecto; mapeado a 2.2 en las versiones 1.0 a 3.0 del benchmark). Según su descripción, lee el sink y revisa que `includeChildren` sea `true`, que `destination` tenga a dónde escribir y que `filter` **esté lleno**. Eso no pide un sink sin filtro; el título del control sí. Leído el 2026-11-24 en el texto de la página (no en un resumen) | **Sin resolver.** Detector y título no dicen lo mismo. Pendiente del PDF |
| 4.11 | Familias que admiten Confidential VM, costo y versiones de GKE | **Resuelto** con la documentación de Google (ver la fila de 4.11 y "Fuentes"). Sigue sin medir: la cuota por familia (N2D o C3) del sandbox y el precio base de N2D o C3 frente a E2 |
| 4.11 | Los nodos de GKE Autopilot no son VMs declaradas en Terraform. La tabla del CIS evalúa la VM del LLM; los nodos se describen arriba como alternativa | Sin medir en el clúster |

## Alternativas

| Opción | Por qué no |
|---|---|
| Cambiar los roles `*.admin` de la cuenta de apply por roles propios más chicos (cierra 1.5) | Toca 18 de los 23 roles y todas las etapas, a ocho días de la entrega. Un permiso faltante solo se descubre al aplicar. `0-bootstrap` se aplica en local y es permanente |
| Una cuenta de apply por etapa (reduce 1.5, 1.6 y 1.8) | Más cuentas, más reglas de Workload Identity y un cambio en los cuatro workflows. No evaluado a fondo |
| Quitar el filtro del sink ya (cierra 2.2 según el título) | El costo es almacenamiento en Cloud Storage de un volumen sin medir, que el PR #88 ya sube. Y el detector de Google parece pedir un filtro lleno, no vacío |
| Activar Bucket Lock ya (cierra 2.3) | Irreversible. No se toma sin el dueño del proyecto |
| Bucket Lock solo en producción, por variable apagada por defecto | Es una opción para el dueño. No está decidida ni escrita |
| Cambiar la VM del LLM a `n2d-standard-4` con AMD SEV (cierra 4.11 para esa VM) | Es posible según la documentación y cabe en la cuota global de vCPU. No se hace porque la VM es un extra apagado (ADR 0015) y el cambio recrea la VM, exige disco NVMe, otra imagen (Debian 12 no admite la atestación) y otro tipo de máquina en dev, que lo pasa explícito (`llm_machine_type`), y suma un recargo de unos 0.034 USD por hora encendida. Un interruptor apagado no cambiaría el estado del control. Sin probar en GCP y sin medir la cuota de la familia |
| Nodos confidenciales en GKE Autopilot | A nivel de clúster solo al crearlo: recrear dev y prod. Por carga, con una ComputeClass. En los dos casos, recargo en cada nodo y nada probado a nueve días de la entrega |
| Marcar estos controles como "no aplica" | No es cierto: aplican y el código no los cumple |

## Consecuencias y deuda

| Deuda | Motivo |
|---|---|
| 4 controles quedan en "no cumple" (tras el #121) | 1.5, 2.2, 2.3 y 4.11. Si Security Command Center se corriera, es de esperar que los marque. **Sin verificar**: no se corrió (necesita organización) |
| 2.3 sigue abierto | Hasta que el dueño decida, los logs centrales se pueden borrar antes de sus 30 días por quien tenga permiso sobre el bucket |
| El riesgo de la cuenta de apply sigue | Quien pueda empujar a `main` con un usuario de `apply_actors` obtiene una cuenta con roles de administración. Sin protección de rama (ADR 0007) |
| Lo cerrado solo está cerrado en el código | 2.1, 2.4 a 2.11, 2.12, 3.8 y 4.4 vienen de los PR #88 a #92 y #101, fusionados; no se comprobó que estén aplicados. El #88 y el #121 (1.6 y 1.8) piden aplicar `0-bootstrap` en local; el del #121, **después** del Apply del pipeline. Las 8 alertas no se han probado provocando cada cambio |
| Numeración y títulos sin el PDF | Dos filas de este ADR (1.6 y 1.8, y 2.2) dependen de leer el texto oficial |
| Sin visto bueno de Banorte | Si Banorte exige cerrar alguno, este ADR se reemplaza |

## Fuentes

Consultadas el 2026-11-24. Paráfrasis, no texto copiado.

| Tema | URL |
|---|---|
| Máquinas y tecnologías que admiten Confidential VM | https://docs.cloud.google.com/confidential-computing/confidential-vm/docs/supported-configurations |
| Precio de Confidential VM y de nodos confidenciales en Autopilot | https://cloud.google.com/confidential-computing/confidential-vm/pricing |
| Nodos confidenciales en GKE (Autopilot, versiones, costo) | https://docs.cloud.google.com/kubernetes-engine/docs/how-to/confidential-gke-nodes |
| Tamaños de N2D y C3 | https://docs.cloud.google.com/compute/docs/general-purpose-machines |
| Precio de Cloud Logging (ingesta, retención, enrutamiento) | https://cloud.google.com/products/observability/pricing |
| Precio de Cloud Storage (almacenamiento, operaciones, red) | https://cloud.google.com/storage/pricing |
| Detector `LOG_NOT_EXPORTED` | https://docs.cloud.google.com/security-command-center/docs/concepts-security-health-analytics-findings |
