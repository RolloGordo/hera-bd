-- =============================================================================
--  HERA — Human Enterprise Resource Assistant (BD Integrada M1 + M2 + M3)
--  Base de datos: hera_erp  ·  PostgreSQL 16 o superior (local)
--  Corporacion Norandina S.A.C.  ·  Proyecto NOR-TD-2026-04
--
--  Integra en una sola base desacoplada bajo ADR-02:
--    * hera_core : Nucleo de plataforma (10 tablas + 3 particiones)
--    * hera_m2   : Nucleo de Personal, Estructura y Tiempo — Equipo F (24 tablas + 6 particiones)
--    * hera_m3   : Desarrollo del Talento, Desempeno y Aprendizaje v2.0 — Equipo B (32 tablas)
--    * hera_m1   : Atraccion y Vinculacion del Talento v2.0 — Equipo G (18 tablas, al final del archivo)
--
--  NOTA: Sin claves foraneas fisicas entre esquemas (ADR-02).
--        Compatible con pgAdmin 4 Query Tool y con psql (sin metacomandos \).
-- =============================================================================

SET client_min_messages = warning;

-- =============================================================================
--  1. EXTENSIONES Y ESQUEMAS
-- =============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;    -- cifrado, gen_random_uuid(), gen_random_bytes()
CREATE EXTENSION IF NOT EXISTS btree_gist;  -- restricciones EXCLUDE USING gist
CREATE EXTENSION IF NOT EXISTS pg_trgm;     -- busqueda por similitud
CREATE EXTENSION IF NOT EXISTS unaccent;    -- normalizacion de tildes

CREATE SCHEMA IF NOT EXISTS hera_core;
CREATE SCHEMA IF NOT EXISTS hera_m2;
CREATE SCHEMA IF NOT EXISTS hera_m3;

COMMENT ON SCHEMA hera_core IS 'Nucleo de Plataforma: identidad, autorizacion, auditoria y mensajeria.';
COMMENT ON SCHEMA hera_m2   IS 'M2 Nucleo de Personal, Estructura y Tiempo. Equipo F. Fuente de verdad.';
COMMENT ON SCHEMA hera_m3   IS 'M3 Desarrollo del Talento, Desempeno y Aprendizaje (v2.0). Equipo B.';

-- Se retira la creacion libre en public, manteniendo USAGE para extensiones (unaccent, pgcrypto)
REVOKE CREATE ON SCHEMA public FROM PUBLIC;

-- =============================================================================
--  2. FUNCION COMUN DE AUDITORIA DE ACTUALIZACION
-- =============================================================================

CREATE OR REPLACE FUNCTION hera_core.fn_marcar_actualizacion()
RETURNS trigger AS $$
BEGIN
    NEW.actualizado_en := now();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

COMMENT ON FUNCTION hera_core.fn_marcar_actualizacion() IS
    'Disparador comun. Actualiza actualizado_en en tablas transaccionales.';

-- =============================================================================
--  3. TIPOS ENUMERADOS (hera_core y hera_m2)
-- =============================================================================

-- ---- hera_core -------------------------------------------------------------
CREATE TYPE hera_core.tipo_usuario        AS ENUM ('INTERNO','CANDIDATO','SERVICIO');
CREATE TYPE hera_core.estado_usuario      AS ENUM ('ACTIVO','BLOQUEADO','INACTIVO');
CREATE TYPE hera_core.accion_permiso      AS ENUM ('LEER','CREAR','ACTUALIZAR','APROBAR','ELIMINAR','EXPORTAR');
CREATE TYPE hera_core.tipo_ambito         AS ENUM ('PROPIO','JERARQUICO','ORGANIZACIONAL','GLOBAL');
CREATE TYPE hera_core.accion_auditoria    AS ENUM ('ACCESO','ALTA','MODIFICACION','BAJA','AUTENTICACION_FALLIDA','CAMBIO_PERMISOS');
CREATE TYPE hera_core.componente_ia       AS ENUM ('IA1','IA2','IA3','IA4');
CREATE TYPE hera_core.resultado_decision  AS ENUM ('PENDIENTE','ACEPTADA','DESESTIMADA');
CREATE TYPE hera_core.canal_notificacion  AS ENUM ('CORREO','EN_APP');
CREATE TYPE hera_core.estado_notificacion AS ENUM ('PENDIENTE','ENVIADA','LEIDA','FALLIDA');
CREATE TYPE hera_core.estado_evento       AS ENUM ('PUBLICADO','CONSUMIDO','FALLIDO');


-- ---- hera_m2 ---------------------------------------------------------------
CREATE TYPE hera_m2.tipo_documento_persona    AS ENUM ('DNI','CARNE_EXTRANJERIA','PASAPORTE');
CREATE TYPE hera_m2.parentesco                AS ENUM ('CONYUGE','CONVIVIENTE','HIJO','PADRE','MADRE','OTRO');
CREATE TYPE hera_m2.estado_posicion           AS ENUM ('PRESUPUESTADA','VACANTE','OCUPADA','CONGELADA','SUPRIMIDA');
CREATE TYPE hera_m2.estado_empleado           AS ENUM ('ACTIVO','SUSPENDIDO','CESADO');
CREATE TYPE hera_m2.tipo_movimiento           AS ENUM ('PROMOCION','TRANSFERENCIA','SUSPENSION','CESE');
CREATE TYPE hera_m2.tipo_turno                AS ENUM ('FIJO','ROTATIVO','PARTIDO');
CREATE TYPE hera_m2.tipo_sede                 AS ENUM ('PLANTA','FUNDO','TIENDA','OFICINA');
CREATE TYPE hera_m2.origen_marcacion          AS ENUM ('TERMINAL_SEDE','APP_MOVIL','REGULARIZACION');
CREATE TYPE hera_m2.movimiento_marcacion      AS ENUM ('ENTRADA','SALIDA','INICIO_REFRIGERIO','FIN_REFRIGERIO');
CREATE TYPE hera_m2.tipo_incidencia           AS ENUM ('FUERA_DE_TURNO','FUERA_DE_GEOCERCA','MARCACION_DUPLICADA','MARCACION_FALTANTE');
CREATE TYPE hera_m2.estado_incidencia         AS ENUM ('ABIERTA','REGULARIZADA','DESESTIMADA');
CREATE TYPE hera_m2.estado_solicitud_ausencia AS ENUM ('REGISTRADA','VALIDADA','APROBADA','RECHAZADA','ANULADA');
CREATE TYPE hera_m2.clasificacion_dato        AS ENUM ('SENSIBLE','INTERNO','PUBLICO_INTERNO');


--  5. ESQUEMA hera_core  —  Nucleo de Plataforma (10 tablas)
-- =============================================================================

CREATE TABLE hera_core.usuario (
    usuario_id             uuid                     PRIMARY KEY DEFAULT gen_random_uuid(),
    persona_id             uuid,
    nombre_usuario         varchar(60)              NOT NULL,
    credencial_hash        varchar(255)             NOT NULL,
    tipo                   hera_core.tipo_usuario   NOT NULL,
    estado                 hera_core.estado_usuario NOT NULL DEFAULT 'ACTIVO',
    segundo_factor_activo  boolean                  NOT NULL DEFAULT false,
    intentos_fallidos      integer                  NOT NULL DEFAULT 0,
    ultimo_acceso_en       timestamptz,
    creado_en              timestamptz              NOT NULL DEFAULT now(),
    creado_por             uuid                     NOT NULL,
    actualizado_en         timestamptz,
    actualizado_por        uuid,
    activo                 boolean                  NOT NULL DEFAULT true,
    CONSTRAINT uq_usuario_nombre  UNIQUE (nombre_usuario),
    CONSTRAINT ck_usuario_intentos CHECK (intentos_fallidos >= 0)
);

CREATE TABLE hera_core.rol (
    rol_id          uuid         PRIMARY KEY DEFAULT gen_random_uuid(),
    codigo          varchar(40)  NOT NULL,
    nombre          varchar(80)  NOT NULL,
    descripcion     varchar(255),
    es_sistema      boolean      NOT NULL DEFAULT false,
    creado_en       timestamptz  NOT NULL DEFAULT now(),
    creado_por      uuid         NOT NULL,
    actualizado_en  timestamptz,
    actualizado_por uuid,
    activo          boolean      NOT NULL DEFAULT true,
    CONSTRAINT uq_rol_codigo UNIQUE (codigo)
);

CREATE TABLE hera_core.permiso (
    permiso_id      uuid                     PRIMARY KEY DEFAULT gen_random_uuid(),
    recurso         varchar(60)              NOT NULL,
    accion          hera_core.accion_permiso NOT NULL,
    descripcion     varchar(255),
    creado_en       timestamptz              NOT NULL DEFAULT now(),
    actualizado_en  timestamptz,
    CONSTRAINT uq_permiso_recurso_accion UNIQUE (recurso, accion)
);

CREATE TABLE hera_core.rol_permiso (
    rol_permiso_id uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    rol_id         uuid        NOT NULL,
    permiso_id     uuid        NOT NULL,
    creado_en      timestamptz NOT NULL DEFAULT now(),
    creado_por     uuid        NOT NULL,
    CONSTRAINT fk_rol_permiso_rol_id     FOREIGN KEY (rol_id)     REFERENCES hera_core.rol (rol_id)         ON DELETE CASCADE  ON UPDATE RESTRICT,
    CONSTRAINT fk_rol_permiso_permiso_id FOREIGN KEY (permiso_id) REFERENCES hera_core.permiso (permiso_id) ON DELETE CASCADE  ON UPDATE RESTRICT,
    CONSTRAINT uq_rol_permiso UNIQUE (rol_id, permiso_id)
);

CREATE TABLE hera_core.ambito_acceso (
    ambito_id       uuid                   PRIMARY KEY DEFAULT gen_random_uuid(),
    tipo            hera_core.tipo_ambito  NOT NULL,
    alcance         jsonb,
    profundidad     integer,
    descripcion     varchar(120),
    creado_en       timestamptz            NOT NULL DEFAULT now(),
    creado_por      uuid                   NOT NULL,
    actualizado_en  timestamptz,
    actualizado_por uuid,
    activo          boolean                NOT NULL DEFAULT true,
    CONSTRAINT ck_ambito_alcance
        CHECK ((tipo = 'ORGANIZACIONAL' AND alcance IS NOT NULL)
            OR (tipo <> 'ORGANIZACIONAL')),
    CONSTRAINT ck_ambito_profundidad
        CHECK (profundidad IS NULL OR (tipo = 'JERARQUICO' AND profundidad > 0))
);

