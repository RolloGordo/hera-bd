-- =============================================================================
-- HERA · Human Enterprise Resource Assistant — Corporación Norandina S.A.C.
-- Macromódulo M1 · Atracción y vinculación del talento — EQUIPO G
-- Script del modelo relacional (MR) · PostgreSQL en Neon (plan gratuito)
--
-- Fuente: Procesos del área y Modelo Entidad-Relación (NOR-TD-2026-04-PRC-MER v1.1),
--         paso 5 (atributos, PK y FK) y paso 6 (diccionario de datos).
-- 15 tablas: 11 entidades + 4 tablas de relaciones N:M.
--
-- Partes:
--   1. Cuentas y privilegios del Equipo G (ISO/IEC 27001: mínimo privilegio, 5.15 y 8.2)
--   2. Esquema hera_m1, cuyo dueño es el rol del Equipo G
--   3. Bitácora de auditoría del módulo
--   4. Tablas con dominios (CHECK), obligatorios (NOT NULL) y llaves candidatas (UNIQUE)
--   5. Llaves foráneas internas y referencias lógicas a M2 y M3
--   6. Índices, auditoría y permisos de la cuenta de aplicación
--   7. Verificación
--
-- v1.1 (revisión): llaves candidatas UNIQUE, reglas de negocio CHECK, sin índices redundantes
--       con la llave primaria y verificación 7.2 ejecutada como el Equipo G.
--       Panel evaluador: puntaje y recomendación se exigen solo al enviar la ficha.
--
-- Ejecución: SQL Editor de Neon, con el rol dueño de la base (neondb_owner), todo de una vez.
-- Antes de ejecutar, cambie las contraseñas de la parte 1.
-- SQL estándar ISO/IEC 9075; las extensiones propias de PostgreSQL se marcan con [PG].
-- =============================================================================

BEGIN;

-- 1. Cuentas y privilegios del Equipo G --------------------------------------
CREATE ROLE equipo_g_m1 NOLOGIN;
COMMENT ON ROLE equipo_g_m1 IS 'Equipo G — dueño del esquema hera_m1: crea y modifica las tablas de M1.';
CREATE ROLE usr_equipo_g LOGIN PASSWORD 'Cambiar-EquipoG-2026!k4W' IN ROLE equipo_g_m1;
COMMENT ON ROLE usr_equipo_g IS 'Usuario de los integrantes del Equipo G; hereda el rol equipo_g_m1.';
CREATE ROLE app_m1 LOGIN PASSWORD 'Cambiar-AppM1-2026!r8T';
COMMENT ON ROLE app_m1 IS 'Cuenta del servicio de M1: solo lee y escribe datos, no crea tablas.';
CREATE ROLE usr_docente LOGIN PASSWORD 'Cambiar-Docente-2026!h5J';
COMMENT ON ROLE usr_docente IS 'Solo lectura del esquema hera_m1, para revisión del docente.';

-- El dueño de la base puede actuar como el Equipo G para crear su esquema y sus tablas,
-- sin heredar sus privilegios.
GRANT equipo_g_m1 TO CURRENT_USER WITH INHERIT FALSE, SET TRUE;

-- Solo estas cuentas entran a la base; nadie crea objetos en el esquema public.
DO $$   -- [PG] bloque anónimo: toma el nombre de la base de la sesión
BEGIN
    EXECUTE format('REVOKE ALL ON DATABASE %I FROM PUBLIC', current_database());
    EXECUTE format('GRANT CONNECT ON DATABASE %I TO usr_equipo_g, app_m1, usr_docente', current_database());
END $$;
REVOKE CREATE ON SCHEMA public FROM PUBLIC;

-- 2. Esquema del módulo --------------------------------------------------------
CREATE SCHEMA hera_m1 AUTHORIZATION equipo_g_m1;

-- Desde aquí todo se crea a nombre del Equipo G
SET ROLE equipo_g_m1;
COMMENT ON SCHEMA hera_m1 IS 'M1 · Atracción y vinculación del talento — Equipo G (15 tablas).';
GRANT USAGE ON SCHEMA hera_m1 TO app_m1, usr_docente;

-- 3. Bitácora de auditoría del módulo (ISO/IEC 27001, control 8.15) ------------
CREATE TABLE hera_m1.auditoria (
    id_auditoria   bigint GENERATED ALWAYS AS IDENTITY,
    tabla          varchar(63)  NOT NULL,
    operacion      varchar(6)   NOT NULL CHECK (operacion IN ('INSERT', 'UPDATE', 'DELETE')),
    usuario_bd     varchar(63)  NOT NULL,
    fecha_hora     timestamp with time zone NOT NULL DEFAULT current_timestamp,
    datos_antes    jsonb,       -- [PG] tipo jsonb
    datos_despues  jsonb,
    CONSTRAINT pk_auditoria PRIMARY KEY (id_auditoria)
);
COMMENT ON TABLE hera_m1.auditoria IS 'Registro de cada alta, cambio o baja en las tablas de M1.';

-- [PG] función de disparador en PL/pgSQL. SECURITY DEFINER: escribe en la bitácora con los
-- permisos del Equipo G, así la cuenta de aplicación no puede alterarla directamente.
CREATE FUNCTION hera_m1.fn_auditar() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = hera_m1, pg_temp AS $$
BEGIN
    INSERT INTO hera_m1.auditoria (tabla, operacion, usuario_bd, datos_antes, datos_despues)
    VALUES (TG_TABLE_NAME, TG_OP, session_user,
            CASE WHEN TG_OP IN ('UPDATE', 'DELETE') THEN to_jsonb(OLD) END,
            CASE WHEN TG_OP IN ('INSERT', 'UPDATE') THEN to_jsonb(NEW) END);
    RETURN NULL;
END $$;
REVOKE ALL ON FUNCTION hera_m1.fn_auditar() FROM PUBLIC;

-- 4. Tablas de M1 -------------------------------------------------------------

