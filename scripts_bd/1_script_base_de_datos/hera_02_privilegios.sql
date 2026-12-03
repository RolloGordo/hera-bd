-- =============================================================================
--  HERA — Human Enterprise Resource Assistant (BD Integrada M1 + M2 + M3)
--  PASO 2: Privilegios minimos por esquema (ADR-02 / RNF-36)
--
--  EJECUCION:
--    Conectarse a la base "hera_erp" como superusuario (postgres) DESPUES de
--    ejecutar hera_01_ddl.sql.
-- =============================================================================

-- Restringir conexion solo a los roles autorizados del ERP
REVOKE ALL ON DATABASE hera_erp FROM PUBLIC;
GRANT CONNECT, TEMPORARY ON DATABASE hera_erp
    TO hera_migracion, hera_core_app, hera_m1_app, hera_m2_app, hera_m3_app, hera_lectura;

-- Permitir uso de funciones de extensiones en public (pgcrypto, unaccent, btree_gist)
-- sin permitir crear objetos en public.
GRANT USAGE ON SCHEMA public TO hera_core_app, hera_m1_app, hera_m2_app, hera_m3_app, hera_lectura;

-- Cada rol de aplicacion alcanza unicamente su propio esquema
DO $$
DECLARE
    r record;
BEGIN
    FOR r IN
        SELECT * FROM (VALUES
            ('hera_core', 'hera_core_app'),
            ('hera_m1',   'hera_m1_app'),
            ('hera_m2',   'hera_m2_app'),
            ('hera_m3',   'hera_m3_app')
        ) AS t(esquema, rol)
    LOOP
        EXECUTE format('GRANT USAGE ON SCHEMA %I TO %I', r.esquema, r.rol);
        EXECUTE format('GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA %I TO %I', r.esquema, r.rol);
        EXECUTE format('GRANT USAGE ON ALL SEQUENCES IN SCHEMA %I TO %I', r.esquema, r.rol);
        EXECUTE format('GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA %I TO %I', r.esquema, r.rol);
        EXECUTE format('ALTER DEFAULT PRIVILEGES IN SCHEMA %I GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO %I', r.esquema, r.rol);
        EXECUTE format('ALTER DEFAULT PRIVILEGES IN SCHEMA %I GRANT EXECUTE ON FUNCTIONS TO %I', r.esquema, r.rol);
    END LOOP;
END $$;

-- Reglas de inmutabilidad en M3 (RN-43, RN-51, RNF-M3-07): solo insercion/lectura
REVOKE UPDATE, DELETE ON hera_m3.ajuste_calibracion, hera_m3.certificacion FROM hera_m3_app;
REVOKE DELETE ON hera_m3.competencia, hera_m3.curso, hera_m3.factor_matriz FROM hera_m3_app;

-- Reglas de M1 (Equipo G): la bitacora solo la escribe su disparador; la replica de
-- posiciones (Contrato 3) solo la escribe su procedimiento de sincronizacion; la bandeja
-- de salida no admite borrado (trazabilidad del Contrato 4)
REVOKE INSERT, UPDATE, DELETE ON hera_m1.auditoria    FROM hera_m1_app;
REVOKE INSERT, UPDATE, DELETE ON hera_m1.posicion_ref FROM hera_m1_app;
REVOKE DELETE ON hera_m1.evento_saliente, hera_m1.consentimiento_datos FROM hera_m1_app;
REVOKE EXECUTE ON PROCEDURE hera_m1.sp_sincronizar_posicion_ref() FROM hera_m1_app, PUBLIC;

-- Reglas de solo insercion en auditoria y marcaciones (Core y M2)
REVOKE UPDATE, DELETE ON hera_core.registro_auditoria FROM hera_core_app;
REVOKE UPDATE, DELETE ON hera_m2.registro_marcacion  FROM hera_m2_app;

-- Excepcion unica de funcion comun de auditoria de actualizacion
GRANT EXECUTE ON FUNCTION hera_core.fn_marcar_actualizacion()
    TO hera_m1_app, hera_m2_app, hera_m3_app;

-- Analitica corporativa / verificacion integrada: solo lectura sobre los 4 esquemas
GRANT USAGE ON SCHEMA hera_core, hera_m1, hera_m2, hera_m3 TO hera_lectura;
GRANT SELECT ON ALL TABLES IN SCHEMA hera_core, hera_m1, hera_m2, hera_m3 TO hera_lectura;
ALTER DEFAULT PRIVILEGES IN SCHEMA hera_m1   GRANT SELECT ON TABLES TO hera_lectura;
ALTER DEFAULT PRIVILEGES IN SCHEMA hera_core GRANT SELECT ON TABLES TO hera_lectura;
ALTER DEFAULT PRIVILEGES IN SCHEMA hera_m2   GRANT SELECT ON TABLES TO hera_lectura;
ALTER DEFAULT PRIVILEGES IN SCHEMA hera_m3   GRANT SELECT ON TABLES TO hera_lectura;

-- Search path por defecto de cada servicio (lo fija el administrador de roles:
-- postgres en local o neondb_owner en Neon; RESET ROLE no cambia nada en local)
RESET ROLE;
ALTER ROLE hera_core_app SET search_path = hera_core, public;
ALTER ROLE hera_m1_app   SET search_path = hera_m1, public;
ALTER ROLE hera_m2_app   SET search_path = hera_m2, public;
ALTER ROLE hera_m3_app   SET search_path = hera_m3, public;
ALTER ROLE hera_lectura  SET search_path = hera_core, hera_m1, hera_m2, hera_m3, public;