CREATE TABLE hera_core.usuario_rol (
    usuario_rol_id  uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    usuario_id      uuid        NOT NULL,
    rol_id          uuid        NOT NULL,
    ambito_id       uuid        NOT NULL,
    vigente_desde   date        NOT NULL,
    vigente_hasta   date,
    creado_en       timestamptz NOT NULL DEFAULT now(),
    creado_por      uuid        NOT NULL,
    actualizado_en  timestamptz,
    actualizado_por uuid,
    activo          boolean     NOT NULL DEFAULT true,
    CONSTRAINT fk_usuario_rol_usuario_id FOREIGN KEY (usuario_id) REFERENCES hera_core.usuario (usuario_id)      ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_usuario_rol_rol_id     FOREIGN KEY (rol_id)     REFERENCES hera_core.rol (rol_id)              ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_usuario_rol_ambito_id  FOREIGN KEY (ambito_id)  REFERENCES hera_core.ambito_acceso (ambito_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT ck_usuario_rol_vigencia CHECK (vigente_hasta IS NULL OR vigente_hasta > vigente_desde)
);

-- Tabla particionada por rango de fecha (E6, capitulo 10).
-- La clave principal DEBE incluir la columna de particion: exigencia del motor.
CREATE TABLE hera_core.registro_auditoria (
    auditoria_id     uuid                        NOT NULL DEFAULT gen_random_uuid(),
    usuario_id       uuid                        NOT NULL,
    accion           hera_core.accion_auditoria  NOT NULL,
    esquema          varchar(20)                 NOT NULL,
    entidad          varchar(60)                 NOT NULL,
    entidad_id       uuid,
    valores_previos  jsonb,
    direccion_origen varchar(45),
    fecha_hora       timestamptz                 NOT NULL DEFAULT now(),
    CONSTRAINT pk_registro_auditoria PRIMARY KEY (auditoria_id, fecha_hora)
) PARTITION BY RANGE (fecha_hora);

CREATE TABLE hera_core.decision_asistida (
    decision_id      uuid                          NOT NULL DEFAULT gen_random_uuid(),
    componente       hera_core.componente_ia       NOT NULL,
    proveedor        varchar(60)                   NOT NULL,
    version_servicio varchar(40)                   NOT NULL,
    esquema          varchar(20)                   NOT NULL,
    entidad          varchar(60)                   NOT NULL,
    entidad_id       uuid                          NOT NULL,
    entrada_resumen  jsonb                         NOT NULL,
    resultado        jsonb                         NOT NULL,
    uso_alternativa  boolean                       NOT NULL DEFAULT false,
    decidido_por     uuid,
    decision         hera_core.resultado_decision  NOT NULL DEFAULT 'PENDIENTE',
    decidido_en      timestamptz,
    fecha_hora       timestamptz                   NOT NULL DEFAULT now(),
    CONSTRAINT pk_decision_asistida PRIMARY KEY (decision_id),
    CONSTRAINT ck_decision_coherencia
        CHECK ((decision = 'PENDIENTE' AND decidido_por IS NULL)
            OR (decision <> 'PENDIENTE' AND decidido_por IS NOT NULL))
);

CREATE TABLE hera_core.notificacion (
    notificacion_id uuid                           PRIMARY KEY DEFAULT gen_random_uuid(),
    usuario_id      uuid                           NOT NULL,
    canal           hera_core.canal_notificacion   NOT NULL,
    asunto          varchar(150)                   NOT NULL,
    cuerpo          text                           NOT NULL,
    estado          hera_core.estado_notificacion  NOT NULL DEFAULT 'PENDIENTE',
    intentos        integer                        NOT NULL DEFAULT 0,
    enviado_en      timestamptz,
    leido_en        timestamptz,
    creado_en       timestamptz                    NOT NULL DEFAULT now(),
    CONSTRAINT fk_notificacion_usuario_id FOREIGN KEY (usuario_id) REFERENCES hera_core.usuario (usuario_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT ck_notificacion_intentos CHECK (intentos >= 0)
);

CREATE TABLE hera_core.evento_integracion (
    evento_id      uuid                      PRIMARY KEY DEFAULT gen_random_uuid(),
    tipo           varchar(80)               NOT NULL,
    esquema_origen varchar(20)               NOT NULL,
    entidad_id     uuid                      NOT NULL,
    contenido      jsonb                     NOT NULL,
    estado         hera_core.estado_evento   NOT NULL DEFAULT 'PUBLICADO',
    intentos       integer                   NOT NULL DEFAULT 0,
    publicado_en   timestamptz               NOT NULL DEFAULT now(),
    consumido_en   timestamptz,
    CONSTRAINT ck_evento_intentos CHECK (intentos >= 0)
);

-- =============================================================================

--  6. ESQUEMA hera_m2  —  Nucleo de Personal, Estructura y Tiempo
--     23 entidades del modelo + 1 tabla de catalogo (modalidad_contrato).
--     Se crea antes que m1 y m3 porque es la fuente de verdad del sistema.
-- =============================================================================

-- ---- 6.1 Catalogo de negocio ampliable (E6, apartado 5.2) -------------------
CREATE TABLE hera_m2.modalidad_contrato (
    modalidad_contrato_id uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    codigo                varchar(20) NOT NULL,
    nombre                varchar(80) NOT NULL,
    requiere_fecha_fin    boolean     NOT NULL DEFAULT true,
    base_legal            varchar(120),
    orden                 integer     NOT NULL DEFAULT 0,
    creado_en             timestamptz NOT NULL DEFAULT now(),
    actualizado_en        timestamptz,
    activo                boolean     NOT NULL DEFAULT true,
    CONSTRAINT uq_modalidad_contrato_codigo UNIQUE (codigo)
);

-- ---- 6.2 Estructura organizacional -----------------------------------------
CREATE TABLE hera_m2.empresa (
    empresa_id       uuid         PRIMARY KEY DEFAULT gen_random_uuid(),
    razon_social     varchar(150) NOT NULL,
    nombre_comercial varchar(100),
    ruc              varchar(11)  NOT NULL,
    domicilio_fiscal varchar(255) NOT NULL,
    creado_en        timestamptz  NOT NULL DEFAULT now(),
    creado_por       uuid         NOT NULL,
    actualizado_en   timestamptz,
    actualizado_por  uuid,
    activo           boolean      NOT NULL DEFAULT true,
    CONSTRAINT uq_empresa_ruc UNIQUE (ruc),
    CONSTRAINT ck_empresa_ruc CHECK (ruc ~ '^[0-9]{11}$')
);

CREATE TABLE hera_m2.sede (
    sede_id               uuid                PRIMARY KEY DEFAULT gen_random_uuid(),
    empresa_id            uuid                NOT NULL,
    codigo                varchar(20)         NOT NULL,
    nombre                varchar(100)        NOT NULL,
    tipo                  hera_m2.tipo_sede   NOT NULL,
    ciudad                varchar(80)         NOT NULL,
    direccion             varchar(255),
    latitud               numeric(9,6),
    longitud              numeric(9,6),
    radio_geocerca_metros integer,
    creado_en             timestamptz         NOT NULL DEFAULT now(),
    creado_por            uuid                NOT NULL,
    actualizado_en        timestamptz,
    actualizado_por       uuid,
    activo                boolean             NOT NULL DEFAULT true,
    CONSTRAINT fk_sede_empresa_id FOREIGN KEY (empresa_id) REFERENCES hera_m2.empresa (empresa_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT uq_sede_empresa_codigo UNIQUE (empresa_id, codigo),
    CONSTRAINT ck_sede_geocerca CHECK (radio_geocerca_metros IS NULL OR radio_geocerca_metros > 0)
);

CREATE TABLE hera_m2.centro_costo (
    centro_costo_id uuid         PRIMARY KEY DEFAULT gen_random_uuid(),
    empresa_id      uuid         NOT NULL,
    codigo          varchar(20)  NOT NULL,
    nombre          varchar(100) NOT NULL,
    creado_en       timestamptz  NOT NULL DEFAULT now(),
    creado_por      uuid         NOT NULL,
    actualizado_en  timestamptz,
    actualizado_por uuid,
    activo          boolean      NOT NULL DEFAULT true,
    CONSTRAINT fk_centro_costo_empresa_id FOREIGN KEY (empresa_id) REFERENCES hera_m2.empresa (empresa_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT uq_centro_costo_empresa_codigo UNIQUE (empresa_id, codigo)
);

CREATE TABLE hera_m2.departamento (
    departamento_id       uuid         PRIMARY KEY DEFAULT gen_random_uuid(),
    empresa_id            uuid         NOT NULL,
    departamento_padre_id uuid,
    codigo                varchar(20)  NOT NULL,
    nombre                varchar(100) NOT NULL,
    nivel                 integer      NOT NULL DEFAULT 0,
    creado_en             timestamptz  NOT NULL DEFAULT now(),
    creado_por            uuid         NOT NULL,
    actualizado_en        timestamptz,
    actualizado_por       uuid,
    activo                boolean      NOT NULL DEFAULT true,
    CONSTRAINT fk_departamento_empresa_id FOREIGN KEY (empresa_id)            REFERENCES hera_m2.empresa (empresa_id)           ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_departamento_padre_id   FOREIGN KEY (departamento_padre_id) REFERENCES hera_m2.departamento (departamento_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT uq_departamento_empresa_codigo UNIQUE (empresa_id, codigo),
    CONSTRAINT ck_departamento_nivel CHECK (nivel >= 0),
    CONSTRAINT ck_departamento_no_autopadre CHECK (departamento_padre_id IS NULL OR departamento_padre_id <> departamento_id)
);

CREATE TABLE hera_m2.puesto (
    puesto_id       uuid         PRIMARY KEY DEFAULT gen_random_uuid(),
    codigo          varchar(20)  NOT NULL,
    nombre          varchar(100) NOT NULL,
    familia         varchar(60)  NOT NULL,
    nivel           integer      NOT NULL,
    descripcion     text,
    creado_en       timestamptz  NOT NULL DEFAULT now(),
    creado_por      uuid         NOT NULL,
    actualizado_en  timestamptz,
    actualizado_por uuid,
    activo          boolean      NOT NULL DEFAULT true,
    CONSTRAINT uq_puesto_codigo UNIQUE (codigo),
    CONSTRAINT ck_puesto_nivel CHECK (nivel > 0)
);

CREATE TABLE hera_m2.banda_salarial (
    banda_id        uuid           PRIMARY KEY DEFAULT gen_random_uuid(),
    puesto_id       uuid           NOT NULL,
    minimo          numeric(10,2)  NOT NULL,
    maximo          numeric(10,2)  NOT NULL,
    moneda          varchar(3)     NOT NULL DEFAULT 'PEN',
    vigente_desde   date           NOT NULL,
    vigente_hasta   date,
    creado_en       timestamptz    NOT NULL DEFAULT now(),
    creado_por      uuid           NOT NULL,
    actualizado_en  timestamptz,
    actualizado_por uuid,
    activo          boolean        NOT NULL DEFAULT true,
    CONSTRAINT fk_banda_salarial_puesto_id FOREIGN KEY (puesto_id) REFERENCES hera_m2.puesto (puesto_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT ck_banda_salarial_rango    CHECK (maximo >= minimo AND minimo >= 0),
    CONSTRAINT ck_banda_salarial_vigencia CHECK (vigente_hasta IS NULL OR vigente_hasta > vigente_desde)
);

CREATE TABLE hera_m2.posicion (
    posicion_id             uuid                     PRIMARY KEY DEFAULT gen_random_uuid(),
    puesto_id               uuid                     NOT NULL,
    departamento_id         uuid                     NOT NULL,
    centro_costo_id         uuid                     NOT NULL,
    sede_id                 uuid                     NOT NULL,
    reporta_a_posicion_id   uuid,
    codigo                  varchar(20)              NOT NULL,
    estado                  hera_m2.estado_posicion  NOT NULL DEFAULT 'PRESUPUESTADA',
    presupuestada_desde     date                     NOT NULL,
    creado_en               timestamptz              NOT NULL DEFAULT now(),
    creado_por              uuid                     NOT NULL,
    actualizado_en          timestamptz,
    actualizado_por         uuid,
    activo                  boolean                  NOT NULL DEFAULT true,
    CONSTRAINT fk_posicion_puesto_id       FOREIGN KEY (puesto_id)             REFERENCES hera_m2.puesto (puesto_id)             ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_posicion_departamento_id FOREIGN KEY (departamento_id)       REFERENCES hera_m2.departamento (departamento_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_posicion_centro_costo_id FOREIGN KEY (centro_costo_id)       REFERENCES hera_m2.centro_costo (centro_costo_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_posicion_sede_id         FOREIGN KEY (sede_id)               REFERENCES hera_m2.sede (sede_id)                 ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_posicion_reporta_a       FOREIGN KEY (reporta_a_posicion_id) REFERENCES hera_m2.posicion (posicion_id)         ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT uq_posicion_codigo UNIQUE (codigo),
    CONSTRAINT ck_posicion_no_autoreporte CHECK (reporta_a_posicion_id IS NULL OR reporta_a_posicion_id <> posicion_id)
);

-- ---- 6.3 Personal -----------------------------------------------------------
CREATE TABLE hera_m2.persona (
    persona_id            uuid                             PRIMARY KEY DEFAULT gen_random_uuid(),
    tipo_documento        hera_m2.tipo_documento_persona   NOT NULL,
    numero_documento_cif  bytea                            NOT NULL,
    numero_documento_hash varchar(64)                      NOT NULL,
    nombres               varchar(80)                      NOT NULL,
    apellido_paterno      varchar(60)                      NOT NULL,
    apellido_materno      varchar(60),
    fecha_nacimiento      date                             NOT NULL,
    sexo                  varchar(1),
    correo_personal       varchar(120),
    telefono              varchar(20),
    creado_en             timestamptz                      NOT NULL DEFAULT now(),
    creado_por            uuid                             NOT NULL,
    actualizado_en        timestamptz,
    actualizado_por       uuid,
    activo                boolean                          NOT NULL DEFAULT true,
    CONSTRAINT uq_persona_documento UNIQUE (tipo_documento, numero_documento_hash),
    CONSTRAINT ck_persona_sexo CHECK (sexo IS NULL OR sexo IN ('M','F','X')),
    CONSTRAINT ck_persona_nacimiento CHECK (fecha_nacimiento < CURRENT_DATE)
);

CREATE TABLE hera_m2.derechohabiente (
    derechohabiente_id    uuid                             PRIMARY KEY DEFAULT gen_random_uuid(),
    persona_id            uuid                             NOT NULL,
    parentesco            hera_m2.parentesco               NOT NULL,
    nombres_completos     varchar(150)                     NOT NULL,
    tipo_documento        hera_m2.tipo_documento_persona,
    numero_documento_cif  bytea,
    fecha_nacimiento      date,
    creado_en             timestamptz                      NOT NULL DEFAULT now(),
    creado_por            uuid                             NOT NULL,
    actualizado_en        timestamptz,
    actualizado_por       uuid,
    activo                boolean                          NOT NULL DEFAULT true,
    CONSTRAINT fk_derechohabiente_persona_id FOREIGN KEY (persona_id) REFERENCES hera_m2.persona (persona_id) ON DELETE RESTRICT ON UPDATE RESTRICT
);

CREATE TABLE hera_m2.empleado (
    empleado_id        uuid                     PRIMARY KEY DEFAULT gen_random_uuid(),
    persona_id         uuid                     NOT NULL,
    empresa_id         uuid                     NOT NULL,
    posicion_id        uuid                     NOT NULL,
    codigo_planilla    varchar(20)              NOT NULL,
    fecha_ingreso      date                     NOT NULL,
    fecha_cese         date,
    estado             hera_m2.estado_empleado  NOT NULL DEFAULT 'ACTIVO',
    correo_corporativo varchar(120),
    creado_en          timestamptz              NOT NULL DEFAULT now(),
    creado_por         uuid                     NOT NULL,
    actualizado_en     timestamptz,
    actualizado_por    uuid,
    activo             boolean                  NOT NULL DEFAULT true,
    CONSTRAINT fk_empleado_persona_id  FOREIGN KEY (persona_id)  REFERENCES hera_m2.persona (persona_id)   ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_empleado_empresa_id  FOREIGN KEY (empresa_id)  REFERENCES hera_m2.empresa (empresa_id)   ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_empleado_posicion_id FOREIGN KEY (posicion_id) REFERENCES hera_m2.posicion (posicion_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT uq_empleado_codigo_planilla UNIQUE (empresa_id, codigo_planilla),
    CONSTRAINT ck_empleado_cese
        CHECK ((estado = 'CESADO' AND fecha_cese IS NOT NULL AND fecha_cese >= fecha_ingreso)
            OR (estado <> 'CESADO' AND fecha_cese IS NULL))
);

CREATE TABLE hera_m2.contrato (
    contrato_id           uuid          PRIMARY KEY DEFAULT gen_random_uuid(),
    empleado_id           uuid          NOT NULL,
    modalidad_contrato_id uuid          NOT NULL,
    fecha_inicio          date          NOT NULL,
    fecha_fin             date,
    remuneracion_cif      bytea         NOT NULL,
    jornada_horas_semana  numeric(4,2)  NOT NULL,
    es_vigente            boolean       NOT NULL DEFAULT true,
    creado_en             timestamptz   NOT NULL DEFAULT now(),
    creado_por            uuid          NOT NULL,
    actualizado_en        timestamptz,
    actualizado_por       uuid,
    activo                boolean       NOT NULL DEFAULT true,
    CONSTRAINT fk_contrato_empleado_id  FOREIGN KEY (empleado_id)           REFERENCES hera_m2.empleado (empleado_id)                     ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_contrato_modalidad_id FOREIGN KEY (modalidad_contrato_id) REFERENCES hera_m2.modalidad_contrato (modalidad_contrato_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT ck_contrato_fechas   CHECK (fecha_fin IS NULL OR fecha_fin > fecha_inicio),
    CONSTRAINT ck_contrato_jornada  CHECK (jornada_horas_semana > 0 AND jornada_horas_semana <= 48)
);

CREATE TABLE hera_m2.movimiento_personal (
    movimiento_id       uuid                     PRIMARY KEY DEFAULT gen_random_uuid(),
    empleado_id         uuid                     NOT NULL,
    tipo                hera_m2.tipo_movimiento  NOT NULL,
    fecha_efectiva      date                     NOT NULL,
    posicion_origen_id  uuid,
    posicion_destino_id uuid,
    contrato_id         uuid,
    motivo_cif          bytea                    NOT NULL,
    autorizado_por      uuid                     NOT NULL,
    creado_en           timestamptz              NOT NULL DEFAULT now(),
    creado_por          uuid                     NOT NULL,
    actualizado_en      timestamptz,
    actualizado_por     uuid,
    activo              boolean                  NOT NULL DEFAULT true,
    CONSTRAINT fk_movimiento_empleado_id      FOREIGN KEY (empleado_id)         REFERENCES hera_m2.empleado (empleado_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_movimiento_posicion_origen  FOREIGN KEY (posicion_origen_id)  REFERENCES hera_m2.posicion (posicion_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_movimiento_posicion_destino FOREIGN KEY (posicion_destino_id) REFERENCES hera_m2.posicion (posicion_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_movimiento_contrato_id      FOREIGN KEY (contrato_id)         REFERENCES hera_m2.contrato (contrato_id) ON DELETE SET NULL  ON UPDATE RESTRICT,
    CONSTRAINT ck_movimiento_posiciones
        CHECK ((tipo = 'CESE' AND posicion_destino_id IS NULL)
            OR (tipo <> 'CESE' AND posicion_destino_id IS NOT NULL))
);

CREATE TABLE hera_m2.documento_expediente (
    documento_id    uuid                          PRIMARY KEY DEFAULT gen_random_uuid(),
    empleado_id     uuid                          NOT NULL,
    tipo            varchar(50)                   NOT NULL,
    clasificacion   hera_m2.clasificacion_dato    NOT NULL DEFAULT 'INTERNO',
    ruta_archivo    varchar(255)                  NOT NULL,
    fecha_documento date,
    vence_en        date,
    creado_en       timestamptz                   NOT NULL DEFAULT now(),
    creado_por      uuid                          NOT NULL,
    actualizado_en  timestamptz,
    actualizado_por uuid,
    activo          boolean                       NOT NULL DEFAULT true,
    CONSTRAINT fk_documento_expediente_empleado_id FOREIGN KEY (empleado_id) REFERENCES hera_m2.empleado (empleado_id) ON DELETE RESTRICT ON UPDATE RESTRICT
);

-- ---- 6.4 Jornada, asistencia y ausencias ------------------------------------
CREATE TABLE hera_m2.calendario_laboral (
    calendario_id   uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    empresa_id      uuid        NOT NULL,
    anio            integer     NOT NULL,
    nombre          varchar(80) NOT NULL,
    creado_en       timestamptz NOT NULL DEFAULT now(),
    creado_por      uuid        NOT NULL,
    actualizado_en  timestamptz,
    actualizado_por uuid,
    activo          boolean     NOT NULL DEFAULT true,
    CONSTRAINT fk_calendario_empresa_id FOREIGN KEY (empresa_id) REFERENCES hera_m2.empresa (empresa_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT uq_calendario_empresa_anio_nombre UNIQUE (empresa_id, anio, nombre),
    CONSTRAINT ck_calendario_anio CHECK (anio BETWEEN 2000 AND 2100)
);

CREATE TABLE hera_m2.feriado (
    feriado_id      uuid         PRIMARY KEY DEFAULT gen_random_uuid(),
    calendario_id   uuid         NOT NULL,
    fecha           date         NOT NULL,
    descripcion     varchar(100) NOT NULL,
    es_laborable    boolean      NOT NULL DEFAULT false,
    creado_en       timestamptz  NOT NULL DEFAULT now(),
    creado_por      uuid         NOT NULL,
    actualizado_en  timestamptz,
    actualizado_por uuid,
    activo          boolean      NOT NULL DEFAULT true,
    CONSTRAINT fk_feriado_calendario_id FOREIGN KEY (calendario_id) REFERENCES hera_m2.calendario_laboral (calendario_id) ON DELETE CASCADE ON UPDATE RESTRICT,
    CONSTRAINT uq_feriado_calendario_fecha UNIQUE (calendario_id, fecha)
);

CREATE TABLE hera_m2.turno (
    turno_id           uuid               PRIMARY KEY DEFAULT gen_random_uuid(),
    codigo             varchar(20)        NOT NULL,
    nombre             varchar(80)        NOT NULL,
    tipo               hera_m2.tipo_turno NOT NULL,
    hora_entrada       time               NOT NULL,
    hora_salida        time               NOT NULL,
    minutos_refrigerio integer            NOT NULL DEFAULT 60,
    tolerancia_minutos integer            NOT NULL DEFAULT 10,
    cruza_medianoche   boolean            NOT NULL DEFAULT false,
    creado_en          timestamptz        NOT NULL DEFAULT now(),
    creado_por         uuid               NOT NULL,
    actualizado_en     timestamptz,
    actualizado_por    uuid,
    activo             boolean            NOT NULL DEFAULT true,
    CONSTRAINT uq_turno_codigo UNIQUE (codigo),
    CONSTRAINT ck_turno_refrigerio  CHECK (minutos_refrigerio >= 0),
    CONSTRAINT ck_turno_tolerancia  CHECK (tolerancia_minutos >= 0)
);

CREATE TABLE hera_m2.asignacion_turno (
    asignacion_id   uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    empleado_id     uuid        NOT NULL,
    turno_id        uuid        NOT NULL,
    vigente_desde   date        NOT NULL,
    vigente_hasta   date,
    dias_semana     varchar(7)  NOT NULL DEFAULT '1111110',
    creado_en       timestamptz NOT NULL DEFAULT now(),
    creado_por      uuid        NOT NULL,
    actualizado_en  timestamptz,
    actualizado_por uuid,
    activo          boolean     NOT NULL DEFAULT true,
    CONSTRAINT fk_asignacion_turno_empleado_id FOREIGN KEY (empleado_id) REFERENCES hera_m2.empleado (empleado_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_asignacion_turno_turno_id    FOREIGN KEY (turno_id)    REFERENCES hera_m2.turno (turno_id)       ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT ck_asignacion_turno_vigencia CHECK (vigente_hasta IS NULL OR vigente_hasta > vigente_desde),
    CONSTRAINT ck_asignacion_turno_dias     CHECK (dias_semana ~ '^[01]{7}$')
);

-- Tabla particionada: la de mayor volumen del sistema (E6, capitulo 10).
CREATE TABLE hera_m2.registro_marcacion (
    marcacion_id    uuid                            NOT NULL DEFAULT gen_random_uuid(),
    empleado_id     uuid                            NOT NULL,
    fecha_hora      timestamptz                     NOT NULL,
    tipo_movimiento hera_m2.movimiento_marcacion    NOT NULL,
    origen          hera_m2.origen_marcacion        NOT NULL,
    sede_id         uuid,
    latitud         numeric(9,6),
    longitud        numeric(9,6),
    dentro_geocerca boolean,
    creado_en       timestamptz                     NOT NULL DEFAULT now(),
    creado_por      uuid                            NOT NULL,
    CONSTRAINT pk_registro_marcacion PRIMARY KEY (marcacion_id, fecha_hora)
) PARTITION BY RANGE (fecha_hora);

CREATE TABLE hera_m2.incidencia_asistencia (
    incidencia_id    uuid                        PRIMARY KEY DEFAULT gen_random_uuid(),
    empleado_id      uuid                        NOT NULL,
    marcacion_id     uuid,
    fecha            date                        NOT NULL,
    tipo             hera_m2.tipo_incidencia     NOT NULL,
    estado           hera_m2.estado_incidencia   NOT NULL DEFAULT 'ABIERTA',
    justificacion    varchar(255),
    regularizada_por uuid,
    regularizada_en  timestamptz,
    creado_en        timestamptz                 NOT NULL DEFAULT now(),
    creado_por       uuid                        NOT NULL,
    actualizado_en   timestamptz,
    actualizado_por  uuid,
    activo           boolean                     NOT NULL DEFAULT true,
    CONSTRAINT fk_incidencia_empleado_id FOREIGN KEY (empleado_id) REFERENCES hera_m2.empleado (empleado_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT ck_incidencia_regularizacion
        CHECK ((estado = 'REGULARIZADA' AND justificacion IS NOT NULL AND regularizada_por IS NOT NULL)
            OR (estado <> 'REGULARIZADA'))
);

CREATE TABLE hera_m2.periodo_asistencia (
    periodo_id          uuid          PRIMARY KEY DEFAULT gen_random_uuid(),
    empleado_id         uuid          NOT NULL,
    anio_mes            varchar(7)    NOT NULL,
    dias_laborados      integer       NOT NULL DEFAULT 0,
    tardanzas_minutos   integer       NOT NULL DEFAULT 0,
    sobretiempo_minutos integer       NOT NULL DEFAULT 0,
    horas_extra         numeric(6,2)  NOT NULL DEFAULT 0,
    dias_ausencia       integer       NOT NULL DEFAULT 0,
    cerrado_en          timestamptz,
    creado_en           timestamptz   NOT NULL DEFAULT now(),
    creado_por          uuid          NOT NULL,
    actualizado_en      timestamptz,
    actualizado_por     uuid,
    activo              boolean       NOT NULL DEFAULT true,
    CONSTRAINT fk_periodo_asistencia_empleado_id FOREIGN KEY (empleado_id) REFERENCES hera_m2.empleado (empleado_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT uq_periodo_asistencia UNIQUE (empleado_id, anio_mes),
    CONSTRAINT ck_periodo_formato CHECK (anio_mes ~ '^[0-9]{4}-[0-9]{2}$'),
    CONSTRAINT ck_periodo_valores CHECK (dias_laborados >= 0 AND tardanzas_minutos >= 0
                                         AND sobretiempo_minutos >= 0 AND horas_extra >= 0
                                         AND dias_ausencia >= 0)
);

CREATE TABLE hera_m2.tipo_ausencia (
    tipo_ausencia_id   uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    codigo             varchar(20) NOT NULL,
    nombre             varchar(80) NOT NULL,
    con_goce           boolean     NOT NULL DEFAULT true,
    requiere_saldo     boolean     NOT NULL DEFAULT false,
    requiere_documento boolean     NOT NULL DEFAULT false,
    dias_maximos       integer,
    es_sensible        boolean     NOT NULL DEFAULT false,
    creado_en          timestamptz NOT NULL DEFAULT now(),
    actualizado_en     timestamptz,
    activo             boolean     NOT NULL DEFAULT true,
    CONSTRAINT uq_tipo_ausencia_codigo UNIQUE (codigo),
    CONSTRAINT ck_tipo_ausencia_dias CHECK (dias_maximos IS NULL OR dias_maximos > 0)
);

CREATE TABLE hera_m2.saldo_ausencia (
    saldo_id         uuid          PRIMARY KEY DEFAULT gen_random_uuid(),
    empleado_id      uuid          NOT NULL,
    tipo_ausencia_id uuid          NOT NULL,
    periodo          varchar(9)    NOT NULL,
    dias_generados   numeric(5,2)  NOT NULL DEFAULT 0,
    dias_gozados     numeric(5,2)  NOT NULL DEFAULT 0,
    dias_disponibles numeric(5,2)  NOT NULL DEFAULT 0,
    vigente_desde    date          NOT NULL,
    vigente_hasta    date,
    creado_en        timestamptz   NOT NULL DEFAULT now(),
    creado_por       uuid          NOT NULL,
    actualizado_en   timestamptz,
    actualizado_por  uuid,
    activo           boolean       NOT NULL DEFAULT true,
    CONSTRAINT fk_saldo_ausencia_empleado_id FOREIGN KEY (empleado_id)      REFERENCES hera_m2.empleado (empleado_id)           ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_saldo_ausencia_tipo_id     FOREIGN KEY (tipo_ausencia_id) REFERENCES hera_m2.tipo_ausencia (tipo_ausencia_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT uq_saldo_ausencia UNIQUE (empleado_id, tipo_ausencia_id, periodo),
    CONSTRAINT ck_saldo_ausencia_coherencia CHECK (dias_disponibles = dias_generados - dias_gozados AND dias_disponibles >= 0),
    CONSTRAINT ck_saldo_ausencia_vigencia   CHECK (vigente_hasta IS NULL OR vigente_hasta > vigente_desde)
);

CREATE TABLE hera_m2.solicitud_ausencia (
    solicitud_id      uuid                                PRIMARY KEY DEFAULT gen_random_uuid(),
    empleado_id       uuid                                NOT NULL,
    tipo_ausencia_id  uuid                                NOT NULL,
    fecha_desde       date                                NOT NULL,
    fecha_hasta       date                                NOT NULL,
    dias_solicitados  integer                             NOT NULL,
    motivo            varchar(255),
    estado            hera_m2.estado_solicitud_ausencia   NOT NULL DEFAULT 'REGISTRADA',
    aprobado_por      uuid,
    aprobado_en       timestamptz,
    motivo_rechazo    varchar(255),
    creado_en         timestamptz                         NOT NULL DEFAULT now(),
    creado_por        uuid                                NOT NULL,
    actualizado_en    timestamptz,
    actualizado_por   uuid,
    activo            boolean                             NOT NULL DEFAULT true,
    CONSTRAINT fk_solicitud_ausencia_empleado_id FOREIGN KEY (empleado_id)      REFERENCES hera_m2.empleado (empleado_id)           ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_solicitud_ausencia_tipo_id     FOREIGN KEY (tipo_ausencia_id) REFERENCES hera_m2.tipo_ausencia (tipo_ausencia_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT ck_solicitud_ausencia_rango_fechas CHECK (fecha_hasta >= fecha_desde),
    CONSTRAINT ck_solicitud_ausencia_dias         CHECK (dias_solicitados > 0),
    CONSTRAINT ck_solicitud_ausencia_rechazo
        CHECK ((estado = 'RECHAZADA' AND motivo_rechazo IS NOT NULL) OR (estado <> 'RECHAZADA'))
);

-- =============================================================================

--  9. PARTICIONES
--     Solo las dos tablas de alto volumen (E6, capitulo 10).
-- =============================================================================

-- Funcion de creacion anticipada de particiones mensuales.
CREATE OR REPLACE FUNCTION hera_m2.fn_crear_particion_mes(
    p_esquema text, p_tabla text, p_desde date)
RETURNS text AS $$
DECLARE
    v_hasta  date := (p_desde + interval '1 month')::date;
    v_nombre text := format('%s_%s', p_tabla, to_char(p_desde, 'YYYY_MM'));
BEGIN
    EXECUTE format(
        'CREATE TABLE IF NOT EXISTS %I.%I PARTITION OF %I.%I FOR VALUES FROM (%L) TO (%L)',
        p_esquema, v_nombre, p_esquema, p_tabla, p_desde, v_hasta);
    RETURN format('%s.%s', p_esquema, v_nombre);
END;
$$ LANGUAGE plpgsql;

COMMENT ON FUNCTION hera_m2.fn_crear_particion_mes(text, text, date) IS
    'Crea la particion mensual indicada si no existe. La invoca una tarea programada con un mes de antelacion: sin particion destino, la insercion falla.';

-- Particiones iniciales de marcaciones (setiembre 2026 a febrero 2027).
SELECT hera_m2.fn_crear_particion_mes('hera_m2', 'registro_marcacion', d::date)
  FROM generate_series(DATE '2026-09-01', DATE '2027-02-01', interval '1 month') AS d;

-- Auditoria: granularidad trimestral.
CREATE TABLE hera_core.registro_auditoria_2026_q3 PARTITION OF hera_core.registro_auditoria
    FOR VALUES FROM ('2026-07-01') TO ('2026-10-01');
CREATE TABLE hera_core.registro_auditoria_2026_q4 PARTITION OF hera_core.registro_auditoria
    FOR VALUES FROM ('2026-10-01') TO ('2027-01-01');
CREATE TABLE hera_core.registro_auditoria_2027_q1 PARTITION OF hera_core.registro_auditoria
    FOR VALUES FROM ('2027-01-01') TO ('2027-04-01');

-- =============================================================================

--  10. RESTRICCIONES DE EXCLUSION
--      Las cuatro reglas de no superposicion (E6, apartado 8.4).
--      Requieren la extension btree_gist para combinar igualdad con solapamiento.
-- =============================================================================

ALTER TABLE hera_m2.solicitud_ausencia
    ADD CONSTRAINT ex_solicitud_ausencia_sin_solape
    EXCLUDE USING gist (
        empleado_id WITH =,
        (daterange(fecha_desde, fecha_hasta, '[]')) WITH &&
    ) WHERE (estado IN ('VALIDADA', 'APROBADA'));

ALTER TABLE hera_m2.asignacion_turno
    ADD CONSTRAINT ex_asignacion_turno_sin_solape
    EXCLUDE USING gist (
        empleado_id WITH =,
        (daterange(vigente_desde, COALESCE(vigente_hasta, DATE 'infinity'))) WITH &&
    ) WHERE (activo);

ALTER TABLE hera_m2.banda_salarial
    ADD CONSTRAINT ex_banda_salarial_sin_solape
    EXCLUDE USING gist (
        puesto_id WITH =,
        (daterange(vigente_desde, COALESCE(vigente_hasta, DATE 'infinity'))) WITH &&
    ) WHERE (activo);


-- =============================================================================
--  INDICES UNICOS PARCIALES (hera_core y hera_m2)
-- =============================================================================

CREATE UNIQUE INDEX uq_usuario_persona_interno
    ON hera_core.usuario (persona_id)
    WHERE tipo = 'INTERNO' AND activo AND persona_id IS NOT NULL;

CREATE UNIQUE INDEX uq_empleado_persona_activo
    ON hera_m2.empleado (persona_id)
    WHERE estado <> 'CESADO';

CREATE UNIQUE INDEX uq_contrato_empleado_vigente
    ON hera_m2.contrato (empleado_id)
    WHERE es_vigente;

--  12. INDICES
--      Los previstos en la tabla 18 del Modelo Logico, mas los de clave foranea
--      de las tablas con volumen. No se indexa la columna activo por si sola:
--      su selectividad es pesima (E6, apartado 9.3).
-- =============================================================================

-- ---- hera_core --------------------------------------------------------------
CREATE INDEX ix_usuario_rol_usuario       ON hera_core.usuario_rol (usuario_id) WHERE activo;
CREATE INDEX ix_rol_permiso_permiso       ON hera_core.rol_permiso (permiso_id);
CREATE INDEX ix_auditoria_entidad         ON hera_core.registro_auditoria (entidad, entidad_id, fecha_hora DESC);
CREATE INDEX ix_auditoria_usuario         ON hera_core.registro_auditoria (usuario_id, fecha_hora DESC);
CREATE INDEX ix_decision_entidad          ON hera_core.decision_asistida (entidad_id, componente);
CREATE INDEX ix_decision_pendiente        ON hera_core.decision_asistida (componente, fecha_hora DESC) WHERE decision = 'PENDIENTE';
CREATE INDEX ix_notificacion_pendiente    ON hera_core.notificacion (usuario_id, creado_en DESC) WHERE estado = 'PENDIENTE';
CREATE INDEX ix_evento_pendiente          ON hera_core.evento_integracion (estado, publicado_en) WHERE estado <> 'CONSUMIDO';

-- ---- hera_m2 ----------------------------------------------------------------
CREATE INDEX ix_registro_marcacion_empleado_fecha ON hera_m2.registro_marcacion (empleado_id, fecha_hora DESC);
CREATE INDEX ix_registro_marcacion_sede           ON hera_m2.registro_marcacion (sede_id, fecha_hora DESC);
CREATE INDEX ix_incidencia_empleado_fecha         ON hera_m2.incidencia_asistencia (empleado_id, fecha DESC);
CREATE INDEX ix_incidencia_abiertas               ON hera_m2.incidencia_asistencia (fecha DESC) WHERE estado = 'ABIERTA';
CREATE INDEX ix_solicitud_ausencia_pendientes     ON hera_m2.solicitud_ausencia (empleado_id, fecha_desde)
    WHERE estado IN ('REGISTRADA', 'VALIDADA');
CREATE INDEX ix_solicitud_ausencia_rango          ON hera_m2.solicitud_ausencia (empleado_id, fecha_desde, fecha_hasta);
CREATE INDEX ix_empleado_empresa_estado           ON hera_m2.empleado (empresa_id, estado);
CREATE INDEX ix_empleado_posicion                 ON hera_m2.empleado (posicion_id);
CREATE INDEX ix_empleado_persona                  ON hera_m2.empleado (persona_id);
CREATE INDEX ix_posicion_vacante                  ON hera_m2.posicion (estado) WHERE estado IN ('PRESUPUESTADA', 'VACANTE');
CREATE INDEX ix_posicion_reporta_a                ON hera_m2.posicion (reporta_a_posicion_id);
CREATE INDEX ix_posicion_departamento             ON hera_m2.posicion (departamento_id);
CREATE INDEX ix_contrato_empleado                 ON hera_m2.contrato (empleado_id);
CREATE INDEX ix_movimiento_empleado_fecha         ON hera_m2.movimiento_personal (empleado_id, fecha_efectiva DESC);
CREATE INDEX ix_asignacion_turno_empleado         ON hera_m2.asignacion_turno (empleado_id, vigente_desde DESC);
CREATE INDEX ix_saldo_ausencia_empleado           ON hera_m2.saldo_ausencia (empleado_id, tipo_ausencia_id);
CREATE INDEX ix_documento_expediente_empleado     ON hera_m2.documento_expediente (empleado_id);
CREATE INDEX ix_departamento_padre                ON hera_m2.departamento (departamento_padre_id);
CREATE INDEX ix_periodo_asistencia_empleado       ON hera_m2.periodo_asistencia (empleado_id, anio_mes DESC);

-- Busqueda de personas por nombre parcial con tildes normalizadas.
--
-- OJO: unaccent() se declara STABLE, no IMMUTABLE, porque depende del diccionario
-- de la configuracion. PostgreSQL RECHAZA indexar una expresion no inmutable. El
-- envoltorio siguiente fija el diccionario de forma explicita y puede declararse
-- IMMUTABLE. Es el rodeo habitual y sin el, el CREATE INDEX falla.
CREATE OR REPLACE FUNCTION hera_m2.fn_sin_tildes(p_texto text)
RETURNS text AS $$
    SELECT public.unaccent('public.unaccent'::regdictionary, p_texto);
$$ LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE;

COMMENT ON FUNCTION hera_m2.fn_sin_tildes(text) IS 'Envoltorio inmutable de unaccent, necesario para poder indexar la expresion: unaccent() por si sola es STABLE y PostgreSQL no admite indexar expresiones no inmutables.';

CREATE INDEX ix_persona_nombre_trgm ON hera_m2.persona
    USING gin ((hera_m2.fn_sin_tildes(nombres || ' ' || apellido_paterno)) gin_trgm_ops);


-- =============================================================================
--  DISPARADORES DE actualizado_en (hera_core y hera_m2)
-- =============================================================================

DO $$
DECLARE r record;
BEGIN
    FOR r IN
        SELECT c.table_schema AS esquema, c.table_name AS tabla
          FROM information_schema.columns c
          JOIN information_schema.tables t
            ON t.table_schema = c.table_schema AND t.table_name = c.table_name
         WHERE c.column_name  = 'actualizado_en'
           AND t.table_type   = 'BASE TABLE'
           AND c.table_schema IN ('hera_core', 'hera_m2')
    LOOP
        EXECUTE format(
            'CREATE TRIGGER trg_%s_actualizado BEFORE UPDATE ON %I.%I FOR EACH ROW EXECUTE FUNCTION hera_core.fn_marcar_actualizacion()',
            r.tabla, r.esquema, r.tabla);
    END LOOP;
END $$;

--  14. VISTAS Y FUNCIONES DE APOYO
--      Pocas y por criterio: la logica de negocio vive en la capa de dominio,
--      no en la base (E6, capitulo 13).
-- =============================================================================

CREATE VIEW hera_m2.v_empleado_activo AS
SELECT e.empleado_id,
       e.persona_id,
       e.empresa_id,
       p.nombres || ' ' || p.apellido_paterno
           || COALESCE(' ' || p.apellido_materno, '') AS nombres_completos,
       e.codigo_planilla,
       e.fecha_ingreso,
       pos.posicion_id,
       pu.puesto_id,
       pu.nombre                                       AS puesto_nombre,
       d.departamento_id,
       s.sede_id,
       jefe.empleado_id                                AS jefatura_empleado_id,
       e.actualizado_en
  FROM hera_m2.empleado      e
  JOIN hera_m2.persona       p   ON p.persona_id       = e.persona_id
  JOIN hera_m2.posicion      pos ON pos.posicion_id    = e.posicion_id
  JOIN hera_m2.puesto        pu  ON pu.puesto_id       = pos.puesto_id
  JOIN hera_m2.departamento  d   ON d.departamento_id  = pos.departamento_id
  JOIN hera_m2.sede          s   ON s.sede_id          = pos.sede_id
  LEFT JOIN hera_m2.empleado jefe ON jefe.posicion_id  = pos.reporta_a_posicion_id
                                 AND jefe.estado       = 'ACTIVO'
 WHERE e.estado = 'ACTIVO' AND e.activo;

COMMENT ON VIEW hera_m2.v_empleado_activo IS
    'Directorio de colaboradores activos. Origen de la sincronizacion por delta hacia hera_m3.empleado_ref: se consulta filtrando por actualizado_en.';

-- Recorrido de la jerarquia de posiciones. El limite de doce niveles no es una
-- restriccion del negocio: impide que un ciclo en los datos cuelgue la consulta.
CREATE VIEW hera_m2.v_organigrama AS
WITH RECURSIVE rama AS (
    SELECT posicion_id,
           reporta_a_posicion_id,
           posicion_id AS raiz,
           0           AS nivel
      FROM hera_m2.posicion
     WHERE activo
    UNION ALL
    SELECT p.posicion_id,
           p.reporta_a_posicion_id,
           r.raiz,
           r.nivel + 1
      FROM hera_m2.posicion p
      JOIN rama r ON p.reporta_a_posicion_id = r.posicion_id
     WHERE p.activo AND r.nivel < 12
)
SELECT raiz, posicion_id, nivel FROM rama;

COMMENT ON VIEW hera_m2.v_organigrama IS
    'Resuelve el ambito JERARQUICO del control de acceso: dada la posicion de un usuario, devuelve todas las posiciones que cuelgan de ella.';

-- Dias habiles entre dos fechas, descontando feriados del calendario.
CREATE OR REPLACE FUNCTION hera_m2.fn_dias_habiles(
    p_calendario_id uuid, p_desde date, p_hasta date)
RETURNS integer AS $$
    SELECT COUNT(*)::integer
      FROM generate_series(p_desde, p_hasta, interval '1 day') AS d
     WHERE EXTRACT(ISODOW FROM d) < 6
       AND NOT EXISTS (
           SELECT 1 FROM hera_m2.feriado f
            WHERE f.calendario_id = p_calendario_id
              AND f.fecha         = d::date
              AND NOT f.es_laborable);
$$ LANGUAGE sql STABLE;

COMMENT ON FUNCTION hera_m2.fn_dias_habiles(uuid, date, date) IS
    'Cuenta dias habiles descontando sabados, domingos y feriados no laborables. La emplean el calculo de ausencias y el cierre de periodo.';

-- =============================================================================

-- =============================================================================
--  COMENTARIOS SOBRE REFERENCIAS LOGICAS Y DATOS SENSIBLES (hera_core y hera_m2)
-- =============================================================================

COMMENT ON COLUMN hera_core.usuario.persona_id IS
    'REFERENCIA LOGICA a hera_m2.persona. Sin clave foranea (ADR-02). Admite nulo: un fallo de M2 no debe impedir crear un usuario de servicio.';
COMMENT ON COLUMN hera_m2.empleado.creado_por IS
    'REFERENCIA LOGICA a hera_core.usuario. Sin clave foranea: evita que cada tabla de negocio dependa del esquema de plataforma.';
COMMENT ON COLUMN hera_m2.persona.numero_documento_cif IS
    'Nivel SENSIBLE. Cifrado con pgcrypto. El texto claro no existe en la base.';
COMMENT ON COLUMN hera_m2.persona.numero_documento_hash IS
    'Resumen determinista del documento, indexado para busqueda por igualdad y para garantizar la unicidad.';
COMMENT ON COLUMN hera_m2.contrato.remuneracion_cif IS
    'Nivel SENSIBLE. Cifrado con pgcrypto. Se valida contra la banda del puesto en la capa de aplicacion.';
COMMENT ON COLUMN hera_m2.movimiento_personal.motivo_cif IS
    'Nivel SENSIBLE cuando el tipo es CESE. Cifrado con pgcrypto.';
COMMENT ON COLUMN hera_m2.persona.fecha_nacimiento IS
    'ATRIBUTO PROTEGIDO. Se conserva por obligacion de planilla. Excluido de toda puntuacion de IA.';
COMMENT ON COLUMN hera_m2.persona.sexo IS
    'ATRIBUTO PROTEGIDO. Mismo tratamiento que fecha_nacimiento.';
COMMENT ON TABLE hera_m2.registro_marcacion IS
    'Particionada por rango de fecha_hora, mensual. Tabla de solo insercion.';
COMMENT ON TABLE hera_core.registro_auditoria IS
    'Particionada por rango de fecha_hora, trimestral. Tabla de solo insercion.';
COMMENT ON TABLE hera_core.decision_asistida IS
    'Registro de toda invocacion a componentes de IA (IA3, IA4) y la decision humana posterior.';

-- =============================================================================
--  BLOQUE INTEGRADO: ESQUEMA hera_m3 (v2.0 — 32 tablas, Equipo B)
-- =============================================================================

--  2. DOMINIOS (17 tipos enumerados)
-- =============================================================================

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type t JOIN pg_namespace n ON n.oid = t.typnamespace WHERE n.nspname = 'hera_m3' AND t.typname = 'tipo_plantilla') THEN
        CREATE TYPE hera_m3.tipo_plantilla AS ENUM ('GRADOS_90', 'GRADOS_180', 'GRADOS_360');
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_type t JOIN pg_namespace n ON n.oid = t.typnamespace WHERE n.nspname = 'hera_m3' AND t.typname = 'estado_ciclo') THEN
        CREATE TYPE hera_m3.estado_ciclo AS ENUM ('CONFIGURADO', 'ABIERTO', 'EN_CALIBRACION', 'PUBLICADO', 'CERRADO');
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_type t JOIN pg_namespace n ON n.oid = t.typnamespace WHERE n.nspname = 'hera_m3' AND t.typname = 'estado_participante') THEN
        CREATE TYPE hera_m3.estado_participante AS ENUM ('PARTICIPANTE', 'EXCLUIDO', 'OBSERVADO');
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_type t JOIN pg_namespace n ON n.oid = t.typnamespace WHERE n.nspname = 'hera_m3' AND t.typname = 'motivo_exclusion') THEN
        CREATE TYPE hera_m3.motivo_exclusion AS ENUM ('CESADO', 'SIN_ANTIGUEDAD', 'LICENCIA_PROLONGADA');
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_type t JOIN pg_namespace n ON n.oid = t.typnamespace WHERE n.nspname = 'hera_m3' AND t.typname = 'tipo_evaluacion') THEN
        CREATE TYPE hera_m3.tipo_evaluacion AS ENUM ('AUTOEVALUACION', 'JEFE', 'PAR', 'COLABORADOR_A_CARGO');
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_type t JOIN pg_namespace n ON n.oid = t.typnamespace WHERE n.nspname = 'hera_m3' AND t.typname = 'estado_evaluacion') THEN
        CREATE TYPE hera_m3.estado_evaluacion AS ENUM ('PENDIENTE', 'BORRADOR', 'ENVIADA', 'REABIERTA');
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_type t JOIN pg_namespace n ON n.oid = t.typnamespace WHERE n.nspname = 'hera_m3' AND t.typname = 'estado_plan') THEN
        CREATE TYPE hera_m3.estado_plan AS ENUM ('PROPUESTO', 'APROBADO', 'ACEPTADO', 'EN_EJECUCION', 'CUMPLIDO', 'SIN_PLAN');
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_type t JOIN pg_namespace n ON n.oid = t.typnamespace WHERE n.nspname = 'hera_m3' AND t.typname = 'tipo_actividad') THEN
        CREATE TYPE hera_m3.tipo_actividad AS ENUM ('CURSO', 'MENTORIA', 'PROYECTO', 'ROTACION', 'AUTOAPRENDIZAJE');
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_type t JOIN pg_namespace n ON n.oid = t.typnamespace WHERE n.nspname = 'hera_m3' AND t.typname = 'estado_actividad') THEN
        CREATE TYPE hera_m3.estado_actividad AS ENUM ('PENDIENTE', 'EN_CURSO', 'CUMPLIDA', 'VENCIDA', 'DESCARTADA');
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_type t JOIN pg_namespace n ON n.oid = t.typnamespace WHERE n.nspname = 'hera_m3' AND t.typname = 'modalidad_curso') THEN
        CREATE TYPE hera_m3.modalidad_curso AS ENUM ('PRESENCIAL', 'VIRTUAL', 'MIXTA');
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_type t JOIN pg_namespace n ON n.oid = t.typnamespace WHERE n.nspname = 'hera_m3' AND t.typname = 'estado_sesion') THEN
        CREATE TYPE hera_m3.estado_sesion AS ENUM ('PROGRAMADA', 'ABIERTA', 'EN_CURSO', 'FINALIZADA', 'CANCELADA');
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_type t JOIN pg_namespace n ON n.oid = t.typnamespace WHERE n.nspname = 'hera_m3' AND t.typname = 'estado_inscripcion') THEN
        CREATE TYPE hera_m3.estado_inscripcion AS ENUM (
            'INSCRITA', 'EN_LISTA_ESPERA', 'PENDIENTE_AUTORIZACION',
            'ASISTIDA', 'CERTIFICADA', 'NO_CERTIFICADA', 'DADA_DE_BAJA'
        );
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_type t JOIN pg_namespace n ON n.oid = t.typnamespace WHERE n.nspname = 'hera_m3' AND t.typname = 'estado_evento') THEN
        CREATE TYPE hera_m3.estado_evento AS ENUM ('PENDIENTE', 'NOTIFICADO', 'FALLIDO');
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_type t JOIN pg_namespace n ON n.oid = t.typnamespace WHERE n.nspname = 'hera_m3' AND t.typname = 'eje_matriz') THEN
        CREATE TYPE hera_m3.eje_matriz AS ENUM ('DESEMPENO', 'POTENCIAL');
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_type t JOIN pg_namespace n ON n.oid = t.typnamespace WHERE n.nspname = 'hera_m3' AND t.typname = 'preparacion_sucesor') THEN
        CREATE TYPE hera_m3.preparacion_sucesor AS ENUM ('LISTO_AHORA', 'UNO_A_DOS_ANIOS', 'EN_DESARROLLO');
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_type t JOIN pg_namespace n ON n.oid = t.typnamespace WHERE n.nspname = 'hera_m3' AND t.typname = 'estado_sucesion') THEN
        CREATE TYPE hera_m3.estado_sucesion AS ENUM ('PROPUESTO', 'APROBADO', 'DIFERIDO', 'VENCIDO');
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_type t JOIN pg_namespace n ON n.oid = t.typnamespace WHERE n.nspname = 'hera_m3' AND t.typname = 'origen_recomendacion') THEN
        CREATE TYPE hera_m3.origen_recomendacion AS ENUM ('IA4', 'REGLA_ALTERNATIVA');
    END IF;
END $$;

-- =============================================================================
--  3. TABLAS DEL MODELO RELACIONAL (32 tablas)
-- =============================================================================

-- ---------- E1. Replica de presentacion del directorio de M2 (CU-M3-02) -------
CREATE TABLE hera_m3.empleado_ref (
    empleado_id      uuid         PRIMARY KEY,              -- Ref. logica a hera_m2.empleado
    codigo_empleado  varchar(20)  NOT NULL UNIQUE,
    nombre_completo  varchar(200) NOT NULL,
    puesto_id        uuid         NOT NULL,                 -- Ref. logica a hera_m2.puesto
    departamento_id  uuid         NOT NULL,                 -- Ref. logica a hera_m2.departamento
    empresa_id       uuid         NOT NULL,                 -- Ref. logica a hera_m2.empresa
    jefe_empleado_id uuid,                                  -- Ref. logica al jefe inmediato
    fecha_ingreso    date         NOT NULL,
    estado           varchar(20)  NOT NULL,
    sincronizado_en  timestamp    NOT NULL DEFAULT now(),
    CONSTRAINT ck_empleado_ref_estado
        CHECK (estado IN ('ACTIVO', 'VACACIONES', 'LICENCIA', 'SUSPENDIDO', 'CESADO'))
);

CREATE INDEX ix_empleado_ref_jefe  ON hera_m3.empleado_ref (jefe_empleado_id);
CREATE INDEX ix_empleado_ref_depto ON hera_m3.empleado_ref (departamento_id);

-- ---------- E2-E4. Modelo de competencias (CU-M3-01) -------------------------
CREATE TABLE hera_m3.competencia (
    competencia_id uuid         PRIMARY KEY DEFAULT gen_random_uuid(),
    codigo         varchar(20)  NOT NULL UNIQUE,
    nombre         varchar(120) NOT NULL UNIQUE,
    familia        varchar(60)  NOT NULL,
    definicion     text         NOT NULL,
    activa         boolean      NOT NULL DEFAULT true
);

CREATE TABLE hera_m3.nivel_dominio (
    competencia_id uuid     NOT NULL REFERENCES hera_m3.competencia (competencia_id) ON DELETE CASCADE,
    nivel          smallint NOT NULL,
    descriptor     text     NOT NULL,
    PRIMARY KEY (competencia_id, nivel),
    CONSTRAINT ck_nivel_dominio_rango CHECK (nivel BETWEEN 1 AND 5)
);

CREATE TABLE hera_m3.puesto_competencia (
    puesto_id       uuid     NOT NULL,                      -- Ref. logica a hera_m2.puesto
    competencia_id  uuid     NOT NULL REFERENCES hera_m3.competencia (competencia_id),
    nivel_requerido smallint NOT NULL,
    PRIMARY KEY (puesto_id, competencia_id),
    CONSTRAINT ck_puesto_comp_nivel CHECK (nivel_requerido BETWEEN 1 AND 5)
);

-- ---------- E5-E12. Gestion del desempeno (CU-M3-01 a CU-M3-06) ---------------
CREATE TABLE hera_m3.plantilla_evaluacion (
    plantilla_id uuid                   PRIMARY KEY DEFAULT gen_random_uuid(),
    nombre       varchar(120)           NOT NULL,
    tipo         hera_m3.tipo_plantilla NOT NULL,
    congelada    boolean                NOT NULL DEFAULT false,  -- RN-39
    creada_por   uuid                   NOT NULL,                -- Ref. logica a hera_core.usuario
    creada_en    timestamp              NOT NULL DEFAULT now()
);

CREATE TABLE hera_m3.criterio_plantilla (
    criterio_id    uuid         PRIMARY KEY DEFAULT gen_random_uuid(),
    plantilla_id   uuid         NOT NULL REFERENCES hera_m3.plantilla_evaluacion (plantilla_id) ON DELETE CASCADE,
    competencia_id uuid         NOT NULL REFERENCES hera_m3.competencia (competencia_id),
    ponderacion    numeric(5,2) NOT NULL,
    CONSTRAINT uq_criterio_plantilla   UNIQUE (plantilla_id, competencia_id),
    CONSTRAINT ck_criterio_ponderacion CHECK (ponderacion > 0 AND ponderacion <= 100)
);

CREATE TABLE hera_m3.ciclo_evaluacion (
    ciclo_id                uuid                 PRIMARY KEY DEFAULT gen_random_uuid(),
    plantilla_id            uuid                 NOT NULL REFERENCES hera_m3.plantilla_evaluacion (plantilla_id),
    nombre                  varchar(120)         NOT NULL,
    empresa_id              uuid,                -- NULL = corporativo; ref. logica a hera_m2.empresa
    fecha_apertura          date                 NOT NULL,
    fecha_cierre            date                 NOT NULL,
    antiguedad_minima_meses smallint             NOT NULL DEFAULT 3,
    estado                  hera_m3.estado_ciclo NOT NULL DEFAULT 'CONFIGURADO',
    publicado_en            timestamp,
    CONSTRAINT ck_ciclo_fechas      CHECK (fecha_apertura < fecha_cierre),
    CONSTRAINT ck_ciclo_antiguedad  CHECK (antiguedad_minima_meses >= 0),
    CONSTRAINT ck_ciclo_publicacion CHECK (estado NOT IN ('PUBLICADO', 'CERRADO') OR publicado_en IS NOT NULL)
);

CREATE TABLE hera_m3.participante_ciclo (
    ciclo_id         uuid                        NOT NULL REFERENCES hera_m3.ciclo_evaluacion (ciclo_id),
    empleado_id      uuid                        NOT NULL REFERENCES hera_m3.empleado_ref (empleado_id),
    estado           hera_m3.estado_participante NOT NULL DEFAULT 'PARTICIPANTE',
    motivo_exclusion hera_m3.motivo_exclusion,
    PRIMARY KEY (ciclo_id, empleado_id),
    CONSTRAINT ck_participante_motivo CHECK ((estado = 'EXCLUIDO') = (motivo_exclusion IS NOT NULL))
);

CREATE TABLE hera_m3.evaluacion (
    evaluacion_id     uuid                      PRIMARY KEY DEFAULT gen_random_uuid(),
    ciclo_id          uuid                      NOT NULL,
    evaluado_id       uuid                      NOT NULL,
    evaluador_id      uuid                      NOT NULL REFERENCES hera_m3.empleado_ref (empleado_id),
    tipo              hera_m3.tipo_evaluacion   NOT NULL,
    estado            hera_m3.estado_evaluacion NOT NULL DEFAULT 'PENDIENTE',
    enviada_en        timestamp,
    reabierta_por     uuid,                     -- Ref. logica a hera_core.usuario
    motivo_reapertura text,
    FOREIGN KEY (ciclo_id, evaluado_id) REFERENCES hera_m3.participante_ciclo (ciclo_id, empleado_id),
    CONSTRAINT uq_evaluacion            UNIQUE (ciclo_id, evaluado_id, evaluador_id, tipo),
    CONSTRAINT ck_evaluacion_auto       CHECK ((tipo = 'AUTOEVALUACION') = (evaluado_id = evaluador_id)),
    CONSTRAINT ck_evaluacion_envio      CHECK (estado <> 'ENVIADA' OR enviada_en IS NOT NULL),
    CONSTRAINT ck_evaluacion_reapertura CHECK (estado <> 'REABIERTA' OR (reabierta_por IS NOT NULL AND motivo_reapertura IS NOT NULL))
);

CREATE INDEX ix_evaluacion_pendientes
    ON hera_m3.evaluacion (ciclo_id, evaluador_id)
    WHERE estado IN ('PENDIENTE', 'BORRADOR', 'REABIERTA');

CREATE TABLE hera_m3.respuesta_evaluacion (
    evaluacion_id  uuid     NOT NULL REFERENCES hera_m3.evaluacion (evaluacion_id) ON DELETE CASCADE,
    competencia_id uuid     NOT NULL REFERENCES hera_m3.competencia (competencia_id),
    puntaje        smallint NOT NULL,
    comentario     text,
    PRIMARY KEY (evaluacion_id, competencia_id),
    CONSTRAINT ck_respuesta_puntaje CHECK (puntaje BETWEEN 1 AND 5)
);

CREATE TABLE hera_m3.resultado_competencia (
    resultado_id    uuid         PRIMARY KEY DEFAULT gen_random_uuid(),
    ciclo_id        uuid         NOT NULL,
    empleado_id     uuid         NOT NULL,
    competencia_id  uuid         NOT NULL REFERENCES hera_m3.competencia (competencia_id),
    puntaje_final   numeric(4,2) NOT NULL,
    nivel_alcanzado smallint     NOT NULL,
    publicado       boolean      NOT NULL DEFAULT false,
    FOREIGN KEY (ciclo_id, empleado_id) REFERENCES hera_m3.participante_ciclo (ciclo_id, empleado_id),
    CONSTRAINT uq_resultado         UNIQUE (ciclo_id, empleado_id, competencia_id),
    CONSTRAINT ck_resultado_puntaje CHECK (puntaje_final BETWEEN 1 AND 5),
    CONSTRAINT ck_resultado_nivel   CHECK (nivel_alcanzado BETWEEN 1 AND 5)
);

CREATE TABLE hera_m3.ajuste_calibracion (
    ajuste_id        uuid         PRIMARY KEY DEFAULT gen_random_uuid(),
    resultado_id     uuid         NOT NULL REFERENCES hera_m3.resultado_competencia (resultado_id),
    puntaje_anterior numeric(4,2) NOT NULL,
    puntaje_nuevo    numeric(4,2) NOT NULL,
    justificacion    text         NOT NULL,                 -- RN-43
    ajustado_por     uuid         NOT NULL,                 -- Ref. logica a hera_core.usuario
    ajustado_en      timestamp    NOT NULL DEFAULT now(),
    CONSTRAINT ck_ajuste_justificacion CHECK (length(trim(justificacion)) >= 10),
    CONSTRAINT ck_ajuste_cambio        CHECK (puntaje_anterior <> puntaje_nuevo)
);

-- ---------- E13-E14. Brechas y planes de desarrollo (CU-M3-07 a CU-M3-10) -----
CREATE TABLE hera_m3.brecha_competencia (
    brecha_id       uuid     PRIMARY KEY DEFAULT gen_random_uuid(),
    ciclo_id        uuid     NOT NULL,
    empleado_id     uuid     NOT NULL,
    competencia_id  uuid     NOT NULL REFERENCES hera_m3.competencia (competencia_id),
    nivel_requerido smallint NOT NULL,
    nivel_alcanzado smallint NOT NULL,
    brecha          smallint GENERATED ALWAYS AS (nivel_requerido - nivel_alcanzado) STORED,
    significativa   boolean  GENERATED ALWAYS AS ((nivel_requerido - nivel_alcanzado) >= 2) STORED,  -- RN-45
    FOREIGN KEY (ciclo_id, empleado_id) REFERENCES hera_m3.participante_ciclo (ciclo_id, empleado_id),
    CONSTRAINT uq_brecha         UNIQUE (ciclo_id, empleado_id, competencia_id),
    CONSTRAINT ck_brecha_niveles CHECK (nivel_requerido BETWEEN 1 AND 5 AND nivel_alcanzado BETWEEN 1 AND 5)
);

CREATE TABLE hera_m3.plan_desarrollo (
    plan_id      uuid                PRIMARY KEY DEFAULT gen_random_uuid(),
    empleado_id  uuid                NOT NULL,
    ciclo_id     uuid                NOT NULL,
    estado       hera_m3.estado_plan NOT NULL DEFAULT 'PROPUESTO',
    aprobado_por uuid,               -- Jefe inmediato (ref. logica a hera_m2.empleado / usuario)
    aprobado_en  timestamp,
    aceptado_en  timestamp,
    FOREIGN KEY (ciclo_id, empleado_id) REFERENCES hera_m3.participante_ciclo (ciclo_id, empleado_id),
    CONSTRAINT uq_plan            UNIQUE (empleado_id, ciclo_id),
    CONSTRAINT ck_plan_aprobacion CHECK (estado IN ('PROPUESTO', 'SIN_PLAN') OR (aprobado_por IS NOT NULL AND aprobado_en IS NOT NULL)),  -- RN-46
    CONSTRAINT ck_plan_aceptacion CHECK (estado NOT IN ('ACEPTADO', 'EN_EJECUCION', 'CUMPLIDO') OR aceptado_en IS NOT NULL)               -- RN-47
);

-- ---------- E15-E26. Capacitaciones y certificacion (CU-M3-11 a CU-M3-13) ----
CREATE TABLE hera_m3.curso (
    curso_id              uuid                    PRIMARY KEY DEFAULT gen_random_uuid(),
    codigo                varchar(20)             NOT NULL UNIQUE,
    nombre                varchar(150)            NOT NULL,
    objetivos             text                    NOT NULL,
    modalidad             hera_m3.modalidad_curso NOT NULL,
    duracion_horas        numeric(5,1)            NOT NULL,
    costo_referencial     numeric(10,2)           NOT NULL DEFAULT 0,
    nota_minima           numeric(4,2)            NOT NULL DEFAULT 14,
    escala_maxima         numeric(4,2)            NOT NULL DEFAULT 20,
    asistencia_minima_pct numeric(5,2)            NOT NULL DEFAULT 80,
    vigencia_meses        smallint,
    activo                boolean                 NOT NULL DEFAULT true,
    CONSTRAINT ck_curso_duracion   CHECK (duracion_horas > 0),
    CONSTRAINT ck_curso_costo      CHECK (costo_referencial >= 0),
    CONSTRAINT ck_curso_nota       CHECK (nota_minima > 0 AND nota_minima <= escala_maxima),
    CONSTRAINT ck_curso_asistencia CHECK (asistencia_minima_pct BETWEEN 0 AND 100),
    CONSTRAINT ck_curso_vigencia   CHECK (vigencia_meses IS NULL OR vigencia_meses > 0)
);

CREATE TABLE hera_m3.curso_competencia (
    curso_id       uuid     NOT NULL REFERENCES hera_m3.curso (curso_id) ON DELETE CASCADE,
    competencia_id uuid     NOT NULL REFERENCES hera_m3.competencia (competencia_id),
    nivel_alcanza  smallint NOT NULL,
    PRIMARY KEY (curso_id, competencia_id),
    CONSTRAINT ck_curso_comp_nivel CHECK (nivel_alcanza BETWEEN 1 AND 5)
);

CREATE TABLE hera_m3.programa_capacitacion (
    programa_id     uuid         PRIMARY KEY DEFAULT gen_random_uuid(),
    nombre          varchar(150) NOT NULL,
    departamento_id uuid,        -- NULL = corporativo; ref. logica a hera_m2.departamento
    anio            smallint     NOT NULL,
    creado_por      uuid         NOT NULL,                  -- Ref. logica a hera_core.usuario
    CONSTRAINT ck_programa_anio CHECK (anio BETWEEN 2026 AND 2100)
);

CREATE TABLE hera_m3.presupuesto_capacitacion (
    presupuesto_id     uuid          PRIMARY KEY DEFAULT gen_random_uuid(),
    departamento_id    uuid          NOT NULL,              -- Ref. logica a hera_m2.departamento
    anio               smallint      NOT NULL,
    monto_asignado     numeric(12,2) NOT NULL,
    monto_comprometido numeric(12,2) NOT NULL DEFAULT 0,
    CONSTRAINT uq_presupuesto        UNIQUE (departamento_id, anio),
    CONSTRAINT ck_presupuesto_montos CHECK (monto_asignado >= 0 AND monto_comprometido >= 0)
);

CREATE TABLE hera_m3.sesion_capacitacion (
    sesion_id      uuid                  PRIMARY KEY DEFAULT gen_random_uuid(),
    programa_id    uuid                  NOT NULL REFERENCES hera_m3.programa_capacitacion (programa_id),
    curso_id       uuid                  NOT NULL REFERENCES hera_m3.curso (curso_id),
    inicio         timestamp             NOT NULL,
    fin            timestamp             NOT NULL,
    lugar_o_enlace varchar(255)          NOT NULL,
    instructor     varchar(150)          NOT NULL,
    cupos          smallint              NOT NULL,
    cupos_ocupados smallint              NOT NULL DEFAULT 0,
    estado         hera_m3.estado_sesion NOT NULL DEFAULT 'PROGRAMADA',
    CONSTRAINT ck_sesion_horario CHECK (inicio < fin),
    CONSTRAINT ck_sesion_cupos   CHECK (cupos > 0 AND cupos_ocupados BETWEEN 0 AND cupos),  -- RN-49
    CONSTRAINT ex_sesion_instructor EXCLUDE USING gist (
        instructor WITH =,
        tsrange(inicio, fin) WITH &&
    ) WHERE (estado <> 'CANCELADA')
);

CREATE TABLE hera_m3.actividad_plan (
    actividad_id    uuid                     PRIMARY KEY DEFAULT gen_random_uuid(),
    plan_id         uuid                     NOT NULL REFERENCES hera_m3.plan_desarrollo (plan_id) ON DELETE CASCADE,
    brecha_id       uuid                     REFERENCES hera_m3.brecha_competencia (brecha_id),
    tipo            hera_m3.tipo_actividad   NOT NULL,
    curso_id        uuid                     REFERENCES hera_m3.curso (curso_id),
    descripcion     varchar(255)             NOT NULL,
    responsable_id  uuid                     NOT NULL,      -- Ref. logica a empleado_ref
    fecha_limite    date                     NOT NULL,
    estado          hera_m3.estado_actividad NOT NULL DEFAULT 'PENDIENTE',
    motivo_descarte text,
    CONSTRAINT ck_actividad_curso    CHECK ((tipo = 'CURSO') = (curso_id IS NOT NULL)),
    CONSTRAINT ck_actividad_descarte CHECK (estado <> 'DESCARTADA' OR motivo_descarte IS NOT NULL)
);

CREATE TABLE hera_m3.inscripcion (
    inscripcion_id          uuid                       PRIMARY KEY DEFAULT gen_random_uuid(),
    sesion_id               uuid                       NOT NULL REFERENCES hera_m3.sesion_capacitacion (sesion_id),
    empleado_id             uuid                       NOT NULL REFERENCES hera_m3.empleado_ref (empleado_id),
    actividad_id            uuid                       REFERENCES hera_m3.actividad_plan (actividad_id),
    estado                  hera_m3.estado_inscripcion NOT NULL DEFAULT 'INSCRITA',
    solicitada_en           timestamp                  NOT NULL DEFAULT clock_timestamp(), -- Orden lista de espera
    autorizada_por          uuid,                      -- RN-50 (ref. logica)
    motivo_no_certificacion varchar(30),
    CONSTRAINT uq_inscripcion       UNIQUE (sesion_id, empleado_id),
    CONSTRAINT ck_inscripcion_motivo CHECK (
        estado <> 'NO_CERTIFICADA'
        OR motivo_no_certificacion IN ('NOTA', 'ASISTENCIA', 'NOTA_Y_ASISTENCIA')
    )
);

CREATE INDEX ix_inscripcion_espera
    ON hera_m3.inscripcion (sesion_id, solicitada_en)
    WHERE estado = 'EN_LISTA_ESPERA';

CREATE TABLE hera_m3.asistencia_sesion (
    inscripcion_id uuid    NOT NULL REFERENCES hera_m3.inscripcion (inscripcion_id) ON DELETE CASCADE,
    fecha          date    NOT NULL,
    asistio        boolean NOT NULL,
    registrado_por uuid    NOT NULL,                        -- Ref. logica a hera_core.usuario
    PRIMARY KEY (inscripcion_id, fecha)
);

CREATE TABLE hera_m3.nota_curso (
    inscripcion_id uuid         PRIMARY KEY REFERENCES hera_m3.inscripcion (inscripcion_id) ON DELETE CASCADE,
    nota           numeric(4,2) NOT NULL,
    escala_maxima  numeric(4,2) NOT NULL DEFAULT 20,
    fecha          date         NOT NULL,
    CONSTRAINT ck_nota_escala CHECK (nota >= 0 AND nota <= escala_maxima)
);

CREATE TABLE hera_m3.certificacion (
    certificacion_id   uuid         PRIMARY KEY DEFAULT gen_random_uuid(),
    inscripcion_id     uuid         NOT NULL UNIQUE REFERENCES hera_m3.inscripcion (inscripcion_id),
    codigo_verificable varchar(24)  NOT NULL UNIQUE DEFAULT upper(substr(encode(gen_random_bytes(12), 'hex'), 1, 16)),
    nota_obtenida      numeric(4,2) NOT NULL,
    asistencia_pct     numeric(5,2) NOT NULL,
    emitida_en         timestamp    NOT NULL DEFAULT now(),
    vigente_hasta      date,
    CONSTRAINT ck_cert_asistencia CHECK (asistencia_pct BETWEEN 0 AND 100)
);

CREATE TABLE hera_m3.evento_saliente (
    evento_id      uuid                  PRIMARY KEY DEFAULT gen_random_uuid(), -- Idempotencia en M2
    tipo           varchar(40)           NOT NULL,
    agregado_id    uuid                  NOT NULL,          -- certificacion_id
    payload        jsonb                 NOT NULL,
    estado         hera_m3.estado_evento NOT NULL DEFAULT 'PENDIENTE',
    intentos       smallint              NOT NULL DEFAULT 0,
    correlacion_id uuid                  NOT NULL DEFAULT gen_random_uuid(),
    creado_en      timestamp             NOT NULL DEFAULT now(),
    notificado_en  timestamp,
    CONSTRAINT ck_evento_tipo       CHECK (tipo IN ('CERTIFICACION_OBTENIDA')),
    CONSTRAINT ck_evento_intentos   CHECK (intentos BETWEEN 0 AND 3),
    CONSTRAINT ck_evento_notificado CHECK (estado <> 'NOTIFICADO' OR notificado_en IS NOT NULL)
);

CREATE INDEX ix_evento_pendiente
    ON hera_m3.evento_saliente (creado_en)
    WHERE estado = 'PENDIENTE';

CREATE TABLE hera_m3.recomendacion_curso (
    recomendacion_id     uuid                         PRIMARY KEY DEFAULT gen_random_uuid(),
    brecha_id            uuid                         NOT NULL REFERENCES hera_m3.brecha_competencia (brecha_id),
    curso_id             uuid                         NOT NULL REFERENCES hera_m3.curso (curso_id),
    afinidad             numeric(4,3)                 NOT NULL,
    origen               hera_m3.origen_recomendacion NOT NULL,
    justificacion        text                         NOT NULL, -- RN-61: factores visibles
    decision_asistida_id uuid,                        -- Ref. logica a hera_core.decision_asistida
    aceptada             boolean,                     -- NULL = sin decidir
    CONSTRAINT uq_recomendacion          UNIQUE (brecha_id, curso_id),
    CONSTRAINT ck_recomendacion_afinidad CHECK (afinidad BETWEEN 0 AND 1)
);

-- ---------- E27-E32. Talento y sucesion (CU-M3-14 y CU-M3-15) ----------------
CREATE TABLE hera_m3.factor_matriz (
    factor_id uuid               PRIMARY KEY DEFAULT gen_random_uuid(),
    eje       hera_m3.eje_matriz NOT NULL,
    nombre    varchar(80)        NOT NULL,
    peso      numeric(5,2)       NOT NULL,
    activo    boolean            NOT NULL DEFAULT true,
    CONSTRAINT uq_factor      UNIQUE (eje, nombre),
    CONSTRAINT ck_factor_peso CHECK (peso > 0 AND peso <= 100)
);

CREATE TABLE hera_m3.ubicacion_matriz (
    ciclo_id           uuid         NOT NULL,
    empleado_id        uuid         NOT NULL,
    puntaje_desempeno  numeric(4,2) NOT NULL,
    puntaje_potencial  numeric(4,2) NOT NULL,
    banda_desempeno    smallint     NOT NULL,
    banda_potencial    smallint     NOT NULL,
    cuadrante          smallint     GENERATED ALWAYS AS ((banda_potencial - 1) * 3 + banda_desempeno) STORED,
    factores_aplicados jsonb        NOT NULL,               -- RN-53: factores y pesos visibles
    calculado_en       timestamp    NOT NULL DEFAULT now(),
    PRIMARY KEY (ciclo_id, empleado_id),
    FOREIGN KEY (ciclo_id, empleado_id) REFERENCES hera_m3.participante_ciclo (ciclo_id, empleado_id),
    CONSTRAINT ck_ubicacion_bandas CHECK (banda_desempeno BETWEEN 1 AND 3 AND banda_potencial BETWEEN 1 AND 3)
);

CREATE TABLE hera_m3.propuesta_alto_potencial (
    propuesta_id  uuid      PRIMARY KEY DEFAULT gen_random_uuid(),
    ciclo_id      uuid      NOT NULL,
    empleado_id   uuid      NOT NULL,
    propuesto_por uuid      NOT NULL,                       -- Jefe (ref. logica)
    justificacion text      NOT NULL,
    discrepancia  boolean   NOT NULL,
    propuesto_en  timestamp NOT NULL DEFAULT now(),
    FOREIGN KEY (ciclo_id, empleado_id) REFERENCES hera_m3.ubicacion_matriz (ciclo_id, empleado_id),
    CONSTRAINT uq_propuesta UNIQUE (ciclo_id, empleado_id)
);

CREATE TABLE hera_m3.plan_sucesion (
    plan_sucesion_id uuid                    PRIMARY KEY DEFAULT gen_random_uuid(),
    nombre           varchar(120)            NOT NULL,
    vigente_desde    date                    NOT NULL,
    vigente_hasta    date                    NOT NULL,
    estado           hera_m3.estado_sucesion NOT NULL DEFAULT 'PROPUESTO',
    decidido_por     uuid,                   -- Gerente RR. HH. (ref. logica)
    decidido_en      timestamp,
    fundamento       text,
    CONSTRAINT ck_sucesion_vigencia CHECK (vigente_desde < vigente_hasta),
    CONSTRAINT ck_sucesion_decision CHECK (
        estado IN ('PROPUESTO', 'VENCIDO')
        OR (decidido_por IS NOT NULL AND decidido_en IS NOT NULL AND fundamento IS NOT NULL)
    )
);

CREATE TABLE hera_m3.puesto_critico (
    puesto_critico_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    plan_sucesion_id  uuid NOT NULL REFERENCES hera_m3.plan_sucesion (plan_sucesion_id) ON DELETE CASCADE,
    posicion_id       uuid NOT NULL,                        -- Ref. logica a hera_m2.posicion
    titular_id        uuid REFERENCES hera_m3.empleado_ref (empleado_id),
    motivo_criticidad text NOT NULL,
    CONSTRAINT uq_puesto_critico UNIQUE (plan_sucesion_id, posicion_id)
);

CREATE TABLE hera_m3.sucesor (
    puesto_critico_id uuid                        NOT NULL REFERENCES hera_m3.puesto_critico (puesto_critico_id) ON DELETE CASCADE,
    empleado_id       uuid                        NOT NULL REFERENCES hera_m3.empleado_ref (empleado_id),
    prioridad         smallint                    NOT NULL,
    preparacion       hera_m3.preparacion_sucesor NOT NULL,
    PRIMARY KEY (puesto_critico_id, empleado_id),
    CONSTRAINT uq_sucesor_prioridad UNIQUE (puesto_critico_id, prioridad),
    CONSTRAINT ck_sucesor_prioridad CHECK (prioridad BETWEEN 1 AND 5)
);

-- =============================================================================
--  4. FUNCIONES Y DISPARADORES DE INTEGRIDAD DE NEGOCIO (7 disparadores)
-- =============================================================================

-- RI-M3-03: la plantilla congelada no admite cambios en sus criterios (RN-39)
CREATE OR REPLACE FUNCTION hera_m3.fn_bloquear_plantilla_congelada() RETURNS trigger AS $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM hera_m3.plantilla_evaluacion p
         WHERE p.plantilla_id = COALESCE(NEW.plantilla_id, OLD.plantilla_id)
           AND p.congelada
    ) THEN
        RAISE EXCEPTION 'La plantilla esta congelada: el ciclo ya fue abierto (RN-39)';
    END IF;
    RETURN COALESCE(NEW, OLD);
END $$ LANGUAGE plpgsql;

CREATE TRIGGER tg_criterio_congelado
    BEFORE INSERT OR UPDATE OR DELETE ON hera_m3.criterio_plantilla
    FOR EACH ROW EXECUTE FUNCTION hera_m3.fn_bloquear_plantilla_congelada();

-- RI-M3-02: al congelar, las ponderaciones deben sumar exactamente 100 %
CREATE OR REPLACE FUNCTION hera_m3.fn_validar_ponderacion() RETURNS trigger AS $$
DECLARE
    v_suma numeric;
BEGIN
    IF NEW.congelada AND NOT OLD.congelada THEN
        SELECT COALESCE(SUM(ponderacion), 0) INTO v_suma
          FROM hera_m3.criterio_plantilla
         WHERE plantilla_id = NEW.plantilla_id;
        IF v_suma <> 100 THEN
            RAISE EXCEPTION 'Las ponderaciones suman % y deben sumar 100', v_suma;
        END IF;
    ELSIF OLD.congelada AND NOT NEW.congelada THEN
        RAISE EXCEPTION 'Una plantilla congelada no se puede descongelar (RN-39)';
    END IF;
    RETURN NEW;
END $$ LANGUAGE plpgsql;

CREATE TRIGGER tg_plantilla_ponderacion
    BEFORE UPDATE OF congelada ON hera_m3.plantilla_evaluacion
    FOR EACH ROW EXECUTE FUNCTION hera_m3.fn_validar_ponderacion();

-- RI-M3-05: una evaluacion ENVIADA no se modifica sin reapertura expresa (RN-42)
CREATE OR REPLACE FUNCTION hera_m3.fn_respuesta_inmutable() RETURNS trigger AS $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM hera_m3.evaluacion e
         WHERE e.evaluacion_id = COALESCE(NEW.evaluacion_id, OLD.evaluacion_id)
           AND e.estado = 'ENVIADA'
    ) THEN
        RAISE EXCEPTION 'Evaluacion enviada: requiere reapertura autorizada (RN-42)';
    END IF;
    RETURN COALESCE(NEW, OLD);