CREATE SEQUENCE hera_m1.seq_requisicion;
CREATE TABLE hera_m1.requisicion (   -- Tabla 50 del MER
    id_requisicion             char(10) DEFAULT 'REQ-' || lpad(CAST(nextval('hera_m1.seq_requisicion') AS varchar), 6, '0') NOT NULL,
    cantidad_posiciones        smallint NOT NULL CHECK (cantidad_posiciones > 0),
    motivo                     varchar(9) NOT NULL CHECK (motivo IN ('NUEVA', 'REEMPLAZO', 'CAMPANA')),
    urgencia                   varchar(7) NOT NULL CHECK (urgencia IN ('NORMAL', 'ALTA', 'CRITICA')),
    justificacion              text NOT NULL,
    ruta_justificacion         varchar(255),
    fecha_registro             timestamp with time zone NOT NULL,
    fecha_requerida            date NOT NULL,
    estado                     varchar(10) NOT NULL CHECK (estado IN ('REGISTRADA', 'VALIDADA', 'EN_PROCESO', 'CUBIERTA', 'RECHAZADA')),
    fecha_validacion           timestamp with time zone,
    motivo_rechazo             varchar(255),
    id_puesto                  char(10) NOT NULL,
    id_jefe_solicitante        char(10) NOT NULL,
    id_departamento_solicitante char(10) NOT NULL,
    CONSTRAINT pk_requisicion PRIMARY KEY (id_requisicion),
    CONSTRAINT ck_requisicion_rechazo CHECK (estado <> 'RECHAZADA' OR motivo_rechazo IS NOT NULL)
);
ALTER SEQUENCE hera_m1.seq_requisicion OWNED BY hera_m1.requisicion.id_requisicion;
COMMENT ON TABLE hera_m1.requisicion IS 'Requisición. Tabla 50 del MER.';
COMMENT ON COLUMN hera_m1.requisicion.id_requisicion IS 'Código interno de la requisición. Formato: REQ-000001';
COMMENT ON COLUMN hera_m1.requisicion.cantidad_posiciones IS 'Posiciones del puesto que se pide cubrir. Formato: Mayor que cero.';
COMMENT ON COLUMN hera_m1.requisicion.motivo IS 'Causa de la necesidad de personal. Formato: NUEVA, REEMPLAZO o CAMPANA.';
COMMENT ON COLUMN hera_m1.requisicion.urgencia IS 'Prioridad; ordena la bandeja del especialista de selección. Formato: NORMAL, ALTA o CRITICA.';
COMMENT ON COLUMN hera_m1.requisicion.justificacion IS 'Sustento de la necesidad. Formato: Texto libre.';
COMMENT ON COLUMN hera_m1.requisicion.ruta_justificacion IS 'Documento de justificación adjunto. Formato: Ruta del archivo adjunto.';
COMMENT ON COLUMN hera_m1.requisicion.fecha_registro IS 'Momento del registro. Formato: dd/mm/aaaa hh:mm';
COMMENT ON COLUMN hera_m1.requisicion.fecha_requerida IS 'Fecha requerida de cobertura. Formato: dd/mm/aaaa';
COMMENT ON COLUMN hera_m1.requisicion.estado IS 'Situación de la requisición. Formato: REGISTRADA, VALIDADA, EN_PROCESO, CUBIERTA o RECHAZADA.';
COMMENT ON COLUMN hera_m1.requisicion.fecha_validacion IS 'Momento en que M2 confirmó la posición vacante. Formato: dd/mm/aaaa hh:mm';
COMMENT ON COLUMN hera_m1.requisicion.motivo_rechazo IS 'Motivo devuelto por M2, si se rechazó. Formato: Texto libre.';
COMMENT ON COLUMN hera_m1.requisicion.id_puesto IS 'Referencia a Puesto (relación «se solicita en»). Formato: PUE-000001';
COMMENT ON COLUMN hera_m1.requisicion.id_jefe_solicitante IS 'Referencia a Empleado (relación «formula»). Formato: EMP-000001';
COMMENT ON COLUMN hera_m1.requisicion.id_departamento_solicitante IS 'Referencia a Departamento (relación «solicita»). Formato: DEP-000001';

CREATE SEQUENCE hera_m1.seq_vacante;
CREATE TABLE hera_m1.vacante (   -- Tabla 51 del MER
    id_vacante                 char(10) DEFAULT 'VAC-' || lpad(CAST(nextval('hera_m1.seq_vacante') AS varchar), 6, '0') NOT NULL,
    titulo                     varchar(150) NOT NULL,
    descripcion                text NOT NULL,
    numero_plazas              smallint NOT NULL CHECK (numero_plazas > 0),
    formacion_minima           varchar(120) NOT NULL,
    experiencia_anios          smallint NOT NULL CHECK (experiencia_anios >= 0),
    conocimientos_deseables    text,
    regimen                    varchar(7) NOT NULL CHECK (regimen IN ('GENERAL', 'AGRARIO')),
    estado                     varchar(13) NOT NULL CHECK (estado IN ('BORRADOR', 'PUBLICADA', 'EN_EVALUACION', 'CUBIERTA', 'DESIERTA', 'CANCELADA')),
    fecha_publicacion          date,
    fecha_cierre               date,
    id_requisicion             char(10) NOT NULL,
    id_sede                    char(10) NOT NULL,
    CONSTRAINT pk_vacante PRIMARY KEY (id_vacante),
    CONSTRAINT ck_vacante_fechas CHECK (fecha_cierre >= fecha_publicacion)
);
ALTER SEQUENCE hera_m1.seq_vacante OWNED BY hera_m1.vacante.id_vacante;
COMMENT ON TABLE hera_m1.vacante IS 'Vacante. Tabla 51 del MER.';
COMMENT ON COLUMN hera_m1.vacante.id_vacante IS 'Código interno de la convocatoria. Formato: VAC-000001';
COMMENT ON COLUMN hera_m1.vacante.titulo IS 'Título con que se publica. Formato: Mayúscula inicial.';
COMMENT ON COLUMN hera_m1.vacante.descripcion IS 'Descripción de la convocatoria. Formato: Texto libre.';
COMMENT ON COLUMN hera_m1.vacante.numero_plazas IS 'Plazas que se buscan cubrir. Formato: Mayor que cero.';
COMMENT ON COLUMN hera_m1.vacante.formacion_minima IS 'Grado de instrucción exigido. Formato: Texto libre.';
COMMENT ON COLUMN hera_m1.vacante.experiencia_anios IS 'Experiencia mínima exigida. Formato: Años.';
COMMENT ON COLUMN hera_m1.vacante.conocimientos_deseables IS 'Conocimientos que suman pero no se exigen. Formato: Texto libre.';
COMMENT ON COLUMN hera_m1.vacante.regimen IS 'Régimen laboral de la convocatoria. Formato: GENERAL o AGRARIO.';
COMMENT ON COLUMN hera_m1.vacante.estado IS 'Situación de la vacante. Formato: BORRADOR, PUBLICADA, EN_EVALUACION, CUBIERTA, DESIERTA o CANCELADA.';
COMMENT ON COLUMN hera_m1.vacante.fecha_publicacion IS 'Fecha de apertura de la convocatoria. Formato: dd/mm/aaaa';
COMMENT ON COLUMN hera_m1.vacante.fecha_cierre IS 'Cierre de la convocatoria. Formato: dd/mm/aaaa';
COMMENT ON COLUMN hera_m1.vacante.id_requisicion IS 'Referencia a Requisición (relación «origina»). Formato: REQ-000001';
COMMENT ON COLUMN hera_m1.vacante.id_sede IS 'Referencia a Sede (relación «acoge»). Formato: SED-000001';

CREATE SEQUENCE hera_m1.seq_plantilla_aviso;
CREATE TABLE hera_m1.plantilla_aviso (   -- Tabla 52 del MER
    id_plantilla               char(10) DEFAULT 'PLA-' || lpad(CAST(nextval('hera_m1.seq_plantilla_aviso') AS varchar), 6, '0') NOT NULL,
    nombre                     varchar(100) NOT NULL,
    texto                      text NOT NULL,
    activa                     boolean NOT NULL,
    id_puesto                  char(10) NOT NULL,
    CONSTRAINT pk_plantilla_aviso PRIMARY KEY (id_plantilla)
);
ALTER SEQUENCE hera_m1.seq_plantilla_aviso OWNED BY hera_m1.plantilla_aviso.id_plantilla;
COMMENT ON TABLE hera_m1.plantilla_aviso IS 'Plantilla de aviso. Tabla 52 del MER.';
COMMENT ON COLUMN hera_m1.plantilla_aviso.id_plantilla IS 'Código interno de la plantilla. Formato: PLA-000001';
COMMENT ON COLUMN hera_m1.plantilla_aviso.nombre IS 'Nombre de la plantilla. Formato: Mayúscula inicial.';
COMMENT ON COLUMN hera_m1.plantilla_aviso.texto IS 'Contenido base del aviso. Formato: Texto con campos variables.';
COMMENT ON COLUMN hera_m1.plantilla_aviso.activa IS 'Si puede usarse en nuevas convocatorias. Formato: Sí o No.';
COMMENT ON COLUMN hera_m1.plantilla_aviso.id_puesto IS 'Referencia a Puesto (relación «dispone de»). Formato: PUE-000001';

