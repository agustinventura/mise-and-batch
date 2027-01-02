# Backlog del Slice 0 (Walking Skeleton): Mise and Batch

Mapa maestro de tareas, estados, dependencias y ventanas de paralelismo del **Slice 0**. La fuente funcional de verdad es [slice-0-definition.md](../product/slice-0-definition.md) y la forma de trabajo sigue [project-management.md](../project-management.md).

**Leyenda de estados:** `[ ]` Pendiente · `[~]` En curso · `[x]` Hecha

## Notas de alineación

- **Instrucciones opcionales y CU-10:** se respeta [slice-0-definition.md](../product/slice-0-definition.md) (incluye instrucciones de receta opcionales en texto libre y ajuste manual de cantidad en ítems pendientes del menú — `CU-10`), aunque [vertical-slices-plan.md](../product/vertical-slices-plan.md) los omita por ser de mayor nivel.
- **Orden del *Friction Log* (Hito 0.4):** `T4.2` (crear el *Friction Log*) se completa **antes** de `T4.3` (carga de recetas habituales) para capturar fricciones desde el primer contacto, cumpliendo el *Definition of Done*.
- **Alineación de `T0.6` (`ADR-006`):** aunque puede arrancarse en paralelo con el resto de la oleada intermedia, debe verificarse contra el modelo de identidad de `ADR-003` (`T0.3`) antes de cerrarse.
- **Cambio de alcance urgente `C1.1` (franjas en recetas):** para respetar el DAG `G4` (`shared ← household ← recipes ← weekly_menu`), `MealSlotType` vive en `lib/src/shared/domain/meal_slot_type.dart` y su formateador UI en `lib/src/shared/presentation/meal_slot_formatter.dart`. `T2.1` debe reutilizar `MealSlotType` de `shared/domain/` y `T2.3` debe abrir el selector rápido de platos pre-filtrado por la franja del hueco con opción «Todas».
- **Cambio de alcance urgente `C3.1` (Variante B — depuración de comprados de menú obsoletos al regenerar):** `replace_pending_menu_items(uuid, jsonb)` mantiene firma y nombre (sin cambios en Dart de producción en `lib/`); se actualiza vía migración SQL aditiva para borrar también ítems `origin = 'menu' AND is_purchased = true` cuya clave `(lower(btrim(display_name)), familia)` ya no esté en el menú consolidado, conservando sin duplicar los comprados que sí siguen presentes y respetando intactos todos los ítems libres (`PH-6`).

## Fase 0: Arquitectura (ADRs), Especificación Técnica y Arranque

Los archivos y estados de cada ADR se centralizan en [docs/adrs/README.md](../adrs/README.md) usando la plantilla [_template.md](../adrs/_template.md).