END $$ LANGUAGE plpgsql;

CREATE TRIGGER tg_respuesta_inmutable
    BEFORE INSERT OR UPDATE OR DELETE ON hera_m3.respuesta_evaluacion
    FOR EACH ROW EXECUTE FUNCTION hera_m3.fn_respuesta_inmutable();

-- RI-M3-06: no se calibra ni publica con evaluaciones pendientes (RN-40, RF-M3-13)
CREATE OR REPLACE FUNCTION hera_m3.fn_bloquear_calibracion() RETURNS trigger AS $$
DECLARE
    v_pend integer;
BEGIN
    IF NEW.estado IN ('EN_CALIBRACION', 'PUBLICADO') AND OLD.estado = 'ABIERTO' THEN
        SELECT count(*) INTO v_pend
          FROM hera_m3.evaluacion
         WHERE ciclo_id = NEW.ciclo_id
           AND estado <> 'ENVIADA';
        IF v_pend > 0 THEN
            RAISE EXCEPTION 'Existen % evaluaciones pendientes en el ciclo (RF-M3-13)', v_pend;
        END IF;
    END IF;
    RETURN NEW;
END $$ LANGUAGE plpgsql;

CREATE TRIGGER tg_ciclo_calibracion
    BEFORE UPDATE OF estado ON hera_m3.ciclo_evaluacion
    FOR EACH ROW EXECUTE FUNCTION hera_m3.fn_bloquear_calibracion();