CREATE SEQUENCE hera_m1.seq_etapa_evaluacion;
CREATE TABLE hera_m1.etapa_evaluacion (   -- Tabla 53 del MER
    id_etapa                   char(10) DEFAULT 'ETA-' || lpad(CAST(nextval('hera_m1.seq_etapa_evaluacion') AS varchar), 6, '0') NOT NULL,
    tipo                       varchar(19) NOT NULL CHECK (tipo IN ('FILTRO_DOCUMENTAL', 'PRUEBA_PSICOTECNICA', 'PRUEBA_TECNICA', 'ENTREVISTA')),
    orden                      smallint NOT NULL CHECK (orden > 0),
    rol_responsable            varchar(24) NOT NULL CHECK (rol_responsable IN ('ESPECIALISTA_SELECCION', 'JEFE_AREA', 'PSICOLOGO')),
    es_eliminatoria            boolean NOT NULL,
    puntaje_minimo             numeric(5,2) NOT NULL CHECK (puntaje_minimo BETWEEN 0 AND 100),
    id_vacante                 char(10) NOT NULL,
    CONSTRAINT pk_etapa_evaluacion PRIMARY KEY (id_etapa),
    CONSTRAINT uq_etapa_evaluacion_vacante_orden UNIQUE (id_vacante, orden)
);
ALTER SEQUENCE hera_m1.seq_etapa_evaluacion OWNED BY hera_m1.etapa_evaluacion.id_etapa;
COMMENT ON TABLE hera_m1.etapa_evaluacion IS 'Etapa de evaluación. Tabla 53 del MER.';
COMMENT ON COLUMN hera_m1.etapa_evaluacion.id_etapa IS 'Código interno de la etapa. Formato: ETA-000001';
COMMENT ON COLUMN hera_m1.etapa_evaluacion.tipo IS 'Clase de etapa. Formato: FILTRO_DOCUMENTAL, PRUEBA_PSICOTECNICA, PRUEBA_TECNICA o ENTREVISTA.';
COMMENT ON COLUMN hera_m1.etapa_evaluacion.orden IS 'Posición de la etapa en el pipeline. Formato: 1, 2, 3…';
COMMENT ON COLUMN hera_m1.etapa_evaluacion.rol_responsable IS 'Quién conduce la etapa. Formato: ESPECIALISTA_SELECCION, JEFE_AREA o PSICOLOGO.';
COMMENT ON COLUMN hera_m1.etapa_evaluacion.es_eliminatoria IS 'Si reprobarla descarta al candidato. Formato: Sí o No.';
COMMENT ON COLUMN hera_m1.etapa_evaluacion.puntaje_minimo IS 'Umbral de aprobación de la etapa. Formato: De 0 a 100.';
COMMENT ON COLUMN hera_m1.etapa_evaluacion.id_vacante IS 'Referencia a Vacante (relación «se evalúa en»). Formato: VAC-000001';

CREATE SEQUENCE hera_m1.seq_fuente_reclutamiento;
CREATE TABLE hera_m1.fuente_reclutamiento (   -- Tabla 54 del MER
    id_fuente                  char(10) DEFAULT 'FUE-' || lpad(CAST(nextval('hera_m1.seq_fuente_reclutamiento') AS varchar), 6, '0') NOT NULL,
    nombre                     varchar(80) NOT NULL,
    tipo                       varchar(13) NOT NULL CHECK (tipo IN ('PORTAL_PROPIO', 'BOLSA_EXTERNA', 'REFERIDO', 'FERIA_LABORAL', 'RED_SOCIAL')),
    costo_publicacion          numeric(10,2) CHECK (costo_publicacion >= 0),
    CONSTRAINT pk_fuente_reclutamiento PRIMARY KEY (id_fuente)
);
ALTER SEQUENCE hera_m1.seq_fuente_reclutamiento OWNED BY hera_m1.fuente_reclutamiento.id_fuente;
COMMENT ON TABLE hera_m1.fuente_reclutamiento IS 'Fuente de reclutamiento. Tabla 54 del MER.';
COMMENT ON COLUMN hera_m1.fuente_reclutamiento.id_fuente IS 'Código interno de la fuente. Formato: FUE-000001';
COMMENT ON COLUMN hera_m1.fuente_reclutamiento.nombre IS 'Nombre del canal. Formato: Mayúscula inicial.';
COMMENT ON COLUMN hera_m1.fuente_reclutamiento.tipo IS 'Clase de canal. Formato: PORTAL_PROPIO, BOLSA_EXTERNA, REFERIDO, FERIA_LABORAL o RED_SOCIAL.';
COMMENT ON COLUMN hera_m1.fuente_reclutamiento.costo_publicacion IS 'Costo por convocatoria publicada. Formato: Soles.';

CREATE SEQUENCE hera_m1.seq_candidato;
CREATE TABLE hera_m1.candidato (   -- Tabla 55 del MER
    id_candidato               char(10) DEFAULT 'CAN-' || lpad(CAST(nextval('hera_m1.seq_candidato') AS varchar), 6, '0') NOT NULL,
    correo                     varchar(120) NOT NULL CHECK (correo ~ '^[^@[:space:]]+@[^@[:space:]]+\.[A-Za-z]{2,}$'),
    telefono                   varchar(20) CHECK (telefono ~ '^\+51[0-9]{9}$'),
    estado                     varchar(13) NOT NULL CHECK (estado IN ('NUEVO', 'EN_PROCESO', 'CONTRATADO', 'DESCARTADO', 'BANCO_TALENTO')),
    ruta_cv                    varchar(255) NOT NULL,
    id_persona                 char(10) NOT NULL,
    CONSTRAINT pk_candidato PRIMARY KEY (id_candidato),
    CONSTRAINT uq_candidato_correo UNIQUE (correo),
    CONSTRAINT uq_candidato_id_persona UNIQUE (id_persona)
);
ALTER SEQUENCE hera_m1.seq_candidato OWNED BY hera_m1.candidato.id_candidato;
COMMENT ON TABLE hera_m1.candidato IS 'Candidato. Tabla 55 del MER.';
COMMENT ON COLUMN hera_m1.candidato.id_candidato IS 'Código interno del candidato. Formato: CAN-000001';
COMMENT ON COLUMN hera_m1.candidato.correo IS 'Correo de contacto del candidato. Formato: usuario@dominio';
COMMENT ON COLUMN hera_m1.candidato.telefono IS 'Teléfono de contacto. Formato: +51 y nueve dígitos.';
COMMENT ON COLUMN hera_m1.candidato.estado IS 'Situación del candidato. Formato: NUEVO, EN_PROCESO, CONTRATADO, DESCARTADO o BANCO_TALENTO.';
COMMENT ON COLUMN hera_m1.candidato.ruta_cv IS 'Hoja de vida cargada, en su formato original. Formato: PDF, DOC o DOCX de hasta 5 MB.';
COMMENT ON COLUMN hera_m1.candidato.id_persona IS 'Referencia a Persona (relación «se registra como»). Formato: PER-000001';

