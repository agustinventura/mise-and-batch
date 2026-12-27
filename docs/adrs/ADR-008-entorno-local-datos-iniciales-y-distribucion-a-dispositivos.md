# ADR-008: Entorno local, datos iniciales (seed) y distribución a dispositivos

- **Estado:** Aprobado
- **Fecha:** 2026-12-26
- **Tarea relacionada:** `T0.9` en [backlog.md](../slice-0/backlog.md)
- **Slice afectado:** Slice 0 (con impacto operativo en Slices 1–4)

## 1. Contexto

Con el stack Flutter/Dart 3 ([ADR-002](ADR-002-stack-tecnologico-y-plataforma-de-cliente.md)), el esquema PostgreSQL en Supabase ([ADR-003](ADR-003-persistencia-y-diseno-del-almacenamiento.md)), la sesión técnica silenciosa inyectada en compilación ([ADR-006](ADR-006-modelo-de-acceso-de-dogfooding-y-preparacion-para-autenticacion.md)) y la pirámide de pruebas de 4 niveles ([ADR-007](ADR-007-estrategia-de-pruebas-bdd-tdd-y-guardrails-de-calidad.md)) ya definidos, este ADR cierra la operativa reproducible de desarrollo local, integración continua (CI), carga inicial de datos (*seed*) y entrega del `.apk` a los dos móviles Android del hogar ([slice-0-definition.md](../product/slice-0-definition.md)).

La decisión parte de cuatro hechos verificados del entorno y del repositorio:

1. **Host Linux listo para herramientas declarativas:** la estación de desarrollo corre **Linux `x86_64`** y cuenta ya con **`mise` (`2026.12.15`)** y **`Docker` (`29.10.1`)** instalados y operativos.
2. **Restricción crítica de seguridad por repositorio público:** el repositorio `agustinventura/mise-and-batch` en GitHub es **público (`isPrivate: false`)**. Dado que el `.apk` de *dogfooding* (Slices 0–2) empaqueta `config/supabase-credentials.json` y `config/bootstrap.json` mediante `--dart-define-from-file` ([ADR-006](ADR-006-modelo-de-acceso-de-dogfooding-y-preparacion-para-autenticacion.md)), **publicar ese `.apk` en GitHub Releases o en artefactos de GitHub Actions expondría públicamente la credencial técnica del hogar**.
3. **Separación entre esquema y datos en dos entornos distintos:** local y CI requieren reinicios destructivos frecuentes (`supabase db reset`) con datos deterministas, mientras que Supabase Cloud aloja datos vivos del *dogfooding* en casa que jamás deben truncarse al reejecutar un *seed*.
4. **Actualizaciones sin perder el perfil local (`CU-01`):** durante el *dogfooding* se instalarán varias compilaciones en los 2 teléfonos Android; desinstalar la app entre versiones borraría el `MemberId` persistido en `shared_preferences` ([ADR-005](ADR-005-arquitectura-de-presentacion-navegacion-y-gestion-de-estado.md)) y la sesión cacheada.

## 2. Opciones evaluadas

### 2.1. Dimensión A: Entorno local reproducible en Linux y CI

| Criterio | A1: `mise.toml` + Docker + SDK/AVD Android local (Elegida) | A2: Instalaciones globales manuales sin fijar | A3: DevContainer completo para compilar y emular Android |
| --- | :---: | :---: | :---: |
| Versiones exactas (`flutter`, `java`, `supabase`) | **Sí** (declaradas en `mise.toml`) | No (deriva entre máquina local y CI) | Sí (fijadas en imagen Docker) |
| Aprovecha host Linux (`mise` + `Docker` ya presentes) | **Directo y sin sobrecoste** | Parcial y propenso a conflictos de JDK | No (duplica capas y penaliza I/O de Gradle) |
| Rendimiento KVM para Nivel 4 (`integration_test/`) y ADB | **Nativo en host y runner Linux** | Nativo pero manual | Fricción alta (passthrough KVM/USB anidado) |
| Velocidad del bucle TDD/IA (`< 5 s` en Niveles 1–2) | **Máxima** (ejecución nativa directa) | Máxima | Media (latencia de contenedor y volúmenes) |

