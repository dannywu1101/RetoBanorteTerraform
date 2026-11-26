# Prueba de restauración de un respaldo de Cloud SQL (dev, 26 nov 2026)

Criterio del PDF del reto: "El simulacro de DR restaura Cloud SQL…" y la
restauración de respaldos que pide la sección de respaldo y recuperación.
Prod no se volvió a levantar, así que la prueba se hizo en **dev** con un
respaldo **nativo** de Cloud SQL (Backup and DR sigue sin encender, ADR 0023).
Todo es **MEDIDO** salvo donde dice lo contrario. Horas en UTC.

## Qué se hizo

1. Respaldo usado: el automático de `bnt-dev-app-sql` del 25 nov 2026, 08:00
   (estado `SUCCESSFUL`, tipo `AUTOMATED`). La instancia origen tiene respaldos
   y PITR encendidos y disco con CMEK (llave `sql` de dev).
2. Instancia destino temporal `bnt-dev-app-sql-restore`, creada con `gcloud`
   (prueba a mano en dev, fuera de Terraform): PostgreSQL 18, `db-f1-micro`,
   ENTERPRISE, solo IP privada en la red de dev, CMEK con la misma llave, sin
   respaldos propios.
3. `gcloud sql backups restore <id> --restore-instance=bnt-dev-app-sql-restore --backup-instance=bnt-dev-app-sql`.
4. Comparación y borrado de la instancia temporal.

## Resultado

| Paso | Inicio | Fin | Duración |
|---|---|---|---|
| Crear la instancia destino | 03:31:26.7 | 03:40:46.2 | 9 min 20 s |
| Restaurar el respaldo (`RESTORE_VOLUME`) | 03:41:20.6 | 03:56:55.0 | **15 min 34 s** |

- Bases de datos: origen `postgres, app`; restaurada `postgres, app`: **coinciden**.
- Usuarios en la restaurada: 1 integrado (`postgres`) y 1 de IAM (la cuenta de la
  app de dev), los mismos tipos que crea `modules/cloud-sql`.
- La instancia temporal se borró al terminar (03:5x). Su nombre queda bloqueado
  unos 7 días.

## Lo que NO se midió

- **Filas:** la base `app` de dev no tiene datos de aplicación y no hay usuario
  con contraseña para contar filas; la comparación es de bases y usuarios, no
  de contenido.
- Restaurar a un punto en el tiempo (PITR).
- Restaurar en otra región (us-east4): con CMEK la llave es regional y la
  restauración entre regiones queda bloqueada mientras la región está caída
  (ADR 0023).
- Backup and DR (bóveda, plan, asociación): sigue sin encender.
- Prod: no se probó; la duración en prod (más disco) será distinta.

## Costo

ESTIMADO: una `db-f1-micro` unos 30 minutos, menos de 0.05 USD.
