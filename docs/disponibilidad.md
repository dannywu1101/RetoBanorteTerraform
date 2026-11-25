# Disponibilidad: cálculo a partir de los SLA publicados

Escrito el 24 de noviembre de 2026 contra `origin/main` (commit `d954775`). Páginas de Google consultadas ese mismo día.

> **Aviso. Esto es un CÁLCULO, no una medición.**
>
> - La disponibilidad de un mes **no se midió** y **no se puede medir** antes de la entrega del 3 de diciembre: prod no ha estado un mes encendido ni recibe tráfico.
> - Las cifras salen de los SLA publicados por Google. Un SLA es un **compromiso comercial con crédito**: si Google no cumple, devuelve parte de la factura. No es una medición ni una garantía técnica.
> - El resultado del cálculo queda **por debajo** de 99.9 %. Ver la sección 4.

## 1. Qué pide el reto

| Meta | Valor | Fuente |
|---|---|---|
| Disponibilidad de cargas críticas | 99.9 % | `CLAUDE.md`, objetivo 3 |
| RPO | ≤ 15 min | igual |
| RTO | ≤ 4 h | igual |

99.9 % en un mes de 30 días (43 200 min) permite **43.2 min** de caída.

## 2. La ruta de una solicitud en prod, según el código

Prod **no está encendido de forma permanente**. Se levanta para simulacros y mediciones y se destruye (ADR 0009). Lo que sigue es lo que el código crea cuando se aplica.

| # | Eslabón del diseño | Lo que hay en el código de prod | Archivo |
|---|---|---|---|
| 1 | Usuario por HTTPS a un dominio público | **No existe.** No hay dominio | — |
| 2 | Cloud Armor + balanceador global | **No desplegado.** El módulo `cloud-armor` existe; ninguna raíz lo llama | `modules/cloud-armor` |
| 3 | Balanceador interno | **No existe en prod.** Solo está conectado en dev y apagado (`ilb_enabled = false`) | `stages/5-workloads/envs/dev/ilb.tf`, `variables.tf` línea 110 |
| 4 | Aplicación | GKE Autopilot regional en us-central1 | `stages/5-workloads/envs/prod/main.tf` líneas 52–64; `modules/gke/main.tf` líneas 45 y 47 |
| 4b | Aplicación desplegada | **Ninguna por defecto.** `gitops_package_digest = null` | `stages/5-workloads/envs/prod/variables.tf` línea 57 |
| 5a | Base de datos | Cloud SQL PostgreSQL, edición Enterprise, `REGIONAL` (alta disponibilidad) en us-central1 | `modules/cloud-sql/main.tf` líneas 26 y 28; `envs/prod/main.tf` línea 104 |
| 5b | Réplica de DR | Réplica de lectura en us-east4, `ZONAL` (sin alta disponibilidad propia) | `modules/cloud-sql/main.tf` líneas 133–151 |
| 5c | Objetos | Bucket regional en us-central1, clase `STANDARD` | `modules/storage/main.tf` líneas 9–10; `envs/prod/main.tf` línea 121 |
| — | Cifrado | Cloud KMS (CMEK) para Cloud SQL, bucket y secrets de GKE | `envs/prod/main.tf` líneas 60, 101 y 122 |

Servicios de apoyo, fuera de la ruta de entrada:

| Servicio | Dónde | Papel |
|---|---|---|
| Cloud NAT | Uno por spoke (`modules/network-spoke/main.tf` línea 90, ADR 0002) | Solo salida a internet |
| Cloud DNS | Zonas privadas por entorno (`stages/3-networks/envs/prod/main.tf` línea 84) | Nombres internos y reenvío a la oficina |
| HA VPN | Hub (`stages/3-networks/envs/shared/vpn.tf`) | Oficinas. Hoy contra una VPC simulada |
| Memorystore, Cloud Run | Solo dev, apagados (ADR 0018) | No están en prod |
| Artifact Registry | `2-security` | Imágenes y paquete de GitOps |

**Consecuencia:** hoy una solicitud de un cliente **no tiene por dónde entrar** a prod. La ruta que se puede calcular empieza en el eslabón 4.

## 3. SLA de cada servicio

Fecha de consulta de todas las páginas: **2026-11-24**. Las cifras se leyeron en la página oficial; el texto es paráfrasis.

### 3.1 Eslabones de la ruta de prod