| Estado | ID | Tarea | Ejecución | Depende de | Entregable / Alcance clave |
| :---: | --- | --- | --- | --- | --- |
| [x] | **T0.1** | Redactar y aprobar **ADR-001** (Arquitectura general y límites de capas) | Secuencial | — | Forma de la app, dominio puro desacoplado, organización por *vertical slices* y reglas de dependencia. |
| [x] | **T0.2** | Redactar y aprobar **ADR-002** (Stack tecnológico y plataforma de cliente) | Secuencial *(acoplada a T0.1)* | T0.1 | Lenguaje, framework móvil y formato de ejecución pensando en productividad con IA y futuro *drag-and-drop*. |
| [x] | **T0.3** | Redactar y aprobar **ADR-003** (Persistencia y diseño del almacenamiento) | Paralelizable *(Carril A)* | T0.1, T0.2 | Motor de BD, esquema 1:N, ingredientes estructurados y distinción interna menú vs. ítems libres. |
| [x] | **T0.4** | Redactar y aprobar **ADR-004** (Sincronización en tiempo real, concurrencia y camino a *offline-first*) | Secuencial en Carril A | T0.3 | Mecanismo de sync casi inmediato, tachado concurrente sin colisiones y compatibilidad con PH-9 (Slice 2). |
| [x] | **T0.5** | Redactar y aprobar **ADR-005** (Presentación, navegación y gestión de estado) | Paralelizable *(Carril B)* | T0.1, T0.2 | Patrón de estado reactivo, navegación entre las 4 vistas, formulario dinámico y persistencia local de perfil. |
| [x] | **T0.6** | Redactar y aprobar **ADR-006** (Acceso de *dogfooding* y preparación PH-7) | Paralelizable *(Carril C; revisar con T0.3)* | T0.1, T0.3 *(alineación modelo)* | Protección mínima sin login y modelado de identidad de hogar/miembros preparado para *Magic Links* (Slice 3). |
| [x] | **T0.7** | Redactar y aprobar **ADR-007** (Estrategia de pruebas BDD/TDD y guardrails) | Paralelizable *(Carril D)* | T0.1, T0.2 | Pirámide de tests, framework BDD para CU-01 a CU-10, tests de integración, linters y reglas arquitectónicas. |
| [x] | **T0.8** | Redactar y aprobar **ADR-009** (Manejo de errores, validaciones y diagnóstico mínimo) | Paralelizable *(Carril E)* | T0.1, T0.2 | Propagación uniforme de errores de dominio/red hacia UI y registro técnico básico (sin telemetría de producto). |
| [x] | **T0.9** | Redactar y aprobar **ADR-008** (Entorno local, *seed* y distribución a dispositivos) | Paralelizable *(Oleada 3)* | T0.2, T0.3, T0.6 | Flujo local, *seed* idempotente de hogar 1:N + 2 perfiles fijos y canal de despliegue rápido a los 2 móviles. |
| [x] | **T0.10** | Redactar y aprobar **ADR-010** (Estructura del repo y flujo asistido con IA) | Paralelizable *(Oleada 3)* | T0.1, T0.2, T0.7 | Árbol de carpetas, contexto/guardrails para agentes (evitar *scope creep*), commits e integración por micro-hito. |
| [x] | **T0.11** | Redactar la **Especificación Técnica del Slice 0** ([tech-spec.md](tech-spec.md)) | Secuencial | T0.1–T0.10 | Contratos de dominio, esquema físico exacto, contratos de sync, especificación de las 4 vistas y mapeo BDD. |
| [x] | **T0.12** | **Scaffolding del repositorio, `README.md`, guardrails de CI y despliegue base ("Hello World" en 2 móviles)** | Secuencial *(solapable al cierre de T0.11)* | T0.9, T0.10, T0.11 | Estructura base, `README.md` del proyecto, `AGENTS.md`, suite de tests y linters en verde, verificación de arquitectura y pipeline de instalación en ambos móviles. |
| [x] | **I0.1** | **Incidencia CI: fallo del paso E2E en `integration-e2e.yml`** | Secuencial | T0.12 | `reactivecircus/android-emulator-runner@v2` ejecuta `script` línea a línea, pasando `\` final como objetivo unitario y descartando `--dart-define-from-file`; resuelto con invocación en una sola línea (`-d emulator-5554`) y verificado en verde en GitHub Actions (`4a1e76a`). |

## Fase 1: Hito 0.1 — Cimientos 1:N y Catálogo Mínimo (CU-01, CU-02, CU-03 parcial)

| Estado | ID | Tarea | Ejecución | Depende de | Entregable / Alcance clave |
| :---: | --- | --- | --- | --- | --- |
| [x] | **T1.1** | **Dominio 1:N, Recetas e Ingredientes + Tests BDD/TDD** | Secuencial | T0.12 | Entidades `Hogar`, `Miembro` (1:N), `Receta`, `Ingrediente`, 7 unidades canónicas; validaciones (título obligatorio, ≥1 ingrediente, cantidad >0, "al gusto" sin cantidad numérica, instrucciones opcionales). Escenarios CU-01, CU-02 y CU-03 (sin bloqueo). |
| [x] | **T1.2** | **Persistencia, sync base y *seed* idempotente** | Paralelizable *(Carril A)* | T1.1 | Tablas/colecciones de hogar, miembros y recetas; repositorios + tests de integración; *seed* con hogar 1:N y 2 perfiles fijos. |
| [x] | **T1.3** | **UI Vista 1: Selector de Perfil del Hogar** | Paralelizable *(Carril B)* | T1.1 | Selección inicial de perfil, recordatorio persistente en dispositivo y cambio rápido sin pérdida de datos (CU-01). |
| [x] | **T1.4** | **UI Vista 2: Catálogo y Formulario de Recetas** | Paralelizable *(Carril C)* | T1.1 | Listado, vista detalle, alta/edición/borrado, filas dinámicas de ingredientes con ocultación/bloqueo de cantidad en "al gusto" y errores claros (CU-02, CU-03 sin bloqueo). |
| [x] | **I1.1** | **Incidencia arquitectónica: mover puertos (*ports*) de `domain/` a `application/ports/`** | Secuencial | T1.2, T1.3, T1.4 | Movidos los 7 puertos existentes (`household`, `recipes` y transversales de `shared`, incluido `DiagnosticLogger`) a `application/ports/`, actualizados `ADR-001`/`002`/`004`/`005`/`007`/`009`/`010`, `tech-spec.md`, `AGENTS.md` y reglas `G3`/`G4` en `architecture_test.dart`. Verificación rápida (85/85) y Nivel 3 (18/18) en verde. |
| [x] | **I1.2** | **Incidencia operativa: importador idempotente de recetas (`scripts/import_recipes.sh`)** | Secuencial | T1.2, I1.1 | Añadido `scripts/import_recipes.sh` genérico (`--local`, `--dry-run`, validación `jq`, RPC `save_recipe_with_ingredients` idempotente y manejo de `23503`) para carga de *dogfooding* fuera de Git (`config/dogfood-recipes.json`, ignorado por `.gitignore`) y futuro *onboarding*; verificada carga idempotente en Cloud (91 recetas / 410 ingredientes) y verificación rápida en verde. |
| [x] | **T1.5** | **Integración, despliegue y validación E2E del Hito 0.1** | Secuencial | T1.2, T1.3, T1.4, I1.1 | Cableado completo de `shared`, `household` y `recipes` en `lib/app/` y `lib/main.dart`, APK firmado instalado en `CPH2399` y validado manualmente, `fast-verify` (`87/87` + `G1`–`G5`) e `integration-e2e` (Nivel 3 + Nivel 4) en verde en GitHub Actions (`de29f89`/`5c43b55`). |
| [x] | **C1.1** | **Cambio de alcance urgente: clasificación y filtrado de recetas por franja de comida** | Secuencial | T1.5 | `MealSlotType` en `shared/domain`, `mealSlots` obligatorio (`1..4`) en `Recipe`, migración aditiva `recipes.meal_slots text[]` + RPC 6 params, chips de filtro con contadores en Vista 2, actualización de `scripts/import_recipes.sh` y pre-filtrado comprometido en `T2.3` (`CU-02.1`, `CU-02.2`, `CU-03.1`, `CU-03.4`). Verificación rápida (`93/93` + `G1`–`G5`, `bash -n` OK), Nivel 3 local (`18/18`), importador `--local` idempotente, borrado en Cloud (`0` recetas), migración aplicada en Cloud (integración Supabase–GitHub) y Nivel 4 en verde en GitHub Actions. |

## Fase 2: Hito 0.2 — Tablero Semanal y Apilado PH-10 (CU-04, CU-05, CU-03.3)

| Estado | ID | Tarea | Ejecución | Depende de | Entregable / Alcance clave |
| :---: | --- | --- | --- | --- | --- |
| [x] | **T2.1** | **Dominio de Menú Semanal, Apilado, Escalado y Bloqueo de Recetas + Tests BDD/TDD** | Secuencial | T1.5, C1.1 | `MenúSemanalActivo` (7 días L–D × 4 franjas = 28 huecos, reutilizando `MealSlotType` de `shared/domain`), `AsignaciónDePlato` (múltiples/repetidas por hueco, multiplicador 0,5x/1x/2x con hasta 2 decimales limpios, relación N:M explícita con 1..N miembros del hogar —por defecto todos—) y regla de bloqueo de edición/borrado si la receta está en uso (CU-04, CU-05, CU-03.3). Verificación rápida (`111/111` + `G1`–`G5`), `hito-0-1` (`9/9`) y `hito-0-2` (`6/6`) en verde. |
| [x] | **T2.2** | **Persistencia y sync del Tablero Semanal** | Paralelizable *(Carril A)* | T2.1 | Almacenamiento de menú y asignaciones, consulta eficiente de "receta en uso" y tests de integración. `SupabaseWeeklyMenuRepository` + Nivel 3 serializado (`25/25`, incluye Realtime 2 clientes, `22023`, `23503`, `23514` y RLS) y `--concurrency=1` en CI/`AGENTS.md`. |
| [x] | **T2.3** | **UI Vista 3: Tablero Semanal (7×4) y Selector Rápido** | Paralelizable *(Carril B)* | T2.1 | Navegación móvil por días con 4 franjas apiladas, botón "+", selector de receta pre-filtrado por la franja del hueco (con opción «Todas») + multiplicador + multi-selección de miembros (todos por defecto) y retirada selectiva de platos (CU-04, CU-05). Widget tests incluidos en `124/124` + `G1`–`G5`. |
| [x] | **T2.4** | **Actualización Vista 2: Bloqueo de Recetas en Uso** | Paralelizable *(Carril C)* | T2.1 | Deshabilitar edición/borrado en catálogo cuando la receta esté asignada al menú activo mostrando aviso claro (CU-03.3). Banner `recipe_in_use_banner`, deshabilitación reactiva y widget tests de `CU-03.3`/`CU-05.2`/concurrencia en verde (`124/124`). |
| [x] | **T2.5** | **Integración, despliegue y validación E2E del Hito 0.2** | Secuencial | T2.2, T2.3, T2.4 | Composición de una semana completa en los 2 móviles con platos apilados, 2x, etiquetas por miembro y verificación de bloqueo/desbloqueo de recetas. `fast-verify` (`125/125` + `G1`–`G5`, run `52794181527`) e `integration-e2e` (Nivel 3 `25/25` + Nivel 4 `milestone_02_e2e_test.dart`, run `52794181851`) en verde en `5a0f985` (tras `3e401e3`); APK firmado (`55.1 MB`) instalado y validado manualmente en dispositivos reales. |

## Fase 3: Hito 0.3 — Consolidación, Lista Única e Ítems Libres PH-6 (CU-06 a CU-10)

| Estado | ID | Tarea | Ejecución | Depende de | Entregable / Alcance clave |
| :---: | --- | --- | --- | --- | --- |
| [x] | **T3.1** | **Dominio de Lista Única, Motor de Consolidación y Ciclo de Menú + Tests BDD/TDD** | Secuencial | T2.5 | `ListaDeLaCompraÚnica` (estado pendiente/comprado, origen menú/libre); motor de consolidación (case-insensitive + *trim*, g↔kg y ml↔l con umbral 1000 y ≤2 decimales sin redondear al alza, "al gusto" único, magnitudes incompatibles separadas sin error); regeneración parcial respetando comprados y libres; ítems libres PH-6; ajuste manual de cantidad en pendientes de menú (>0, cambio métrico compatible, bloqueado en "al gusto"/comprados); "Nuevo menú" limpiando solo comprados (CU-06 a CU-10). Verificación rápida (`153/153` + `G1`–`G5`), `hito-0-1` (`9/9`), `hito-0-2` (`6/6`) y `hito-0-3` (`17/17`, 16 escenarios `CU-06`–`CU-10` + ejemplo runner) en verde. |
| [x] | **T3.2** | **Persistencia, sync concurrente y degradación ante falta de red** | Paralelizable *(Carril A)* | T3.1 | Persistencia diferenciada de origen/estado, escrituras independientes por ítem para tachado simultáneo sin pisarse (CU-08.2), transacciones de regeneración/nuevo menú e indicador honesto de desconexión/pendiente. `SupabaseShoppingListRepository` + Nivel 3 (`35/35`, incluye Realtime 2 clientes `CU-08.2`, guarda concurrente, `CHECK 23514` y RLS) en verde. |
| [x] | **T3.3** | **UI Vista 4: Lista de la Compra Única** | Paralelizable *(Carril B)* | T3.1 | Campo superior de alta rápida de ítems libres y borrado (CU-07), separación visual pendientes vs. comprados, toque para tachar/desmarcar (CU-08), edición de cantidad en ítems pendientes de menú con unidad métrica compatible (CU-10) y aviso de estado de conexión. Widget tests incluidos en `157/157` + `G1`–`G5`. |
| [x] | **T3.4** | **Acciones de ciclo en Vista 3 (Tablero Semanal)** | Paralelizable *(Carril C)* | T3.1 | Conectar "Generar / Regenerar lista" (CU-06) y "Nuevo menú" con diálogo de confirmación obligatoria (CU-09). Barra inferior de ciclo y widget tests de `CU-06`/`CU-09` en verde (`159/159` + `G1`–`G5`). |
| [~] | **T3.5** | **Integración E2E, prueba de concurrencia y auditoría de DoD técnico** | Secuencial | T3.2, T3.3, T3.4 | Verificación completa de CU-01 a CU-10 (automatizados y manuales en 2 móviles), prueba de tachado simultáneo y revisión de ausencia de funcionalidades excluidas del Slice 0. Cableado completo en `lib/app`/`lib/main.dart`, `milestone_03_e2e_test.dart`, verificación local (`159/159`, `9/9`, `6/6`, `17/17`, Nivel 3 `35/35`) y auditoría DoD en verde; `fast-verify` (`53335671612`) e `integration-e2e` (`53335671665`) en verde en `8ebdcad`; pendiente validación manual en los 2 móviles reales. |
| [~] | **C3.1** | **Cambio de alcance urgente: depurar ítems de menú comprados obsoletos al regenerar (Variante B)** | Secuencial | T3.5 | Migración SQL aditiva `20270102000001_c3_1_prune_obsolete_purchased_menu_items.sql` (sin cambios en Dart de producción) actualizando `replace_pending_menu_items` para borrar ítems de menú comprados cuya clave `(nombre normalizado, familia)` ya no esté en el menú y conservar los vigentes sin duplicarlos en pendientes; cascada documental, Fake, Contract Tests, `CU-06.5` y `milestone_03_e2e_test.dart` verificados en local (`supabase db reset` OK, `159/159`, `9/9`, `6/6`, `17/17`, Nivel 3 `35/35`); pendiente `git push` (Cloud + CI). |

## Fase 4: Hito 0.4 — Preparación de *Dogfooding*

| Estado | ID | Tarea | Ejecución | Depende de | Entregable / Alcance clave |
| :---: | --- | --- | --- | --- | --- |
| [ ] | **T4.1** | **Ajustes de legibilidad y ergonomía táctil móvil** | Paralelizable *(Carril A)* | T3.5 | Pulido puntual para uso con una sola mano en los 2 teléfonos reales (áreas táctiles, contraste, claridad de botones). |
| [ ] | **T4.2** | **Crear el *Friction Log* manual** (`friction-log.md`) | Paralelizable *(adelantable a Fase 3)* | — | Plantilla ligera accesible desde el móvil para anotar roces en caliente (alta de recetas, duplicados tipo "Tomate"/"tomates", cobertura, ergonomía). |
| [ ] | **T4.3** | **Carga inicial de recetas habituales del hogar** | Secuencial *(tras T4.2)* | T3.5, T4.2 | Introducir el repertorio habitual de casa desde la propia app registrando las primeras fricciones reales. |
| [ ] | **T4.4** | **Simulacro E2E completo y firma del *Definition of Done*** | Secuencial | T4.1, T4.3 | Ejecutar un ciclo simulado íntegro (receta → menú → lista con libres → ajuste de despensa → tachado en 2 móviles → nuevo menú con limpieza de comprados) sin tocar la BD a mano y confirmar todos los puntos del DoD. |

## Fase 5: Hito 0.5 — Validación en Casa (*Dogfooding*) y *Stage Gate*

| Estado | ID | Tarea | Ejecución | Depende de | Entregable / Alcance clave |
| :---: | --- | --- | --- | --- | --- |
| [ ] | **T5.1** | **Ciclo Real 1 (Semana 1 de planificación y compra)** | Secuencial | T4.4 | Planificar y comprar exclusivamente con Mise and Batch (incluyendo ítems libres PH-6) sin papel ni mensajería; anotar roces en el *Friction Log*. |
| [ ] | **T5.2** | **Ventana de *hotfixes* bloqueantes (solo si aplica)** | Secuencial *(condicional)* | T5.1 | Corregir únicamente fallos que impidan operar el Ciclo 2, sin introducir mejoras ni funciones del Slice 1. |
| [ ] | **T5.3** | **Ciclo Real 2 (Semana 2 consecutiva)** | Secuencial | T5.1 / T5.2 | Repetir el ciclo completo de forma consecutiva usando exclusivamente la app y completando el *Friction Log*. |
| [ ] | **T5.4** | **Evaluación de *Stage Gate* (Slice 0 → Slice 1) y síntesis de aprendizajes** | Secuencial | T5.3 | Verificar cumplimiento del criterio de paso (2 compras reales sin listas externas) y convertir el *Friction Log* en insumos concretos para diseñar el Slice 1. |

## Ruta crítica y ventanas de paralelismo

**Ruta crítica:**
`T0.1 → T0.2 → T0.3 → T0.4 → T0.9/T0.10 → T0.11 → T0.12 → T1.1 → T1.2/T1.4 → T1.5 → T2.1 → T2.3 → T2.5 → T3.1 → T3.2/T3.3 → T3.5 → T4.3 → T4.4 → T5.1 → T5.3 → T5.4`

**Ventanas reales de paralelismo (sesiones o *worktrees* independientes):**

- **Ventana 1 (ADRs intermedios):** tras `T0.1` y `T0.2`, lanzar `(T0.3 → T0.4)`, `T0.5`, `T0.6` *(revisar alineación con T0.3)*, `T0.7` y `T0.8`; luego `T0.9` y `T0.10`.
- **Ventana 2 (Hito 0.1):** tras `T1.1`, ejecutar `T1.2`, `T1.3` y `T1.4`.
- **Ventana 3 (Hito 0.2):** tras `T2.1`, ejecutar `T2.2`, `T2.3` y `T2.4`.
- **Ventana 4 (Hito 0.3):** tras `T3.1`, ejecutar `T3.2`, `T3.3` y `T3.4`.
- **Ventana 5 (Hito 0.4):** `T4.2` puede prepararse desde Fase 3; `T4.1` corre en paralelo con `T4.3` una vez lista `T4.2`.

## Guardrails del Slice 0 (verificar antes de cerrar cualquier tarea)

- **Modelo 1:N real desde el día 1:** nunca acoplar entidades ni etiquetas de plato a "dos usuarios fijos".
- **Semántica estricta de "al gusto":** sin cantidad numérica, inmune a multiplicadores y consolidada en una única línea sin aritmética.
- **Origen diferenciado en la lista única:** ítems de menú e ítems libres (`PH-6`) conviven en UI pero se distinguen internamente en dominio y persistencia.
- **Consolidación determinista sin fallos:** conversión automática `g ↔ kg` y `ml ↔ l` desde `1000`, ≤2 decimales limpios sin redondeo al alza y convivencia separada ante magnitudes incompatibles.
- **Cero *scope creep*:** prohibido introducir login/registro, campos avanzados de receta (notas/etiquetas), diccionario de autocompletado (`PH-2`), *drag-and-drop* (`PH-3`), repetición rápida (`PH-4`), pantalla de Revisión de Despensa, *offline-first* integral (`PH-9`), recálculo diferencial (`PH-5`) ni telemetría automatizada.