-- RI-M3-09: la certificacion exige nota y asistencia minimas (RN-51) y calcula vigencia
CREATE OR REPLACE FUNCTION hera_m3.fn_validar_certificacion() RETURNS trigger AS $$
DECLARE
    v_nota_min numeric;
    v_asis_min numeric;
    v_vig      smallint;
BEGIN
    SELECT c.nota_minima, c.asistencia_minima_pct, c.vigencia_meses
      INTO v_nota_min, v_asis_min, v_vig
      FROM hera_m3.inscripcion i
      JOIN hera_m3.sesion_capacitacion s ON s.sesion_id = i.sesion_id
      JOIN hera_m3.curso c ON c.curso_id = s.curso_id
     WHERE i.inscripcion_id = NEW.inscripcion_id;

    IF NEW.nota_obtenida < v_nota_min OR NEW.asistencia_pct < v_asis_min THEN
        RAISE EXCEPTION 'No cumple nota minima (%) o asistencia minima (%) (RN-51)', v_nota_min, v_asis_min;
    END IF;

    IF NEW.vigente_hasta IS NULL AND v_vig IS NOT NULL THEN
        NEW.vigente_hasta := (NEW.emitida_en + make_interval(months => v_vig))::date;
    END IF;
    RETURN NEW;
END $$ LANGUAGE plpgsql;

