# ADR 0019 — Filestore queda como módulo, sin desplegar

- **Estado:** aceptada por el equipo el 23 de noviembre de 2026, sin respuesta de Banorte (ADR 0018). El módulo existe; **nunca se ha aplicado**.
- **Fecha:** 2026-11-23

## Contexto

El diseño (sección 3.5, paso 5) incluye Filestore entre los servicios de
datos: un recurso compartido NFS administrado.

Lo que existe: `modules/filestore`, en `main`.

| Pieza | Detalle |
|---|---|
| Recurso | Una instancia de Filestore con un recurso compartido NFS |
| Red | Solo IP privada, por Private Service Access |
| Cifrado | CMEK: la llave KMS es una variable obligatoria |
| Montaje | Restringido a los rangos que se le pasen |
| Nivel | `ZONAL` por defecto; admite `REGIONAL` y `ENTERPRISE` |
| Capacidad | 1024 GiB por defecto, que es el mínimo que acepta el módulo |
| Pruebas | 26 bloques `run` de `terraform test`, con proveedor simulado |

El problema es el costo. La instancia más chica que el módulo permite es de
1 TiB. Eso es **del orden de 250 USD al mes**. Esa cifra es una **estimación
sin verificar**: no se midió ni se cotizó con la calculadora de Google.

Para comparar: el servidor LLM de dev se apagó el mismo día por unos 0.13 USD
por hora (ADR 0015).

## Decisión

Filestore **no se despliega**. Queda como módulo con pruebas.

- Ninguna raíz lo llama. No se conecta en dev, ni apagado.
- No se crean en `2-security` ni en `0-bootstrap` las piezas que necesitaría.
  Una llave KMS no se borra nunca: no se crea una que nadie va a usar.
- El módulo se conserva en `main` para quien lo necesite después.

## Alternativas

| Opción | Por qué no |
|---|---|
| Desplegarlo en dev unos minutos, probar y destruir | Verificaría el módulo, pero deja una llave KMS permanente y obliga a tocar `2-security` y `0-bootstrap` para un servicio que ninguna carga usa |
| Conectarlo en dev con interruptor apagado, como los otros tres | Pide la misma llave y los mismos roles aunque esté apagado, y deja un interruptor que, encendido por error, cuesta más que todo lo demás de dev |
| Un nivel más barato (`BASIC_HDD`, `BASIC_SSD`) | El módulo los rechaza porque **se asume** que no admiten CMEK (regla 4). Ese supuesto no está confirmado contra GCP |
| Borrar el módulo | Ya está escrito y probado; conservarlo no cuesta |
| Un bucket de Cloud Storage en su lugar | Ya existe (`modules/storage`), pero no es un sistema de archivos NFS. No sustituye a Filestore para una carga que lo exija |

## Consecuencias y deuda

| Deuda | Motivo |
|---|---|
| Nada del módulo está verificado en real | Solo pasó pruebas con proveedor simulado. No se sabe si el primer apply funcionaría |
| El costo es una estimación | Los ~250 USD al mes no están verificados. Hay que cotizarlo antes de decidir desplegarlo |
| Falta la llave KMS y el permiso de su agente | En `2-security`: una llave `filestore` y el permiso de cifrado para el agente de servicio de Filestore, que tampoco está creado |
| Falta habilitar la API | `file.googleapis.com`, en `2-security` |
| Faltan los roles del pipeline | En `0-bootstrap`, para las cuentas de apply y de plan. Los nombres de los roles **no se confirmaron** (el módulo anota `roles/file.editor` y `roles/file.viewer` como probables) |
| Ninguna raíz lo llama | No pasa por el plan del CI ni por el pipeline; solo por `terraform test` |
| El paso 5 del diseño queda incompleto | Una carga que necesite NFS compartido no tiene dónde montarlo hoy |
| Sin visto bueno de Banorte | Si Banorte exige Filestore, esta ADR se reemplaza y el costo se le plantea a ellos |
