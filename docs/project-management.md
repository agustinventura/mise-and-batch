# Gestión del Proyecto y Forma de Trabajo: Mise and Batch

Este documento define cómo se organiza, planifica y ejecuta el trabajo en **Mise and Batch** para que tanto sesiones humanas como agentes de IA puedan operar con continuidad, bajo acoplamiento y sin pérdida de alcance.

## 1. Fuente única de verdad

La gestión del proyecto vive en **archivos Markdown versionados dentro del propio repositorio** (junto al código y los ADRs), evitando herramientas externas pesadas en el día a día:

- **Fricción mínima:** el estado se actualiza en el mismo commit que completa cada tarea.
- **Consumo directo por IA:** cualquier agente puede leer el plan, las dependencias y los guardrails sin integraciones externas.
- **Visibilidad opcional en GitHub:** si se desea seguimiento visual público, se pueden crear *Milestones* o *Issues* de alto nivel (uno por hito) que apunten al backlog del repositorio, sin duplicar el detalle.

## 2. Estructura de documentación

```text
docs/
├── project-management.md    # Este documento: cómo trabajamos y gestionamos el repo
├── product/                 # Definición de producto (fuente funcional)
│   ├── product-briefing.md
│   ├── vertical-slices-plan.md
│   ├── slice-0-roadmap.md
│   └── slice-0-definition.md
├── adrs/                    # Registros de decisiones de arquitectura (ADR-001.md ...)
└── slice-0/                 # Ejecución del slice activo
    ├── backlog.md           # Mapa maestro con estados, dependencias y carriles paralelos
    ├── tech-spec.md         # Especificación técnica del slice
    ├── friction-log.md      # Registro manual de fricciones (dogfooding)
    └── tasks/               # Fichas breves creadas justo a tiempo (solo tareas de código)
```

Cuando exista divergencia entre documentos de producto de distinto nivel, la **definición detallada del slice activo** (p. ej. `docs/product/slice-0-definition.md`) prevalece como fuente única de verdad funcional.

## 3. Convención de estados y nomenclatura

En `backlog.md` y en las fichas de tarea se usan tres estados:

- `[ ]` **Pendiente** — no iniciada o bloqueada por dependencias.
- `[~]` **En curso** — actualmente en trabajo (con sesión o *worktree* activo).
- `[x]` **Hecha** — criterios de aceptación verificados y cambios integrados.

Las tareas planificadas se numeran como `T<fase>.<n>` (p. ej. `T0.1`, `T1.4`, `T3.2`). Las incidencias o correcciones reactivas detectadas durante o tras una fase se numeran como `I<fase>.<n>` (p. ej. `I0.1`, `I1.1`), usando los mismos estados (`[ ]` / `[~]` / `[x]`) y la misma plantilla de ficha *just-in-time* en `tasks/`.

## 4. Criterio de secuenciación y paralelismo

La ejecución es **híbrida**:

1. **Secuencial entre fases e hitos:** cada fase o micro-hito valida un bloque de riesgo de extremo a extremo antes de abrir el siguiente.
2. **Paralelizable dentro de cada fase:**
   - **En arquitectura (Fase 0):** se cierran primero los ADRs fundacionales (`ADR-001` y `ADR-002`). Después se abren carriles paralelos (datos/sync, presentación, acceso, calidad y errores) que convergen en entorno/despliegue (`ADR-008`) y estructura/flujo con IA (`ADR-010`).
   - **En implementación (Fases 1–3):** dentro de cada micro-hito se implementa **primero el dominio + pruebas BDD/TDD de forma secuencial**; una vez congelados los puertos y contratos, se lanzan en paralelo **Persistencia/Sync** y **Vistas de UI** (en sesiones o *git worktrees* independientes).
3. **Validación empírica no acelerable:** los ciclos reales de *dogfooding* y su *Stage Gate* son obligatoriamente secuenciales en el tiempo. El *Friction Log* debe estar listo **antes** de empezar la carga inicial de datos reales.

## 5. Fichas de tarea *just-in-time*

No se redactan todas las fichas de golpe al inicio del proyecto:

- Al comenzar un slice solo se crea `docs/slice-<n>/backlog.md` con el mapa completo, dependencias y oleadas.
- Las fichas en `tasks/` se crean **justo al arrancar cada micro-hito**, evitando rehacer detalles antes de cerrar los ADRs y la especificación técnica.

Cada ficha ejecutable (especialmente si corre en paralelo con IA) debe incluir **cinco campos mínimos**:

1. **Dependencias y contratos congelados:** qué tarea o interfaz debe estar cerrada antes de empezar.
2. **Frontera de archivos (*file ownership*):** qué rutas puede modificar la tarea y cuáles son de solo lectura (clave para evitar conflictos en paralelo).
3. **Criterios de aceptación trazables:** referencia directa a los casos de uso (`CU-xx`) cubiertos por pruebas automatizadas y/o verificación manual.
4. **Límite negativo ("NO hacer"):** exclusiones explícitas frente a *scope creep* o tentaciones habituales de la IA.
5. **Verificación de cierre:** comando exacto de tests/linters/comprobación que debe pasar en verde para marcarla como `[x]`.

### Plantilla mínima de ficha

```markdown
# T<fase>.<n> (o I<fase>.<n>) — <Título breve>

- **Hito:** <Hito correspondiente>
- **Estado:** [ ] Pendiente
- **Ejecución:** Secuencial | Paralelizable (Carril X, junto a ...)
- **Depende de:** <IDs y contratos congelados>

## Alcance
- ...

## Frontera de archivos
- **Puede modificar:** `<rutas>`
- **Solo lectura:** `<rutas>`

## Criterios de aceptación
- Cubre `CU-xx` (...).

## Guardrails (NO hacer en esta tarea)
- NO ...

## Verificación de cierre
- `<comando de tests / linter / comprobación>`
```

## 6. Guardrails de trabajo con IA y control de alcance

- **Fidelidad al slice activo:** no adelantar funcionalidades asignadas a slices posteriores (ver la frontera *incluido vs. excluido* en la definición del slice).
- **Respeto a invariantes de dominio:** ninguna tarea de UI o persistencia puede romper las reglas blindadas del dominio (p. ej. cardinalidad 1:N real, semántica de "al gusto", origen diferenciado menú vs. ítem libre, conversión métrica determinista).
- **Cierre atómico:** una tarea solo se marca como `[x]` cuando pasa su verificación de cierre y su estado queda actualizado en `backlog.md`.

## 7. Convenciones de repositorio y documentación

- **Idioma:** documentación y mensajes de commit en español, manteniendo términos técnicos estándar cuando aporten claridad.
- **Commits:** formato *Conventional Commits* (`docs:`, `feat:`, `fix:`, `test:`, `chore:`, etc.), pequeños y enfocados en un cambio coherente.
- **Integración de carriles paralelos (*worktrees*):** integrar cada rama en `main` de forma lineal mediante `git rebase main` + `git merge --ff-only`, evitando *merge commits* `--no-ff` genéricos que oculten los mensajes originales en el historial.
- **Markdown válido y limpio:** un solo `H1` por archivo, jerarquía de encabezados sin saltos de nivel, sin negritas redundantes en encabezados ni escapes innecesarios.