CREATE TRIGGER tg_certificacion_requisitos
    BEFORE INSERT ON hera_m3.certificacion
    FOR EACH ROW EXECUTE FUNCTION hera_m3.fn_validar_certificacion();

-- RI-M3-16: bandeja de salida transaccional (certificado + evento a M2 en la misma transaccion)
CREATE OR REPLACE FUNCTION hera_m3.fn_certificacion_outbox() RETURNS trigger AS $$
DECLARE
    v_emp   uuid;
    v_curso varchar(20);
BEGIN
    UPDATE hera_m3.inscripcion
       SET estado = 'CERTIFICADA'
     WHERE inscripcion_id = NEW.inscripcion_id
     RETURNING empleado_id INTO v_emp;

    SELECT c.codigo INTO v_curso
      FROM hera_m3.inscripcion i
      JOIN hera_m3.sesion_capacitacion s ON s.sesion_id = i.sesion_id
      JOIN hera_m3.curso c ON c.curso_id = s.curso_id
     WHERE i.inscripcion_id = NEW.inscripcion_id;

    INSERT INTO hera_m3.evento_saliente (tipo, agregado_id, payload)
    VALUES (
        'CERTIFICACION_OBTENIDA',
        NEW.certificacion_id,
        jsonb_build_object(
            'empleado_id',        v_emp,
            'curso',              v_curso,
            'codigo_verificable', NEW.codigo_verificable,
            'nota',               NEW.nota_obtenida,
            'asistencia_pct',     NEW.asistencia_pct,
            'emitida_en',         NEW.emitida_en,
            'vigente_hasta',      NEW.vigente_hasta
        )
    );
    RETURN NEW;
END $$ LANGUAGE plpgsql;

CREATE TRIGGER tg_certificacion_outbox
    AFTER INSERT ON hera_m3.certificacion
    FOR EACH ROW EXECUTE FUNCTION hera_m3.fn_certificacion_outbox();

-- RI-M3-17: control de cupos y promocion automatica de lista de espera (RN-49)
CREATE OR REPLACE FUNCTION hera_m3.fn_inscripcion_cupos() RETURNS trigger AS $$
DECLARE
    v_s hera_m3.sesion_capacitacion%ROWTYPE;
BEGIN
    SELECT * INTO v_s
      FROM hera_m3.sesion_capacitacion
     WHERE sesion_id = NEW.sesion_id
       FOR UPDATE;

    IF v_s.estado IN ('FINALIZADA', 'CANCELADA') THEN
        RAISE EXCEPTION 'La sesion esta % y no admite inscripciones', v_s.estado;
    END IF;

    IF NEW.estado = 'INSCRITA' THEN
        IF v_s.cupos_ocupados < v_s.cupos THEN
            UPDATE hera_m3.sesion_capacitacion
               SET cupos_ocupados = cupos_ocupados + 1
             WHERE sesion_id = NEW.sesion_id;
        ELSE
            NEW.estado := 'EN_LISTA_ESPERA';
        END IF;
    END IF;
    RETURN NEW;
END $$ LANGUAGE plpgsql;

CREATE TRIGGER tg_inscripcion_cupos
    BEFORE INSERT ON hera_m3.inscripcion
    FOR EACH ROW EXECUTE FUNCTION hera_m3.fn_inscripcion_cupos();

CREATE OR REPLACE FUNCTION hera_m3.fn_inscripcion_baja() RETURNS trigger AS $$
DECLARE
    v_sig uuid;
BEGIN
    IF OLD.estado = 'INSCRITA' AND NEW.estado = 'DADA_DE_BAJA' THEN
        SELECT inscripcion_id INTO v_sig
          FROM hera_m3.inscripcion
         WHERE sesion_id = NEW.sesion_id
           AND estado = 'EN_LISTA_ESPERA'
         ORDER BY solicitada_en
         LIMIT 1
           FOR UPDATE;

        IF v_sig IS NULL THEN
            UPDATE hera_m3.sesion_capacitacion
               SET cupos_ocupados = cupos_ocupados - 1
             WHERE sesion_id = NEW.sesion_id;
        ELSE
            UPDATE hera_m3.inscripcion
               SET estado = 'INSCRITA'
             WHERE inscripcion_id = v_sig;
        END IF;
    END IF;
    RETURN NEW;
END $$ LANGUAGE plpgsql;

CREATE TRIGGER tg_inscripcion_baja
    AFTER UPDATE OF estado ON hera_m3.inscripcion
    FOR EACH ROW EXECUTE FUNCTION hera_m3.fn_inscripcion_baja();

-- =============================================================================
--  5. VISTAS DE INDICADORES DE TALENTO (CU-M3-16, RF-M3-35)
-- =============================================================================

CREATE OR REPLACE VIEW hera_m3.v_horas_formacion AS
SELECT i.empleado_id,
       date_part('year', s.inicio)::int AS anio,
       SUM(c.duracion_horas)            AS horas
  FROM hera_m3.inscripcion i
  JOIN hera_m3.sesion_capacitacion s ON s.sesion_id = i.sesion_id
  JOIN hera_m3.curso c ON c.curso_id = s.curso_id
 WHERE i.estado IN ('ASISTIDA', 'CERTIFICADA', 'NO_CERTIFICADA')
 GROUP BY i.empleado_id, date_part('year', s.inicio);

CREATE OR REPLACE VIEW hera_m3.v_cobertura_sucesion AS
SELECT p.plan_sucesion_id,
       p.nombre,
       count(DISTINCT pc.puesto_critico_id) AS puestos_criticos,
       count(DISTINCT pc.puesto_critico_id) FILTER (WHERE s.empleado_id IS NOT NULL) AS con_sucesor,
       round(
           100.0 * count(DISTINCT pc.puesto_critico_id) FILTER (WHERE s.empleado_id IS NOT NULL)
           / NULLIF(count(DISTINCT pc.puesto_critico_id), 0),
           1
       ) AS cobertura_pct
  FROM hera_m3.plan_sucesion p
  JOIN hera_m3.puesto_critico pc ON pc.plan_sucesion_id = p.plan_sucesion_id
  LEFT JOIN hera_m3.sucesor s ON s.puesto_critico_id = pc.puesto_critico_id
 GROUP BY p.plan_sucesion_id, p.nombre;

CREATE OR REPLACE VIEW hera_m3.v_avance_ciclo AS
SELECT c.ciclo_id,
       c.nombre,
       c.estado,
       count(e.evaluacion_id) AS evaluaciones,
       count(e.evaluacion_id) FILTER (WHERE e.estado = 'ENVIADA') AS enviadas,
       round(
           100.0 * count(e.evaluacion_id) FILTER (WHERE e.estado = 'ENVIADA')
           / NULLIF(count(e.evaluacion_id), 0),
           1
       ) AS avance_pct
  FROM hera_m3.ciclo_evaluacion c
  LEFT JOIN hera_m3.evaluacion e ON e.ciclo_id = c.ciclo_id
 GROUP BY c.ciclo_id, c.nombre, c.estado;

CREATE OR REPLACE VIEW hera_m3.v_cierre_brechas AS
SELECT b.ciclo_id,
       count(*) AS brechas_significativas,
       count(*) FILTER (
           WHERE EXISTS (
               SELECT 1 FROM hera_m3.actividad_plan a
                WHERE a.brecha_id = b.brecha_id
                  AND a.estado = 'CUMPLIDA'
           )
       ) AS brechas_atendidas
  FROM hera_m3.brecha_competencia b
 WHERE b.significativa
 GROUP BY b.ciclo_id;

-- =============================================================================
--  6. DICCIONARIO DE DATOS Y DOCUMENTACION DE REFERENCIAS LOGICAS (ADR-02)
-- =============================================================================

COMMENT ON TABLE hera_m3.empleado_ref             IS 'E1 Replica de presentacion del directorio de M2';
COMMENT ON TABLE hera_m3.competencia              IS 'E2 Catalogo unico de competencias (RN-38)';
COMMENT ON TABLE hera_m3.nivel_dominio            IS 'E3 Descriptores de los niveles 1 a 5';
COMMENT ON TABLE hera_m3.puesto_competencia       IS 'E4 Perfil de competencias del puesto';
COMMENT ON TABLE hera_m3.plantilla_evaluacion     IS 'E5 Plantilla 90/180/360; se congela al abrir';
COMMENT ON TABLE hera_m3.criterio_plantilla       IS 'E6 Competencias ponderadas de la plantilla';
COMMENT ON TABLE hera_m3.ciclo_evaluacion         IS 'E7 Ciclo de evaluacion con periodo y estado';
COMMENT ON TABLE hera_m3.participante_ciclo       IS 'E8 Convocados, excluidos u observados';
COMMENT ON TABLE hera_m3.evaluacion               IS 'E9 Evaluacion por evaluador y tipo';
COMMENT ON TABLE hera_m3.respuesta_evaluacion     IS 'E10 Puntaje y comentario por competencia';
COMMENT ON TABLE hera_m3.resultado_competencia    IS 'E11 Resultado consolidado y calibrado';
COMMENT ON TABLE hera_m3.ajuste_calibracion       IS 'E12 Bitacora de ajustes (RN-43)';
COMMENT ON TABLE hera_m3.brecha_competencia       IS 'E13 Brecha requerido - alcanzado (generada)';
COMMENT ON TABLE hera_m3.plan_desarrollo          IS 'E14 Plan de desarrollo por ciclo';
COMMENT ON TABLE hera_m3.curso                    IS 'E15 Catalogo de cursos y minimos';
COMMENT ON TABLE hera_m3.curso_competencia        IS 'E16 Competencias que desarrolla el curso';
COMMENT ON TABLE hera_m3.programa_capacitacion    IS 'E17 Programa anual por area';
COMMENT ON TABLE hera_m3.presupuesto_capacitacion IS 'E18 Presupuesto por area y anio (RN-50)';
COMMENT ON TABLE hera_m3.sesion_capacitacion      IS 'E19 Sesion con instructor y cupos';
COMMENT ON TABLE hera_m3.actividad_plan           IS 'E20 Actividades del plan';
COMMENT ON TABLE hera_m3.inscripcion              IS 'E21 Inscripcion y lista de espera';
COMMENT ON TABLE hera_m3.asistencia_sesion        IS 'E22 Asistencia diaria';
COMMENT ON TABLE hera_m3.nota_curso               IS 'E23 Nota final del curso';
COMMENT ON TABLE hera_m3.certificacion            IS 'E24 Certificado con codigo verificable';
COMMENT ON TABLE hera_m3.evento_saliente          IS 'E25 Bandeja de salida hacia M2';
COMMENT ON TABLE hera_m3.recomendacion_curso      IS 'E26 Recomendacion IA4 o regla alternativa';
COMMENT ON TABLE hera_m3.factor_matriz            IS 'E27 Factores y pesos de la matriz 9-box';
COMMENT ON TABLE hera_m3.ubicacion_matriz         IS 'E28 Ubicacion en la matriz por ciclo';
COMMENT ON TABLE hera_m3.propuesta_alto_potencial IS 'E29 Propuestas de altos potenciales';
COMMENT ON TABLE hera_m3.plan_sucesion            IS 'E30 Plan de sucesion y decision';
COMMENT ON TABLE hera_m3.puesto_critico           IS 'E31 Posiciones criticas del plan';
COMMENT ON TABLE hera_m3.sucesor                  IS 'E32 Sucesores con prioridad y preparacion';

COMMENT ON COLUMN hera_m3.empleado_ref.empleado_id            IS 'REFERENCIA LOGICA a hera_m2.empleado (ADR-02). Sincronizada por delta.';
COMMENT ON COLUMN hera_m3.empleado_ref.puesto_id              IS 'REFERENCIA LOGICA a hera_m2.puesto (ADR-02).';
COMMENT ON COLUMN hera_m3.empleado_ref.departamento_id        IS 'REFERENCIA LOGICA a hera_m2.departamento (ADR-02).';
COMMENT ON COLUMN hera_m3.empleado_ref.empresa_id             IS 'REFERENCIA LOGICA a hera_m2.empresa (ADR-02).';
COMMENT ON COLUMN hera_m3.puesto_competencia.puesto_id        IS 'REFERENCIA LOGICA a hera_m2.puesto (ADR-02).';
COMMENT ON COLUMN hera_m3.ciclo_evaluacion.empresa_id         IS 'REFERENCIA LOGICA a hera_m2.empresa (NULL = corporativo).';
COMMENT ON COLUMN hera_m3.programa_capacitacion.departamento_id IS 'REFERENCIA LOGICA a hera_m2.departamento (NULL = corporativo).';
COMMENT ON COLUMN hera_m3.presupuesto_capacitacion.departamento_id IS 'REFERENCIA LOGICA a hera_m2.departamento (ADR-02).';
COMMENT ON COLUMN hera_m3.puesto_critico.posicion_id          IS 'REFERENCIA LOGICA a hera_m2.posicion (ADR-02).';
COMMENT ON COLUMN hera_m3.recomendacion_curso.decision_asistida_id IS 'REFERENCIA LOGICA a hera_core.decision_asistida (ADR-02).';