| Servicio | SLA mensual | A qué configuración aplica | ¿El repo cumple la condición? | Página |
|---|---|---|---|---|
| GKE Autopilot, pods | 99.9 % | Pods repartidos en dos o más zonas de la misma región | **No demostrado.** El clúster es regional (`modules/gke/main.tf` línea 45, `location = var.region`). Pero repartir los pods depende de la aplicación, y `app/demo/k8s/demo.yaml` línea 27 tiene `replicas: 1`: una réplica no está en dos zonas | https://cloud.google.com/kubernetes-engine/sla |
| GKE Autopilot, plano de control | 99.95 % | API de Kubernetes, con una versión menor ofrecida en los canales Stable o Regular, o con soporte extendido en Extended | **Sí.** `modules/gke/main.tf` líneas 107–109 fija el canal con `var.release_channel`; `modules/gke/variables.tf` líneas 81–90 lo deja en `REGULAR` por defecto y solo acepta `REGULAR` o `STABLE`. Prod no lo cambia | igual |
| Cloud SQL Enterprise con alta disponibilidad | 99.95 % | Edición Enterprise con alta disponibilidad. Quedan fuera las instancias de una sola zona y las de núcleo compartido | **Sí.** `edition = "ENTERPRISE"` (línea 26), `availability_type = "REGIONAL"` (línea 28 con `high_availability = true`), máquina dedicada `db-custom-2-7680` (`envs/prod/variables.tf` línea 14) | https://cloud.google.com/sql/sla |
| Cloud Storage | 99.9 % | Clase Standard en una ubicación regional | **Sí.** `storage_class = "STANDARD"`, `location` = us-central1 | https://cloud.google.com/storage/sla |
| Cloud KMS | 99.99 % | Cifrar, descifrar y firmar pedidos por una cuenta de servicio, incluido CMEK | **Sí.** Los servicios usan las llaves como CMEK | https://cloud.google.com/kms/sla |

Notas:

- **Cloud SQL:** en la edición Enterprise el mantenimiento programado no cuenta como caída. El reinicio hecho por el cliente tampoco.
- **GKE:** las caídas de menos de cinco minutos seguidos no cuentan. El plano de control no está en el camino de una solicitud; se usa para desplegar.
- **Cloud Storage:** se mide por tasa de errores, no por minutos sin servicio.

### 3.2 Casos sin SLA o ambiguos

| Caso | Qué dice la página | Efecto |
|---|---|---|
| **Balanceador interno de aplicación** | El balanceo se cubre dentro del SLA de Compute Engine (99.99 % en nivel Premium). La caída se define por pérdida de conectividad **externa** en las IP **externas** de las reglas de reenvío. No nombra al balanceador interno, ni para incluirlo ni para excluirlo | **Ambiguo.** No se usa en el cálculo. https://cloud.google.com/compute/sla |
| **Balanceador global con Cloud Armor** | Mismo SLA de balanceo | No desplegado. Fuera del cálculo |
| **Réplica de us-east4** | El SLA de Cloud SQL solo cubre instancias con alta disponibilidad. La réplica es `ZONAL` | **Sin SLA.** Tras una conmutación, la base queda sin SLA hasta que se le active la alta disponibilidad |
| **Cloud SQL sin alta disponibilidad** (dev: `db-f1-micro`, `ZONAL`) | Excluida: una sola zona y núcleo compartido | **Sin SLA.** Dev no es carga crítica |
| **Memorystore, nivel Basic** | La lista de servicios cubiertos nombra el nivel Standard (99.9 %) y no el Basic. No hay una frase que diga que Basic queda fuera | **Sin SLA por omisión.** Solo dev y apagado. https://cloud.google.com/memorystore/sla |
| **Artifact Registry** | No aparece en el directorio de SLA de Google Cloud. Las rutas `/artifact-registry/sla` y `/artifact-registry/docs/sla` dan 404 | **No se encontró SLA.** Afecta a arrancar pods nuevos (jalar la imagen), no a los que ya corren. https://cloud.google.com/terms/sla |
| **Nodos de Autopilot** | El SLA de Compute Engine no nombra a Autopilot. Lo que cubre a Autopilot es el SLA de GKE | Se usa el de GKE |

### 3.3 Servicios de apoyo (no entran en el cálculo)