- **Síntesis A:** **`A1`** aprovecha `mise` y `Docker` ya instalados en el host para fijar versiones exactas de CLI y JDK sin la fricción de USB/KVM ni la penalización de disco de un DevContainer Android (`A3`), evitando roturas de Gradle por versiones globales dispares (`A2`).

### 2.2. Dimensión B: Inicialización de datos (Seed local vs. Cloud)

| Criterio | B1: DDL puro + `seed.sql` local + script admin idempotente Cloud (Elegida) | B2: Insertar hogar semilla dentro de `supabase/migrations/` | B3: Carga manual en panel web de Supabase |
| --- | :---: | :---: | :---: |
| Reproducibilidad de `supabase db reset` en local y CI | **Total** (UUIDs y cuenta técnica deterministas) | Parcial (`auth.users` acoplado a migraciones) | Nula (no automatizable en CI) |
| Higiene de secretos y separación DDL / datos | **Alta** (0 emails/datos reales en `migrations/`) | **Mala** (mezcla datos de entorno con DDL) | Media (propenso a error humano en `app_metadata`) |
| Seguridad ante reejecución en Cloud con datos reales | **Idempotente y no destructiva** (*upsert* por UUID) | Riesgo de colisión o parches SQL ad-hoc | Riesgo de editar o borrar filas activas a mano |

- **Síntesis B:** **`B1`** mantiene `supabase/migrations/*.sql` 100 % libre de datos de entorno, automatiza local/CI con `supabase/seed.sql` y aprovisiona Cloud mediante un script administrativo idempotente y no destructivo.

### 2.3. Dimensión C: Firma y distribución del APK a los 2 móviles Android

| Criterio | C1: Keystore local persistente + `adb install -r` / LAN privada (Elegida) | C2: Firebase App Distribution | C3: GitHub Releases / Artifacts del repo | C4: Google Play Internal Testing |
| --- | :---: | :---: | :---: | :---: |
| Seguridad con repo público (`isPrivate: false`) y `bootstrap.json` | **Máxima** (el binario nunca sale de la red doméstica) | Alta (acceso restringido por invitación) | **Inaceptable** (expone secretos del hogar al público) | Alta (restringido a *testers*) |
| Conserva `shared_preferences` (`CU-01`) al actualizar | **Sí** (misma keystore permite *update in-place*) | Sí (si usa keystore fija) | N/A (descartada) | Sí (Play App Signing) |
| Fricción y setup para 2 móviles en la misma casa (YAGNI) | **Mínima** (segundos por USB, ADB Wi-Fi o LocalSend) | Media (proyecto Firebase, credenciales y plugin Gradle) | Baja pero insegura | **Muy alta** (cuenta, fichas, `.aab` y revisión) |
| Encaje para hogares externos remotos (Slices 1–4) | Limitado (requiere cercanía o envío manual privado) | **Excelente** (vía natural a partir del Slice 1) | Solo viable en Slice 3+ sin secretos en binario | Adecuado en Slice 3–4 |

- **Síntesis C:** **`C3`** queda prohibida por seguridad al ser público el repositorio. **`C2`** y **`C4`** añaden infraestructura externa innecesaria en el Slice 0 (YAGNI) para dos teléfonos presentes en el mismo hogar, aunque **`C2` (Firebase App Distribution)** queda identificada como evolución natural en el Slice 1 para hogares externos. **`C1`** ofrece seguridad total y latencia de segundos.

## 3. Decisión

Adoptamos **Opción A1 + Opción B1 + Opción C1**: fijar el toolchain con **`mise.toml`**, validar en **GitHub Actions CI en dos niveles aislados de Cloud**, separar **DDL puro** de **`supabase/seed.sql` (local/CI)** y **`scripts/seed_cloud_household.sh` (Cloud idempotente)**, y distribuir el `.apk` firmado con una **keystore persistente fuera de Git** exclusivamente por vía local privada (**`adb install -r` o LAN doméstica**).