-- =============================================================================
--  BLOQUE INTEGRADO: ESQUEMA hera_m1 (v2.0 — Equipo G)
--  Macromodulo 1: Atraccion y Vinculacion del Talento
--
--  18 tablas: 11 entidades del MER (tablas 50 a 60), 4 relaciones N:M
--  (tablas 73, 82, 83 y 84), la replica de posiciones de M2 (Contrato 3),
--  la bandeja de salida hacia M2 (Contrato 4) y la bitacora del modulo.
--
--  Cambios frente a la v1.1 (S09, Neon):
--    * Llave primaria uuid como en hera_core, hera_m2 y hera_m3; el codigo
--      del MER (REQ-000001, VAC-000001...) se conserva como llave candidata.
--    * Las referencias a M2 y M3 son uuid reales de esas tablas (ADR-02:
--      sin FOREIGN KEY entre esquemas, documentadas con COMMENT ON COLUMN).
--    * Dominios como tipos ENUM del esquema; columnas de trazabilidad
--      creado_en / creado_por / actualizado_en / actualizado_por / activo.
--    * Candidato guarda sus datos de contacto y el documento cifrado: la
--      Persona de M2 recien existe cuando la contratacion se finaliza.
--    * datos_extraidos (IA1) y decision_asistida_id (IA2) resuelven el
--      pendiente de S09 sobre donde guardar lo que extrae la IA.
-- =============================================================================

CREATE SCHEMA IF NOT EXISTS hera_m1;
COMMENT ON SCHEMA hera_m1 IS 'M1 Atraccion y Vinculacion del Talento. Equipo G.';

-- -----------------------------------------------------------------------------
--  1. DOMINIOS (18 tipos enumerados)
-- -----------------------------------------------------------------------------
CREATE TYPE hera_m1.motivo_requisicion     AS ENUM ('NUEVA','REEMPLAZO','CAMPANA');
CREATE TYPE hera_m1.urgencia_requisicion   AS ENUM ('NORMAL','ALTA','CRITICA');
CREATE TYPE hera_m1.estado_requisicion     AS ENUM ('REGISTRADA','VALIDADA','EN_PROCESO','CUBIERTA','RECHAZADA');
CREATE TYPE hera_m1.regimen_laboral        AS ENUM ('GENERAL','AGRARIO');
CREATE TYPE hera_m1.estado_vacante         AS ENUM ('BORRADOR','PUBLICADA','EN_EVALUACION','CUBIERTA','DESIERTA','CANCELADA');
CREATE TYPE hera_m1.tipo_etapa             AS ENUM ('FILTRO_DOCUMENTAL','PRUEBA_PSICOTECNICA','PRUEBA_TECNICA','ENTREVISTA');
CREATE TYPE hera_m1.rol_responsable        AS ENUM ('ESPECIALISTA_SELECCION','JEFE_AREA','PSICOLOGO');
CREATE TYPE hera_m1.tipo_fuente            AS ENUM ('PORTAL_PROPIO','BOLSA_EXTERNA','REFERIDO','FERIA_LABORAL','RED_SOCIAL');
CREATE TYPE hera_m1.estado_candidato       AS ENUM ('NUEVO','EN_PROCESO','CONTRATADO','DESCARTADO','BANCO_TALENTO');
CREATE TYPE hera_m1.estado_postulacion     AS ENUM ('RECIBIDA','PRESELECCIONADA','EN_EVALUACION','FINALISTA','CONTRATADA','DESCARTADA');
CREATE TYPE hera_m1.motivo_descarte        AS ENUM ('NO_CUMPLE_PERFIL','NO_SUPERA_ETAPA','DESISTE','NO_SE_PRESENTA','OTRO');
CREATE TYPE hera_m1.modalidad_entrevista   AS ENUM ('PRESENCIAL','VIRTUAL');
CREATE TYPE hera_m1.resultado_entrevista   AS ENUM ('APROBADO','DESAPROBADO','NO_SE_PRESENTO');
CREATE TYPE hera_m1.tipo_contrato_oferta   AS ENUM ('INDETERMINADO','SUJETO_A_MODALIDAD');
CREATE TYPE hera_m1.estado_oferta          AS ENUM ('EN_APROBACION','APROBADA','ENVIADA','ACEPTADA','RECHAZADA','CADUCADA','ANULADA');
CREATE TYPE hera_m1.estado_documento       AS ENUM ('PENDIENTE','CARGADO','VERIFICADO','OBSERVADO');
CREATE TYPE hera_m1.decision_aprobacion    AS ENUM ('APROBADA','RECHAZADA');
CREATE TYPE hera_m1.estado_evento          AS ENUM ('PENDIENTE','NOTIFICADO','FALLIDO');

-- Secuencias de los codigos del MER (formato XXX-000001)
CREATE SEQUENCE hera_m1.seq_requisicion;
CREATE SEQUENCE hera_m1.seq_vacante;
CREATE SEQUENCE hera_m1.seq_plantilla_aviso;
CREATE SEQUENCE hera_m1.seq_etapa_evaluacion;
CREATE SEQUENCE hera_m1.seq_fuente_reclutamiento;
CREATE SEQUENCE hera_m1.seq_candidato;
CREATE SEQUENCE hera_m1.seq_consentimiento;
CREATE SEQUENCE hera_m1.seq_postulacion;
CREATE SEQUENCE hera_m1.seq_entrevista;
CREATE SEQUENCE hera_m1.seq_oferta;
CREATE SEQUENCE hera_m1.seq_documento_ingreso;

-- -----------------------------------------------------------------------------
--  2. TABLAS
-- -----------------------------------------------------------------------------

-- ---------- Contrato 3: replica local de las posiciones de M2 ----------------
CREATE TABLE hera_m1.posicion_ref (
    posicion_id      uuid          PRIMARY KEY,               -- Ref. logica a hera_m2.posicion
    codigo_posicion  varchar(20)   NOT NULL UNIQUE,
    puesto_id        uuid          NOT NULL,                  -- Ref. logica a hera_m2.puesto
    puesto_codigo    varchar(20)   NOT NULL,
    puesto_nombre    varchar(100)  NOT NULL,
    departamento_id  uuid          NOT NULL,                  -- Ref. logica a hera_m2.departamento
    sede_id          uuid          NOT NULL,                  -- Ref. logica a hera_m2.sede
    empresa_id       uuid          NOT NULL,                  -- Ref. logica a hera_m2.empresa
    jefe_empleado_id uuid,                                    -- Ref. logica al jefe de la posicion
    estado           varchar(15)   NOT NULL,
    banda_minimo     numeric(10,2),
    banda_maximo     numeric(10,2),
    sincronizado_en  timestamptz   NOT NULL DEFAULT now(),
    CONSTRAINT ck_posicion_ref_estado CHECK (estado IN ('PRESUPUESTADA','VACANTE','OCUPADA','CONGELADA','SUPRIMIDA')),
    CONSTRAINT ck_posicion_ref_banda  CHECK (banda_maximo IS NULL OR banda_maximo >= banda_minimo)
);

-- ---------- Tabla 50. Requisicion --------------------------------------------
CREATE TABLE hera_m1.requisicion (
    requisicion_id           uuid                          PRIMARY KEY DEFAULT gen_random_uuid(),
    codigo                   varchar(20)                   NOT NULL DEFAULT 'REQ-' || lpad(nextval('hera_m1.seq_requisicion')::text, 6, '0'),
    puesto_id                uuid                          NOT NULL,   -- Ref. logica a hera_m2.puesto
    departamento_id          uuid                          NOT NULL,   -- Ref. logica a hera_m2.departamento
    jefe_solicitante_id      uuid                          NOT NULL,   -- Ref. logica a hera_m2.empleado
    cantidad_posiciones      smallint                      NOT NULL,
    motivo                   hera_m1.motivo_requisicion    NOT NULL,
    urgencia                 hera_m1.urgencia_requisicion  NOT NULL DEFAULT 'NORMAL',
    justificacion            text                          NOT NULL,
    ruta_justificacion       varchar(255),
    fecha_registro           timestamptz                   NOT NULL DEFAULT now(),
    fecha_requerida          date                          NOT NULL,
    estado                   hera_m1.estado_requisicion    NOT NULL DEFAULT 'REGISTRADA',
    fecha_validacion         timestamptz,
    motivo_rechazo           varchar(255),
    creado_en                timestamptz                   NOT NULL DEFAULT now(),
    creado_por               uuid                          NOT NULL,
    actualizado_en           timestamptz,
    actualizado_por          uuid,
    activo                   boolean                       NOT NULL DEFAULT true,
    CONSTRAINT uq_requisicion_codigo   UNIQUE (codigo),
    CONSTRAINT ck_requisicion_cantidad CHECK (cantidad_posiciones > 0),
    CONSTRAINT ck_requisicion_rechazo  CHECK (estado <> 'RECHAZADA' OR motivo_rechazo IS NOT NULL),
    CONSTRAINT ck_requisicion_validada CHECK (estado IN ('REGISTRADA','RECHAZADA') OR fecha_validacion IS NOT NULL)
);

