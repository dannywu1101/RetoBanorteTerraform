# ADR 0027 — Presupuesto con alertas de gasto, como código y apagado

- **Estado:** propuesta del equipo del 25 de noviembre de 2026; sin respuesta de Banorte. El código está en `stages/6-observability/budget.tf` y **no se puede aplicar hoy**: falta un permiso sobre la cuenta de facturación que nadie ha dado. **Es deuda**, no un control activo.
- **Fecha:** 2026-11-25

## Contexto

El proyecto no tiene ningún aviso de gasto: el costo "no medido" aparece varias
veces en `CLAUDE.md` y el sandbox se enciende y apaga a mano para no gastar. Un
presupuesto de Cloud Billing avisa por correo cuando el gasto del proyecto pasa
de ciertos porcentajes del monto mensual.

Se comprobó en solo lectura (`gcloud billing projects describe`) que el
proyecto del sandbox **sí tiene una cuenta de facturación vinculada**
(`billingEnabled: True`). El ID de la cuenta no se escribe aquí ni en el repo.

## Decisión

1. **Un solo recurso `google_billing_budget.this` en
   `stages/6-observability/budget.tf`**, con `count = var.budget_enabled ? 1 : 0`
   y `budget_enabled = false` por defecto. Apagado no crea nada y el plan del CI
   de `observability` sigue en "No changes".
2. **Recurso en la raíz y no módulo nuevo.** Se usa una sola vez, necesita el
   canal de correo (`local.channels`) y el número de proyecto que ya están en
   esa raíz, y no tiene lógica que reutilizar; un módulo solo agregaría
   variables de paso. Es el mismo patrón de `owner-alert.tf` (ADR 0025). Si algún
   día hay presupuestos por entorno o por carpeta (con `1-org`), se extrae.
3. Qué crea, encendido:
   - Monto mensual `budget_monthly_amount` (entero, sin moneda: la API usa la de
     la cuenta de facturación).
   - Umbrales de gasto real al 50, 90 y 100 % (`CURRENT_SPEND`).
   - Filtro por el proyecto (`projects/<número>`), no por toda la cuenta.
   - Aviso al canal de correo de observabilidad (`notification_email`) con
     `all_updates_rule.monitoring_notification_channels`. Los administradores
     de la cuenta de facturación siguen recibiendo el correo por defecto. Sin
     `notification_email` no se declara esa regla.
4. **`billing_account` y `budget_monthly_amount` valen `null` por defecto**
   (marcados con `TODO(equipo)`), no un valor inventado, y las validaciones los
   exigen solo con `budget_enabled = true`. Se eligió `null` y no "sin valor por
   defecto" porque una variable obligatoria rompería el plan del CI y el drift
   mientras el presupuesto esté apagado. `billing_account` es `sensitive`.

## Permisos que faltan y quién los tendría que dar

La cuenta de apply (`bnt-common-tf-apply`) y la de plan **no tienen ningún
permiso sobre la cuenta de facturación** y no se les van a dar. Con el
presupuesto encendido, el apply fallaría con 403.

Según la documentación oficial de Cloud Billing, para crear un presupuesto hace
falta, **sobre la cuenta de facturación** (no sobre el proyecto):

| Hace falta | Permisos | Roles que lo incluyen |
|---|---|---|
| Crear | `billing.budgets.create`, `billing.budgets.get`, `billing.budgets.list`, `billing.accounts.get`, `billing.accounts.getIamPolicy`, `billing.accounts.getSpendingInformation` | Billing Account Costs Manager (`roles/billing.costsManager`) o Billing Account Administrator (`roles/billing.admin`) |
| Modificar o borrar | los anteriores más `billing.budgets.update` y `billing.budgets.delete` | los mismos dos roles |
| Solo ver (lo que haría el plan del CI si estuviera encendido) | `billing.budgets.get`, `billing.budgets.list`, `billing.accounts.get`, `billing.accounts.getIamPolicy` | Billing Account Viewer, Costs Manager o Administrator |

Fuentes:

- Crear presupuestos y permisos: https://cloud.google.com/billing/docs/how-to/budgets
- Permisos para conectar un presupuesto a Pub/Sub (no se usa aquí) y lista de
  permisos de rol personalizado: https://cloud.google.com/billing/docs/how-to/notify
- Recurso de Terraform (argumentos y la advertencia de credenciales de usuario,
  `billing_project` y `user_project_override` si se usa ADC de una persona; con
  cuentas de servicio por Workload Identity no aplica):
  https://registry.terraform.io/providers/hashicorp/google/6.50.0/docs/resources/billing_budget
  (versión fijada en `.terraform.lock.hcl`: 6.50.0)

**Quién los tendría que dar:** quien administre la cuenta de facturación
(`roles/billing.admin` sobre esa cuenta). Hoy es una persona; sin organización
no hay grupo (ADR 0025). Los permisos de proyecto del sandbox no bastan.

Además, la API **Cloud Billing Budget** (`billingbudgets.googleapis.com`) no
aparece habilitada en el proyecto (consulta de solo lectura del 25 nov) y no
está en el código de `2-security`; habilitarla también es un paso previo.

## Para encenderlo (nada de esto se hizo)

1. Que el dueño de la cuenta de facturación decida el monto y dé a la cuenta
   que aplica (la de apply, o una nueva solo para esto)
   `roles/billing.costsManager` sobre la cuenta de facturación. A la de plan,
   un rol de lectura sobre esa cuenta, o el plan del CI fallará al leer el
   presupuesto.
2. Habilitar `billingbudgets.googleapis.com` en `2-security`.
3. Pasar `billing_account`, `budget_monthly_amount` y `budget_enabled = true`
   por el pipeline: hoy los workflows no pasan ninguna de las tres
   (`TF_VAR_*` en `ci.yml`, `apply.yml` y `drift.yml`), así que hace falta
   agregarlas (variables de repositorio y esas líneas). No se tocaron.

## Alternativas

| Opción | Por qué no |
|---|---|
| Darle `billing.costsManager` a la cuenta de apply | Decisión del dueño de la cuenta, no nuestra; el equipo decidió no ampliar los permisos del pipeline a la facturación |
| Crear el presupuesto a mano en la consola | Choca con la regla 6 de `CLAUDE.md` ("nada se crea desde la consola") |
| Alerta de Monitoring sobre métricas de costo | Cloud Monitoring no trae el costo como métrica; el presupuesto es la herramienta de Billing para esto |
| Módulo `modules/budget` | Un solo uso; ver la decisión 2 |
| Dejarlo sin código hasta tener permisos | Cuando se den, habría que escribirlo y probarlo con prisa; así solo se enciende |

## Consecuencias

- `6-observability` no cambia su plan (el interruptor está apagado): 0 recursos
  nuevos. La variable `billing_account` es `sensitive`, así que no se imprime
  en planes ni salidas.
- **Sin confirmar contra GCP.** Las pruebas (`tests/budget.tftest.hcl`, 10
  bloques `run`) usan proveedor simulado: comprueban la forma del plan, los
  umbrales, el filtro y las validaciones, no que la API acepte la definición.
  Cosas que podrían fallar en el primer apply real: el 403 por permisos; la API
  sin habilitar; que la API rechace un canal de otro proyecto o sin permiso; que
  el correo del canal no pase la verificación; y la moneda (no se fija en el
  código; si la cuenta usa una moneda distinta a la que espera el equipo, el
  monto cambia de significado).
- La salida `budget_name` es `sensitive`: el nombre del presupuesto tiene la
  forma `billingAccounts/<ID de la cuenta>/budgets/<id>` y Terraform no hereda
  la marca de la variable a lo que calcula el proveedor; sin la marca, el apply
  imprimiría el ID de la cuenta de facturación.
- Los presupuestos **avisan, no frenan** el gasto: no apagan recursos.
- Los presupuestos no admiten etiquetas; no se aplica `labels`.
- Costo del presupuesto: no encontré en la documentación consultada un cargo por
  presupuestos; no está verificado.
