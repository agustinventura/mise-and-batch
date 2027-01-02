# Friction Log manual del Slice 0: Mise and Batch

Registro ligero de roces, fricciones y evidencias reales recogidas durante el *dogfooding* del **Slice 0** (`T4.3`, `T4.4`, `T5.1` y `T5.3`). Sirve como insumo empírico directo para diseñar el **Slice 1** y priorizar mejoras de los slices siguientes.

## Propósito y regla de triaje

Este documento captura lo que incomoda o confunde en uso real sin interrumpir las dos semanas de compra. Sigue las reglas de gobernanza de [project-management.md](../project-management.md):

- **Roce que no impide completar las dos compras reales:** regístralo aquí con la plantilla inferior y pospón la solución al Slice destino sugerido.
- **Fallo técnico bloqueante sin cambio funcional** (cuelgue, error de sincronización, pérdida de datos): abre una incidencia `I4.x` / `I5.x` (`T5.2`).
- **Cambio funcional urgente imprescindible para superar el *Stage Gate*:** escala para triaje y aprobación humana mediante una ficha `C4.x` / `C5.x` antes de tocar código.

## Categorías

- `alta-recetas` — fricción al crear o editar recetas, ingredientes o unidades canónicas.
- `duplicados` — variantes de nombre no consolidadas (p. ej. "Tomate" / "tomates", "Tomate" / "Tomate pera"); insumo directo para el diccionario `PH-2` del Slice 1.
- `tablero-menu` — navegación 7×4, selector rápido, apilado o repetición de platos; insumo para `PH-3` y `PH-4` en el Slice 1.
- `despensa-lista` — ajuste manual de cantidad, regeneración parcial o gestión de ítems libres; insumo para Revisión de Despensa y `PH-5`.
- `cobertura-sync` — cortes de señal en supermercado, latencia de *Realtime* o estado de conexión; insumo para *offline-first* (`PH-9`) en el Slice 2.
- `ergonomia-ui` — legibilidad, uso con una sola mano, contraste o áreas táctiles en pantalla real.

## Plantilla rápida para móvil

Copia y pega este bloque para anotar un roce en caliente y pásalo luego a la tabla de registro:

```text
ID: FL-XX
Fecha: AAAA-MM-DD
Fase/Ciclo: T4.3 | T4.4 | T5.1 (Ciclo 1) | T5.3 (Ciclo 2)
Perfil: <Miembro activo>
Vista: Perfil | Recetas | Menú | Lista
Categoría: alta-recetas | duplicados | tablero-menu | despensa-lista | cobertura-sync | ergonomia-ui
Severidad: Baja | Media | Bloqueante
Qué pasó: <Descripción breve en 1-2 frases>
Workaround usado: <Qué hiciste para seguir>
Slice destino sugerido: Slice 1 | Slice 2 | Slice 3 | Incidencia I4.x/I5.x
```

## Registro de fricciones

| ID | Fecha | Fase/Ciclo | Perfil | Vista | Categoría | Severidad | Qué pasó | Workaround usado | Slice destino sugerido |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |

## Seguimiento del Stage Gate (Slice 0 → Slice 1)

Criterio de paso definido en [slice-0-definition.md](../product/slice-0-definition.md) y [slice-0-roadmap.md](../product/slice-0-roadmap.md): completar al menos **2 ciclos reales y consecutivos** (2 compras semanales completas en casa) usando exclusivamente **Mise and Batch**, incluidos los ítems libres (`PH-6`), sin papel ni mensajería externa.

### Ciclo Real 1 (T5.1)

- [ ] Fecha de planificación y compra: pendiente
- [ ] Compra completada exclusivamente con la app (sin papel ni mensajería)
- [ ] Ítems libres (`PH-6`) gestionados dentro de la app
- [ ] Incidencias bloqueantes detectadas: pendiente (si aplica, enlazar `I5.x`)
- [ ] Entradas de fricción registradas en la tabla superior

### Ciclo Real 2 (T5.3)

- [ ] Fecha de planificación y compra: pendiente
- [ ] Compra completada exclusivamente con la app (sin papel ni mensajería)
- [ ] Ítems libres (`PH-6`) gestionados dentro de la app
- [ ] Incidencias bloqueantes detectadas: pendiente (si aplica, enlazar `I5.x`)
- [ ] Entradas de fricción registradas en la tabla superior

### Síntesis para T5.4

- Resumen de aprendizajes y prioridades para diseñar el Slice 1: pendiente tras cerrar `T5.3`.
