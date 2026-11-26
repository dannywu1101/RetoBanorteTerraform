# Versionado de módulos (propuesta)

- **Estado:** propuesta del equipo, 25 de noviembre de 2026. **No se ha creado
  ninguna etiqueta** y ninguna raíz cambia de fuente.

## Por qué hace falta escribirlo

`CLAUDE.md` §5 dice "los módulos se referencian por tag". **Hoy no es así:**
las raíces de `stages/` llaman a los 24 módulos de `modules/` con rutas
relativas dentro del mismo repositorio (43 bloques `module` con
`source = "../../../../modules/<nombre>"` o parecido; ninguno con `git::`).
Este documento propone cómo se etiquetaría y dice con honestidad qué cambia y
qué no.

## Esquema de etiquetas

Una etiqueta por módulo, con versión semántica:

```
modules/<nombre>/vX.Y.Z
```

Ejemplos: `modules/gke/v1.0.0`, `modules/cloud-sql/v1.2.0`,
`modules/kms/v2.0.0`. El prefijo con el nombre deja versionar cada módulo por
separado aunque vivan en el mismo repositorio.

### Cuándo se sube cada número

| Número | Se sube cuando… | Ejemplos en este repo |
|---|---|---|
| **X (mayor)** | Quien lo llama tiene que cambiar su código, o un `plan` con las mismas entradas recrea o destruye recursos | Quitar o renombrar una variable o salida; cambiar el tipo de una variable; cambiar la clave de un `for_each`; renombrar un recurso sin bloque `moved`; endurecer una validación que rechaza valores que antes pasaban |
| **Y (menor)** | Se agrega algo compatible: con las mismas entradas el plan dice "No changes" | Variable nueva con valor por defecto que conserva el comportamiento; salida nueva; recurso nuevo detrás de un interruptor apagado |
| **Z (parche)** | Arreglo sin cambio de interfaz ni de plan | Corregir una descripción o un mensaje de error; pruebas nuevas; un `moved` que evita una recreación |

Regla práctica: si el plan de alguna raíz que usa el módulo deja de decir
"No changes" con las mismas entradas, no es parche ni menor.

Mientras un módulo esté en `v0.x` (por ejemplo `filestore`, que nunca se ha
aplicado, o los de `1-org` y `4-projects`, probados solo con
`mock_provider`; ADR 0019 y 0021), cualquier cambio puede romper.

## Cómo se referenciaría

```hcl
module "gke" {
  source = "git::https://github.com/dannywu1101/RetoBanorteTerraform.git//modules/gke?ref=modules/gke/v1.0.0"
  # ...
}
```

- `//modules/gke` es la carpeta dentro del repositorio; `?ref=` es la etiqueta.
- El repositorio es **privado**: quien lo consuma (otra máquina, otro repo o
  el runner de Actions) necesita credenciales de Git con acceso de lectura.
  En Actions eso significa un token extra; hoy el pipeline no lo necesita
  porque todo está en el mismo checkout.
- Terraform descarga el módulo en `terraform init`; cambiar de versión es
  editar `ref` y volver a correr `init`.

## Cómo se crearía una etiqueta (cuando se decida, no ahora)

1. El cambio del módulo se fusiona a `main` por PR, con `scripts/verificar.sh`
   en verde.
2. Se elige el número con la tabla de arriba y se anota en el PR.
3. Se crea la etiqueta anotada sobre el commit del merge:
   `git tag -a modules/gke/v1.0.0 -m "gke v1.0.0: ..."` y
   `git push origin modules/gke/v1.0.0`.
4. Las etiquetas no se mueven ni se borran: un error se corrige con una
   versión nueva.

## Evaluación honesta

**Qué NO cambia:** mientras las raíces usen rutas relativas, etiquetar no
cambia nada de lo que se despliega. El pipeline aplica el código de `main`
tal cual, con los módulos de ese mismo commit; una etiqueta es solo un nombre
para un commit que ya existe.

**Qué aporta hoy:**

- **Trazabilidad:** decir "prod se levantó con `gke` v1.0.0" en vez de un SHA,
  y ver con `git log modules/gke/v1.0.0..main -- modules/gke` qué cambió desde
  entonces.
- **Disciplina:** obliga a decidir en cada PR si el cambio rompe a quien llama
  el módulo, que es justo lo que suele causar recreaciones inesperadas.

**Qué prepararía:** el día en que otros repositorios (por ejemplo, uno por
entorno en la organización de Banorte) consuman estos módulos, podrán fijar
una versión y subirla a su ritmo.

**Qué costaría pasar las raíces de este repo a `git::` con `ref`:** cada
cambio de módulo pediría dos PR (módulo y etiqueta, luego subir `ref` en las
raíces), el CI tendría que autenticarse para descargar el propio repositorio,
y `scripts/verificar.sh` probaría el módulo de la rama pero las raíces
seguirían apuntando a la etiqueta vieja. Para un equipo de cuatro personas con
un solo repositorio, **no se recomienda hacerlo ahora**; basta con etiquetar.

**Pendiente de decidir:** si se etiqueta (y desde qué versión arranca cada
módulo) y si se corrige `CLAUDE.md` §5 para que diga lo que hace el código.
