# ADR 0018 — Alcance de los servicios de la Fase 3

- **Estado:** aceptada por el equipo el 23 de noviembre de 2026, **sin respuesta de Banorte** (no se le preguntó). Se revisa si Banorte pide otra cosa. Los tres servicios conectados se aplicaron y probaron en dev (ver "Prueba en dev") y se apagaron después.
- **Actualización (26 nov 2026):** el permiso `redis.instances.getAuthString` de la cuenta de plan ya está en código (PR #120, ADR 0017), sin aplicar.
- **Fecha:** 2026-11-23

## Contexto

El diseño (sección 3.5, recorrido de una solicitud) nombra más servicios de
los que hoy están desplegados:

| Paso | Lo que dice el diseño | Lo que ya existe desplegado en dev |
|---|---|---|
| 3 | Balanceo interno (ILB) | Nada |
| 4 | Aplicación — GKE, MIG o Cloud Run | GKE Autopilot (ADR 0009) |
| 5 | Datos — Cloud SQL, Memorystore, Storage, Filestore | Cloud SQL y Storage (ADR 0009) |

Faltan cinco piezas: ILB, MIG, Cloud Run, Memorystore y Filestore.

Banorte **no ha definido** cuáles de esos servicios son obligatorios. El
equipo no se lo preguntó antes de decidir. La entrega es el 3 de diciembre.

Estado al escribir esta ADR:

- Los módulos `memorystore`, `filestore`, `cloud-run` e `internal-lb` están en
  `main` con pruebas de `terraform test` (19, 26, 26 y 21 bloques `run`). Las
  pruebas usan un proveedor simulado: **ninguno se ha aplicado contra GCP**.
- La conexión en dev se hizo en fila, un pull request por servicio: Memorystore
  (PR #51), Cloud Run (PR #52) y el balanceador interno (PR #54). Los tres
  están en `main`, apagados: fusionarlos no creó nada en GCP.
- No existe un módulo de MIG.
- Las cuotas del sandbox son fijas: 12 vCPU y 250 GB de SSD.

## Decisión

Es una decisión **del equipo**, no de Banorte.

| Servicio | Qué se hace |
|---|---|
| Memorystore | Se conecta en la raíz de dev, apagado por defecto |
| Cloud Run | Se conecta en la raíz de dev, apagado por defecto |
| Balanceador interno (ILB) | Se conecta en la raíz de dev, apagado por defecto |
| Filestore | Queda como módulo con pruebas, sin desplegar (ADR 0019) |
| MIG | No se construye (ADR 0020) |

Cómo se conectan los tres primeros:

- En `stages/5-workloads/envs/dev`, **cada uno en su archivo**, igual que el
  servidor LLM (`llm.tf`, ADR 0015).
- Cada uno con un **interruptor apagado por defecto**. Encenderlo es un pull
  request; el pipeline crea o borra el recurso.
- Solo dev. No se conectan en prod ni en qa (no existe
  `5-workloads/envs/qa`).

## Alternativas

| Opción | Por qué no |
|---|---|
| Desplegar los cinco servicios | Filestore cuesta demasiado para el sandbox (ADR 0019) y un MIG repite el papel de GKE y compite por la cuota (ADR 0020) |
| Dejar los cuatro módulos sin conectar a ninguna raíz | Un módulo que ninguna raíz llama no demuestra que se pueda aplicar: nunca pasaría por el plan ni por el pipeline |
| Conectarlos encendidos | Cuestan mientras existen y el sandbox tiene cuotas fijas. Apagados, el plan de dev no cambia hasta que alguien los pida |
| Esperar la respuesta de Banorte | No hay pregunta hecha ni fecha de respuesta, y la entrega es el 3 de diciembre. La decisión se puede revertir con un pull request |

## Consecuencias y deuda

| Deuda | Motivo |
|---|---|
| Sin visto bueno de Banorte | El recorte lo decidió el equipo. Si Banorte exige Filestore o MIG, esta ADR se reemplaza |
| Filestore es el único módulo de la Fase 3 sin verificar en real | Memorystore, Cloud Run y el balanceador interno se aplicaron y probaron en dev. Filestore solo tiene pruebas con proveedor simulado (ADR 0019) |
| Probado solo en dev y a mano | Las pruebas se hicieron desde un pod temporal. Ninguno de los tres está conectado en prod ni lo usa la aplicación |
| Llaves permanentes en `2-security` | Para Memorystore y Cloud Run ya se crearon las llaves `redis` y `run`, sus agentes, las APIs y los roles del pipeline (PR #49 y #50). Las llaves de KMS no se borran. Para Filestore no se creó nada (ADR 0019) |
| Memorystore deja su contraseña de AUTH en el estado | Google la genera y Terraform la guarda. Choca con "nada de secretos en el estado"; es la excepción del ADR 0017 |
| Cloud Run bloquea imágenes sin firma también en dev | El módulo usa siempre la política de Binary Authorization del proyecto, que bloquea por defecto. En GKE, dev solo audita (ADR 0011) |
| El balanceador interno de dev solo escucha en HTTP (puerto 80) | El certificado y el dominio dependen de Banorte, así que no hay listener HTTPS. El tráfico no sale de la red de dev, pero entre el cliente y el balanceador viaja sin cifrar, **incluido el token de identidad** con el que se invoca Cloud Run. Se acepta solo en dev y solo para pruebas; en prod el balanceador no se conecta hasta tener certificado. El módulo exige pedir el HTTP de forma explícita (`allow_plain_http`) |
| El ILB necesita backends | El módulo recibe los NEG por ID; no los crea. También pide una regla de firewall desde la subred proxy-only |
| El diseño queda cubierto a medias | Del paso 5 falta Filestore desplegado; del paso 4, MIG. Y prod no tendrá ninguno de los tres servicios conectados |

## Prueba en dev

Medido en el sandbox entre el 23 y el 24 de noviembre de 2026 (UTC). Cada
servicio se encendió con un pull request, lo creó el workflow Apply, se probó
desde un pod temporal de dev y se apagó con otro pull request.

| Servicio | Crear | Prueba | Resultado |
|---|---|---|---|
| Memorystore | 4 min 5 s | `redis-cli` con TLS y contraseña | `PONG`, `SET` y `GET` correctos; sin TLS o sin contraseña, rechazado. Detalle en el ADR 0017 |
| Cloud Run | 11 s | Llamada con el token de la cuenta de la aplicación | 200 con token, 403 sin token, 404 desde internet |
| Balanceador interno | 1 min 26 s el job; unos 2 min más hasta responder | La misma llamada, por la IP privada del balanceador | 200 con token, 403 sin token; desde fuera de la red no responde |

Lo que la prueba destapó y ya está corregido en `main`:

| Hallazgo | Arreglo |
|---|---|
| Con Redis encendido, el plan del CI falla: a la cuenta de plan le falta `redis.instances.getAuthString` | Sin arreglar; deuda del ADR 0017 |
| Cloud Run rechaza la red y la subred como self-link (error 400) | PR #62: el módulo las recibe por ID y lo valida al planear |
| Binary Authorization rechazó la imagen en Cloud Run: el Build firmaba el índice y Cloud Run comprueba la imagen de la plataforma | PR #63: el Build firma los dos digests |
| El plan quería quitar en cada corrida un bloque `scaling` que devuelve la API | PR #66: el módulo lo ignora |

Sin comprobar: nada de esto con carga real, ni en prod.