| Servicio | SLA mensual | Condición | Página |
|---|---|---|---|
| Cloud NAT | 99.99 % | Por proyecto y región. La falla de una sola zona no cuenta | https://cloud.google.com/nat/sla |
| Cloud DNS | 100 % | Respuesta de al menos un servidor autoritativo. No distingue zonas privadas de públicas | https://cloud.google.com/dns/sla |
| HA VPN | 99.99 % | Con Cloud Router y al menos un túnel en cada interfaz de la puerta de enlace | https://cloud.google.com/network-connectivity/docs/vpn/sla |
| Secret Manager | 99.95 % | Solo operaciones de acceso | https://cloud.google.com/secret-manager/sla |
| Cloud Run (sin GPU) | 99.95 % | Por proyecto y región | https://cloud.google.com/run/sla |
| Memorystore for Redis, nivel Standard | 99.9 % | El mantenimiento programado no cuenta | https://cloud.google.com/memorystore/sla |
| Compute Engine | 99.99 % en varias zonas; 99.9 % una sola instancia | — | https://cloud.google.com/compute/sla |

## 4. El cálculo

### 4.1 Eslabones en serie

Una solicitud necesita **todos** los eslabones a la vez. Con fallas independientes, la disponibilidad de la serie es el producto.

| Eslabón | SLA |
|---|---|
| Pods de GKE Autopilot en varias zonas | 0.999 |
| Cloud SQL Enterprise con alta disponibilidad | 0.9995 |
| Cloud Storage regional, Standard | 0.999 |
| Cloud KMS (CMEK) | 0.9999 |

```
0.999  × 0.9995 = 0.9985005
       × 0.999  = 0.9975020
       × 0.9999 = 0.9974022
```

| Resultado | Valor |
|---|---|
| Disponibilidad calculada | **99.74 %** |
| Caída al mes que implica (43 200 min) | **112 min** |
| Meta del reto | 99.9 % = 43.2 min |
| ¿Cumple? | **No. Queda por debajo de 99.9 %** |

### 4.2 Variante mínima

Solo aplicación y base de datos, sin bucket ni KMS:

```
0.999 × 0.9995 = 0.9985005  →  99.85 %  →  65 min al mes
```

**También queda por debajo.** Es aritmética: basta un eslabón en serie con SLA de 99.9 % para que el producto no llegue a 99.9 %. Aquí hay dos (pods de GKE y Cloud Storage).

### 4.3 Qué se dejó fuera y por qué

| Eslabón | Por qué queda fuera |
|---|---|
| Entrada (dominio, balanceador global, Cloud Armor, balanceador interno) | **Hueco.** No existe en prod. Y para el balanceador interno el SLA es ambiguo. No se inventa una cifra. Cuando exista, **baja** el resultado |
| Artifact Registry | **Hueco.** No se encontró SLA |
| Plano de control de GKE | No está en el camino de una solicitud |
| Cloud NAT | Solo salida. La ruta de entrada no lo usa |
| Cloud DNS | SLA de 100 %: no cambia el producto. Además el SLA no distingue zonas privadas |
| HA VPN, Secret Manager | No están en la ruta de una solicitud de cliente |
| Memorystore, Cloud Run | No están en prod |
| Réplica de us-east4 | No atiende solicitudes en operación normal. Sin SLA |
| La propia aplicación | Sus errores no los cubre ningún SLA de Google |

### 4.4 Supuestos

| Supuesto | Tipo |
|---|---|
| Las fallas de los eslabones son **independientes** | **Supuesto, no hecho.** Todo vive en us-central1: una falla regional tumba varios a la vez. Las fallas correlacionadas hacen que el producto no describa bien la realidad |
| Cada servicio rinde **exactamente** su SLA | **Supuesto.** El SLA es un umbral de crédito, no lo que el servicio rinde. En la práctica puede rendir más o menos |
| Los pods están en dos o más zonas | **No se cumple hoy** (`replicas: 1`). Sin eso, el 99.9 % de los pods no aplica |
| Mes de 30 días | 43 200 min |
| Cada SLA mide "caída" igual | **Falso.** Unos cuentan minutos, otros tasa de errores; cada uno ignora caídas cortas distintas (1, 2 o 5 min). El producto mezcla definiciones |

### 4.5 Lectura honesta

- Con los SLA publicados **no se puede afirmar** 99.9 % para la ruta completa en una sola región.
- El cálculo no dice que el sistema vaya a rendir 99.74 %. Dice que **los compromisos de Google, multiplicados, no llegan a 99.9 %**.
- Para acercarse harían falta eslabones redundantes (segunda región activa, bucket de dos regiones). Eso no está construido y no se propone en este documento.

## 5. Lo que sí se midió

| Dato | Valor medido | Evidencia |
|---|---|---|
| RPO: atraso máximo de la réplica en la hora previa | 4.5 s (0 s justo antes de promover) | `docs/runbooks/simulacro-dr-2026-11-22.md` |
| Promoción de la réplica de us-east4 a principal | 36 s | igual |
| Prod levantado desde código en el simulacro (42 recursos, en local) | 15 min | igual |
| dev, qa y prod creados por el pipeline en una corrida (73 recursos) | 22 min 32 s de reloj; 20 min 50 s de máquina | `docs/runbooks/medicion-una-corrida-2026-11-24.md` |