CREATE SEQUENCE hera_m1.seq_consentimiento_datos;
CREATE TABLE hera_m1.consentimiento_datos (   -- Tabla 56 del MER
    id_consentimiento          char(10) DEFAULT 'CNS-' || lpad(CAST(nextval('hera_m1.seq_consentimiento_datos') AS varchar), 6, '0') NOT NULL,
    finalidad                  varchar(255) NOT NULL,
    version_texto              varchar(10) NOT NULL,
    otorgado_en                timestamp with time zone NOT NULL,
    vigente_hasta              date NOT NULL,
    revocado_en                timestamp with time zone,
    id_candidato               char(10) NOT NULL,
    CONSTRAINT pk_consentimiento_datos PRIMARY KEY (id_consentimiento)
);
ALTER SEQUENCE hera_m1.seq_consentimiento_datos OWNED BY hera_m1.consentimiento_datos.id_consentimiento;
COMMENT ON TABLE hera_m1.consentimiento_datos IS 'Consentimiento de datos. Tabla 56 del MER.';
COMMENT ON COLUMN hera_m1.consentimiento_datos.id_consentimiento IS 'Código interno del consentimiento. Formato: CNS-000001';
COMMENT ON COLUMN hera_m1.consentimiento_datos.finalidad IS 'Para qué se tratarán los datos. Formato: Texto de la finalidad declarada.';
COMMENT ON COLUMN hera_m1.consentimiento_datos.version_texto IS 'Versión de la política que se aceptó. Formato: Ej.: v2026.1';
COMMENT ON COLUMN hera_m1.consentimiento_datos.otorgado_en IS 'Fecha y hora de la aceptación. Formato: dd/mm/aaaa hh:mm';
COMMENT ON COLUMN hera_m1.consentimiento_datos.vigente_hasta IS 'Fin de la autorización. Formato: dd/mm/aaaa';
COMMENT ON COLUMN hera_m1.consentimiento_datos.revocado_en IS 'Momento de la revocación, si la hubo. Formato: dd/mm/aaaa hh:mm';
COMMENT ON COLUMN hera_m1.consentimiento_datos.id_candidato IS 'Referencia a Candidato (relación «otorga»). Formato: CAN-000001';

CREATE SEQUENCE hera_m1.seq_postulacion;
CREATE TABLE hera_m1.postulacion (   -- Tabla 57 del MER
    id_postulacion             char(10) DEFAULT 'PST-' || lpad(CAST(nextval('hera_m1.seq_postulacion') AS varchar), 6, '0') NOT NULL,
    fecha_postulacion          timestamp with time zone NOT NULL,
    puntaje_compatibilidad     numeric(5,2) CHECK (puntaje_compatibilidad BETWEEN 0 AND 100),
    estado                     varchar(15) NOT NULL CHECK (estado IN ('RECIBIDA', 'PRESELECCIONADA', 'EN_EVALUACION', 'FINALISTA', 'CONTRATADA', 'DESCARTADA')),
    motivo_descarte            varchar(16) CHECK (motivo_descarte IN ('NO_CUMPLE_PERFIL', 'NO_SUPERA_ETAPA', 'DESISTE', 'NO_SE_PRESENTA', 'OTRO')),
    comentario_descarte        varchar(255),
    id_candidato               char(10) NOT NULL,
    id_vacante                 char(10) NOT NULL,
    id_fuente                  char(10) NOT NULL,
    CONSTRAINT pk_postulacion PRIMARY KEY (id_postulacion),
    CONSTRAINT uq_postulacion_candidato_vacante UNIQUE (id_candidato, id_vacante),
    CONSTRAINT ck_postulacion_descarte CHECK (estado <> 'DESCARTADA' OR motivo_descarte IS NOT NULL)
);
ALTER SEQUENCE hera_m1.seq_postulacion OWNED BY hera_m1.postulacion.id_postulacion;
COMMENT ON TABLE hera_m1.postulacion IS 'Postulación. Tabla 57 del MER.';
COMMENT ON COLUMN hera_m1.postulacion.id_postulacion IS 'Código interno de la postulación. Formato: PST-000001';
COMMENT ON COLUMN hera_m1.postulacion.fecha_postulacion IS 'Momento en que postuló. Formato: dd/mm/aaaa hh:mm';
COMMENT ON COLUMN hera_m1.postulacion.puntaje_compatibilidad IS 'Afinidad calculada por el componente IA2. Formato: De 0 a 100.';
COMMENT ON COLUMN hera_m1.postulacion.estado IS 'Situación de la postulación. Formato: RECIBIDA, PRESELECCIONADA, EN_EVALUACION, FINALISTA, CONTRATADA o DESCARTADA.';
COMMENT ON COLUMN hera_m1.postulacion.motivo_descarte IS 'Motivo tipificado del descarte. Formato: NO_CUMPLE_PERFIL, NO_SUPERA_ETAPA, DESISTE, NO_SE_PRESENTA u OTRO.';
COMMENT ON COLUMN hera_m1.postulacion.comentario_descarte IS 'Comentario opcional de quien descarta. Formato: Texto libre.';
COMMENT ON COLUMN hera_m1.postulacion.id_candidato IS 'Referencia a Candidato (relación «presenta»). Formato: CAN-000001';
COMMENT ON COLUMN hera_m1.postulacion.id_vacante IS 'Referencia a Vacante (relación «recibe»). Formato: VAC-000001';
COMMENT ON COLUMN hera_m1.postulacion.id_fuente IS 'Referencia a Fuente de reclutamiento (relación «capta»). Formato: FUE-000001';

