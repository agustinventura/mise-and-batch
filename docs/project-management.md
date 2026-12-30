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

Las tareas planificadas se numeran como `T<fase>.<n>` (p. ej. `T0.1`, `T1.4`, `T3.2`). Las incidencias o correcciones reactivas sin cambio funcional se numeran como `I<fase>.<n>` (p. ej. `I0.1`, `I1.1`). Los cambios de alcance urgentes descubiertos en uso real se numeran como `C<fase>.<n>` (p. ej. `C1.1`). Los tres prefijos viven en `tasks/` y comparten los mismos estados (`[ ]` / `[~]` / `[x]`).

| Tipo | Cuándo se usa | ¿Modifica `docs/product/`? | ¿Requiere aprobación humana explícita? |
| --- | --- | :---: | :---: |
| **`T<fase>.<n>`** | Trabajo planificado del slice activo según `backlog.md` | No | No (sigue el plan aprobado) |
| **`I<fase>.<n>`** | Bug, fallo de CI, deuda arquitectónica o utilidad operativa sin cambio funcional | No | No (con reporte/escalado) |
| **`C<fase>.<n>`** | Cambio de alcance urgente que altera dominio, UX o datos del slice activo | Sí (obligatorio antes de código) | Sí (ver sección 6) |
| **`friction-log.md`** | Roce o mejora real que **no impide** completar el *Stage Gate* del slice activo | No (insumo para Slice N+1) | No (un agente puede proponer entradas) |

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

Válida para tareas planificadas (`T<fase>.<n>`) e incidencias sin cambio funcional (`I<fase>.<n>`). Los cambios de alcance urgentes (`C<fase>.<n>`) usan la plantilla extendida de la sección 6.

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

## 6. Gestión de cambios de alcance urgentes (`C<fase>.<n>`)

Cuando durante el desarrollo o la validación en uso real surge una mejora funcional que **no** estaba en el alcance original del slice activo, no debe meterse como una incidencia `I<fase>.<n>` ni implementarse directamente en código. Todo cambio de alcance urgente sigue tres pasos obligatorios:

### Paso 1 — Triaje y filtro anti-*scope creep* (aprobación humana obligatoria)

Antes de diseñar o editar código, el humano evalúa tres puntos y aprueba explícitamente la apertura de la ficha:

1. **Prueba del *Stage Gate*:** ¿sin este cambio es inviable completar la validación del slice activo (en Slice 0: dos compras reales sin papel ni mensajería)? Si la respuesta es **no**, se registra en `friction-log.md` y se pospone al slice siguiente.
2. **Recorte mínimo:** definir explícitamente la versión mínima que desbloquea el uso real del slice activo y qué extensiones más ricas se difieren al *Friction Log* / slice siguiente.
3. **Impacto hacia delante:** identificar qué tareas pendientes en `backlog.md` quedan afectadas (por ejemplo, contratos, vistas o scripts posteriores).

### Paso 2 — Cascada documental *top-down* antes de tocar código

Una vez aprobado el triaje, el cambio se propaga en el orden estricto de precedencia documental antes de modificar código de producción:

1. **`docs/product/slice-<n>-definition.md`:** actualizar frontera *Incluido vs. Excluido*, lenguaje ubicuo/invariantes, casos de uso (`CU-xx`) y vistas afectadas. No hace falta reescribir documentos de mayor nivel (`vertical-slices-plan.md`, `slice-<n>-roadmap.md`), ya que la definición del slice activo prevalece como fuente funcional de verdad.
2. **`docs/adrs/ADR-xxx.md`:** únicamente si el cambio contradice o amplía una decisión arquitectónica aprobada, añadir una nota o enmienda fechada sin reescribir la decisión histórica.
3. **`docs/slice-<n>/tech-spec.md`:** reflejar contratos Dart, esquema SQL/migraciones, cambios de UI y mapeo BDD.
4. **`AGENTS.md`:** únicamente si cambia algún guardrail negativo del slice activo.
5. **`docs/slice-<n>/backlog.md`:** registrar `C<fase>.<n>`, añadir una nota en *Notas de alineación* y actualizar el alcance de las tareas futuras impactadas.

### Paso 3 — Ejecución según alcance

- **Cambio acotado** (p. ej. presentación o un único módulo): se ejecuta íntegro de forma secuencial dentro de `docs/slice-<n>/tasks/C<fase>.<n>.md`.
- **Cambio transversal** (dominio + persistencia/migración + UI + scripts): `C<fase>.<n>` cierra el triaje, la cascada documental y el congelado de dominio/contratos, y se desglosa en subtareas `C<fase>.<n>.1`, `C<fase>.<n>.2`… respetando el mismo protocolo de *file ownership* y verificación de cierre.

### Plantilla extendida de ficha `C<fase>.<n>`

```markdown
# C<fase>.<n> — <Título breve del cambio de alcance>

- **Hito:** <Hito correspondiente>
- **Estado:** [ ] Pendiente
- **Ejecución:** Secuencial | Paralelizable (desglosada en C<fase>.<n>.1...)
- **Depende de:** <IDs y contratos congelados>
- **Aprobación humana:** <Fecha / confirmación>

## Evidencia / disparador
- <Qué observación real en uso/pruebas origina esta propuesta>

## Justificación frente al Stage Gate
- <Por qué no puede esperar al siguiente slice>

## Recorte de alcance
- **Incluido en este slice:** <Versión mínima necesaria>
- **Diferido al Friction Log / Slice siguiente:** <Qué se deja fuera explícitamente>

## Cascada documental afectada
- `docs/product/slice-<n>-definition.md`: <qué sección cambia>
- `docs/adrs/ADR-xxx.md`: <no aplica | enmienda fechada>
- `docs/slice-<n>/tech-spec.md`: <qué contrato/vista cambia>
- `AGENTS.md`: <no aplica | guardrail afectado>
- `docs/slice-<n>/backlog.md`: <registro y tareas futuras afectadas>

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

## 7. Guardrails de trabajo con IA y control de alcance

- **Fidelidad al slice activo:** no adelantar funcionalidades asignadas a slices posteriores (ver la frontera *incluido vs. excluido* en la definición del slice).
- **Sin auto-aprobación de cambios de alcance por IA:** un agente nunca puede crear ni ejecutar por iniciativa propia una ficha `C<fase>.<n>` ni modificar `docs/product/`; ante una propuesta de mejora funcional debe escalar al humano para pasar el triaje de la sección 6.
- **Respeto a invariantes de dominio:** ninguna tarea de UI o persistencia puede romper las reglas blindadas del dominio (p. ej. cardinalidad 1:N real, semántica de "al gusto", origen diferenciado menú vs. ítem libre, conversión métrica determinista).
- **Cierre atómico:** una tarea solo se marca como `[x]` cuando pasa su verificación de cierre y su estado queda actualizado en `backlog.md`.

## 8. Convenciones de repositorio y documentación

- **Idioma:** documentación y mensajes de commit en español, manteniendo términos técnicos estándar cuando aporten claridad.
- **Commits:** formato *Conventional Commits* (`docs:`, `feat:`, `fix:`, `test:`, `chore:`, etc.), pequeños y enfocados en un cambio coherente.
- **Integración de carriles paralelos (*worktrees*):** integrar cada rama en `main` de forma lineal mediante `git rebase main` + `git merge --ff-only`, evitando *merge commits* `--no-ff` genéricos que oculten los mensajes originales en el historial.
- **Markdown válido y limpio:** un solo `H1` por archivo, jerarquía de encabezados sin saltos de nivel, sin negritas redundantes en encabezados ni escapes innecesarios.
