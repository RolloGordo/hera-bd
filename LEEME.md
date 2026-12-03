# HERA — Base de datos integrada `hera_erp` (M1 + M2 + M3)

**Human Enterprise Resource Assistant** · Corporación Norandina S.A.C. · Proyecto NOR-TD-2026-04
Curso: Sistemas de Información Integrados — UPAO · Equipos F, G y B

| Esquema | Equipo | Contenido | Tablas | Vistas |
|---|---|---|:---:|:---:|
| `hera_core` | F (núcleo de plataforma) | Usuarios, roles, permisos, auditoría particionada, decisiones de IA, notificaciones y eventos de integración | 10 (+3 particiones) | 0 |
| `hera_m1` | **G** | Atracción y vinculación del talento: requisición, vacante, candidato, postulación (IA1/IA2), entrevistas, oferta e ingreso | 18 | 2 |
| `hera_m2` | F | Núcleo de personal, estructura y tiempo (fuente única de verdad) | 24 (+6 particiones) | 2 |
| `hera_m3` | B | Desarrollo del talento, desempeño y aprendizaje | 32 | 4 |

Ningún esquema tiene claves foráneas hacia otro (**ADR-02**): las referencias cruzadas son columnas documentadas con `COMMENT ON COLUMN` y la integración se hace por **contratos**:

| Contrato | Origen → Destino | Mecanismo |
|---|---|---|
| 1 · Directorio de colaboradores | `hera_m2.v_empleado_activo` → `hera_m3.empleado_ref` | Réplica idempotente (`hera_m3.sp_sincronizar_empleado_ref`) |
| 2 · Certificaciones | `hera_m3.evento_saliente` → `hera_core.evento_integracion` → `hera_m2.documento_expediente` | Bandeja de salida (outbox) |
| 3 · Posiciones y bandas salariales | `hera_m2.posicion` + `puesto` + `banda_salarial` → `hera_m1.posicion_ref` | Réplica idempotente (`hera_m1.sp_sincronizar_posicion_ref`) |
| 4 · Contratación finalizada | `hera_m1.evento_saliente` → `hera_core.evento_integracion` → `hera_m2.persona`, `empleado`, `contrato`, `asignacion_turno` | Outbox (`hera_m1.sp_publicar_eventos` y `hera_core.sp_entregar_contrataciones_m2`); luego el Contrato 1 lleva al nuevo colaborador a M3 |

## Estructura del repositorio

```
scripts_bd/
├── 0_neon/                              Solo para el gestor en la nube (Neon)
│   └── hera_00b_preparacion_neon.sql
├── 1_script_base_de_datos/              Script de creación de la base de datos
│   ├── hera_00_roles_y_bd.sql
│   ├── hera_01_ddl.sql
│   └── hera_02_privilegios.sql
├── 2_script_poblacion/                  Script de población (datos semilla y contratos)
│   └── hera_03_semilla_y_contratos.sql
├── 3_script_procedimiento_poblacion/    Script con los procedimientos de población
│   └── hera_06_procedimiento_poblacion.sql
└── 4_pruebas_y_consultas/
    ├── hera_04_pruebas_contratos.sql
    ├── hera_05_consultas_m3_tablas.sql
    └── hera_07_consultas_m1_tablas.sql
versiones_previas/
└── equipo_g_m1_s09/                     Esquema de M1 independiente (avance S09)
```

## Orden de ejecución

### Opción A · Servidor local (PostgreSQL 16 o superior, pgAdmin 4 o `psql`)

| Orden | Archivo | Base donde conectar | Qué hace |
|:---:|---|---|---|
| 0 | `hera_00_roles_y_bd.sql` | `postgres` | Crea los roles (`hera_migracion`, `hera_core_app`, `hera_m1_app`, `hera_m2_app`, `hera_m3_app`, `hera_lectura`) y la base `hera_erp`. |
| 1 | `hera_01_ddl.sql` | `hera_erp` | Extensiones, esquemas, tipos `ENUM`, tablas, particiones, restricciones, índices, disparadores, vistas y procedimientos de los contratos. |
| 2 | `hera_02_privilegios.sql` | `hera_erp` | Aislamiento ADR-02: cada servicio solo opera en su esquema; `hera_lectura` solo lee. |
| 3 | `hera_03_semilla_y_contratos.sql` | `hera_erp` | Datos sintéticos de los tres macromódulos y ejecución de los contratos 1 a 4. |
| 4 | `hera_06_procedimiento_poblacion.sql` | `hera_erp` | Crea los procedimientos de población masiva y el orquestador. Luego: `CALL hera_core.sp_poblar_hera(200, 10, 6);` |
| 5 | `hera_04_pruebas_contratos.sql` | `hera_erp` | Verifica contratos, aislamiento de roles y reglas de negocio (ver la pestaña *Messages*). |
| 6 | `hera_05_consultas_m3_tablas.sql` y `hera_07_consultas_m1_tablas.sql` | `hera_erp` | Consultas cortas para revisar cada tabla de M3 y de M1. |