-- ---------- Tabla 51. Vacante ------------------------------------------------
CREATE TABLE hera_m1.vacante (
    vacante_id               uuid                      PRIMARY KEY DEFAULT gen_random_uuid(),
    codigo                   varchar(20)               NOT NULL DEFAULT 'VAC-' || lpad(nextval('hera_m1.seq_vacante')::text, 6, '0'),
    requisicion_id           uuid                      NOT NULL,
    sede_id                  uuid                      NOT NULL,       -- Ref. logica a hera_m2.sede
    titulo                   varchar(150)              NOT NULL,
    descripcion              text                      NOT NULL,
    numero_plazas            smallint                  NOT NULL,
    formacion_minima         varchar(120)              NOT NULL,
    experiencia_anios        smallint                  NOT NULL DEFAULT 0,
    conocimientos_deseables  text,
    regimen                  hera_m1.regimen_laboral   NOT NULL,
    estado                   hera_m1.estado_vacante    NOT NULL DEFAULT 'BORRADOR',
    fecha_publicacion        date,
    fecha_cierre             date,
    creado_en                timestamptz               NOT NULL DEFAULT now(),
    creado_por               uuid                      NOT NULL,
    actualizado_en           timestamptz,
    actualizado_por          uuid,
    activo                   boolean                   NOT NULL DEFAULT true,
    CONSTRAINT fk_vacante_requisicion_id FOREIGN KEY (requisicion_id) REFERENCES hera_m1.requisicion (requisicion_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT uq_vacante_codigo      UNIQUE (codigo),
    CONSTRAINT ck_vacante_plazas      CHECK (numero_plazas > 0),
    CONSTRAINT ck_vacante_experiencia CHECK (experiencia_anios >= 0),
    CONSTRAINT ck_vacante_fechas      CHECK (fecha_cierre IS NULL OR fecha_publicacion IS NULL OR fecha_cierre >= fecha_publicacion),
    CONSTRAINT ck_vacante_publicada   CHECK (estado = 'BORRADOR' OR estado = 'CANCELADA' OR fecha_publicacion IS NOT NULL)
);

-- ---------- Tabla 52. Plantilla de aviso -------------------------------------
CREATE TABLE hera_m1.plantilla_aviso (
    plantilla_id     uuid          PRIMARY KEY DEFAULT gen_random_uuid(),
    codigo           varchar(20)   NOT NULL DEFAULT 'PLA-' || lpad(nextval('hera_m1.seq_plantilla_aviso')::text, 6, '0'),
    puesto_id        uuid          NOT NULL,                  -- Ref. logica a hera_m2.puesto
    nombre           varchar(100)  NOT NULL,
    texto            text          NOT NULL,
    creado_en        timestamptz   NOT NULL DEFAULT now(),
    creado_por       uuid          NOT NULL,
    actualizado_en   timestamptz,
    actualizado_por  uuid,
    activo           boolean       NOT NULL DEFAULT true,
    CONSTRAINT uq_plantilla_aviso_codigo UNIQUE (codigo)
);

-- ---------- Tabla 53. Etapa de evaluacion ------------------------------------
CREATE TABLE hera_m1.etapa_evaluacion (
    etapa_id         uuid                      PRIMARY KEY DEFAULT gen_random_uuid(),
    codigo           varchar(20)               NOT NULL DEFAULT 'ETA-' || lpad(nextval('hera_m1.seq_etapa_evaluacion')::text, 6, '0'),
    vacante_id       uuid                      NOT NULL,
    tipo             hera_m1.tipo_etapa        NOT NULL,
    orden            smallint                  NOT NULL,
    rol_responsable  hera_m1.rol_responsable   NOT NULL,
    es_eliminatoria  boolean                   NOT NULL DEFAULT true,
    puntaje_minimo   numeric(5,2)              NOT NULL,
    creado_en        timestamptz               NOT NULL DEFAULT now(),
    creado_por       uuid                      NOT NULL,
    actualizado_en   timestamptz,
    actualizado_por  uuid,
    activo           boolean                   NOT NULL DEFAULT true,
    CONSTRAINT fk_etapa_evaluacion_vacante_id FOREIGN KEY (vacante_id) REFERENCES hera_m1.vacante (vacante_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT uq_etapa_evaluacion_codigo UNIQUE (codigo),
    CONSTRAINT uq_etapa_evaluacion_orden  UNIQUE (vacante_id, orden),
    CONSTRAINT ck_etapa_evaluacion_orden  CHECK (orden > 0),
    CONSTRAINT ck_etapa_evaluacion_minimo CHECK (puntaje_minimo BETWEEN 0 AND 100)
);

-- ---------- Tabla 54. Fuente de reclutamiento --------------------------------
CREATE TABLE hera_m1.fuente_reclutamiento (
    fuente_id          uuid                  PRIMARY KEY DEFAULT gen_random_uuid(),
    codigo             varchar(20)           NOT NULL DEFAULT 'FUE-' || lpad(nextval('hera_m1.seq_fuente_reclutamiento')::text, 6, '0'),
    nombre             varchar(80)           NOT NULL,
    tipo               hera_m1.tipo_fuente   NOT NULL,
    costo_publicacion  numeric(10,2),
    creado_en          timestamptz           NOT NULL DEFAULT now(),
    creado_por         uuid                  NOT NULL,
    actualizado_en     timestamptz,
    actualizado_por    uuid,
    activo             boolean               NOT NULL DEFAULT true,
    CONSTRAINT uq_fuente_reclutamiento_codigo UNIQUE (codigo),
    CONSTRAINT uq_fuente_reclutamiento_nombre UNIQUE (nombre),
    CONSTRAINT ck_fuente_reclutamiento_costo  CHECK (costo_publicacion IS NULL OR costo_publicacion >= 0)
);

-- ---------- Tabla 55. Candidato ----------------------------------------------
CREATE TABLE hera_m1.candidato (
    candidato_id          uuid                       PRIMARY KEY DEFAULT gen_random_uuid(),
    codigo                varchar(20)                NOT NULL DEFAULT 'CAN-' || lpad(nextval('hera_m1.seq_candidato')::text, 6, '0'),
    persona_id            uuid,                                       -- Ref. logica a hera_m2.persona (al contratar)
    tipo_documento        varchar(20)                NOT NULL DEFAULT 'DNI',
    numero_documento_cif  bytea                      NOT NULL,
    numero_documento_hash varchar(64)                NOT NULL,
    nombres               varchar(80)                NOT NULL,
    apellido_paterno      varchar(60)                NOT NULL,
    apellido_materno      varchar(60),
    fecha_nacimiento      date                       NOT NULL,
    sexo                  varchar(1),
    correo                varchar(120)               NOT NULL,
    telefono              varchar(20),
    ruta_cv               varchar(255)               NOT NULL,
    datos_extraidos       jsonb,                                      -- IA1: formacion, experiencia, cursos, idiomas
    datos_confirmados_en  timestamptz,                                -- confirmacion humana de lo extraido por IA1
    estado                hera_m1.estado_candidato   NOT NULL DEFAULT 'NUEVO',
    creado_en             timestamptz                NOT NULL DEFAULT now(),
    creado_por            uuid                       NOT NULL,
    actualizado_en        timestamptz,
    actualizado_por       uuid,
    activo                boolean                    NOT NULL DEFAULT true,
    CONSTRAINT uq_candidato_codigo    UNIQUE (codigo),
    CONSTRAINT uq_candidato_correo    UNIQUE (correo),
    CONSTRAINT uq_candidato_documento UNIQUE (tipo_documento, numero_documento_hash),
    CONSTRAINT ck_candidato_tipo_doc  CHECK (tipo_documento IN ('DNI','CARNE_EXTRANJERIA','PASAPORTE')),
    CONSTRAINT ck_candidato_correo    CHECK (correo ~ '^[^@[:space:]]+@[^@[:space:]]+\.[A-Za-z]{2,}$'),
    CONSTRAINT ck_candidato_telefono  CHECK (telefono IS NULL OR telefono ~ '^\+51[0-9]{9}$'),
    CONSTRAINT ck_candidato_sexo      CHECK (sexo IS NULL OR sexo IN ('M','F','X')),
    CONSTRAINT ck_candidato_ia1       CHECK (datos_confirmados_en IS NULL OR datos_extraidos IS NOT NULL)
);

-- ---------- Tabla 56. Consentimiento de datos (Ley 29733) ---------------------
CREATE TABLE hera_m1.consentimiento_datos (
    consentimiento_id  uuid          PRIMARY KEY DEFAULT gen_random_uuid(),
    codigo             varchar(20)   NOT NULL DEFAULT 'CNS-' || lpad(nextval('hera_m1.seq_consentimiento')::text, 6, '0'),
    candidato_id       uuid          NOT NULL,
    finalidad          varchar(255)  NOT NULL,
    version_texto      varchar(10)   NOT NULL,
    otorgado_en        timestamptz   NOT NULL DEFAULT now(),
    vigente_hasta      date          NOT NULL,
    revocado_en        timestamptz,
    creado_en          timestamptz   NOT NULL DEFAULT now(),
    creado_por         uuid          NOT NULL,
    CONSTRAINT fk_consentimiento_datos_candidato_id FOREIGN KEY (candidato_id) REFERENCES hera_m1.candidato (candidato_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT uq_consentimiento_datos_codigo UNIQUE (codigo),
    CONSTRAINT ck_consentimiento_revocado     CHECK (revocado_en IS NULL OR revocado_en >= otorgado_en)
);

-- ---------- Tabla 57. Postulacion --------------------------------------------
CREATE TABLE hera_m1.postulacion (
    postulacion_id          uuid                         PRIMARY KEY DEFAULT gen_random_uuid(),
    codigo                  varchar(20)                  NOT NULL DEFAULT 'PST-' || lpad(nextval('hera_m1.seq_postulacion')::text, 6, '0'),
    candidato_id            uuid                         NOT NULL,
    vacante_id              uuid                         NOT NULL,
    fuente_id               uuid                         NOT NULL,
    fecha_postulacion       timestamptz                  NOT NULL DEFAULT now(),
    puntaje_compatibilidad  numeric(5,2),                             -- IA2
    decision_asistida_id    uuid,                                     -- Ref. logica a hera_core.decision_asistida
    estado                  hera_m1.estado_postulacion   NOT NULL DEFAULT 'RECIBIDA',
    motivo_descarte         hera_m1.motivo_descarte,
    comentario_descarte     varchar(255),
    creado_en               timestamptz                  NOT NULL DEFAULT now(),
    creado_por              uuid                         NOT NULL,
    actualizado_en          timestamptz,
    actualizado_por         uuid,
    activo                  boolean                      NOT NULL DEFAULT true,
    CONSTRAINT fk_postulacion_candidato_id FOREIGN KEY (candidato_id) REFERENCES hera_m1.candidato (candidato_id)          ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_postulacion_vacante_id   FOREIGN KEY (vacante_id)   REFERENCES hera_m1.vacante (vacante_id)              ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_postulacion_fuente_id    FOREIGN KEY (fuente_id)    REFERENCES hera_m1.fuente_reclutamiento (fuente_id)  ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT uq_postulacion_codigo            UNIQUE (codigo),
    CONSTRAINT uq_postulacion_candidato_vacante UNIQUE (candidato_id, vacante_id),
    CONSTRAINT ck_postulacion_puntaje           CHECK (puntaje_compatibilidad IS NULL OR puntaje_compatibilidad BETWEEN 0 AND 100),
    CONSTRAINT ck_postulacion_descarte          CHECK (estado <> 'DESCARTADA' OR motivo_descarte IS NOT NULL)
);

-- ---------- Tabla 58. Entrevista (evaluacion programada de una etapa) ---------
CREATE TABLE hera_m1.entrevista (
    entrevista_id        uuid                            PRIMARY KEY DEFAULT gen_random_uuid(),
    codigo               varchar(20)                     NOT NULL DEFAULT 'ENT-' || lpad(nextval('hera_m1.seq_entrevista')::text, 6, '0'),
    postulacion_id       uuid                            NOT NULL,
    etapa_id             uuid                            NOT NULL,
    fecha_programada     timestamptz                     NOT NULL,
    duracion_minutos     smallint                        NOT NULL DEFAULT 45,
    modalidad            hera_m1.modalidad_entrevista    NOT NULL,
    lugar_o_enlace       varchar(255)                    NOT NULL,
    fecha_realizada      timestamptz,
    puntaje_consolidado  numeric(5,2),
    resultado            hera_m1.resultado_entrevista,
    creado_en            timestamptz                     NOT NULL DEFAULT now(),
    creado_por           uuid                            NOT NULL,
    actualizado_en       timestamptz,
    actualizado_por      uuid,
    activo               boolean                         NOT NULL DEFAULT true,
    CONSTRAINT fk_entrevista_postulacion_id FOREIGN KEY (postulacion_id) REFERENCES hera_m1.postulacion (postulacion_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_entrevista_etapa_id       FOREIGN KEY (etapa_id)       REFERENCES hera_m1.etapa_evaluacion (etapa_id)  ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT uq_entrevista_codigo           UNIQUE (codigo),
    CONSTRAINT uq_entrevista_postulacion_etapa UNIQUE (postulacion_id, etapa_id),
    CONSTRAINT ck_entrevista_duracion         CHECK (duracion_minutos > 0),
    CONSTRAINT ck_entrevista_puntaje          CHECK (puntaje_consolidado IS NULL OR puntaje_consolidado BETWEEN 0 AND 100),
    CONSTRAINT ck_entrevista_resultado        CHECK (resultado IS NULL OR resultado = 'NO_SE_PRESENTO' OR fecha_realizada IS NOT NULL)
);

-- ---------- Tabla 59. Oferta laboral -----------------------------------------
CREATE TABLE hera_m1.oferta_laboral (
    oferta_id               uuid                            PRIMARY KEY DEFAULT gen_random_uuid(),
    codigo                  varchar(20)                     NOT NULL DEFAULT 'OFE-' || lpad(nextval('hera_m1.seq_oferta')::text, 6, '0'),
    postulacion_id          uuid                            NOT NULL,
    posicion_id             uuid                            NOT NULL,   -- Ref. logica a hera_m2.posicion
    remuneracion_ofrecida   numeric(10,2)                   NOT NULL,
    fecha_inicio_prevista   date                            NOT NULL,
    tipo_contrato           hera_m1.tipo_contrato_oferta    NOT NULL,
    duracion_meses          smallint,
    jornada_horas_semana    numeric(4,2)                    NOT NULL DEFAULT 48,
    beneficios              text,
    vence_en                timestamptz                     NOT NULL,
    estado                  hera_m1.estado_oferta           NOT NULL DEFAULT 'EN_APROBACION',
    fecha_respuesta         timestamptz,
    creado_en               timestamptz                     NOT NULL DEFAULT now(),
    creado_por              uuid                            NOT NULL,
    actualizado_en          timestamptz,
    actualizado_por         uuid,
    activo                  boolean                         NOT NULL DEFAULT true,
    CONSTRAINT fk_oferta_laboral_postulacion_id FOREIGN KEY (postulacion_id) REFERENCES hera_m1.postulacion (postulacion_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT uq_oferta_laboral_codigo     UNIQUE (codigo),
    CONSTRAINT ck_oferta_laboral_monto      CHECK (remuneracion_ofrecida > 0),
    CONSTRAINT ck_oferta_laboral_jornada    CHECK (jornada_horas_semana > 0 AND jornada_horas_semana <= 48),
    CONSTRAINT ck_oferta_laboral_duracion   CHECK ((tipo_contrato = 'SUJETO_A_MODALIDAD' AND duracion_meses > 0)
                                                OR (tipo_contrato = 'INDETERMINADO' AND duracion_meses IS NULL)),
    CONSTRAINT ck_oferta_laboral_respuesta  CHECK (estado NOT IN ('ACEPTADA','RECHAZADA') OR fecha_respuesta IS NOT NULL)
);

-- Una sola oferta viva por postulacion (las rechazadas, caducadas o anuladas no cuentan)
CREATE UNIQUE INDEX uq_oferta_laboral_viva
    ON hera_m1.oferta_laboral (postulacion_id)
    WHERE estado NOT IN ('RECHAZADA','CADUCADA','ANULADA');

-- ---------- Tabla 60. Documento de ingreso -----------------------------------
CREATE TABLE hera_m1.documento_ingreso (
    documento_ingreso_id  uuid                        PRIMARY KEY DEFAULT gen_random_uuid(),
    codigo                varchar(20)                 NOT NULL DEFAULT 'DIN-' || lpad(nextval('hera_m1.seq_documento_ingreso')::text, 6, '0'),
    oferta_id             uuid                        NOT NULL,
    tipo_documento        varchar(30)                 NOT NULL,
    es_obligatorio        boolean                     NOT NULL DEFAULT true,
    ruta_archivo          varchar(255),
    estado                hera_m1.estado_documento    NOT NULL DEFAULT 'PENDIENTE',
    fecha_carga           timestamptz,
    observacion           varchar(255),
    creado_en             timestamptz                 NOT NULL DEFAULT now(),
    creado_por            uuid                        NOT NULL,
    actualizado_en        timestamptz,
    actualizado_por       uuid,
    activo                boolean                     NOT NULL DEFAULT true,
    CONSTRAINT fk_documento_ingreso_oferta_id FOREIGN KEY (oferta_id) REFERENCES hera_m1.oferta_laboral (oferta_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT uq_documento_ingreso_codigo UNIQUE (codigo),
    CONSTRAINT uq_documento_ingreso_tipo   UNIQUE (oferta_id, tipo_documento),
    CONSTRAINT ck_documento_ingreso_tipo   CHECK (tipo_documento IN ('DNI','ANTECEDENTES','CERTIFICADO_ESTUDIOS','DECLARACION_JURADA','CUENTA_SUELDO','EXAMEN_MEDICO')),
    CONSTRAINT ck_documento_ingreso_carga  CHECK (estado = 'PENDIENTE' OR (ruta_archivo IS NOT NULL AND fecha_carga IS NOT NULL)),
    CONSTRAINT ck_documento_ingreso_obs    CHECK (estado <> 'OBSERVADO' OR observacion IS NOT NULL)
);

-- ---------- Tabla 73. Panel evaluador (N:M «califica») -----------------------
CREATE TABLE hera_m1.panel_evaluador (
    entrevista_id    uuid           NOT NULL,
    empleado_id      uuid           NOT NULL,                     -- Ref. logica a hera_m2.empleado
    es_responsable   boolean        NOT NULL DEFAULT false,
    puntaje          numeric(5,2),
    recomienda       boolean,
    comentario       text,
    enviada_en       timestamptz,
    creado_en        timestamptz    NOT NULL DEFAULT now(),
    creado_por       uuid           NOT NULL,
    CONSTRAINT pk_panel_evaluador PRIMARY KEY (entrevista_id, empleado_id),
    CONSTRAINT fk_panel_evaluador_entrevista_id FOREIGN KEY (entrevista_id) REFERENCES hera_m1.entrevista (entrevista_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT ck_panel_evaluador_puntaje CHECK (puntaje IS NULL OR puntaje BETWEEN 0 AND 100),
    CONSTRAINT ck_panel_evaluador_envio   CHECK (enviada_en IS NULL OR (puntaje IS NOT NULL AND recomienda IS NOT NULL))
);

-- ---------- Tabla 82. Competencias exigidas por la vacante (N:M «exige») ------
CREATE TABLE hera_m1.competencia_vacante (
    vacante_id       uuid       NOT NULL,
    competencia_id   uuid       NOT NULL,                         -- Ref. logica a hera_m3.competencia
    nivel_requerido  smallint   NOT NULL,
    CONSTRAINT pk_competencia_vacante PRIMARY KEY (vacante_id, competencia_id),
    CONSTRAINT fk_competencia_vacante_vacante_id FOREIGN KEY (vacante_id) REFERENCES hera_m1.vacante (vacante_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT ck_competencia_vacante_nivel CHECK (nivel_requerido BETWEEN 1 AND 5)
);

-- ---------- Tabla 83. Difusion de la convocatoria (N:M «se difunde por») -------
CREATE TABLE hera_m1.difusion_convocatoria (
    vacante_id       uuid           NOT NULL,
    fuente_id        uuid           NOT NULL,
    fecha_difusion   date           NOT NULL,
    costo            numeric(10,2),
    CONSTRAINT pk_difusion_convocatoria PRIMARY KEY (vacante_id, fuente_id),
    CONSTRAINT fk_difusion_convocatoria_vacante_id FOREIGN KEY (vacante_id) REFERENCES hera_m1.vacante (vacante_id)             ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_difusion_convocatoria_fuente_id  FOREIGN KEY (fuente_id)  REFERENCES hera_m1.fuente_reclutamiento (fuente_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT ck_difusion_convocatoria_costo CHECK (costo IS NULL OR costo >= 0)
);

-- ---------- Tabla 84. Aprobacion de la oferta (N:M «aprueba») ----------------
CREATE TABLE hera_m1.aprobacion_oferta (
    oferta_id         uuid                           NOT NULL,
    nivel_aprobacion  smallint                       NOT NULL,
    empleado_id       uuid                           NOT NULL,    -- Ref. logica a hera_m2.empleado
    decision          hera_m1.decision_aprobacion    NOT NULL,
    fecha_decision    timestamptz                    NOT NULL DEFAULT now(),
    comentario        varchar(255),
    CONSTRAINT pk_aprobacion_oferta PRIMARY KEY (oferta_id, nivel_aprobacion),
    CONSTRAINT fk_aprobacion_oferta_oferta_id FOREIGN KEY (oferta_id) REFERENCES hera_m1.oferta_laboral (oferta_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT ck_aprobacion_oferta_nivel     CHECK (nivel_aprobacion > 0),
    CONSTRAINT ck_aprobacion_oferta_rechazo   CHECK (decision = 'APROBADA' OR comentario IS NOT NULL)
);

-- ---------- Contrato 4: bandeja de salida hacia M2 ---------------------------
CREATE TABLE hera_m1.evento_saliente (
    evento_id       uuid                    PRIMARY KEY DEFAULT gen_random_uuid(),   -- idempotencia en M2
    tipo            varchar(40)             NOT NULL,
    agregado_id     uuid                    NOT NULL,                                -- postulacion_id
    payload         jsonb                   NOT NULL,
    estado          hera_m1.estado_evento   NOT NULL DEFAULT 'PENDIENTE',
    intentos        smallint                NOT NULL DEFAULT 0,
    creado_en       timestamptz             NOT NULL DEFAULT now(),
    notificado_en   timestamptz,
    CONSTRAINT uq_evento_saliente_agregado UNIQUE (tipo, agregado_id),
    CONSTRAINT ck_evento_saliente_tipo      CHECK (tipo IN ('CONTRATACION_FINALIZADA')),
    CONSTRAINT ck_evento_saliente_intentos  CHECK (intentos BETWEEN 0 AND 3),
    CONSTRAINT ck_evento_saliente_notificado CHECK (estado <> 'NOTIFICADO' OR notificado_en IS NOT NULL)
);

-- ---------- Bitacora del modulo (ISO/IEC 27001, control 8.15) ------------------
CREATE TABLE hera_m1.auditoria (
    auditoria_id   bigint        GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    tabla          varchar(63)   NOT NULL,
    operacion      varchar(6)    NOT NULL,
    usuario_bd     varchar(63)   NOT NULL DEFAULT session_user,
    fecha_hora     timestamptz   NOT NULL DEFAULT now(),
    datos_antes    jsonb,
    datos_despues  jsonb,
    CONSTRAINT ck_auditoria_operacion CHECK (operacion IN ('INSERT','UPDATE','DELETE'))
);

-- -----------------------------------------------------------------------------
--  3. INDICES (claves foraneas, referencias logicas y consultas de bandeja)
-- -----------------------------------------------------------------------------
CREATE INDEX ix_m1_requisicion_estado        ON hera_m1.requisicion (estado, urgencia);
CREATE INDEX ix_m1_requisicion_puesto        ON hera_m1.requisicion (puesto_id);
CREATE INDEX ix_m1_requisicion_jefe          ON hera_m1.requisicion (jefe_solicitante_id);
CREATE INDEX ix_m1_vacante_requisicion       ON hera_m1.vacante (requisicion_id);
CREATE INDEX ix_m1_vacante_publicada         ON hera_m1.vacante (fecha_cierre) WHERE estado = 'PUBLICADA';
CREATE INDEX ix_m1_plantilla_puesto          ON hera_m1.plantilla_aviso (puesto_id) WHERE activo;
CREATE INDEX ix_m1_consentimiento_candidato  ON hera_m1.consentimiento_datos (candidato_id);
CREATE INDEX ix_m1_postulacion_vacante_rank  ON hera_m1.postulacion (vacante_id, puntaje_compatibilidad DESC);
CREATE INDEX ix_m1_postulacion_fuente        ON hera_m1.postulacion (fuente_id);
CREATE INDEX ix_m1_entrevista_etapa          ON hera_m1.entrevista (etapa_id);
CREATE INDEX ix_m1_entrevista_agenda         ON hera_m1.entrevista (fecha_programada) WHERE resultado IS NULL;
CREATE INDEX ix_m1_oferta_postulacion        ON hera_m1.oferta_laboral (postulacion_id);
CREATE INDEX ix_m1_oferta_posicion           ON hera_m1.oferta_laboral (posicion_id);
CREATE INDEX ix_m1_panel_empleado            ON hera_m1.panel_evaluador (empleado_id);
CREATE INDEX ix_m1_competencia_vacante_comp  ON hera_m1.competencia_vacante (competencia_id);
CREATE INDEX ix_m1_difusion_fuente           ON hera_m1.difusion_convocatoria (fuente_id);
CREATE INDEX ix_m1_aprobacion_empleado       ON hera_m1.aprobacion_oferta (empleado_id);
CREATE INDEX ix_m1_evento_pendiente          ON hera_m1.evento_saliente (creado_en) WHERE estado = 'PENDIENTE';
CREATE INDEX ix_m1_posicion_ref_disponible   ON hera_m1.posicion_ref (puesto_id) WHERE estado IN ('PRESUPUESTADA','VACANTE');

-- -----------------------------------------------------------------------------
--  4. FUNCIONES Y DISPARADORES DE INTEGRIDAD DE NEGOCIO (M1)
-- -----------------------------------------------------------------------------

-- actualizado_en comun (misma funcion de hera_core que usan M2 y M3)
DO $$
DECLARE r record;
BEGIN
    FOR r IN
        SELECT c.table_name AS tabla
          FROM information_schema.columns c
          JOIN information_schema.tables t
            ON t.table_schema = c.table_schema AND t.table_name = c.table_name
         WHERE c.column_name = 'actualizado_en' AND t.table_type = 'BASE TABLE'
           AND c.table_schema = 'hera_m1'
    LOOP
        EXECUTE format('CREATE TRIGGER trg_%s_actualizado BEFORE UPDATE ON hera_m1.%I FOR EACH ROW EXECUTE FUNCTION hera_core.fn_marcar_actualizacion()', r.tabla, r.tabla);
    END LOOP;
END $$;

-- Bitacora: SECURITY DEFINER para que hera_m1_app escriba en ella sin poder alterarla
CREATE OR REPLACE FUNCTION hera_m1.fn_auditar() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = hera_m1, pg_temp AS $$
BEGIN
    INSERT INTO hera_m1.auditoria (tabla, operacion, usuario_bd, datos_antes, datos_despues)
    VALUES (TG_TABLE_NAME, TG_OP, session_user,
            CASE WHEN TG_OP IN ('UPDATE','DELETE') THEN to_jsonb(OLD) END,
            CASE WHEN TG_OP IN ('INSERT','UPDATE') THEN to_jsonb(NEW) END);
    RETURN NULL;
END $$;
REVOKE ALL ON FUNCTION hera_m1.fn_auditar() FROM PUBLIC;

DO $$
DECLARE t text;
BEGIN
    FOREACH t IN ARRAY ARRAY['requisicion','vacante','plantilla_aviso','etapa_evaluacion','fuente_reclutamiento',
                             'candidato','consentimiento_datos','postulacion','entrevista','oferta_laboral',
                             'documento_ingreso','panel_evaluador','competencia_vacante','difusion_convocatoria',
                             'aprobacion_oferta']
    LOOP
        EXECUTE format('CREATE TRIGGER tg_%s_auditoria AFTER INSERT OR UPDATE OR DELETE ON hera_m1.%I FOR EACH ROW EXECUTE FUNCTION hera_m1.fn_auditar()', t, t);
    END LOOP;
END $$;

-- RN-M1-05 · Ley 29733: no se registra una postulacion sin consentimiento vigente
CREATE OR REPLACE FUNCTION hera_m1.fn_postulacion_consentimiento() RETURNS trigger AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM hera_m1.consentimiento_datos c
                    WHERE c.candidato_id = NEW.candidato_id
                      AND c.revocado_en IS NULL
                      AND c.vigente_hasta >= NEW.fecha_postulacion::date) THEN
        RAISE EXCEPTION 'El candidato no tiene un consentimiento de datos vigente (Ley 29733)'
              USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END $$ LANGUAGE plpgsql;

CREATE TRIGGER tg_postulacion_consentimiento
    BEFORE INSERT ON hera_m1.postulacion
    FOR EACH ROW EXECUTE FUNCTION hera_m1.fn_postulacion_consentimiento();

-- RN-M1-02 · Solo se postula a convocatorias publicadas y dentro del plazo
CREATE OR REPLACE FUNCTION hera_m1.fn_postulacion_vacante_abierta() RETURNS trigger AS $$
DECLARE v hera_m1.vacante%ROWTYPE;
BEGIN
    SELECT * INTO v FROM hera_m1.vacante WHERE vacante_id = NEW.vacante_id;
    IF v.estado <> 'PUBLICADA' OR NEW.fecha_postulacion::date > v.fecha_cierre THEN
        RAISE EXCEPTION 'La vacante % no esta publicada o ya cerro su convocatoria', v.codigo
              USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END $$ LANGUAGE plpgsql;

CREATE TRIGGER tg_postulacion_vacante_abierta
    BEFORE INSERT ON hera_m1.postulacion
    FOR EACH ROW EXECUTE FUNCTION hera_m1.fn_postulacion_vacante_abierta();

-- RN-M1-12 · La remuneracion ofrecida debe caer dentro de la banda del puesto
--            (Contrato 3: la banda llega de M2 en hera_m1.posicion_ref)
CREATE OR REPLACE FUNCTION hera_m1.fn_oferta_banda() RETURNS trigger AS $$
DECLARE p hera_m1.posicion_ref%ROWTYPE;
BEGIN
    SELECT * INTO p FROM hera_m1.posicion_ref WHERE posicion_id = NEW.posicion_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'La posicion % no esta en la replica de M2 (ejecute hera_m1.sp_sincronizar_posicion_ref)', NEW.posicion_id
              USING ERRCODE = 'foreign_key_violation';
    END IF;
    IF TG_OP = 'INSERT' AND p.estado NOT IN ('PRESUPUESTADA','VACANTE') THEN
        RAISE EXCEPTION 'La posicion % no esta disponible (estado %)', p.codigo_posicion, p.estado
              USING ERRCODE = 'check_violation';
    END IF;
    IF p.banda_minimo IS NOT NULL
       AND NEW.remuneracion_ofrecida NOT BETWEEN p.banda_minimo AND p.banda_maximo THEN
        RAISE EXCEPTION 'Remuneracion % fuera de la banda del puesto % (% a %)',
              NEW.remuneracion_ofrecida, p.puesto_codigo, p.banda_minimo, p.banda_maximo
              USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END $$ LANGUAGE plpgsql;

CREATE TRIGGER tg_oferta_banda
    BEFORE INSERT OR UPDATE OF remuneracion_ofrecida, posicion_id ON hera_m1.oferta_laboral
    FOR EACH ROW EXECUTE FUNCTION hera_m1.fn_oferta_banda();

-- RN-M1-14 · La oferta solo se envia con todos los niveles de aprobacion en APROBADA
CREATE OR REPLACE FUNCTION hera_m1.fn_oferta_aprobada() RETURNS trigger AS $$
BEGIN
    IF NEW.estado IN ('APROBADA','ENVIADA') AND OLD.estado = 'EN_APROBACION' THEN
        IF NOT EXISTS (SELECT 1 FROM hera_m1.aprobacion_oferta WHERE oferta_id = NEW.oferta_id)
           OR EXISTS (SELECT 1 FROM hera_m1.aprobacion_oferta WHERE oferta_id = NEW.oferta_id AND decision = 'RECHAZADA') THEN
            RAISE EXCEPTION 'La oferta % no tiene todas sus aprobaciones', NEW.codigo
                  USING ERRCODE = 'check_violation';
        END IF;
    END IF;
    RETURN NEW;
END $$ LANGUAGE plpgsql;

CREATE TRIGGER tg_oferta_aprobada
    BEFORE UPDATE OF estado ON hera_m1.oferta_laboral
    FOR EACH ROW EXECUTE FUNCTION hera_m1.fn_oferta_aprobada();

-- RN-M1-11 · Consolidacion de la ficha del panel: cuando todos enviaron su ficha,
--            la entrevista toma el promedio y el resultado segun el umbral de la etapa
CREATE OR REPLACE FUNCTION hera_m1.fn_panel_consolidar() RETURNS trigger AS $$
DECLARE
    v_pendientes int;
    v_promedio   numeric(5,2);
    v_minimo     numeric(5,2);
BEGIN
    IF NEW.enviada_en IS NULL THEN RETURN NEW; END IF;
    SELECT count(*) FILTER (WHERE enviada_en IS NULL), round(avg(puntaje), 2)
      INTO v_pendientes, v_promedio
      FROM hera_m1.panel_evaluador WHERE entrevista_id = NEW.entrevista_id;
    IF v_pendientes = 0 THEN
        SELECT et.puntaje_minimo INTO v_minimo
          FROM hera_m1.entrevista en JOIN hera_m1.etapa_evaluacion et ON et.etapa_id = en.etapa_id
         WHERE en.entrevista_id = NEW.entrevista_id;
        UPDATE hera_m1.entrevista
           SET puntaje_consolidado = v_promedio,
               resultado = CASE WHEN v_promedio >= v_minimo THEN 'APROBADO' ELSE 'DESAPROBADO' END::hera_m1.resultado_entrevista,
               fecha_realizada = COALESCE(fecha_realizada, NEW.enviada_en)
         WHERE entrevista_id = NEW.entrevista_id;
    END IF;
    RETURN NEW;
END $$ LANGUAGE plpgsql;

CREATE TRIGGER tg_panel_consolidar
    AFTER INSERT OR UPDATE OF enviada_en ON hera_m1.panel_evaluador
    FOR EACH ROW EXECUTE FUNCTION hera_m1.fn_panel_consolidar();

-- RN-M1-15 · Documentos completos: si la oferta esta ACEPTADA y no queda ningun
--            documento obligatorio sin VERIFICAR, la postulacion pasa a CONTRATADA
CREATE OR REPLACE FUNCTION hera_m1.fn_documentos_completos() RETURNS trigger AS $$
DECLARE o hera_m1.oferta_laboral%ROWTYPE;
BEGIN
    SELECT * INTO o FROM hera_m1.oferta_laboral WHERE oferta_id = NEW.oferta_id;
    IF o.estado = 'ACEPTADA'
       AND NOT EXISTS (SELECT 1 FROM hera_m1.documento_ingreso
                        WHERE oferta_id = o.oferta_id AND es_obligatorio AND estado <> 'VERIFICADO') THEN
        UPDATE hera_m1.postulacion SET estado = 'CONTRATADA'
         WHERE postulacion_id = o.postulacion_id AND estado <> 'CONTRATADA';
    END IF;
    RETURN NEW;
END $$ LANGUAGE plpgsql;

CREATE TRIGGER tg_documentos_completos
    AFTER INSERT OR UPDATE OF estado ON hera_m1.documento_ingreso
    FOR EACH ROW EXECUTE FUNCTION hera_m1.fn_documentos_completos();

-- Contrato 4 · Al pasar a CONTRATADA se escribe el evento en la bandeja de salida
--   (patron outbox, igual que tg_certificacion_outbox de M3). El candidato pasa a
--   CONTRATADO y la vacante a CUBIERTA cuando completa sus plazas.
CREATE OR REPLACE FUNCTION hera_m1.fn_contratacion_outbox() RETURNS trigger AS $$
DECLARE
    c  hera_m1.candidato%ROWTYPE;
    o  hera_m1.oferta_laboral%ROWTYPE;
    p  hera_m1.posicion_ref%ROWTYPE;
    v  hera_m1.vacante%ROWTYPE;
BEGIN
    IF NEW.estado <> 'CONTRATADA' OR OLD.estado = 'CONTRATADA' THEN RETURN NEW; END IF;

    SELECT * INTO c FROM hera_m1.candidato WHERE candidato_id = NEW.candidato_id;
    SELECT * INTO o FROM hera_m1.oferta_laboral
     WHERE postulacion_id = NEW.postulacion_id AND estado = 'ACEPTADA';
    IF NOT FOUND THEN
        RAISE EXCEPTION 'La postulacion % no tiene una oferta ACEPTADA', NEW.codigo USING ERRCODE = 'check_violation';
    END IF;
    SELECT * INTO p FROM hera_m1.posicion_ref WHERE posicion_id = o.posicion_id;

    INSERT INTO hera_m1.evento_saliente (tipo, agregado_id, payload)
    VALUES ('CONTRATACION_FINALIZADA', NEW.postulacion_id,
            jsonb_build_object(
                'postulacion',           NEW.codigo,
                'candidato_id',          c.candidato_id,
                'persona_id',            c.persona_id,
                'tipo_documento',        c.tipo_documento,
                'numero_documento_cif',  encode(c.numero_documento_cif, 'hex'),
                'numero_documento_hash', c.numero_documento_hash,
                'nombres',               c.nombres,
                'apellido_paterno',      c.apellido_paterno,
                'apellido_materno',      c.apellido_materno,
                'fecha_nacimiento',      c.fecha_nacimiento,
                'sexo',                  c.sexo,
                'correo',                c.correo,
                'telefono',              c.telefono,
                'oferta',                o.codigo,
                'posicion_id',           o.posicion_id,
                'empresa_id',            p.empresa_id,
                'remuneracion',          o.remuneracion_ofrecida,
                'fecha_inicio',          o.fecha_inicio_prevista,
                'tipo_contrato',         o.tipo_contrato,
                'duracion_meses',        o.duracion_meses,
                'jornada_horas_semana',  o.jornada_horas_semana))
    ON CONFLICT (tipo, agregado_id) DO NOTHING;            -- idempotente

    UPDATE hera_m1.candidato SET estado = 'CONTRATADO' WHERE candidato_id = NEW.candidato_id;

    SELECT * INTO v FROM hera_m1.vacante WHERE vacante_id = NEW.vacante_id;
    IF (SELECT count(*) FROM hera_m1.postulacion
         WHERE vacante_id = NEW.vacante_id AND estado = 'CONTRATADA') >= v.numero_plazas THEN
        UPDATE hera_m1.vacante SET estado = 'CUBIERTA' WHERE vacante_id = NEW.vacante_id;
        UPDATE hera_m1.requisicion SET estado = 'CUBIERTA'
         WHERE requisicion_id = v.requisicion_id
           AND NOT EXISTS (SELECT 1 FROM hera_m1.vacante x
                            WHERE x.requisicion_id = v.requisicion_id AND x.estado NOT IN ('CUBIERTA','CANCELADA','DESIERTA'));
    END IF;
    RETURN NEW;
END $$ LANGUAGE plpgsql;

CREATE TRIGGER tg_contratacion_outbox
    AFTER UPDATE OF estado ON hera_m1.postulacion
    FOR EACH ROW EXECUTE FUNCTION hera_m1.fn_contratacion_outbox();

-- -----------------------------------------------------------------------------
--  5. CONTRATOS DE INTEGRACION DE M1 (procedimientos)
-- -----------------------------------------------------------------------------

-- Contrato 3 (M2 -> M1): replica idempotente de las posiciones de M2 con su puesto
-- y la banda salarial vigente. M1 nunca lee hera_m2 en linea: consulta su replica.
CREATE OR REPLACE PROCEDURE hera_m1.sp_sincronizar_posicion_ref()
LANGUAGE plpgsql AS $$
BEGIN
    INSERT INTO hera_m1.posicion_ref
        (posicion_id, codigo_posicion, puesto_id, puesto_codigo, puesto_nombre,
         departamento_id, sede_id, empresa_id, jefe_empleado_id, estado, banda_minimo, banda_maximo, sincronizado_en)
    SELECT pos.posicion_id, pos.codigo, pu.puesto_id, pu.codigo, pu.nombre,
           pos.departamento_id, pos.sede_id, s.empresa_id, jefe.empleado_id, pos.estado::text,
           b.minimo, b.maximo, now()
      FROM hera_m2.posicion pos
      JOIN hera_m2.puesto   pu ON pu.puesto_id = pos.puesto_id
      JOIN hera_m2.sede     s  ON s.sede_id    = pos.sede_id
      LEFT JOIN hera_m2.empleado jefe
             ON jefe.posicion_id = pos.reporta_a_posicion_id AND jefe.estado = 'ACTIVO'
      LEFT JOIN hera_m2.banda_salarial b
             ON b.puesto_id = pu.puesto_id AND b.activo
            AND CURRENT_DATE >= b.vigente_desde
            AND (b.vigente_hasta IS NULL OR CURRENT_DATE < b.vigente_hasta)
     WHERE pos.activo
    ON CONFLICT (posicion_id) DO UPDATE
       SET estado          = EXCLUDED.estado,
           jefe_empleado_id = EXCLUDED.jefe_empleado_id,
           banda_minimo    = EXCLUDED.banda_minimo,
           banda_maximo    = EXCLUDED.banda_maximo,
           puesto_nombre   = EXCLUDED.puesto_nombre,
           sincronizado_en = now();
END $$;

-- Contrato 4, paso 1 (M1 -> hera_core): publica los eventos pendientes de la bandeja
CREATE OR REPLACE PROCEDURE hera_m1.sp_publicar_eventos()
LANGUAGE plpgsql AS $$
BEGIN
    WITH publicados AS (
        INSERT INTO hera_core.evento_integracion
            (evento_id, tipo, esquema_origen, entidad_id, contenido, estado, intentos)
        SELECT es.evento_id, es.tipo, 'hera_m1', es.agregado_id, es.payload, 'PUBLICADO', 1
          FROM hera_m1.evento_saliente es
         WHERE es.estado = 'PENDIENTE'
        ON CONFLICT (evento_id) DO NOTHING
        RETURNING evento_id)
    UPDATE hera_m1.evento_saliente es
       SET estado = 'NOTIFICADO', intentos = es.intentos + 1, notificado_en = now()
      FROM publicados p
     WHERE es.evento_id = p.evento_id;
END $$;

-- Contrato 4, paso 2 (hera_core -> M2): el nucleo entrega cada CONTRATACION_FINALIZADA
-- a M2, que crea Persona, Empleado, Contrato y asignacion de turno, y ocupa la posicion.
-- Idempotente: un evento CONSUMIDO no se vuelve a procesar y una persona ya registrada
-- (mismo documento) se reutiliza.
CREATE OR REPLACE PROCEDURE hera_core.sp_entregar_contrataciones_m2(
    p_clave_cifrado text DEFAULT 'clave_de_demostracion_no_usar_en_produccion')
LANGUAGE plpgsql AS $$
DECLARE
    ev          record;
    d           jsonb;
    v_persona   uuid;
    v_empleado  uuid;
    v_empresa   uuid;
    v_prefijo   text;
    v_codigo    text;
    v_modalidad uuid;
    v_turno     uuid;
    v_sistema   constant uuid := '00000000-0000-0000-0000-000000000001';
BEGIN
    FOR ev IN SELECT * FROM hera_core.evento_integracion
               WHERE tipo = 'CONTRATACION_FINALIZADA' AND estado = 'PUBLICADO'
               ORDER BY publicado_en
    LOOP
        d := ev.contenido;
        SELECT s.empresa_id INTO v_empresa
          FROM hera_m2.posicion pos JOIN hera_m2.sede s ON s.sede_id = pos.sede_id
         WHERE pos.posicion_id = (d->>'posicion_id')::uuid;

        -- Persona: se reutiliza si el documento ya existe en M2
        SELECT persona_id INTO v_persona FROM hera_m2.persona
         WHERE tipo_documento = (d->>'tipo_documento')::hera_m2.tipo_documento_persona
           AND numero_documento_hash = d->>'numero_documento_hash';
        IF v_persona IS NULL THEN
            INSERT INTO hera_m2.persona
                (tipo_documento, numero_documento_cif, numero_documento_hash, nombres, apellido_paterno,
                 apellido_materno, fecha_nacimiento, sexo, correo_personal, telefono, creado_por)
            VALUES ((d->>'tipo_documento')::hera_m2.tipo_documento_persona,
                    decode(d->>'numero_documento_cif', 'hex'), d->>'numero_documento_hash',
                    d->>'nombres', d->>'apellido_paterno', d->>'apellido_materno',
                    (d->>'fecha_nacimiento')::date, d->>'sexo', d->>'correo', d->>'telefono', v_sistema)
            RETURNING persona_id INTO v_persona;
        END IF;

        -- Codigo de planilla con el prefijo de la empresa (AGR-, RET-, SSC-)
        v_prefijo := CASE (SELECT nombre_comercial FROM hera_m2.empresa WHERE empresa_id = v_empresa)
                         WHEN 'Norandina Agro' THEN 'AGR' WHEN 'Norandina Retail' THEN 'RET' ELSE 'SSC' END;
        SELECT v_prefijo || '-' || lpad((COALESCE(max(substr(codigo_planilla, 5)::int), 0) + 1)::text, 4, '0')
          INTO v_codigo
          FROM hera_m2.empleado
         WHERE empresa_id = v_empresa AND codigo_planilla ~ ('^' || v_prefijo || '-[0-9]+$');

        INSERT INTO hera_m2.empleado
            (persona_id, empresa_id, posicion_id, codigo_planilla, fecha_ingreso, estado, creado_por)
        VALUES (v_persona, v_empresa, (d->>'posicion_id')::uuid, v_codigo,
                (d->>'fecha_inicio')::date, 'ACTIVO', v_sistema)
        RETURNING empleado_id INTO v_empleado;

        SELECT modalidad_contrato_id INTO v_modalidad FROM hera_m2.modalidad_contrato
         WHERE codigo = CASE d->>'tipo_contrato' WHEN 'INDETERMINADO' THEN 'INDETERMINADO' ELSE 'PLAZO_FIJO' END;

        INSERT INTO hera_m2.contrato
            (empleado_id, modalidad_contrato_id, fecha_inicio, fecha_fin, remuneracion_cif,
             jornada_horas_semana, es_vigente, creado_por)
        VALUES (v_empleado, v_modalidad, (d->>'fecha_inicio')::date,
                CASE WHEN d->>'tipo_contrato' = 'INDETERMINADO' THEN NULL
                     ELSE ((d->>'fecha_inicio')::date + make_interval(months => (d->>'duracion_meses')::int))::date - 1 END,
                pgp_sym_encrypt(d->>'remuneracion', p_clave_cifrado),
                (d->>'jornada_horas_semana')::numeric, true, v_sistema);

        -- Turno por defecto segun la sede (planta/fundo: PLANTA_M; tienda: TIENDA; oficina: ADM_GEN)
        SELECT t.turno_id INTO v_turno
          FROM hera_m2.turno t
         WHERE t.codigo = (SELECT CASE s.tipo WHEN 'TIENDA' THEN 'TIENDA' WHEN 'OFICINA' THEN 'ADM_GEN' ELSE 'PLANTA_M' END
                             FROM hera_m2.posicion pos JOIN hera_m2.sede s ON s.sede_id = pos.sede_id
                            WHERE pos.posicion_id = (d->>'posicion_id')::uuid);
        IF v_turno IS NOT NULL THEN
            INSERT INTO hera_m2.asignacion_turno (empleado_id, turno_id, vigente_desde, dias_semana, creado_por)
            VALUES (v_empleado, v_turno, (d->>'fecha_inicio')::date, '1111110', v_sistema);
        END IF;

        UPDATE hera_m2.posicion SET estado = 'OCUPADA' WHERE posicion_id = (d->>'posicion_id')::uuid;

        UPDATE hera_core.evento_integracion
           SET estado = 'CONSUMIDO', consumido_en = now(),
               contenido = contenido || jsonb_build_object('persona_id_m2', v_persona,
                                                           'empleado_id_m2', v_empleado,
                                                           'codigo_planilla', v_codigo)
         WHERE evento_id = ev.evento_id;
    END LOOP;
END $$;

-- Contrato 4, paso 3 (acuse hacia M1): el candidato queda enlazado a su Persona de M2
CREATE OR REPLACE PROCEDURE hera_m1.sp_registrar_acuse_contratacion()
LANGUAGE plpgsql AS $$
BEGIN
    UPDATE hera_m1.candidato c
       SET persona_id = (ev.contenido->>'persona_id_m2')::uuid
      FROM hera_core.evento_integracion ev
     WHERE ev.tipo = 'CONTRATACION_FINALIZADA' AND ev.estado = 'CONSUMIDO'
       AND (ev.contenido->>'candidato_id')::uuid = c.candidato_id
       AND c.persona_id IS DISTINCT FROM (ev.contenido->>'persona_id_m2')::uuid;
END $$;

-- -----------------------------------------------------------------------------
--  6. VISTAS DE M1 (lista priorizada e indicadores, CU-M1-08 y CU-M1-17)
-- -----------------------------------------------------------------------------
CREATE VIEW hera_m1.v_lista_priorizada AS
SELECT v.codigo                        AS vacante,
       v.titulo,
       p.codigo                        AS postulacion,
       c.nombres || ' ' || c.apellido_paterno AS candidato,
       p.puntaje_compatibilidad,
       rank() OVER (PARTITION BY p.vacante_id ORDER BY p.puntaje_compatibilidad DESC NULLS LAST) AS prioridad,
       p.estado,
       f.nombre                        AS fuente
  FROM hera_m1.postulacion p
  JOIN hera_m1.vacante v               ON v.vacante_id = p.vacante_id
  JOIN hera_m1.candidato c             ON c.candidato_id = p.candidato_id
  JOIN hera_m1.fuente_reclutamiento f  ON f.fuente_id = p.fuente_id
 WHERE p.estado <> 'DESCARTADA';

COMMENT ON VIEW hera_m1.v_lista_priorizada IS 'CU-M1-08. Postulantes de cada vacante ordenados por el puntaje de IA2; el especialista decide.';

CREATE VIEW hera_m1.v_indicadores_reclutamiento AS
SELECT v.codigo                                                   AS vacante,
       v.titulo,
       v.estado,
       v.numero_plazas,
       count(p.postulacion_id)                                    AS postulantes,
       count(p.postulacion_id) FILTER (WHERE p.estado = 'CONTRATADA') AS contratados,
       (SELECT COALESCE(sum(d.costo), 0) FROM hera_m1.difusion_convocatoria d WHERE d.vacante_id = v.vacante_id) AS costo_difusion,
       (max(o.fecha_respuesta) FILTER (WHERE o.estado = 'ACEPTADA'))::date - r.fecha_registro::date AS dias_cobertura
  FROM hera_m1.vacante v
  JOIN hera_m1.requisicion r       ON r.requisicion_id = v.requisicion_id
  LEFT JOIN hera_m1.postulacion p  ON p.vacante_id = v.vacante_id
  LEFT JOIN hera_m1.oferta_laboral o ON o.postulacion_id = p.postulacion_id
 GROUP BY v.vacante_id, v.codigo, v.titulo, v.estado, v.numero_plazas, r.fecha_registro;

COMMENT ON VIEW hera_m1.v_indicadores_reclutamiento IS 'CU-M1-17. Postulantes por vacante, contrataciones, costo de difusion y dias de cobertura.';

-- -----------------------------------------------------------------------------
--  7. DICCIONARIO Y REFERENCIAS LOGICAS (ADR-02)
-- -----------------------------------------------------------------------------
COMMENT ON TABLE hera_m1.posicion_ref          IS 'Contrato 3. Replica de presentacion de hera_m2.posicion con puesto y banda salarial.';
COMMENT ON TABLE hera_m1.requisicion           IS 'Tabla 50 del MER. Pedido de personal de un jefe de area.';
COMMENT ON TABLE hera_m1.vacante               IS 'Tabla 51 del MER. Convocatoria publicada a partir de una requisicion validada.';
COMMENT ON TABLE hera_m1.plantilla_aviso       IS 'Tabla 52 del MER. Texto base del aviso por puesto.';
COMMENT ON TABLE hera_m1.etapa_evaluacion      IS 'Tabla 53 del MER. Pipeline de evaluacion de la vacante.';
COMMENT ON TABLE hera_m1.fuente_reclutamiento  IS 'Tabla 54 del MER. Canal por el que llega el candidato.';
COMMENT ON TABLE hera_m1.candidato             IS 'Tabla 55 del MER. Postulante externo; dato personal (Ley 29733).';
COMMENT ON TABLE hera_m1.consentimiento_datos  IS 'Tabla 56 del MER. Autorizacion de tratamiento de datos (Ley 29733).';
COMMENT ON TABLE hera_m1.postulacion           IS 'Tabla 57 del MER. Candidato en una vacante, con el puntaje de IA2.';
COMMENT ON TABLE hera_m1.entrevista            IS 'Tabla 58 del MER. Evaluacion programada de una etapa.';
COMMENT ON TABLE hera_m1.oferta_laboral        IS 'Tabla 59 del MER. Propuesta de condiciones al finalista.';
COMMENT ON TABLE hera_m1.documento_ingreso     IS 'Tabla 60 del MER. Documentos que el candidato carga tras aceptar.';
COMMENT ON TABLE hera_m1.panel_evaluador       IS 'Tabla 73 del MER. Relacion N:M «califica» entre Empleado (M2) y Entrevista.';
COMMENT ON TABLE hera_m1.competencia_vacante   IS 'Tabla 82 del MER. Relacion N:M «exige» entre Vacante y Competencia (M3).';
COMMENT ON TABLE hera_m1.difusion_convocatoria IS 'Tabla 83 del MER. Relacion N:M «se difunde por» entre Vacante y Fuente.';
COMMENT ON TABLE hera_m1.aprobacion_oferta     IS 'Tabla 84 del MER. Relacion N:M «aprueba» entre Empleado (M2) y Oferta.';
COMMENT ON TABLE hera_m1.evento_saliente       IS 'Contrato 4. Bandeja de salida (outbox) de CONTRATACION_FINALIZADA hacia M2.';
COMMENT ON TABLE hera_m1.auditoria             IS 'Bitacora de altas, cambios y bajas de M1 (ISO/IEC 27001, control 8.15).';

COMMENT ON COLUMN hera_m1.posicion_ref.posicion_id           IS 'REFERENCIA LOGICA a hera_m2.posicion (ADR-02). Sincronizada por hera_m1.sp_sincronizar_posicion_ref.';
COMMENT ON COLUMN hera_m1.requisicion.puesto_id              IS 'REFERENCIA LOGICA a hera_m2.puesto (ADR-02).';
COMMENT ON COLUMN hera_m1.requisicion.departamento_id        IS 'REFERENCIA LOGICA a hera_m2.departamento (ADR-02).';
COMMENT ON COLUMN hera_m1.requisicion.jefe_solicitante_id    IS 'REFERENCIA LOGICA a hera_m2.empleado (ADR-02).';
COMMENT ON COLUMN hera_m1.vacante.sede_id                    IS 'REFERENCIA LOGICA a hera_m2.sede (ADR-02).';
COMMENT ON COLUMN hera_m1.plantilla_aviso.puesto_id          IS 'REFERENCIA LOGICA a hera_m2.puesto (ADR-02).';
COMMENT ON COLUMN hera_m1.candidato.persona_id               IS 'REFERENCIA LOGICA a hera_m2.persona (ADR-02). Se completa con el acuse del Contrato 4 al contratar.';
COMMENT ON COLUMN hera_m1.candidato.numero_documento_cif     IS 'Nivel SENSIBLE. Cifrado con pgcrypto, igual que hera_m2.persona.';
COMMENT ON COLUMN hera_m1.candidato.fecha_nacimiento         IS 'ATRIBUTO PROTEGIDO. Se entrega a M2 al contratar. Excluido de toda puntuacion de IA (IA2).';
COMMENT ON COLUMN hera_m1.candidato.sexo                     IS 'ATRIBUTO PROTEGIDO. Mismo tratamiento que fecha_nacimiento.';
COMMENT ON COLUMN hera_m1.candidato.datos_extraidos          IS 'Resultado de IA1 (formacion, experiencia, cursos, idiomas). Solo es definitivo con datos_confirmados_en.';
COMMENT ON COLUMN hera_m1.postulacion.decision_asistida_id   IS 'REFERENCIA LOGICA a hera_core.decision_asistida (traza del puntaje de IA2).';
COMMENT ON COLUMN hera_m1.oferta_laboral.posicion_id         IS 'REFERENCIA LOGICA a hera_m2.posicion (ADR-02). Validada contra hera_m1.posicion_ref.';
COMMENT ON COLUMN hera_m1.oferta_laboral.remuneracion_ofrecida IS 'Dato confidencial. M2 la guarda cifrada en hera_m2.contrato.remuneracion_cif al contratar.';
COMMENT ON COLUMN hera_m1.panel_evaluador.empleado_id        IS 'REFERENCIA LOGICA a hera_m2.empleado (ADR-02).';
COMMENT ON COLUMN hera_m1.competencia_vacante.competencia_id IS 'REFERENCIA LOGICA a hera_m3.competencia (ADR-02).';
COMMENT ON COLUMN hera_m1.aprobacion_oferta.empleado_id      IS 'REFERENCIA LOGICA a hera_m2.empleado (ADR-02).';
