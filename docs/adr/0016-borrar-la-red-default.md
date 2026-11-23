# ADR 0016 — Borrar a mano la red `default` del proyecto

- **Estado:** aceptada y ejecutada el 23 de noviembre de 2026. La red `default` ya no existe en el sandbox.
- **Fecha:** 2026-11-23

## Contexto

Google crea una red llamada `default` en todo proyecto nuevo. El sandbox la
tiene y **no está en Terraform**: nadie la pidió y ninguna raíz la administra.

Lo que existía (consultado el 23 de noviembre con comandos de solo lectura, antes de borrarla):

| Recurso | Detalle |
|---|---|
| Red `default` | Modo automático, 42 subredes (una por región de Google) y sus rutas |
| `default-allow-ssh` | Entrada tcp/22 desde `0.0.0.0/0` |
| `default-allow-rdp` | Entrada tcp/3389 desde `0.0.0.0/0` |
| `default-allow-icmp` | Entrada icmp desde `0.0.0.0/0` |
| `default-allow-internal` | Entrada tcp, udp e icmp desde `10.128.0.0/9` |

Nada la usaba: 0 máquinas virtuales, 0 direcciones reservadas, 0 conexiones de
Private Service Access, 0 clústeres, 0 instancias de Cloud SQL y 0 peerings.

Por qué importa:

- Choca con dos controles del CIS Google Cloud Foundations Benchmark: que no
  exista la red `default` (3.1) y que SSH y RDP no estén abiertos a internet
  (3.6 y 3.7). Es un hallazgo seguro en Security Command Center.
- Tiene subredes en 40 regiones fuera de las dos permitidas (regla 5).
- Aparece como recurso no administrado al comparar Cloud Asset Inventory con
  el estado de Terraform (objetivo 2 del reto).

## Decisión

Borrarla **una sola vez, a mano**, con `gcloud`, y dejar esta ADR como la
excepción documentada a la regla 6 ("nada se crea desde la consola"; aquí se
borra algo que Terraform nunca creó).

```bash
for r in default-allow-ssh default-allow-rdp default-allow-icmp default-allow-internal; do
  gcloud compute firewall-rules delete "$r" --project <proyecto> --quiet
done
gcloud compute networks delete default --project <proyecto> --quiet
```

Se borran 5 recursos con nombre (4 reglas y la red); las 42 subredes y sus
rutas se van con la red. No hay forma de deshacerlo, salvo crear otra red.

Cómo se evita que vuelva: en la organización real, la política
`compute.skipDefaultNetworkCreation` impide que Google la cree. Eso va en
`1-org`, que no existe porque el sandbox no tiene organización.

## Alternativas

| Opción | Por qué no |
|---|---|
| Importarla a Terraform y luego quitarla del código para que Terraform la destruya | Queda en el historial de Git y pasa por el pipeline, pero pide dos pull requests y dos applies para algo que se hace una vez, y deja en el código recursos que nunca debieron existir |
| Dejarla | Mantiene los hallazgos del CIS y reglas abiertas a internet, aunque nada las use |
| Solo borrar las reglas de firewall | Quita la exposición, pero la red sigue contando como hallazgo y como recurso no administrado |

## Consecuencias

- Es una acción manual en el proyecto: queda registrada en los logs de
  auditoría de GCP a nombre de quien la ejecute, y aquí.
- Cualquier servicio que se cree después sin indicar red fallará en vez de
  caer en `default`. Es lo deseado: todo debe nombrar su red.
- En un proyecto nuevo (por ejemplo, para medir un despliegue desde cero)
  habrá que repetirlo, mientras no exista la política de organización.

## Ejecución (23 de noviembre de 2026)

Aprobada por el responsable de seguridad del equipo y ejecutada el mismo día,
a las 18:39 UTC, con los comandos de la sección "Decisión".

| Paso | Resultado |
|---|---|
| Reconfirmar que nada la usaba | 0 máquinas, direcciones, reglas de reenvío, routers, instancias de Cloud SQL, clústeres y peerings |
| Borrar las 4 reglas de firewall | Borradas |
| Borrar la red `default` | Borrada, con sus 42 subredes y 43 rutas. 76 s en total |
| Redes que quedan | `bnt-common-net-hub-vpc`, `bnt-dev-net-spoke-vpc` y `bnt-prod-net-spoke-vpc` (esta última, un resto pendiente de borrar) |
| Regiones con subredes | Solo `us-central1` y `us-east4` |
| Reglas de firewall clásicas que quedan | Las 2 `gke-*` que crea GKE para su clúster |
| `terraform plan` en las 6 raíces | "No changes" en todas |
| Clúster de dev | Sin afectación: el pod `demo` siguió en `Running` |

Queda en los logs de auditoría de GCP a nombre de la cuenta con la que se
ejecutó `gcloud`.

Con esto, el inventario del 23 de noviembre
(`docs/runbooks/inventario-activos-2026-11-23.md`) pasó de 91 activos sin
administrar a 1: la cuenta de servicio por defecto de Compute Engine. Se
volvió a medir ese mismo día con `scripts/inventario-activos.sh` y dio 1.
Después esa cuenta se deshabilitó por Terraform (PR #47) y la medición
siguiente dio 0.