Límites de esas mediciones, tal como los dicen los runbooks:

- El simulacro se hizo **sin carga**: la base no recibía escrituras. Con tráfico el atraso será mayor.
- Los 36 s son solo de la base de datos. **No** es el RTO de la aplicación.
- La aplicación no se levantó en us-east4: la subred de DR no tiene rangos de GKE (ADR 0009).
- No se probó el regreso a us-central1.
- La corrida del 24 de noviembre no parte de cero en todo (KMS, `0-bootstrap`, red del hub) y usó una sola aprobación.

**Ninguna de estas mediciones es una medición de disponibilidad.**

### Pendiente del simulacro con carga

Está planeado. No se ha hecho.

| Campo | Valor |
|---|---|
| Fecha | sin medir |
| Carga aplicada (solicitudes por segundo, duración) | sin medir |
| RPO con escrituras en curso | sin medir |
| RTO de la base de datos | sin medir |
| RTO de la aplicación arriba en us-east4 | sin medir |
| Porcentaje de solicitudes fallidas durante la conmutación | sin medir |
| Evidencia (runbook) | sin medir |

## 6. Comprobación de disponibilidad (uptime check)

En este cambio **no se construye nada**. Esto es lo que dice la documentación de Cloud Monitoring.

| Pregunta | Respuesta | Página |
|---|---|---|
| ¿Un check público puede apuntar a una IP interna? | No. El destino necesita un punto público o estar detrás de un firewall que deje pasar a los servidores de Google | https://docs.cloud.google.com/monitoring/uptime-checks |
| ¿Existen checks privados? | Sí. Van por Service Directory hacia una IP interna, con HTTP, HTTPS o TCP | https://docs.cloud.google.com/monitoring/uptime-checks/private-checks |
| ¿Qué destinos nombra la documentación? | Máquinas virtuales y balanceadores internos **L4** | igual |
| ¿Y el balanceador interno de aplicación (L7)? | **Ambiguo.** No está en la lista. Pero la misma página, para comprobar Cloud Run, recomienda ponerle delante un balanceador interno de aplicación regional | igual |
| Requisitos | APIs de Monitoring, Service Directory, Service Networking y Compute Engine; regla de firewall de entrada desde `35.199.192.0/19`; sin acceso global, el balanceador debe estar en una región con comprobadores (us-central1 y us-east4 lo están) | igual |
| Límites | No valida el certificado TLS. No sigue redirecciones | igual |

Conclusión:

- **Hoy no hay un punto alcanzable para un check público.** No hay dominio ni IP pública, y prod no tiene balanceador.
- El check privado es el único camino sin dominio. Para el módulo `internal-lb` (L7) la documentación no alcanza para afirmar que funciona.
- **Prueba que lo resolvería, en dev:** encender `ilb_enabled`, registrar la regla de reenvío del balanceador en Service Directory, abrir el firewall a `35.199.192.0/19`, crear el check privado HTTPS con `gcloud` y ver si pasa. No se ha hecho.
- Sin uptime check no hay serie de datos de disponibilidad. Aunque prod estuviera encendido un mes, hoy no habría con qué medirlo.

## 7. Lo que queda sin demostrar

- La disponibilidad real de un mes. No hay medición ni forma de tenerla antes de la entrega.
- Que la ruta llegue a 99.9 %. El cálculo con los SLA publicados da **99.74 %** (o 99.85 % en la variante mínima): por debajo.
- La entrada a prod: no hay dominio, balanceador global, Cloud Armor ni balanceador interno en prod.
- Que el SLA de balanceo cubra al balanceador interno de aplicación.
- Un SLA para Artifact Registry.
- Que los pods de la aplicación corran en dos o más zonas. Hoy la demo tiene una réplica.
- Que las fallas sean independientes. Todo está en una región.
- El RPO con carga real.
- El RTO de la aplicación completa en us-east4. Solo se midió la promoción de la base.
- El porcentaje de solicitudes fallidas durante una conmutación.
- La base promovida en us-east4 con alta disponibilidad. La réplica es `ZONAL` y queda sin SLA.
- El regreso a us-central1 después de una conmutación.
- Un uptime check privado contra el balanceador interno de aplicación.
- Prod encendido de forma permanente. Se levanta y se destruye.
