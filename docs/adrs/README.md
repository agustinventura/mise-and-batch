# Índice de ADRs: Mise and Batch

Registros de Decisiones de Arquitectura (*Architecture Decision Records*) del proyecto. Cada nuevo ADR se crea partiendo de [_template.md](_template.md).

La definición detallada de lo que debe analizar cada ADR del Slice 0 está en [slice-0-definition.md](../product/slice-0-definition.md#73-índice-exhaustivo-de-adrs-requeridos-antes-de-la-especificación-técnica), y el estado operativo de sus tareas en [backlog.md](../slice-0/backlog.md).

**Estados posibles:** `Pendiente` · `Propuesto` · `Aprobado` · `Sustituido`

| ID | Título | Tarea | Depende de | Estado | Archivo |
| --- | --- | --- | --- | --- | --- |
| **ADR-001** | Arquitectura general y límites de capas | T0.1 | — | Aprobado | [ADR-001](ADR-001-arquitectura-general-y-limites-de-capas.md) |
| **ADR-002** | Stack tecnológico y plataforma de cliente | T0.2 | ADR-001 | Aprobado | [ADR-002](ADR-002-stack-tecnologico-y-plataforma-de-cliente.md) |
| **ADR-003** | Persistencia y diseño del almacenamiento | T0.3 | ADR-001, ADR-002 | Aprobado | [ADR-003](ADR-003-persistencia-y-diseno-del-almacenamiento.md) |
| **ADR-004** | Sincronización en tiempo real, concurrencia y camino a *offline-first* | T0.4 | ADR-003 | Aprobado | [ADR-004](ADR-004-sincronizacion-en-tiempo-real-concurrencia-y-camino-a-offline-first.md) |
| **ADR-005** | Arquitectura de presentación, navegación y gestión de estado | T0.5 | ADR-001, ADR-002 | Aprobado | [ADR-005](ADR-005-arquitectura-de-presentacion-navegacion-y-gestion-de-estado.md) |
| **ADR-006** | Modelo de acceso de *dogfooding* y preparación para autenticación (PH-7) | T0.6 | ADR-001, ADR-003 *(alineación)* | Aprobado | [ADR-006](ADR-006-modelo-de-acceso-de-dogfooding-y-preparacion-para-autenticacion.md) |
| **ADR-007** | Estrategia de pruebas (BDD, TDD) y guardrails de calidad | T0.7 | ADR-001, ADR-002 | Aprobado | [ADR-007](ADR-007-estrategia-de-pruebas-bdd-tdd-y-guardrails-de-calidad.md) |
| **ADR-008** | Entorno local, datos iniciales (*seed*) y distribución a dispositivos | T0.9 | ADR-002, ADR-003, ADR-006 | Aprobado | [ADR-008](ADR-008-entorno-local-datos-iniciales-y-distribucion-a-dispositivos.md) |
| **ADR-009** | Manejo de errores, validaciones y diagnóstico mínimo | T0.8 | ADR-001, ADR-002 | Aprobado | [ADR-009](ADR-009-manejo-de-errores-validaciones-y-diagnostico-minimo.md) |
| **ADR-010** | Estructura del repositorio y flujo de trabajo asistido con IA | T0.10 | ADR-001, ADR-002, ADR-007 | Aprobado | [ADR-010](ADR-010-estructura-del-repositorio-y-flujo-de-trabajo-asistido-con-ia.md) |