```mermaid
flowchart LR
    MISE["mise.toml (flutter stable, java 21, supabase CLI)"]

    subgraph LocalCI["Entorno Local y GitHub Actions CI (Efímero)"]
        MIG["supabase/migrations/*.sql (DDL puro, 0 datos)"]
        SEED_L["supabase/seed.sql (UUIDs fijos + cuenta técnica local)"]
        CI1["Job 1 fast-verify: format + analyze + Niveles 1-2"]
        CI2["Job 2 integration-e2e: supabase start + Nivel 3 + Nivel 4 AVD KVM"]
    end

    subgraph Dogfood["Máquina Dev -> Dogfooding Privado en Casa"]
        SEED_C["scripts/seed_cloud_household.sh (SERVICE_ROLE_KEY efímera en RAM)"]
        CLOUD["Supabase Cloud (Upsert idempotente, 0 truncado)"]
        BUILD["flutter build apk + config/*.json + upload-keystore.jks"]
        PHONES["2 Móviles Android Casa (adb install -r / LAN privada)"]
    end

    MISE --> CI1
    MISE --> CI2
    MISE --> BUILD
    MIG --> SEED_L --> CI2
    MIG --> CLOUD
    SEED_C -->|"API Admin Auth + PostgREST"| CLOUD
    BUILD -->|"Actualiza in-place sin perder CU-01"| PHONES
```

### 3.1. Entorno local con mise, tubería CI en dos niveles y salud de Cloud

1. **Toolchain fijado en `mise.toml` (raíz del repositorio):**
   - Declara versiones exactas de `flutter` (canal `stable`), `java` (`temurin-21`, LTS compatible con Android Gradle Plugin y plugins Flutter) y `supabase` CLI, ejecutándose sobre `mise` y `Docker` ya instalados en Linux.
   - El host local aporta Android SDK (`platform-tools`, `build-tools`, imagen de sistema `x86_64` API 34+) y un AVD con aceleración KVM para `integration_test/` ([ADR-007](ADR-007-estrategia-de-pruebas-bdd-tdd-y-guardrails-de-calidad.md)).
2. **Tubería de GitHub Actions CI sobria y 100 % desconectada de Cloud:**
   - **Nivel rápido (`fast-verify`, en cada `push` y `pull_request`):** instala toolchain con `mise`, verifica `dart format --output=none --set-exit-if-changed .`, `dart analyze --fatal-infos --fatal-warnings` y `flutter test --exclude-tags integration` (Niveles 1–2 + reglas `G1`–`G5`). Sin Docker ni emulador.
   - **Nivel integración y E2E (`integration-e2e`, en `pull_request` y `push` a `main`):** levanta `supabase start` en el runner Linux, genera credenciales locales efímeras desde `supabase status`, ejecuta `flutter test --tags integration` (Nivel 3) y corre `flutter test integration_test/` (Nivel 4) sobre emulador Android con KVM habilitado.
   - **Guardrail de seguridad en CI:** GitHub Actions **no almacena secretos del proyecto Supabase Cloud de casa** y **tiene prohibido subir artefactos `.apk` compilados con credenciales reales**.
3. **Mitigación frente a pausa por inactividad en Supabase Cloud (Free Tier):**
   - Supabase Cloud pausa proyectos gratuitos tras **>7 días sin tráfico**. Durante las 2 semanas de *dogfooding* del Slice 0 el uso cotidiano evita la pausa de forma natural.
   - Como red operativa antes de salir al supermercado o tras parones entre slices, se incluye `scripts/check_cloud_health.sh` (ping ligero autenticado que confirma respuesta HTTP 200 de PostgREST/Auth en `< 2 s` usando `config/supabase-credentials.json`), recordando reactivar el proyecto en el panel de Supabase con antelación si estuvo inactivo más de una semana.

### 3.2. Separación estricta DDL vs. seed idempotente (Local y Cloud)