CREATE SEQUENCE hera_m1.seq_entrevista;
CREATE TABLE hera_m1.entrevista (   -- Tabla 58 del MER
    id_entrevista              char(10) DEFAULT 'ENT-' || lpad(CAST(nextval('hera_m1.seq_entrevista') AS varchar), 6, '0') NOT NULL,
    fecha_programada           timestamp with time zone NOT NULL,
    duracion_minutos           smallint NOT NULL CHECK (duracion_minutos > 0),
    modalidad                  varchar(10) NOT NULL CHECK (modalidad IN ('PRESENCIAL', 'VIRTUAL')),
    lugar_o_enlace             varchar(255) NOT NULL,
    fecha_realizada            timestamp with time zone,
    puntaje_consolidado        numeric(5,2) CHECK (puntaje_consolidado BETWEEN 0 AND 100),
    resultado                  varchar(14) CHECK (resultado IN ('APROBADO', 'DESAPROBADO', 'NO_SE_PRESENTO')),
    id_postulacion             char(10) NOT NULL,
    id_etapa                   char(10) NOT NULL,
    CONSTRAINT pk_entrevista PRIMARY KEY (id_entrevista)
);
ALTER SEQUENCE hera_m1.seq_entrevista OWNED BY hera_m1.entrevista.id_entrevista;
COMMENT ON TABLE hera_m1.entrevista IS 'Entrevista. Tabla 58 del MER.';
COMMENT ON COLUMN hera_m1.entrevista.id_entrevista IS 'Código interno de la evaluación programada. Formato: ENT-000001';
COMMENT ON COLUMN hera_m1.entrevista.fecha_programada IS 'Fecha y hora pactadas. Formato: dd/mm/aaaa hh:mm';
COMMENT ON COLUMN hera_m1.entrevista.duracion_minutos IS 'Duración prevista. Formato: Minutos.';
COMMENT ON COLUMN hera_m1.entrevista.modalidad IS 'Forma en que se realiza. Formato: PRESENCIAL o VIRTUAL.';
COMMENT ON COLUMN hera_m1.entrevista.lugar_o_enlace IS 'Dónde se realiza. Formato: Dirección o enlace de la reunión.';
COMMENT ON COLUMN hera_m1.entrevista.fecha_realizada IS 'Fecha y hora reales. Formato: dd/mm/aaaa hh:mm';
COMMENT ON COLUMN hera_m1.entrevista.puntaje_consolidado IS 'Promedio de las fichas del panel. Formato: De 0 a 100.';
COMMENT ON COLUMN hera_m1.entrevista.resultado IS 'Avance o descarte según el umbral de la etapa. Formato: APROBADO, DESAPROBADO o NO_SE_PRESENTO.';
COMMENT ON COLUMN hera_m1.entrevista.id_postulacion IS 'Referencia a Postulación (relación «se evalúa mediante»). Formato: PST-000001';
COMMENT ON COLUMN hera_m1.entrevista.id_etapa IS 'Referencia a Etapa de evaluación (relación «corresponde a»). Formato: ETA-000001';

CREATE SEQUENCE hera_m1.seq_oferta_laboral;
CREATE TABLE hera_m1.oferta_laboral (   -- Tabla 59 del MER
    id_oferta                  char(10) DEFAULT 'OFE-' || lpad(CAST(nextval('hera_m1.seq_oferta_laboral') AS varchar), 6, '0') NOT NULL,
    remuneracion_ofrecida      numeric(10,2) NOT NULL CHECK (remuneracion_ofrecida > 0),
    fecha_inicio_prevista      date NOT NULL,
    tipo_contrato              varchar(18) NOT NULL CHECK (tipo_contrato IN ('INDETERMINADO', 'SUJETO_A_MODALIDAD')),
    duracion_meses             smallint,
    jornada_horas_semana       numeric(4,2) NOT NULL CHECK (jornada_horas_semana > 0 AND jornada_horas_semana <= 48),
    beneficios                 text,
    vence_en                   timestamp with time zone NOT NULL,
    estado                     varchar(13) NOT NULL CHECK (estado IN ('EN_APROBACION', 'APROBADA', 'ENVIADA', 'ACEPTADA', 'RECHAZADA', 'CADUCADA', 'ANULADA')),
    fecha_respuesta            timestamp with time zone,
    id_postulacion             char(10) NOT NULL,
    id_posicion                char(10) NOT NULL,
    CONSTRAINT pk_oferta_laboral PRIMARY KEY (id_oferta),
    CONSTRAINT ck_oferta_laboral_duracion CHECK (
        (tipo_contrato = 'SUJETO_A_MODALIDAD' AND duracion_meses > 0) OR
        (tipo_contrato = 'INDETERMINADO' AND duracion_meses IS NULL))
);
ALTER SEQUENCE hera_m1.seq_oferta_laboral OWNED BY hera_m1.oferta_laboral.id_oferta;
COMMENT ON TABLE hera_m1.oferta_laboral IS 'Oferta laboral. Tabla 59 del MER.';
COMMENT ON COLUMN hera_m1.oferta_laboral.id_oferta IS 'Código interno de la oferta. Formato: OFE-000001';
COMMENT ON COLUMN hera_m1.oferta_laboral.remuneracion_ofrecida IS 'Remuneración mensual propuesta. Formato: Soles, dentro de la banda. Dato confidencial: solo lo leen las cuentas autorizadas.';
COMMENT ON COLUMN hera_m1.oferta_laboral.fecha_inicio_prevista IS 'Fecha prevista de ingreso. Formato: dd/mm/aaaa';
COMMENT ON COLUMN hera_m1.oferta_laboral.tipo_contrato IS 'Tipo de contrato ofrecido. Formato: INDETERMINADO o SUJETO_A_MODALIDAD.';
COMMENT ON COLUMN hera_m1.oferta_laboral.duracion_meses IS 'Duración del contrato ofrecido. Formato: Meses; solo si es sujeto a modalidad.';
COMMENT ON COLUMN hera_m1.oferta_laboral.jornada_horas_semana IS 'Jornada ofrecida. Formato: Hasta 48 horas.';
COMMENT ON COLUMN hera_m1.oferta_laboral.beneficios IS 'Beneficios asociados a la oferta. Formato: Texto libre.';
COMMENT ON COLUMN hera_m1.oferta_laboral.vence_en IS 'Fecha límite de respuesta del candidato. Formato: dd/mm/aaaa hh:mm';
COMMENT ON COLUMN hera_m1.oferta_laboral.estado IS 'Situación de la oferta. Formato: EN_APROBACION, APROBADA, ENVIADA, ACEPTADA, RECHAZADA, CADUCADA o ANULADA.';
COMMENT ON COLUMN hera_m1.oferta_laboral.fecha_respuesta IS 'Momento en que respondió. Formato: dd/mm/aaaa hh:mm';
COMMENT ON COLUMN hera_m1.oferta_laboral.id_postulacion IS 'Referencia a Postulación (relación «concluye en»). Formato: PST-000001';
COMMENT ON COLUMN hera_m1.oferta_laboral.id_posicion IS 'Referencia a Posición (relación «compromete»). Formato: POS-000001';

CREATE SEQUENCE hera_m1.seq_documento_ingreso;
CREATE TABLE hera_m1.documento_ingreso (   -- Tabla 60 del MER
    id_documento_ingreso       char(10) DEFAULT 'DIN-' || lpad(CAST(nextval('hera_m1.seq_documento_ingreso') AS varchar), 6, '0') NOT NULL,
    tipo_documento             varchar(30) NOT NULL,
    es_obligatorio             boolean NOT NULL,
    ruta_archivo               varchar(255),
    estado                     varchar(10) NOT NULL CHECK (estado IN ('PENDIENTE', 'CARGADO', 'VERIFICADO', 'OBSERVADO')),
    fecha_carga                timestamp with time zone,
    observacion                varchar(255),
    id_oferta                  char(10) NOT NULL,
    CONSTRAINT pk_documento_ingreso PRIMARY KEY (id_documento_ingreso),
    CONSTRAINT uq_documento_ingreso_oferta_tipo UNIQUE (id_oferta, tipo_documento)
);
ALTER SEQUENCE hera_m1.seq_documento_ingreso OWNED BY hera_m1.documento_ingreso.id_documento_ingreso;
COMMENT ON TABLE hera_m1.documento_ingreso IS 'Documento de ingreso. Tabla 60 del MER.';
COMMENT ON COLUMN hera_m1.documento_ingreso.id_documento_ingreso IS 'Código interno del documento de ingreso. Formato: DIN-000001';
COMMENT ON COLUMN hera_m1.documento_ingreso.tipo_documento IS 'Documento que se pide. Formato: DNI, ANTECEDENTES, CERTIFICADO_ESTUDIOS, DECLARACION_JURADA, CUENTA_SUELDO…';
COMMENT ON COLUMN hera_m1.documento_ingreso.es_obligatorio IS 'Si es obligatorio para el tipo de contrato. Formato: Sí o No.';
COMMENT ON COLUMN hera_m1.documento_ingreso.ruta_archivo IS 'Archivo cargado por el candidato. Formato: Ruta del archivo; vacío mientras no se carga.';
COMMENT ON COLUMN hera_m1.documento_ingreso.estado IS 'Situación del documento. Formato: PENDIENTE, CARGADO, VERIFICADO u OBSERVADO.';
COMMENT ON COLUMN hera_m1.documento_ingreso.fecha_carga IS 'Momento de la carga. Formato: dd/mm/aaaa hh:mm';
COMMENT ON COLUMN hera_m1.documento_ingreso.observacion IS 'Motivo por el que se observa. Formato: Texto libre.';
COMMENT ON COLUMN hera_m1.documento_ingreso.id_oferta IS 'Referencia a Oferta laboral (relación «exige»). Formato: OFE-000001';

