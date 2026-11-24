# Controles del CIS Benchmark contra el código

Borrador del 23 de noviembre de 2026. **Revisado control por control el 24 de noviembre de 2026 contra `origin/main` (commit `c51de71`).** Alcance: `modules/` y `stages/`. **Actualizado el 24 de noviembre de 2026 con el código de los PR #88 a #92 y #101, leído en sus ramas con `git show origin/<rama>:<ruta>`. Esos PR están abiertos: no están fusionados ni aplicados en GCP.** Las filas que cambian lo dicen en su evidencia. Lo que no se cierra está en el [ADR 0022](../adr/0022-controles-cis-que-no-se-cierran.md).

## Qué es y qué no es este documento

- Es **análisis estático del código** de Terraform: una lectura del código, más una corrida de checkov. Solo afirma lo que **está escrito en Terraform**.
- **Security Command Center no se corrió.** Ningún resultado de este documento sale de sus detectores.
- **No afirma nada medido en GCP.** No se consultó el proyecto. No se corrió `terraform plan`, `apply` ni `gcloud`.
- **No es una medición del objetivo 4 del reto.** Ese objetivo se mide con Security Command Center, y Security Command Center exige organización. El proyecto corre en un sandbox de un solo proyecto, **sin organización**: ahí no se puede medir. Lo dicen `stages/6-observability/main.tf:2` y `docs/adr/0010-observabilidad.md:21`. Lo dice también Google: para activar Security Command Center en un proyecto, el proyecto debe pertenecer a una organización (<https://docs.cloud.google.com/security-command-center/docs/activate-scc-for-a-project>, consultada el 2026-11-24).
- `1-org` y `4-projects` **no existen en `origin/main`**. Ahí irían las políticas de organización, los grupos, el sink central de logs y VPC Service Controls. El equipo los está escribiendo como código, sin desplegar (dato del equipo; no se vio en este árbol). Mientras no estén en `main`, este documento no los cuenta.
- Las pruebas `terraform test` que se citan existen con ese nombre (se buscó cada una). `scripts/verificar.sh` las corre con proveedor simulado: prueban el código, no el proyecto.
- Este documento **no cierra controles** ni cambia código. Los controles que aquí pasan a "cumple en el código" los cierran los PR #88 a #92 y #101, que al escribir esto siguen abiertos. La tabla "Para cerrar" del final lista lo que falta, sin hacerlo.

## 1. Versión del benchmark

- Asume el **CIS Google Cloud Platform Foundation Benchmark v2.0.0**.
- Hay versiones más nuevas (v3.0.0 y posteriores). Pueden cambiar números y agregar controles. No se revisaron.

### Aviso: qué se cotejó de la numeración y contra qué (2026-11-24)

- **El PDF oficial del benchmark NO se leyó.** CIS lo entrega tras registrarse en su sitio (<https://www.cisecurity.org/benchmark/google_cloud_computing_platform>). No se creó una cuenta y no se usaron copias de terceros.
- **Fuente usada (secundaria, oficial de Google, no de CIS):** la documentación de Security Command Center que lista los detectores de Security Health Analytics con el número de control de "CIS GCP Foundation 2.0" de cada uno: <https://docs.cloud.google.com/security-command-center/docs/concepts-vulnerabilities-findings> (consultada el 2026-11-24; la página dice "Last updated 2026-11-10 UTC").
- **Qué se cotejó:** el **número** de cada control y su **tema** (que el detector de Google con ese número trate de lo mismo que la fila). **No se cotejó el texto literal del título.** Los títulos de este documento siguen siendo paráfrasis hechas de memoria.
- **Resultado sobre las 75 filas:** 68 con el número cotejado, 7 que no aparecen en la fuente, 0 contradicciones de número.
- **Números añadidos:** 7 banderas de PostgreSQL iban sin número. Ahora llevan 6.2.1 a 6.2.7, tomados de la fuente. Están dentro de las 68.
- **Las 7 que no aparecen:** 1.3, 2.11, 2.15, 3.10, 4.10, 4.12 y la bandera `cloudsql.enable_pgaudit`. Su número sigue saliendo de memoria (pgaudit sigue sin número). Que no aparezcan no dice que el número esté mal: Google no tiene detector para todos los controles.
- **Una discrepancia sin resolver (2.11):** la fuente pone el detector de cambios de configuración en Cloud SQL en el control 2.8, el mismo número que da al de cambios en rutas, y no lista ningún 2.11. Dos temas en un número. No se cambió la fila: hace falta el PDF para saber cuál es.
- **Límite de la fuente:** dice qué control asocia Google a cada detector. No es el texto del benchmark y puede tener errores propios.
- El cotejo no cambió ningún estado de cumplimiento ni la evidencia de código.

Columna "Numeración" de las tablas de la sección 3:

| Valor | Significado |
|---|---|
| **Cotejado** | Número cotejado con la documentación de Security Command Center (URL de arriba) |
| **No aparece** | No aparece en la fuente consultada |
| **Corregido (decía X)** | Contradicción corregida. No hubo ninguna; sí hubo números añadidos donde no había |

- GKE no es parte de este benchmark (tiene el suyo, CIS GKE Benchmark). Va en una tabla aparte, sin números y fuera del conteo.

### Estados (solo tres)

| Estado | Significado |
|---|---|
| **Cumple en el código** | Hay un recurso o un atributo en Terraform que lo implementa. Se cita archivo y línea. No dice nada del proyecto real |
| **No cumple** | El código no lo configura, o lo configura a medias |
| **No aplica o no verificable en el sandbox** | Necesita organización o Security Command Center, el código no declara ese servicio, o solo se sabe midiendo en GCP |

Cuando se cita un control de checkov (`CKV_GCP_*`) es apoyo, no la evidencia principal. La evidencia es el archivo.

### Qué significa cada estado y qué NO se hizo

- **Es análisis estático.** Se leyó el código de Terraform: `main` (commit `c51de71`) y, para 2.1, 2.4 a 2.12, 3.8 y 4.4, las ramas de los PR #88 a #92 y, para 2.12, también la del #101. No se consultó el proyecto de GCP.
- **Security Command Center no se corrió.** Exige organización y el sandbox no la tiene (enlace de Google arriba, en "Qué es y qué no es este documento"). Ningún estado sale de sus detectores.
- **"Cumple en el código" no es "medido en GCP".** Dice que el recurso o el atributo está escrito. No dice que exista en el proyecto ni que funcione.
- **Los PR #88 a #92 y #101 no están fusionados ni aplicados.** Mientras no se fusionen, `main` sigue como antes: 30 cumplen, 18 no cumplen, 27 no aplican. El conteo nuevo describe el estado tras fusionarlos.
- **Fusionar el #88 no lo aplica.** `0-bootstrap` no está en el pipeline: se aplica en local. El control 2.1 queda sin efecto en GCP hasta ese apply.
- **Las alertas de 2.4 a 2.11 no se han probado.** Los filtros de logs se escribieron de memoria (lo dice `stages/6-observability/audit-alerts.tf`). Nadie provocó cada cambio para ver que la métrica cuente y la alerta suene.
- **checkov en verde no equivale a CIS cumplido.** Ejemplo del repo: `CKV_GCP_42` ("la cuenta de servicio no tiene privilegios de administrador") pasa y el control 1.5 no se cumple. Comprobado así: no hay ninguna supresión de `CKV_GCP_42` en el repo (grep sin resultados), la corrida de la sección 2 da 0 fallas, y la cuenta de apply tiene roles `*.admin` (`stages/0-bootstrap/variables.tf:120-148`). Explicación probable, leída en el código de checkov 3.4.3 (`GoogleProjectAdminServiceAccount.py`): el control solo falla si el texto de `member` termina en `.iam.gserviceaccount.com`, y aquí `member` es una referencia (`google_service_account.apply.email`) que checkov no resuelve. **No se volvió a correr checkov para esta actualización**: en la máquina donde se escribió no arranca (error al importar `pyexpat`).
- **La numeración se cotejó contra la documentación de Google, no contra el PDF de CIS** (ver el aviso de la sección 1). Los títulos son paráfrasis.

### Interpretaciones que dependen del texto exacto del control (cotejar)

La columna de la derecha dice qué revisa el detector de Google con ese número (misma fuente del aviso). Es el detector, no el texto del control.

| Control | Duda | Qué dice la fuente consultada |
|---|---|---|
| 1.6 y 1.8 | El título habla de usuarios. Aquí quien tiene los roles es una cuenta de servicio (la de apply). Se dejan en "no cumple" porque checkov los asocia a `CKV_GCP_41` y `CKV_GCP_49`, y ambos están suprimidos | Los dos detectores hablan de "un usuario" con esos roles. No aclara si incluye cuentas de servicio |
| 1.10 | La llave de firma de imágenes es asimétrica y no rota sola. Se asume que el control habla de llaves de cifrado simétricas | El detector habla de llaves de cifrado sin rotación configurada, a 90 días. No distingue simétricas de asimétricas |
| 3.8 | Se asume que el control pide muestreo del 100 %. En `main` el código usa 50 %; el PR #91 lo sube a 100 % | El detector revisa flow logs activos, intervalo de 5 s, metadatos incluidos y muestreo al 100 % |
| 4.2 | La VM usa cuenta propia con alcance `cloud-platform`. El control, según se recuerda, solo prohíbe ese alcance en la cuenta por defecto | El detector solo marca la cuenta por defecto con el alcance `cloud-platform` |
| 4.7 | El título dice CSEK (llave entregada por el cliente). El código usa CMEK (Cloud KMS). checkov lo acepta (`CKV_GCP_38`) | El detector se llama "Disk CSEK disabled" y habla de llaves entregadas por el cliente (CSEK) |

## 2. Corrida de checkov

- Versión 3.4.3. Comando del repo: `checkov -d . --config-file .checkov.yaml` (lo corre `scripts/verificar.sh`).
- Resultado, repetido el 24 nov 2026 sobre `c51de71`: **541 pasan, 0 fallan, 72 omitidas, 337 recursos**.
- La configuración del repo usa `quiet` y oculta lo que pasa. El desglose por control salió de dos corridas aparte, una sobre `modules` (130 pasan, 8 omitidas) y otra sobre `stages` (419 pasan, 64 omitidas). Las omitidas suman 72. Los que pasan suman 549 y no 541: las corridas separadas no cuentan igual que la corrida completa. No se averiguó la diferencia.
- Estas cifras son de `main`, **sin los PR #88 a #92**. No se repitió la corrida con ellos. Los PR #88 y #89 dicen que `scripts/verificar.sh` dio en su rama 625 pasan, 0 fallan y 73 omitidas (dato de cada PR, no comprobado aquí).
- Por qué 14 supresiones dan 72 omitidas: checkov cuenta una omisión por cada elemento de un `for_each` y por cada raíz que llama al módulo.

| Supresión | Omitidas | De dónde salen |
|---|---|---|
| `CKV_GCP_41` | 24 | Los 24 roles de `apply_sa_roles` (`stages/0-bootstrap/iam.tf:76-88`) |
| `CKV_GCP_49` | 24 | Los mismos 24 |
| `CKV_GCP_62` | 5 | `modules/storage` (1 en módulos, 3 desde raíces) y `stages/0-bootstrap/state.tf` (1) |
| `CKV_GCP_65`, `24`, `12`, `61`, `69` | 3 cada una, 15 | `modules/gke` (1 en módulos, 2 desde raíces) |
| `CKV_GCP_43` | 2 | `modules/binary-authorization` (1 + 1) |
| `CKV_GCP_125` | 1 | `stages/0-bootstrap/wif.tf` |
| `CKV_GCP_73` | 1 | `modules/cloud-armor` (ninguna raíz lo llama) |
| `CKV2_GCP_18` (2 supresiones) | 0 | Ningún control `CKV2_GCP_*` aparece en la salida JSON, ni como pasado ni como omitido. No se averiguó por qué |

## 3. Tablas por sección

### Sección 1. IAM

| Control | Estado | Evidencia | Numeración |
|---|---|---|---|
| 1.1 Usar credenciales corporativas | No aplica o no verificable en el sandbox | Sin evidencia en el código: es del proveedor de identidad. `docs/runbooks/inventario-activos-2026-11-23.md` registra un rol `owner` dado a una persona, fuera de Terraform | Cotejado |
| 1.2 MFA en cuentas que no son de servicio | No aplica o no verificable en el sandbox | Sin evidencia en el código: se configura en el proveedor de identidad | Cotejado |
| 1.3 Llaves de seguridad para administradores | No aplica o no verificable en el sandbox | Necesita organización (Cloud Identity o Workspace) | No aparece |
| 1.4 Sin llaves de cuentas de servicio administradas por usuarios | Cumple en el código | Ningún `google_service_account_key` en `modules/` ni `stages/` (grep sin resultados). El pipeline entra por Workload Identity Federation: pool en `stages/0-bootstrap/wif.tf:15-22`, proveedor en `wif.tf:24-56`. Pruebas `cuenta_de_build_sin_llaves_y_solo_desde_main` y `cuenta_de_despliegue_sin_llaves_y_solo_desde_main`. No hay política de organización que impida crear una llave a mano | Cotejado |
| 1.5 Cuentas de servicio sin privilegios de administrador | No cumple | La cuenta de apply recibe roles `*.admin` de proyecto: `stages/0-bootstrap/variables.tf:120-148` (`cloudkms.admin`, `storage.admin`, `cloudsql.admin`, `container.admin`, `iam.serviceAccountAdmin`, entre otros), aplicados en `iam.tf:76-88`. El código sí rechaza `owner`, `editor` y `viewer` (`variables.tf:150-153`). `CKV_GCP_42` pasa, pero no detecta estos roles: no es evidencia. Riesgo aceptado en el ADR 0006 | Cotejado |
| 1.6 Sin Service Account User ni Token Creator a nivel de proyecto | No cumple | `roles/iam.serviceAccountUser` de proyecto para la cuenta de apply: `stages/0-bootstrap/variables.tf:141`. Suprimido con `CKV_GCP_41` (`iam.tf:81`). No hay `serviceAccountTokenCreator` en el código | Cotejado |
| 1.7 Rotar llaves de cuentas de servicio cada 90 días | No aplica o no verificable en el sandbox | No aplica: el código no crea llaves de cuentas de servicio (ver 1.4) | Cotejado |
| 1.8 Separación de funciones en roles de cuentas de servicio | No cumple | La misma cuenta tiene `iam.serviceAccountAdmin` y `iam.serviceAccountUser`: `stages/0-bootstrap/variables.tf:140-141`. Suprimido con `CKV_GCP_49` (`iam.tf:82`) | Cotejado |
| 1.9 Llaves de KMS sin acceso público | Cumple en el código | Los permisos sobre llaves solo van a miembros declarados: `modules/kms/main.tf:38-44`, `stages/0-bootstrap/state.tf:37-49`. El módulo rechaza todo lo que no sea `serviceAccount:` o `group:` (`modules/kms/variables.tf:41-44`). Prueba `falla_con_permiso_a_una_persona`. `CKV_GCP_112` pasa | Cotejado |
| 1.10 Rotación de llaves de KMS en 90 días o menos | Cumple en el código | `rotation_period` en `modules/kms/main.tf:30` y `stages/0-bootstrap/state.tf:18`. Las variables rechazan más de 90 días: `modules/kms/variables.tf:47-56`, `stages/0-bootstrap/variables.tf:44-53`. Pruebas `falla_con_rotacion_mayor_a_90_dias`. `CKV_GCP_43` pasa. **Excepción:** la llave de firma de imágenes es asimétrica y no rota sola; suprimida en `modules/binary-authorization/main.tf:28` | Cotejado |
| 1.11 Separación de funciones en roles de KMS | Cumple en el código | Ninguna identidad declarada tiene a la vez `cloudkms.admin` y un rol de cifrado. `cloudkms.admin`: cuenta de apply (`stages/0-bootstrap/variables.tf:127`) y grupos de `kms_admin_groups` (`state.tf:43-49`, vacío por defecto). `cryptoKeyEncrypterDecrypter`: solo agentes de servicio de Google (`state.tf:37-41`, `stages/2-security/agents.tf:58-66`, `modules/kms/main.tf:38-44`). Es una propiedad del código. El `owner` personal del sandbox queda fuera del código e incluye ambos permisos | Cotejado |
| 1.12 Llaves de API solo para servicios activos | No aplica o no verificable en el sandbox | No aplica: ningún `google_apikeys_key` en el código. No se consultó el proyecto | Cotejado |
| 1.13 Llaves de API restringidas por host y aplicación | No aplica o no verificable en el sandbox | Igual que 1.12 | Cotejado |
| 1.14 Llaves de API restringidas a las APIs necesarias | No aplica o no verificable en el sandbox | Igual que 1.12 | Cotejado |
| 1.15 Rotar llaves de API cada 90 días | No aplica o no verificable en el sandbox | Igual que 1.12 | Cotejado |
| 1.16 Contactos esenciales de la organización | No aplica o no verificable en el sandbox | Necesita organización. `1-org` no existe en `main` | Cotejado |
| 1.17 Clústeres de Dataproc con CMEK | No aplica o no verificable en el sandbox | No aplica: ningún `google_dataproc_*` | Cotejado |
| 1.18 Secretos fuera de variables de entorno de Cloud Functions | No aplica o no verificable en el sandbox | No aplica: ningún `google_cloudfunctions*` | Cotejado |

### Sección 2. Logging y Monitoring

| Control | Estado | Evidencia | Numeración |
|---|---|---|---|
| 2.1 Auditoría de acceso a datos bien configurada | Cumple en el código | `google_project_iam_audit_config.all_services` con `service = "allServices"`: `stages/0-bootstrap/audit.tf:13-24`. Los tres tipos (`ADMIN_READ`, `DATA_READ`, `DATA_WRITE`) son el valor por defecto de `audit_log_types` (`variables.tf:215`). Sin `exempted_members`. Prueba `auditoria_para_todos_los_servicios`. **Límites:** la variable deja quitar tipos; con menos de tres el control deja de cumplirse. `0-bootstrap` se aplica en local: fusionar no lo aplica. En `main` sigue el alcance parcial (solo `storage.googleapis.com`, sin `ADMIN_READ`). En el PR #88, sin fusionar al escribir; sin aplicar en GCP | Cotejado |
| 2.2 Sink para todas las entradas de log | No cumple | El sink existe pero tiene filtro (auditoría, firewall, flow logs y GKE): `stages/6-observability/main.tf:42-54`. El control pide un sink sin filtro | Cotejado |
| 2.3 Retención con Bucket Lock en el bucket de logs | No cumple | Ningún `retention_policy` ni `is_locked` en el código (grep sin resultados). `modules/storage/main.tf:31-41` solo borra objetos a los `retention_days` | Cotejado |
| 2.4 Métrica y alerta: cambios de propietario del proyecto | Cumple en el código | Métrica `google_logging_metric.audit` (`stages/6-observability/audit-alerts.tf:118-131`) y alerta `google_monitoring_alert_policy.audit` (`audit-alerts.tf:136-165`, umbral mayor que 0), una por cada clave del mapa `audit_changes` (`audit-alerts.tf:21-115`). Clave de este control: `iam-propietario`. Pruebas `una_metrica_y_una_alerta_por_control`, `cada_alerta_apunta_a_su_metrica` y `filtros_de_cada_control`. **Límites (valen para 2.4 a 2.11):** los filtros se escribieron de memoria y nadie provocó el cambio para probarlos; el tipo de recurso de cada alerta sale de documentación, sin probar; `notification_email` es `null` por defecto y entonces la alerta existe pero no avisa a nadie (prueba `sin_correo_no_avisan`). El pipeline pasa la variable de GitHub `NOTIFICATION_EMAIL`, que existe (se vio el nombre, no el valor). En el PR #89, sin fusionar al escribir; sin aplicar en GCP | Cotejado |
| 2.5 Métrica y alerta: cambios en la configuración de auditoría | Cumple en el código | Igual que 2.4, con sus mismos límites. Clave `auditoria-config`. En el PR #89, sin fusionar al escribir; sin aplicar en GCP | Cotejado |
| 2.6 Métrica y alerta: cambios en roles propios | Cumple en el código | Igual que 2.4, con sus mismos límites. Clave `roles-personalizados`. En el PR #89, sin fusionar al escribir; sin aplicar en GCP | Cotejado |
| 2.7 Métrica y alerta: cambios en reglas de firewall | Cumple en el código | Igual que 2.4, con sus mismos límites. Clave `firewall`. El filtro cubre las reglas clásicas y añade los métodos de las network firewall policies, que son las que usa el repo; el tipo de recurso de esos logs no está confirmado: si llega otro, la métrica cuenta pero la alerta no suena. En el PR #89, sin fusionar al escribir; sin aplicar en GCP | Cotejado |
| 2.8 Métrica y alerta: cambios en rutas | Cumple en el código | Igual que 2.4, con sus mismos límites. Clave `rutas`. En el PR #89, sin fusionar al escribir; sin aplicar en GCP | Cotejado |
| 2.9 Métrica y alerta: cambios en redes VPC | Cumple en el código | Igual que 2.4, con sus mismos límites. Clave `redes-vpc`. En el PR #89, sin fusionar al escribir; sin aplicar en GCP | Cotejado |
| 2.10 Métrica y alerta: cambios de IAM en Cloud Storage | Cumple en el código | Igual que 2.4, con sus mismos límites. Clave `storage-iam`. En el PR #89, sin fusionar al escribir; sin aplicar en GCP | Cotejado |
| 2.11 Métrica y alerta: cambios de configuración en Cloud SQL | Cumple en el código | Igual que 2.4, con sus mismos límites. Clave `sql-config`. En el PR #89, sin fusionar al escribir; sin aplicar en GCP | No aparece con ese número: SCC pone el detector de cambios en Cloud SQL en 2.8, igual que el de rutas. Sin resolver |
| 2.12 Logs de Cloud DNS en todas las VPC | Cumple en el código | Tres VPC, tres políticas con `enable_logging = true`. Hub: `modules/network-hub/main.tf:115-125`. Spokes: PR #90, `google_dns_policy.logging` (`modules/network-spoke/main.tf:86-97` en la rama `feat/cis-flow-logs`; `enable_dns_logging` es `true` por defecto, `variables.tf:143`; pruebas `logs_de_dns_activos_por_defecto` y `logs_de_dns_se_pueden_apagar`). Red de simulación de la oficina: PR #101, `google_dns_policy.sim` en `stages/3-networks/envs/shared/onprem-sim.tf` (rama `feat/cis-dns-logs-simulacion`), con el mismo `count` que `google_compute_network.sim`: solo existe con `enable_onprem_simulation = true` (`false` por defecto); pruebas `sin_simulacion_no_hay_politica_dns_simulada` y `simulacion_registra_consultas_dns`. **Límite:** si se apaga `enable_dns_logging` en un spoke, deja de cumplirse. PR #90 y #101 sin fusionar al escribir; sin aplicar en GCP | Cotejado |
| 2.13 Cloud Asset Inventory habilitado | Cumple en el código | `cloudasset.googleapis.com` en `stages/2-security/apis.tf:16`. Prueba `api_de_asset_inventory_habilitada` | Cotejado |
| 2.14 Access Transparency | No aplica o no verificable en el sandbox | Necesita organización | Cotejado |
| 2.15 Access Approval | No aplica o no verificable en el sandbox | Sin evidencia en el código (ningún recurso `*access_approval*`). Se asume que depende de Access Transparency (sin confirmar) | No aparece |
| 2.16 Logs en los balanceadores HTTP(S) | Cumple en el código | `log_config { enable = true }` en `modules/internal-lb/main.tf:82-85`; muestreo 1 por defecto (`variables.tf:207-210`). Es el único balanceador del código y es interno; en dev está apagado por defecto (`stages/5-workloads/envs/dev/variables.tf:110-113`). El balanceador global no existe | Cotejado |

### Sección 3. Networking

| Control | Estado | Evidencia | Numeración |
|---|---|---|---|
| 3.1 No existe la red `default` | No aplica o no verificable en el sandbox | Sin evidencia en el código: Terraform no crea ni borra esa red. El ADR 0016 dice que se borró a mano el 23 nov 2026 (dato medido por otro documento). Sin `1-org` no hay política que evite que reaparezca en un proyecto nuevo | Cotejado |
| 3.2 No existen redes legacy | Cumple en el código | `auto_create_subnetworks = false` en las tres VPC del código: `modules/network-hub/main.tf:21`, `modules/network-spoke/main.tf:20`, `stages/3-networks/envs/shared/onprem-sim.tf:42` | Cotejado |
| 3.3 DNSSEC en Cloud DNS | No aplica o no verificable en el sandbox | No aplica: todas las zonas son privadas (`modules/dns/main.tf:35,55,94`, `modules/network-hub/main.tf:92`). El control es para zonas públicas | Cotejado |
| 3.4 Sin RSASHA1 en la llave de firma de llaves | No aplica o no verificable en el sandbox | Igual que 3.3. `CKV_GCP_17` pasa porque no hay zonas públicas que revisar | Cotejado (SCC lista 3.4 y 3.5 en un solo detector de RSASHA1, sin separar los dos tipos de llave) |
| 3.5 Sin RSASHA1 en la llave de firma de zona | No aplica o no verificable en el sandbox | Igual que 3.4 | Cotejado (SCC lista 3.4 y 3.5 en un solo detector de RSASHA1, sin separar los dos tipos de llave) |
| 3.6 SSH no abierto a internet | Cumple en el código | La política de firewall solo abre el puerto 22 al rango de IAP: `modules/firewall/main.tf:23-29`. Termina en deny-all: `main.tf:51-57`. Pruebas `iap_y_health_checks` y `existe_deny_all_con_la_prioridad_mas_baja`. La red de simulación usa reglas clásicas: 22 solo desde IAP y desde rangos privados (`stages/3-networks/envs/shared/onprem-sim.tf:12-34`). **Límites:** `CKV_GCP_2` solo evalúa las reglas clásicas de la simulación, no la política. `extra_ingress_rules` (`modules/firewall/variables.tf:67-91`) no valida orígenes; hoy ninguna raíz lo usa | Cotejado |
| 3.7 RDP no abierto a internet | Cumple en el código | Misma evidencia que 3.6 (puerto 3389, `modules/firewall/main.tf:28`). La simulación no abre 3389. `CKV_GCP_3`, con el mismo límite | Cotejado |
| 3.8 Flow logs en todas las subredes | Cumple en el código | Activos, cada 5 s, con todos los metadatos y muestreo 1.0: `modules/network-spoke/main.tf:59-63`, `modules/network-hub/main.tf:65-69` (valor por defecto 1.0 en `variables.tf:149` y `variables.tf:126`; ninguna raíz lo cambia, grep sin resultados) y `stages/3-networks/envs/shared/onprem-sim.tf:57-61` (1.0 fijo). Líneas de la rama `feat/cis-flow-logs`. Pruebas `subredes_con_pga_y_flow_logs` (hub y spoke) y `simulacion_on_prem`. **Límites:** la variable admite bajar hasta 0.5 y entonces el control deja de cumplirse (prueba `flow_logs_se_pueden_bajar_al_minimo`). Las subredes proxy-only no llevan flow logs (el código dice que Google no los admite ahí; sin cotejar con el PDF si el control las excluye). `CKV_GCP_26` pasaba antes y pasa ahora: no distingue el cambio. En `main` el muestreo sigue en 0.5. En el PR #91 (apilado sobre el #90), sin fusionar al escribir; sin aplicar en GCP | Cotejado |
| 3.9 Sin políticas SSL débiles en balanceadores HTTPS | No aplica o no verificable en el sandbox | No aplica hoy: ninguna raíz crea un proxy HTTPS (dev usa solo HTTP: `stages/5-workloads/envs/dev/ilb.tf:10-12,56`). **Riesgo latente:** el módulo no obliga una política. `ssl_policy` es `null` por defecto (`modules/internal-lb/variables.tf:184-188`, `main.tf:112`) y con HTTPS usaría la de Google | Cotejado |
| 3.10 IAP: solo tráfico desde rangos de Google | No aplica o no verificable en el sandbox | No aplica: no hay aplicación web detrás de IAP. IAP solo se usa para SSH y RDP (`modules/firewall/main.tf:23-29`) | No aparece |

### Sección 4. Máquinas virtuales

La única VM del código es el servidor LLM (`modules/llm-server`), apagado por defecto (`stages/5-workloads/envs/dev/variables.tf:70-74`). Los nodos de GKE los crea Autopilot: no están en Terraform y esta sección no los evalúa.

| Control | Estado | Evidencia | Numeración |
|---|---|---|---|
| 4.1 Las instancias no usan la cuenta de servicio por defecto | Cumple en el código | Cuenta propia: `modules/llm-server/main.tf:22-26` y `main.tf:64-67`. La cuenta por defecto se deshabilita: `stages/2-security/default-accounts.tf:11-15`. Pruebas `cuenta_propia_con_minimo_privilegio` y `cuentas_por_defecto_deshabilitadas`. `CKV_GCP_30` pasa | Cotejado |
| 4.2 Sin cuenta por defecto con acceso total a las APIs | Cumple en el código | No usa la cuenta por defecto (ver 4.1). La cuenta propia sí lleva el alcance `cloud-platform` (`main.tf:66`); sus permisos los limita IAM (`main.tf:28-37`). `CKV_GCP_31` pasa | Cotejado |
| 4.3 Bloquear llaves SSH de proyecto | Cumple en el código | `block-project-ssh-keys = "TRUE"`: `modules/llm-server/main.tf:92`. `CKV_GCP_32` pasa | Cotejado |
| 4.4 OS Login habilitado en el proyecto | Cumple en el código | `google_compute_project_metadata_item.os_login` con `enable-oslogin = "TRUE"`: `stages/2-security/os-login.tf:15-19`. Prueba `os_login_a_nivel_de_proyecto`. La instancia del servidor LLM también lo lleva (`modules/llm-server/main.tf:91`). **Límite:** un metadato de instancia en `FALSE` le gana al de proyecto; hoy ninguna instancia del código lo pone así. En `main` solo está en la instancia. En el PR #92, sin fusionar al escribir; sin aplicar en GCP | Cotejado |
| 4.5 Puertos serie deshabilitados | Cumple en el código | `serial-port-enable = "FALSE"`: `modules/llm-server/main.tf:93`. `CKV_GCP_35` pasa | Cotejado |
| 4.6 IP forwarding deshabilitado | Cumple en el código | `can_ip_forward = false`: `modules/llm-server/main.tf:46`. `CKV_GCP_36` pasa | Cotejado |
| 4.7 Discos de VMs críticas cifrados con llave del cliente | Cumple en el código | `kms_key_self_link`: `modules/llm-server/main.tf:50`. Es CMEK (Cloud KMS), no CSEK: ver la tabla de interpretaciones. Prueba `disco_cifrado_con_llave_propia`. `CKV_GCP_38` pasa | Cotejado |
| 4.8 Shielded VM | Cumple en el código | `shielded_instance_config` con los tres atributos: `modules/llm-server/main.tf:69-73`. Prueba `vm_protegida`. `CKV_GCP_39` pasa | Cotejado |
| 4.9 Instancias sin IP pública | Cumple en el código | Sin `access_config`: `modules/llm-server/main.tf:59-62`. Prueba `sin_ip_publica`. `CKV_GCP_40` pasa | Cotejado |
| 4.10 App Engine obliga HTTPS | No aplica o no verificable en el sandbox | No aplica: ningún `google_app_engine_*` | No aparece |
| 4.11 Confidential Computing | No cumple | Sin `confidential_instance_config` en `modules/llm-server/main.tf` (grep sin resultados) | Cotejado |
| 4.12 Últimas actualizaciones del sistema operativo | No aplica o no verificable en el sandbox | Sin evidencia en el código: no hay parcheo declarado. La imagen es una familia (`debian-12`, `modules/llm-server/variables.tf:68-72`). Solo se sabe midiendo la VM | No aparece |

### Sección 5. Storage

| Control | Estado | Evidencia | Numeración |
|---|---|---|---|
| 5.1 Buckets sin acceso anónimo ni público | Cumple en el código | `public_access_prevention = "enforced"`: `modules/storage/main.tf:15`, `stages/0-bootstrap/state.tf:65`. Pruebas `bucket_seguro` y `bucket_de_estado_seguro`. `CKV_GCP_114` pasa en los buckets; `CKV_GCP_28` pasa, pero evalúa los permisos de bucket, no el bucket | Cotejado |
| 5.2 Acceso uniforme a nivel de bucket | Cumple en el código | `uniform_bucket_level_access = true`: `modules/storage/main.tf:14`, `stages/0-bootstrap/state.tf:64`. `CKV_GCP_29` pasa | Cotejado |

### Sección 6. Cloud SQL

El código solo usa PostgreSQL (`modules/cloud-sql`). Las banderas de 6.2 llevan el número que les da la documentación de Security Command Center (6.2.1 a 6.2.7); `cloudsql.enable_pgaudit` no aparece ahí y va sin número. Las líneas son de la instancia principal; la réplica de DR repite la misma lista (desde `main.tf:162`).

| Control | Estado | Evidencia | Numeración |
|---|---|---|---|
| 6.1 MySQL (todos sus controles) | No aplica o no verificable en el sandbox | No aplica: no hay instancias de MySQL | Cotejado (SCC lista 6.1.1 a 6.1.3) |
| 6.2.1 PostgreSQL: `log_error_verbosity` | No aplica o no verificable en el sandbox | Sin evidencia en el código: la bandera no está (grep sin resultados). Queda el valor por defecto del motor, que solo se sabe midiendo | Cotejado. Número añadido (decía: sin número) |
| 6.2.2 PostgreSQL: `log_connections` en `on` | Cumple en el código | `modules/cloud-sql/main.tf:86-89`. `CKV_GCP_52` pasa | Cotejado. Número añadido (decía: sin número) |
| 6.2.3 PostgreSQL: `log_disconnections` en `on` | Cumple en el código | `main.tf:90-93`. `CKV_GCP_53` pasa | Cotejado. Número añadido (decía: sin número) |
| 6.2.4 PostgreSQL: `log_statement` definido | Cumple en el código | Valor `ddl`: `main.tf:106-109`. `CKV_GCP_111` pasa | Cotejado. Número añadido (decía: sin número) |
| 6.2.5 PostgreSQL: `log_min_messages` en warning o más estricto | Cumple en el código | Valor `warning`: `main.tf:110-113`. `CKV_GCP_55` pasa | Cotejado. Número añadido (decía: sin número) |
| 6.2.6 PostgreSQL: `log_min_error_statement` en error o más estricto | Cumple en el código | Valor `error`: `main.tf:114-117`. Prueba `banderas_cis_y_login_iam`. `CKV_GCP_109` pasa | Cotejado. Número añadido (decía: sin número) |
| 6.2.7 PostgreSQL: `log_min_duration_statement` en `-1` | Cumple en el código | `main.tf:118-121`. `CKV_GCP_57` pasa | Cotejado. Número añadido (decía: sin número) |
| PostgreSQL: `cloudsql.enable_pgaudit` en `on` | Cumple en el código | `main.tf:78-81`. `CKV_GCP_110` pasa | No aparece. Sigue sin número |
| 6.3 SQL Server (todos sus controles) | No aplica o no verificable en el sandbox | No aplica: no hay instancias de SQL Server | Cotejado (SCC lista 6.3.1 a 6.3.7) |
| 6.4 Conexiones solo con SSL | Cumple en el código | `ssl_mode = "TRUSTED_CLIENT_CERTIFICATE_REQUIRED"`: `modules/cloud-sql/main.tf:39` y `main.tf:159`. `CKV_GCP_6` pasa | Cotejado |
| 6.5 Sin redes autorizadas abiertas al mundo | Cumple en el código | No hay bloque `authorized_networks` en `modules/cloud-sql` (grep sin resultados) y no hay IP pública (ver 6.6). `CKV_GCP_11` pasa | Cotejado |
| 6.6 Sin IP pública | Cumple en el código | `ipv4_enabled = false`: `main.tf:37` y `main.tf:157`. Prueba `solo_ip_privada_y_cmek`. `CKV_GCP_60` pasa | Cotejado (SCC lista el mismo detector también como 6.2.9, IP privada en PostgreSQL) |
| 6.7 Respaldos automáticos | Cumple en el código | `backup_configuration { enabled = true }` con PITR: `main.tf:44-55`. Prueba `respaldos_y_pitr_para_rpo_de_minutos`. `CKV_GCP_14` pasa | Cotejado |

### Sección 7. BigQuery

| Control | Estado | Evidencia | Numeración |
|---|---|---|---|
| 7.1 Datasets sin acceso anónimo ni público | No aplica o no verificable en el sandbox | No aplica: ningún `google_bigquery_*` | Cotejado |
| 7.2 Tablas cifradas con CMEK | No aplica o no verificable en el sandbox | Igual que 7.1 | Cotejado |
| 7.3 CMEK por defecto en los datasets | No aplica o no verificable en el sandbox | Igual que 7.1 | Cotejado |

### GKE (fuera del benchmark de Foundations, sin números, no entra al conteo)

Clúster Autopilot privado: `modules/gke/main.tf`.

| Control | Estado | Evidencia |
|---|---|---|
| Nodos privados | Cumple en el código | `enable_private_nodes = true`: `main.tf:60-63`. `CKV_GCP_25` y `CKV_GCP_64` pasan |
| Plano de control con redes autorizadas | Cumple en el código | `master_authorized_networks_config`: `main.tf:67-75`, lista vacía por defecto. Prueba `falla_con_plano_de_control_abierto_a_internet`. `CKV_GCP_18` y `CKV_GCP_20` pasan. En dev el endpoint DNS acepta tráfico externo con IAM (`main.tf:82-86`, ADR 0013) |
| Sin certificados de cliente | Cumple en el código | `issue_client_certificate = false`: `main.tf:89-93`. `CKV_GCP_13` pasa |
| Binary Authorization | Cumple en el código | `main.tf:103-105`. `CKV_GCP_66` pasa. En dev la política está en modo auditoría (prueba `binary_authorization_dev_en_auditoria_y_el_resto_bloquea`) |
| Canal de versiones | Cumple en el código | `release_channel`: `main.tf:107-109`. `CKV_GCP_70` pasa |
| Secrets cifrados con CMEK | Cumple en el código | `database_encryption`: `main.tf:96-99`. Prueba `autopilot_privado_y_cifrado` |
| Nodos con cuenta propia | Cumple en el código | `main.tf:20-24` y `main.tf:112-117`. Prueba `nodos_con_cuenta_propia_y_minimo_privilegio` |
| RBAC con Google Groups | No cumple | Sin evidencia en el código. Suprimido (`CKV_GCP_65`, `main.tf:38`): requiere dominio de Workspace |
| Autorización legacy, logging, monitoring y nodos Shielded | No aplica o no verificable en el sandbox | Sin atributo en el código. `CKV_GCP_7`, `1`, `8` y `71` pasan por los valores por defecto. El código dice que Autopilot los fija (`main.tf:35-37`); no se comprobó en un clúster |
| NetworkPolicy, PodSecurityPolicy, visibilidad intranodo, metadata server | No aplica o no verificable en el sandbox | Suprimidos (`CKV_GCP_12`, `24`, `61`, `69`, `main.tf:39-42`). El código dice que Autopilot los fija; no se comprobó en un clúster |

## 4. Las 14 supresiones `#checkov:skip`

Búsqueda: `grep -rn 'checkov:skip' --include='*.tf' modules stages`. Resultado: 14, en las líneas que se citan (comprobado en `c51de71`). La justificación está junto a cada una en el código.

| # | Archivo:línea | ID | CIS relacionado | Justificación que da el código |
|---|---|---|---|---|
| 1 | `modules/network-hub/main.tf:16` | `CKV2_GCP_18` | Ninguno directo (cercano a 3.6 y 3.7) | La VPC usa una política de firewall de red con deny-all, no reglas clásicas |
| 2 | `modules/network-spoke/main.tf:16` | `CKV2_GCP_18` | Igual que la 1 | Igual que la 1 |
| 3 | `modules/cloud-armor/main.tf:21` | `CKV_GCP_73` | Ninguno | Falso positivo con bloques `dynamic`; la regla `cve-canary` existe y la cubre `terraform test` |
| 4 | `modules/storage/main.tf:6` | `CKV_GCP_62` | 2.1 (según el comentario del código) | El acceso se audita con Data Access audit logs de Cloud Storage |
| 5 | `stages/0-bootstrap/state.tf:57` | `CKV_GCP_62` | 2.1 (según el comentario del código) | Igual que la 4 |
| 6 | `modules/gke/main.tf:38` | `CKV_GCP_65` | Benchmark de GKE | Google Groups para RBAC requiere un dominio de Workspace de Banorte (pendiente 4) |
| 7 | `modules/gke/main.tf:39` | `CKV_GCP_24` | Benchmark de GKE | PodSecurityPolicy fue retirada; Autopilot aplica sus propias políticas |
| 8 | `modules/gke/main.tf:40` | `CKV_GCP_12` | Benchmark de GKE | Autopilot usa Dataplane V2, que aplica NetworkPolicy |
| 9 | `modules/gke/main.tf:41` | `CKV_GCP_61` | Benchmark de GKE; cercano a 3.8 | Autopilot administra la visibilidad intranodo; flow logs al 50 % en la subred. El PR #91 cambia el texto a "flow logs con muestreo completo" |
| 10 | `modules/gke/main.tf:42` | `CKV_GCP_69` | Benchmark de GKE | Autopilot usa siempre el GKE metadata server |
| 11 | `modules/binary-authorization/main.tf:28` | `CKV_GCP_43` | 1.10 | Cloud KMS no rota llaves asimétricas; rotación manual (ADR 0011) |
| 12 | `stages/0-bootstrap/wif.tf:29` | `CKV_GCP_125` | Ninguno (cercano a 1.4) | Usa el sub immutable de GitHub (IDs numéricos), que checkov no reconoce |
| 13 | `stages/0-bootstrap/iam.tf:81` | `CKV_GCP_41` | 1.6 | El pipeline crea y usa las cuentas de la app y de los nodos; mitigado en ADR 0006 |
| 14 | `stages/0-bootstrap/iam.tf:82` | `CKV_GCP_49` | 1.8 | Igual que la 13 |

Notas:

- 4 y 5: en `main` la justificación vale para Cloud Storage, que es lo que `audit.tf` cubre. El PR #88 pasa `audit.tf` a `allServices`, que incluye Cloud Storage: la justificación sigue siendo cierta. El PR no tocó el texto de las dos supresiones.
- 9: en `main` la justificación cita los flow logs al 50 %, que eran el motivo por el que 3.8 no se cumplía. El PR #91 sube el muestreo a 1.0 y cambia el texto de la justificación (`modules/gke/main.tf:41`). La supresión sigue: son 14 antes y después.
- 11, 13 y 14 son excepciones aceptadas, no falsos positivos. 13 y 14 dejan 1.6 y 1.8 en "no cumple".

## 5. Resumen

### Conteo por estado (secciones 1 a 7, 75 filas)

**Tras fusionar los PR #88 a #92 y #101** (abiertos al escribir; nada aplicado en GCP):

| Estado | 1 | 2 | 3 | 4 | 5 | 6 | 7 | Total |
|---|---|---|---|---|---|---|---|---|
| Cumple en el código | 4 | 12 | 4 | 9 | 2 | 11 | 0 | **42** |
| No cumple | 3 | 2 | 0 | 1 | 0 | 0 | 0 | **6** |
| No aplica o no verificable en el sandbox | 11 | 2 | 6 | 2 | 0 | 3 | 3 | **27** |
| Total | 18 | 16 | 10 | 12 | 2 | 14 | 3 | **75** |

En `main`, sin esos PR, el conteo sigue siendo el anterior: 30 cumplen, 18 no cumplen, 27 no aplican.

- Cambian 12 filas, de "no cumple" a "cumple en el código": 2.1 (PR #88), 2.4 a 2.11 (PR #89, 8 filas), 2.12 (PR #90 y #101), 3.8 (PR #91) y 4.4 (PR #92).
- **2.12 necesita los dos PR.** El #90 cubre los spokes; el #101, la red de simulación de la oficina. Con uno solo no se cumple.
- Las filas 6.1 y 6.3 agrupan varios controles cada una. La tabla de GKE no se cuenta.
- Los 6 "no cumple": 1.5, 1.6, 1.8, 2.2, 2.3 y 4.11. El motivo de cada uno está en el [ADR 0022](../adr/0022-controles-cis-que-no-se-cierran.md).
- De los 27 del tercer estado: 16 son servicios que el código no declara, 4 necesitan organización (1.3, 1.16, 2.14, 2.15) y 7 solo se saben midiendo o no tienen evidencia en el código (1.1, 1.2, 3.1, 3.9, 3.10, 4.12 y `log_error_verbosity`).

### Para cerrar

Los 6 controles que siguen en "no cumple", del más barato de cerrar al más caro. **Nada de esto está hecho.** El costo es una estimación de lectura de código, sin medir. La decisión sobre cada uno está en el ADR 0022.

| Orden | Control | Qué haría falta | Costo estimado y riesgo |
|---|---|---|---|
| 1 | 2.2 Sink sin filtro | Aplicar el PR #88, medir un día el volumen de logs del proyecto y, con la tarifa de Cloud Storage, decidir entre quitar el filtro o un segundo sink sin filtro | Bajo en código. El costo es almacenamiento en Cloud Storage de un volumen sin medir (Logging no cobra el enrutamiento). Detector y título no coinciden: falta el PDF. Detalle en el ADR 0022 |
| 2 | 2.3 Bucket Lock en el bucket de logs | `retention_policy` con `is_locked` en el bucket de logs | Poco código, pero **irreversible**: un bucket bloqueado no se puede borrar ni acortar. **Abierto: decide el dueño del proyecto** |
| 3 | 4.11 Confidential Computing | `confidential_instance_config` y una máquina que lo admita (E2 no; por ejemplo `n2d-standard-4` con AMD SEV), con disco NVMe | Medio. Recrea la VM; recargo publicado de unos 0.034 USD por hora encendida, encima del precio de N2D. Cabe en la cuota global de vCPU; la de la familia no se midió. La VM es un extra apagado por defecto. Detalle en el ADR 0022 |
| 4 | 1.6 y 1.8 Service Account User de proyecto y separación de funciones | Dar `serviceAccountUser` por cuenta de servicio y no por proyecto | Alto. Las cuentas las crea el mismo pipeline que necesita el permiso. Riesgo aceptado hoy en el ADR 0006 |
| 5 | 1.5 Cuentas de servicio con roles de administrador | Cambiar los roles `*.admin` de la cuenta de apply por roles propios más chicos | Alto. Toca los 24 roles del pipeline y cada etapa. Riesgo aceptado hoy en el ADR 0006 |

Pendiente aparte, para que lo ya cerrado en el código valga en GCP: fusionar los PR #88 a #92 y #101, aplicar `0-bootstrap` en local (2.1) y provocar un cambio de cada tipo para probar las 8 alertas (2.4 a 2.11).

### Lo que no se puede verificar desde el código

| Control | Qué haría falta |
|---|---|
| 1.1 Credenciales corporativas | Revisar el `owner` personal. Sin organización no hay grupos |
| 1.2 MFA | Revisarlo en el proveedor de identidad de cada integrante |
| 1.3, 1.16, 2.14, 2.15 | Organización |
| 3.1 Red `default` | Consultar el proyecto (solo lectura) o repetir `scripts/inventario-activos.sh`. La política que lo evita va en `1-org` |
| 3.9 Política SSL | Cuando haya certificado: pasar una `ssl_policy` y hacerla obligatoria en el módulo |
| 3.10 IAP | Aplica cuando exista una aplicación web detrás de IAP |
| 4.12 Actualizaciones del sistema operativo | Definir el parcheo de la VM y medirlo |
| 6.2.1 PostgreSQL `log_error_verbosity` | Poner la bandera explícita en `modules/cloud-sql/main.tf`, o leer el valor en la instancia |

### Lo que este documento no demuestra

- **El objetivo 4 no está medido.** Security Command Center exige organización y el sandbox no la tiene.
- Los "cumple en el código" valen para el código. El estado real del sandbox no se consultó. Doce de ellos (2.1, 2.4 a 2.11, 2.12, 3.8 y 4.4) valen para el código de PR que no están fusionados ni aplicados.
- prod y qa no están desplegados. `1-org` y `4-projects` no están en `main`.
- **El PDF oficial del CIS no se leyó.** 68 de 75 números se cotejaron contra la documentación de Security Command Center, que es una fuente secundaria. Los otros 7 números y todos los títulos vienen de memoria: **cotejar contra el PDF oficial**.
- Un control de checkov en verde no siempre equivale al control del CIS. Tres casos vistos en `main`: `CKV_GCP_42` pasa y 1.5 no se cumple; `CKV_GCP_26` pasa y 3.8 no se cumple; `CKV_GCP_34` pasa y 4.4 no se cumple. Los PR #91 y #92 cierran 3.8 y 4.4 en el código sin que el resultado de checkov cambie.