1. **Migraciones DDL puras (`supabase/migrations/*.sql`):** contienen únicamente estructura (las 7 tablas, `CHECK`, índices, *triggers*, `REPLICA IDENTITY FULL`, las 4 RPCs de [ADR-003](ADR-003-persistencia-y-diseno-del-almacenamiento.md) y políticas RLS de [ADR-006](ADR-006-modelo-de-acceso-de-dogfooding-y-preparacion-para-autenticacion.md)). **Cero `INSERT` de hogares, miembros o cuentas.**
2. **Seed local y CI (`supabase/seed.sql` + `scripts/setup_local_env.sh`):**
   - Ejecutado automáticamente en cada `supabase db reset`. Inserta con **UUIDs fijos de prueba** un hogar local (`Casa Local`), 2 filas en `public.members` (`1:N`) y la cuenta técnica local en `auth.users` / `auth.identities` con `raw_app_meta_data` conteniendo `{"household_id": "<uuid-local>"}`.
   - `scripts/setup_local_env.sh` extrae `API URL` y `anon key` de `supabase status` y genera `config/supabase-credentials.local.json` y `config/bootstrap.local.json` (ignorados por Git) listos para Nivel 3 y Nivel 4.
3. **Seed administrativo idempotente en Supabase Cloud (`scripts/seed_cloud_household.sh`):**
   - Se ejecuta **únicamente desde el terminal Linux del desarrollador**, leyendo `SUPABASE_SERVICE_ROLE_KEY` desde una variable de entorno efímera de sesión (`read -rsp` / `env`), **jamás persistida en `config/`, `.env` versionados ni código Dart**.
   - Invoca la API Admin de Supabase Auth para crear o actualizar la cuenta técnica del hogar estampando `app_metadata.household_id`, y ejecuta *upsert* idempotente por UUID fijo (`INSERT ... ON CONFLICT (id) DO NOTHING`) sobre `public.households` y los 2 `public.members` iniciales.
   - **Garantía no destructiva:** reejecutar el script sobre Cloud verifica o repara el hogar semilla y `app_metadata` **sin truncar ni modificar jamás** filas existentes en `recipes`, `recipe_ingredients`, `dish_assignments`, `dish_assignment_members` ni `shopping_list_items`.

### 3.3. Firma persistente y entrega privada a los 2 teléfonos Android

1. **Keystore dedicada de *dogfooding* fuera de Git:**
   - Se genera una única vez `config/upload-keystore.jks` referenciada por `config/key.properties` (ambos excluidos en `.gitignore`, con respaldo privado seguro fuera del repositorio).
   - `android/app/build.gradle` firma el build `release` con dicha keystore (y solo cae a *debug signing* en compilaciones locales de emulador/CI si `config/key.properties` no existe).
   - **Por qué es obligatoria:** Android exige idéntica firma criptográfica para actualizar un paquete instalado (`adb install -r`). Una firma fija permite instalar cada nueva versión *in-place* en segundos **conservando intactos `shared_preferences` (`MemberId` de `CU-01`) y la sesión persistida de Supabase**; si cada build cambiara de clave, obligaría a desinstalar la app (`INSTALL_FAILED_UPDATE_INCOMPATIBLE`) perdiendo el estado local del dispositivo.
2. **Compilación y canal de distribución doméstico:**
   - Compilación local mediante `scripts/build_dogfood_apk.sh`, que valida la existencia de `config/key.properties`, `config/supabase-credentials.json` y `config/bootstrap.json`, y ejecuta `flutter build apk --release` con ambos `--dart-define-from-file`.
   - Entrega directa a los 2 móviles Android en casa mediante **`adb install -r build/app/outputs/flutter-apk/app-release.apk`** (por cable USB o *ADB Wireless Debugging* en la Wi-Fi local) o transferencia directa en LAN doméstica (p. ej. LocalSend), sin subir el binario a ningún servidor público.

### 3.4. Límites de esta decisión

- La ubicación exacta de `config/`, `scripts/`, `supabase/` y `.github/workflows/` dentro del repositorio se consolida en [ADR-010](ADR-010-estructura-del-repositorio-y-flujo-de-trabajo-asistido-con-ia.md), y el contrato detallado de comandos se documenta en `docs/slice-0/tech-spec.md` (`T0.11`).
- No se configura todavía Firebase App Distribution ni firma/compilación iOS, diferidas al momento en que entren hogares externos.

## 4. Consecuencias