CREATE TABLE hera_m1.panel_evaluador (   -- Tabla 73 del MER · relación N:M «califica»
    id_empleado                char(10) NOT NULL,
    id_entrevista              char(10) NOT NULL,
    puntaje                    numeric(5,2) CHECK (puntaje BETWEEN 0 AND 100),
    comentario                 text,
    recomienda                 boolean,
    es_responsable             boolean NOT NULL,
    enviada_en                 timestamp with time zone,
    CONSTRAINT pk_panel_evaluador PRIMARY KEY (id_empleado, id_entrevista),
    -- El panel se asigna al programar la etapa (IFML-M1-03); la ficha se completa al enviarla
    CONSTRAINT ck_panel_evaluador_envio CHECK (enviada_en IS NULL OR (puntaje IS NOT NULL AND recomienda IS NOT NULL))
);
COMMENT ON TABLE hera_m1.panel_evaluador IS 'Panel evaluador. Tabla 73 del MER · relación N:M «califica».';
COMMENT ON COLUMN hera_m1.panel_evaluador.id_empleado IS 'Referencia a Empleado; forma parte de la llave primaria. Formato: EMP-000001';
COMMENT ON COLUMN hera_m1.panel_evaluador.id_entrevista IS 'Referencia a Entrevista; forma parte de la llave primaria. Formato: ENT-000001';
COMMENT ON COLUMN hera_m1.panel_evaluador.puntaje IS 'Calificación otorgada, ponderada por criterio. Formato: De 0 a 100.';
COMMENT ON COLUMN hera_m1.panel_evaluador.comentario IS 'Comentario cualitativo del evaluador. Formato: Texto libre.';
COMMENT ON COLUMN hera_m1.panel_evaluador.recomienda IS 'Si recomienda continuar. Formato: Sí o No.';
COMMENT ON COLUMN hera_m1.panel_evaluador.es_responsable IS 'Si preside el panel. Formato: Sí o No.';
COMMENT ON COLUMN hera_m1.panel_evaluador.enviada_en IS 'Envío de la ficha; después solo cambia con reapertura autorizada. Formato: dd/mm/aaaa hh:mm';

CREATE TABLE hera_m1.competencia_vacante (   -- Tabla 82 del MER · relación N:M «exige»
    id_vacante                 char(10) NOT NULL,
    id_competencia             char(10) NOT NULL,
    nivel_requerido            smallint NOT NULL CHECK (nivel_requerido BETWEEN 1 AND 5),
    CONSTRAINT pk_competencia_vacante PRIMARY KEY (id_vacante, id_competencia)
);
COMMENT ON TABLE hera_m1.competencia_vacante IS 'Competencias exigidas por la vacante. Tabla 82 del MER · relación N:M «exige».';
COMMENT ON COLUMN hera_m1.competencia_vacante.id_vacante IS 'Referencia a Vacante; forma parte de la llave primaria. Formato: VAC-000001';
COMMENT ON COLUMN hera_m1.competencia_vacante.id_competencia IS 'Referencia a Competencia; forma parte de la llave primaria. Formato: CMP-000001';
COMMENT ON COLUMN hera_m1.competencia_vacante.nivel_requerido IS 'Nivel que el perfil de la vacante exige. Formato: De 1 a 5.';

CREATE TABLE hera_m1.difusion_convocatoria (   -- Tabla 83 del MER · relación N:M «se difunde por»
    id_vacante                 char(10) NOT NULL,
    id_fuente                  char(10) NOT NULL,
    fecha_difusion             date NOT NULL,
    costo                      numeric(10,2) CHECK (costo >= 0),
    CONSTRAINT pk_difusion_convocatoria PRIMARY KEY (id_vacante, id_fuente)
);
COMMENT ON TABLE hera_m1.difusion_convocatoria IS 'Difusión de la convocatoria. Tabla 83 del MER · relación N:M «se difunde por».';
COMMENT ON COLUMN hera_m1.difusion_convocatoria.id_vacante IS 'Referencia a Vacante; forma parte de la llave primaria. Formato: VAC-000001';
COMMENT ON COLUMN hera_m1.difusion_convocatoria.id_fuente IS 'Referencia a Fuente de reclutamiento; forma parte de la llave primaria. Formato: FUE-000001';
COMMENT ON COLUMN hera_m1.difusion_convocatoria.fecha_difusion IS 'Día en que se publicó en el canal. Formato: dd/mm/aaaa';
COMMENT ON COLUMN hera_m1.difusion_convocatoria.costo IS 'Costo de la publicación en ese canal. Formato: Soles.';

CREATE TABLE hera_m1.aprobacion_oferta (   -- Tabla 84 del MER · relación N:M «aprueba»
    id_empleado                char(10) NOT NULL,
    id_oferta                  char(10) NOT NULL,
    nivel_aprobacion           smallint NOT NULL CHECK (nivel_aprobacion > 0),
    decision                   varchar(9) NOT NULL CHECK (decision IN ('APROBADA', 'RECHAZADA')),
    fecha_decision             timestamp with time zone NOT NULL,
    comentario                 varchar(255),
    CONSTRAINT pk_aprobacion_oferta PRIMARY KEY (id_empleado, id_oferta, nivel_aprobacion),
    CONSTRAINT uq_aprobacion_oferta_nivel UNIQUE (id_oferta, nivel_aprobacion)   -- un solo aprobador por nivel
);
COMMENT ON TABLE hera_m1.aprobacion_oferta IS 'Aprobación de la oferta. Tabla 84 del MER · relación N:M «aprueba».';
COMMENT ON COLUMN hera_m1.aprobacion_oferta.id_empleado IS 'Referencia a Empleado; forma parte de la llave primaria. Formato: EMP-000001';
COMMENT ON COLUMN hera_m1.aprobacion_oferta.id_oferta IS 'Referencia a Oferta laboral; forma parte de la llave primaria. Formato: OFE-000001';
COMMENT ON COLUMN hera_m1.aprobacion_oferta.nivel_aprobacion IS 'Nivel de autorización según el monto. Forma parte de la llave primaria. Formato: 1, 2, 3…';
COMMENT ON COLUMN hera_m1.aprobacion_oferta.decision IS 'Decisión del aprobador. Formato: APROBADA o RECHAZADA.';
COMMENT ON COLUMN hera_m1.aprobacion_oferta.fecha_decision IS 'Momento de la decisión. Formato: dd/mm/aaaa hh:mm';
COMMENT ON COLUMN hera_m1.aprobacion_oferta.comentario IS 'Comentario del aprobador. Formato: Texto libre.';

