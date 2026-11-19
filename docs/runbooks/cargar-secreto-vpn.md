# Runbook — aplicar 2-security y cargar la clave de la VPN

**Cuándo:** una vez, después de 0-bootstrap; la carga del secreto, cuando Banorte entregue la clave.
**Quién:** una persona de `gcp-seguridad-admins`, con sus credenciales.
**Duración:** unos 10 minutos.

> En los comandos, `PROYECTO` es el ID del proyecto y `BUCKET` la salida
> `state_bucket` de 0-bootstrap. Se corren desde `gcp-datacenter/`.

## 1. Aplicar 2-security

Crea 6 keyrings, 18 llaves y el secreto vacío. **Las llaves no se pueden borrar
nunca**: revisa el plan antes de escribir `yes`.

```bash
terraform -chdir=stages/2-security init -backend-config="bucket=$BUCKET"
```

```bash
terraform -chdir=stages/2-security apply -var="project_id=PROYECTO" -var="cost_center=tec-reto"
```

Si falla con un error de permisos sobre una llave (por ejemplo, del agente de
GKE o de Cloud SQL), el agente se acaba de crear y IAM tarda en propagarse:
espera 2 minutos y vuelve a correr el mismo `apply`.

## 2. Cargar la clave de la VPN (solo con la VPN real)

La clave la entrega Banorte por un canal seguro (nunca por correo ni chat).

1. Guárdala en un archivo temporal, sin salto de línea al final, con permisos solo para ti:

```bash
umask 077 && printf '%s' 'PEGA-AQUI-LA-CLAVE' > /tmp/vpn-psk.txt
```

2. Súbela como versión del secreto:

```bash
gcloud secrets versions add bnt-common-vpn-psk --project=PROYECTO --data-file=/tmp/vpn-psk.txt
```

3. Borra el archivo temporal y limpia el historial de la terminal:

```bash
rm -P /tmp/vpn-psk.txt && history -c
```

## 3. Usarla en 3-networks

El ID del secreto sale de 2-security:

```bash
terraform -chdir=stages/2-security output -raw vpn_psk_secret_id
```

En `stages/3-networks/envs/shared/terraform.tfvars` pon ese valor en
`vpn_shared_secret_id`, junto con `onprem_vpn_peer_ips` y `onprem_asn` reales.

## Rotar la clave

1. Acordar la clave nueva con Banorte.
2. Repetir el paso 2 (crea una versión nueva; 3-networks lee siempre la última).
3. Aplicar `3-networks/shared` para que los túneles usen la clave nueva.
4. Desactivar la versión anterior:

```bash
gcloud secrets versions disable VERSION_ANTERIOR --secret=bnt-common-vpn-psk --project=PROYECTO
```

## Por qué es manual

Si Terraform generara o recibiera la clave, quedaría escrita en su estado
(ADR 0005). Cargarla a mano en Secret Manager deja una sola copia, cifrada con
llave propia y con acceso auditado. Es deuda documentada en el ADR 0008.