### Opción B · Neon (PostgreSQL 18 en la nube) — despliegue entregado

En Neon no existe superusuario; el dueño del proyecto es `neondb_owner`.

1. SQL Editor, base **`neondb`**: ejecutar `hera_00_roles_y_bd.sql` hasta antes de `CREATE DATABASE`; luego ejecutar el `CREATE DATABASE hera_erp ...` solo (no admite ir dentro de un bloque).
2. Base **`hera_erp`**: ejecutar `0_neon/hera_00b_preparacion_neon.sql` (instala las extensiones).
3. Base **`hera_erp`**: ejecutar `hera_01`, `hera_02`, `hera_03` y `hera_06`, cada uno con la línea `SET ROLE hera_migracion;` al inicio, para que todos los objetos queden a nombre de `hera_migracion`.
4. `SET ROLE hera_migracion; CALL hera_core.sp_poblar_hera(200, 10, 6);`
5. Ejecutar `hera_04`, `hera_05` y `hera_07`.

## Procedimientos de población (`hera_06`)

| Procedimiento | Esquema | Qué genera |
|---|---|---|
| `sp_poblar_personal(p_cantidad, p_dias_marcacion, p_semilla)` | `hera_m2` | Personas (documento cifrado), posiciones, empleados, contratos dentro de la banda, turnos, saldos de vacaciones, marcaciones y algunas posiciones vacantes para M1. |
| `sp_sincronizar_empleado_ref()` | `hera_m3` | Contrato 1: réplica idempotente del directorio activo de M2, primero sin jefe y luego con la jefatura. |
| `sp_poblar_ciclo_evaluacion(p_nombre, p_empresa_id, p_apertura, p_cierre)` | `hera_m3` | Ciclo de 180 grados: participantes (excluye a quien no cumple la antigüedad), evaluaciones, respuestas, resultados y brechas. |
| `sp_poblar_reclutamiento(p_candidatos_por_vacante, p_fecha_base, p_semilla)` | `hera_m1` | Por cada posición disponible: requisición, vacante, etapas, difusión, candidatos con consentimiento, postulaciones con puntaje IA2 trazado en `hera_core`, entrevista y panel, oferta dentro de la banda, aprobaciones, aceptación y documentos; la contratación viaja a M2 por el Contrato 4. |
| `sp_poblar_hera(p_empleados, p_dias_marcacion, p_candidatos_por_vacante)` | `hera_core` | Orquestador: ejecuta todo en orden y muestra el conteo por tabla. |

Resultado de `CALL hera_core.sp_poblar_hera(200, 10, 6);` sobre una base recién creada (Neon, 03/12/2026):

| Tabla | Filas |
|---|---:|
| `hera_m2.empleado` / `hera_m2.contrato` | 218 / 218 |
| `hera_m2.registro_marcacion` | 4 002 |
| `hera_m3.empleado_ref` | 218 (paridad con M2) |
| `hera_m3.evaluacion` / `respuesta_evaluacion` / `brecha_competencia` | 290 / 1 450 / 725 |
| `hera_m1.vacante` / `candidato` / `postulacion` / `oferta_laboral` | 11 / 57 / 57 / 10 |
| `hera_core.evento_integracion` | 11 (1 certificación + 10 contrataciones) |

El procedimiento puede ejecutarse varias veces: los códigos continúan la numeración y los datos nuevos respetan todas las reglas.

## Seguridad

- Los datos son **sintéticos** (ISO/IEC 27001, control 8.33). Documentos y remuneraciones van cifrados con `pgcrypto`; la clave de demostración del script no debe usarse en producción.
- Las contraseñas `cambiar_en_despliegue` del script 0 se reemplazan en cada despliegue con `ALTER ROLE ... PASSWORD`. Las del despliegue en Neon **no están en este repositorio**.