-- 5. Llaves foráneas internas de M1 ------------------------------------------
ALTER TABLE hera_m1.vacante ADD CONSTRAINT fk_vacante_id_requisicion FOREIGN KEY (id_requisicion) REFERENCES hera_m1.requisicion (id_requisicion);
ALTER TABLE hera_m1.etapa_evaluacion ADD CONSTRAINT fk_etapa_evaluacion_id_vacante FOREIGN KEY (id_vacante) REFERENCES hera_m1.vacante (id_vacante);
ALTER TABLE hera_m1.consentimiento_datos ADD CONSTRAINT fk_consentimiento_datos_id_candidato FOREIGN KEY (id_candidato) REFERENCES hera_m1.candidato (id_candidato);
ALTER TABLE hera_m1.postulacion ADD CONSTRAINT fk_postulacion_id_candidato FOREIGN KEY (id_candidato) REFERENCES hera_m1.candidato (id_candidato);
ALTER TABLE hera_m1.postulacion ADD CONSTRAINT fk_postulacion_id_vacante FOREIGN KEY (id_vacante) REFERENCES hera_m1.vacante (id_vacante);
ALTER TABLE hera_m1.postulacion ADD CONSTRAINT fk_postulacion_id_fuente FOREIGN KEY (id_fuente) REFERENCES hera_m1.fuente_reclutamiento (id_fuente);
ALTER TABLE hera_m1.entrevista ADD CONSTRAINT fk_entrevista_id_postulacion FOREIGN KEY (id_postulacion) REFERENCES hera_m1.postulacion (id_postulacion);
ALTER TABLE hera_m1.entrevista ADD CONSTRAINT fk_entrevista_id_etapa FOREIGN KEY (id_etapa) REFERENCES hera_m1.etapa_evaluacion (id_etapa);
ALTER TABLE hera_m1.oferta_laboral ADD CONSTRAINT fk_oferta_laboral_id_postulacion FOREIGN KEY (id_postulacion) REFERENCES hera_m1.postulacion (id_postulacion);
ALTER TABLE hera_m1.documento_ingreso ADD CONSTRAINT fk_documento_ingreso_id_oferta FOREIGN KEY (id_oferta) REFERENCES hera_m1.oferta_laboral (id_oferta);
ALTER TABLE hera_m1.panel_evaluador ADD CONSTRAINT fk_panel_evaluador_id_entrevista FOREIGN KEY (id_entrevista) REFERENCES hera_m1.entrevista (id_entrevista);
ALTER TABLE hera_m1.competencia_vacante ADD CONSTRAINT fk_competencia_vacante_id_vacante FOREIGN KEY (id_vacante) REFERENCES hera_m1.vacante (id_vacante);
ALTER TABLE hera_m1.difusion_convocatoria ADD CONSTRAINT fk_difusion_convocatoria_id_vacante FOREIGN KEY (id_vacante) REFERENCES hera_m1.vacante (id_vacante);
ALTER TABLE hera_m1.difusion_convocatoria ADD CONSTRAINT fk_difusion_convocatoria_id_fuente FOREIGN KEY (id_fuente) REFERENCES hera_m1.fuente_reclutamiento (id_fuente);
ALTER TABLE hera_m1.aprobacion_oferta ADD CONSTRAINT fk_aprobacion_oferta_id_oferta FOREIGN KEY (id_oferta) REFERENCES hera_m1.oferta_laboral (id_oferta);

-- Referencias lógicas a M2 (Equipo F) y M3 (Equipo B). Cada módulo es dueño de sus datos y
-- los expone por su API (ERS 2.4); estas columnas guardan el código y se validan por API,
-- por eso no llevan FOREIGN KEY (son las líneas punteadas del MER).
COMMENT ON COLUMN hera_m1.requisicion.id_puesto IS 'Referencia lógica a hera_m2.puesto.id_puesto; se valida por la API del módulo dueño.';
COMMENT ON COLUMN hera_m1.requisicion.id_jefe_solicitante IS 'Referencia lógica a hera_m2.empleado.id_empleado; se valida por la API del módulo dueño.';
COMMENT ON COLUMN hera_m1.requisicion.id_departamento_solicitante IS 'Referencia lógica a hera_m2.departamento.id_departamento; se valida por la API del módulo dueño.';
COMMENT ON COLUMN hera_m1.vacante.id_sede IS 'Referencia lógica a hera_m2.sede.id_sede; se valida por la API del módulo dueño.';
COMMENT ON COLUMN hera_m1.plantilla_aviso.id_puesto IS 'Referencia lógica a hera_m2.puesto.id_puesto; se valida por la API del módulo dueño.';
COMMENT ON COLUMN hera_m1.candidato.id_persona IS 'Referencia lógica a hera_m2.persona.id_persona; se valida por la API del módulo dueño.';
COMMENT ON COLUMN hera_m1.oferta_laboral.id_posicion IS 'Referencia lógica a hera_m2.posicion.id_posicion; se valida por la API del módulo dueño.';
COMMENT ON COLUMN hera_m1.panel_evaluador.id_empleado IS 'Referencia lógica a hera_m2.empleado.id_empleado; se valida por la API del módulo dueño.';
COMMENT ON COLUMN hera_m1.competencia_vacante.id_competencia IS 'Referencia lógica a hera_m3.competencia.id_competencia; se valida por la API del módulo dueño.';
COMMENT ON COLUMN hera_m1.aprobacion_oferta.id_empleado IS 'Referencia lógica a hera_m2.empleado.id_empleado; se valida por la API del módulo dueño.';