- **Positivas:**
  - Reproducibilidad exacta entre host Linux y GitHub Actions mediante `mise.toml` y `supabase db reset`, manteniendo Niveles 1–2 por debajo de `5 s`.
  - Riesgo cero de fuga de credenciales del hogar en un repositorio GitHub público (`isPrivate: false`), tanto en código como en binarios `.apk` y secretos de CI.
  - Iteración fluida en *dogfooding*: actualizar los 2 móviles de casa toma segundos y preserva el perfil activo (`CU-01`) y los datos reales del hogar en Cloud.
- **Negativas / riesgos asumidos:**
  - Pérdida de `config/upload-keystore.jks` obligaría a desinstalar y reinstalar la app una vez en los 2 móviles (reeligiendo perfil en `CU-01`).
  - La instalación por ADB o LAN local requiere presencia en la misma red o cable, por lo que no sirve para hogares externos remotos.
- **Mitigación:**
  - Guardar copia privada cifrada de `upload-keystore.jks` y `key.properties` en el gestor de contraseñas personal del autor y adoptar Firebase App Distribution en el Slice 1.

## 5. Impacto en Slices 1–4

| Slice | Nuevo reto operativo | Evolución prevista sobre esta base |
| --- | --- | --- |
| **Slice 1** | Entrega remota a 2 hogares piloto externos (3 hogares en total). | Reutilizar `scripts/seed_cloud_household.sh` parametrizado por hogar (`config/bootstrap-<hogar>.json`) e incorporar **Firebase App Distribution** (acceso privado por invitación) reutilizando la misma `upload-keystore.jks`; habilitar target iOS si algún hogar piloto usa iPhone. |
| **Slice 2** | *Offline-First* con SQLite/Drift (`PH-9`). | Conservar la misma `upload-keystore.jks` resulta aún más crítico para que las actualizaciones de la app preserven la base de datos SQLite local y su cola pendiente sin pérdida de datos. |
| **Slice 3** | *Magic Links* (`PH-7`) y retirada de cuenta técnica. | Desaparece `config/bootstrap.json` del binario ([ADR-006](ADR-006-modelo-de-acceso-de-dogfooding-y-preparacion-para-autenticacion.md)); el `.apk`/`.ipa` pasa a ser un binario único multi-hogar solo con `SUPABASE_URL` y `SUPABASE_ANON_KEY`, apto para TestFlight / canales beta estándar. |
| **Slice 4** | Operación estable en 10–100 hogares. | Transición opcional a Google Play Testing / TestFlight manteniendo `mise.toml`, la pirámide CI en GitHub Actions y migraciones SQL aditivas. |

## 6. Criterios de verificación

El cumplimiento de este ADR se comprobará en `docs/slice-0/tech-spec.md` (`T0.11`) y en el *scaffolding* (`T0.12`):

1. **Toolchain declarativo operativo:** `mise install` en la raíz deja disponibles las versiones fijadas de `flutter`, `java` (21) y `supabase`, y `supabase db reset` levanta las 7 tablas + `supabase/seed.sql` sin pasos manuales.
2. **Separación DDL / Seed e idempotencia:** `supabase/migrations/` no contiene `INSERT` de hogares ni cuentas; ejecutar dos veces el *seed* local o `scripts/seed_cloud_household.sh` no duplica miembros ni altera recetas, asignaciones o ítems de compra existentes.
3. **Aislamiento de secretos y artefactos en repo público:** `.gitignore` excluye `config/*.json` (salvo `*.example.json`), `config/*.jks` y `config/key.properties`; ningún workflow de `.github/workflows/` referencia secretos de Supabase Cloud ni ejecuta `upload-artifact` / *release* de `.apk` con credenciales inyectadas.
4. **Tubería CI en dos niveles en verde:** `fast-verify` ejecuta formato, análisis estático y Niveles 1–2, mientras `integration-e2e` supera Nivel 3 y Nivel 4 (`integration_test/`) contra `supabase start` efímero.
5. **Actualización *in-place* verificada en Android:** instalar una segunda compilación firmada con `adb install -r` sobre un teléfono con perfil ya elegido en `CU-01` actualiza el binario conservando el `MemberId` recordado en `shared_preferences`.