-- 6. Índices, auditoría y permisos -------------------------------------------
-- No se indexa la primera columna de una PK compuesta: la PK ya sirve como índice.
CREATE INDEX ix_vacante_id_requisicion ON hera_m1.vacante (id_requisicion);
CREATE INDEX ix_etapa_evaluacion_id_vacante ON hera_m1.etapa_evaluacion (id_vacante);
CREATE INDEX ix_consentimiento_datos_id_candidato ON hera_m1.consentimiento_datos (id_candidato);
CREATE INDEX ix_postulacion_id_candidato ON hera_m1.postulacion (id_candidato);
CREATE INDEX ix_postulacion_id_vacante ON hera_m1.postulacion (id_vacante);
CREATE INDEX ix_postulacion_id_fuente ON hera_m1.postulacion (id_fuente);
CREATE INDEX ix_entrevista_id_postulacion ON hera_m1.entrevista (id_postulacion);
CREATE INDEX ix_entrevista_id_etapa ON hera_m1.entrevista (id_etapa);
CREATE INDEX ix_oferta_laboral_id_postulacion ON hera_m1.oferta_laboral (id_postulacion);
CREATE INDEX ix_documento_ingreso_id_oferta ON hera_m1.documento_ingreso (id_oferta);
CREATE INDEX ix_panel_evaluador_id_entrevista ON hera_m1.panel_evaluador (id_entrevista);
CREATE INDEX ix_difusion_convocatoria_id_fuente ON hera_m1.difusion_convocatoria (id_fuente);
CREATE INDEX ix_aprobacion_oferta_id_oferta ON hera_m1.aprobacion_oferta (id_oferta);
CREATE INDEX ix_requisicion_id_puesto ON hera_m1.requisicion (id_puesto);
CREATE INDEX ix_requisicion_id_jefe_solicitante ON hera_m1.requisicion (id_jefe_solicitante);
CREATE INDEX ix_requisicion_id_departamento_solicitante ON hera_m1.requisicion (id_departamento_solicitante);
CREATE INDEX ix_vacante_id_sede ON hera_m1.vacante (id_sede);
CREATE INDEX ix_plantilla_aviso_id_puesto ON hera_m1.plantilla_aviso (id_puesto);
CREATE INDEX ix_candidato_id_persona ON hera_m1.candidato (id_persona);
CREATE INDEX ix_oferta_laboral_id_posicion ON hera_m1.oferta_laboral (id_posicion);
CREATE INDEX ix_competencia_vacante_id_competencia ON hera_m1.competencia_vacante (id_competencia);

CREATE TRIGGER tg_auditoria AFTER INSERT OR UPDATE OR DELETE ON hera_m1.requisicion FOR EACH ROW EXECUTE FUNCTION hera_m1.fn_auditar();
CREATE TRIGGER tg_auditoria AFTER INSERT OR UPDATE OR DELETE ON hera_m1.vacante FOR EACH ROW EXECUTE FUNCTION hera_m1.fn_auditar();
CREATE TRIGGER tg_auditoria AFTER INSERT OR UPDATE OR DELETE ON hera_m1.plantilla_aviso FOR EACH ROW EXECUTE FUNCTION hera_m1.fn_auditar();
CREATE TRIGGER tg_auditoria AFTER INSERT OR UPDATE OR DELETE ON hera_m1.etapa_evaluacion FOR EACH ROW EXECUTE FUNCTION hera_m1.fn_auditar();
CREATE TRIGGER tg_auditoria AFTER INSERT OR UPDATE OR DELETE ON hera_m1.fuente_reclutamiento FOR EACH ROW EXECUTE FUNCTION hera_m1.fn_auditar();
CREATE TRIGGER tg_auditoria AFTER INSERT OR UPDATE OR DELETE ON hera_m1.candidato FOR EACH ROW EXECUTE FUNCTION hera_m1.fn_auditar();
CREATE TRIGGER tg_auditoria AFTER INSERT OR UPDATE OR DELETE ON hera_m1.consentimiento_datos FOR EACH ROW EXECUTE FUNCTION hera_m1.fn_auditar();
CREATE TRIGGER tg_auditoria AFTER INSERT OR UPDATE OR DELETE ON hera_m1.postulacion FOR EACH ROW EXECUTE FUNCTION hera_m1.fn_auditar();
CREATE TRIGGER tg_auditoria AFTER INSERT OR UPDATE OR DELETE ON hera_m1.entrevista FOR EACH ROW EXECUTE FUNCTION hera_m1.fn_auditar();
CREATE TRIGGER tg_auditoria AFTER INSERT OR UPDATE OR DELETE ON hera_m1.oferta_laboral FOR EACH ROW EXECUTE FUNCTION hera_m1.fn_auditar();
CREATE TRIGGER tg_auditoria AFTER INSERT OR UPDATE OR DELETE ON hera_m1.documento_ingreso FOR EACH ROW EXECUTE FUNCTION hera_m1.fn_auditar();
CREATE TRIGGER tg_auditoria AFTER INSERT OR UPDATE OR DELETE ON hera_m1.panel_evaluador FOR EACH ROW EXECUTE FUNCTION hera_m1.fn_auditar();
CREATE TRIGGER tg_auditoria AFTER INSERT OR UPDATE OR DELETE ON hera_m1.competencia_vacante FOR EACH ROW EXECUTE FUNCTION hera_m1.fn_auditar();
CREATE TRIGGER tg_auditoria AFTER INSERT OR UPDATE OR DELETE ON hera_m1.difusion_convocatoria FOR EACH ROW EXECUTE FUNCTION hera_m1.fn_auditar();
CREATE TRIGGER tg_auditoria AFTER INSERT OR UPDATE OR DELETE ON hera_m1.aprobacion_oferta FOR EACH ROW EXECUTE FUNCTION hera_m1.fn_auditar();

-- La aplicación del módulo solo manipula datos (no crea, altera ni borra tablas);
-- la bitácora es de solo lectura para ella; el docente solo lee.
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA hera_m1 TO app_m1;
REVOKE INSERT, UPDATE, DELETE ON hera_m1.auditoria FROM app_m1;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA hera_m1 TO app_m1;
GRANT SELECT ON ALL TABLES IN SCHEMA hera_m1 TO usr_docente;
ALTER DEFAULT PRIVILEGES IN SCHEMA hera_m1 GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO app_m1;
ALTER DEFAULT PRIVILEGES IN SCHEMA hera_m1 GRANT USAGE, SELECT ON SEQUENCES TO app_m1;
ALTER DEFAULT PRIVILEGES IN SCHEMA hera_m1 GRANT SELECT ON TABLES TO usr_docente;

RESET ROLE;
COMMIT;

-- 7. Verificación (capturas para el informe) ---------------------------------
-- 7.1 Tablas de M1 y su dueño
SELECT tablename AS tabla, tableowner AS dueno FROM pg_tables WHERE schemaname = 'hera_m1' ORDER BY tablename;

-- 7.2 Privilegios de cada cuenta sobre las tablas de M1
--     (como el Equipo G: neondb_owner no hereda sus privilegios y no vería las filas)
SET ROLE equipo_g_m1;
SELECT grantee AS cuenta, table_name AS tabla, string_agg(privilege_type, ', ' ORDER BY privilege_type) AS privilegios
FROM information_schema.role_table_grants
WHERE table_schema = 'hera_m1' AND grantee IN ('equipo_g_m1', 'app_m1', 'usr_docente')
GROUP BY grantee, table_name ORDER BY grantee, table_name;
RESET ROLE;

-- 7.3 Cuentas del Equipo G y a qué rol pertenecen
SELECT r.rolname AS cuenta, r.rolcanlogin AS inicia_sesion, string_agg(g.rolname, ', ') AS pertenece_a
FROM pg_roles r LEFT JOIN pg_auth_members m ON m.member = r.oid LEFT JOIN pg_roles g ON g.oid = m.roleid
WHERE r.rolname IN ('equipo_g_m1', 'usr_equipo_g', 'app_m1', 'usr_docente')
GROUP BY r.rolname, r.rolcanlogin ORDER BY r.rolname;

-- 7.4 Prueba de mínimo privilegio: la cuenta de aplicación no puede crear tablas
--     (ejecutar por separado; debe responder "ERROR: permission denied for schema hera_m1")
-- GRANT app_m1 TO CURRENT_USER WITH INHERIT FALSE, SET TRUE;
-- SET ROLE app_m1;
-- CREATE TABLE hera_m1.prueba (x integer);
-- RESET ROLE;
