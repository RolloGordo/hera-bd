-- =============================================================================
--  HERA — Human Enterprise Resource Assistant (BD Integrada M1 + M2 + M3)
--  PASO 0: Creacion de roles y base de datos hera_erp
--  PostgreSQL 16 o superior (compatible con PostgreSQL 18 local)
--
--  EJECUCION:
--    Conectarse a la base "postgres" como superusuario (postgres) y ejecutar
--    este archivo completo.
--    En Neon: la base hera_erp se crea desde la consola o con
--      neon databases create --name hera_erp --owner-name neondb_owner
--    y este archivo se ejecuta conectado a neondb (el CREATE DATABASE final
--    se omite si la base ya existe).
--    Nota: En pgAdmin 4, ejecutar cada CREATE DATABASE fuera de bloque
--    transaccional (Query Tool lo hace automaticamente si seleccionas todo
--    o ejecutas por partes; en psql usar: psql -U postgres -d postgres -f ...)
-- =============================================================================

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'hera_migracion') THEN
        CREATE ROLE hera_migracion LOGIN PASSWORD 'cambiar_en_despliegue';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'hera_core_app') THEN
        CREATE ROLE hera_core_app LOGIN PASSWORD 'cambiar_en_despliegue';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'hera_m1_app') THEN
        CREATE ROLE hera_m1_app LOGIN PASSWORD 'cambiar_en_despliegue';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'hera_m2_app') THEN
        CREATE ROLE hera_m2_app LOGIN PASSWORD 'cambiar_en_despliegue';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'hera_m3_app') THEN
        CREATE ROLE hera_m3_app LOGIN PASSWORD 'cambiar_en_despliegue';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'hera_lectura') THEN
        CREATE ROLE hera_lectura LOGIN PASSWORD 'cambiar_en_despliegue';
    END IF;
END $$;

COMMENT ON ROLE hera_migracion IS 'Propietario administrativo de la BD hera_erp.';
COMMENT ON ROLE hera_core_app  IS 'Servicio del Nucleo de Plataforma. Solo alcanza hera_core.';
COMMENT ON ROLE hera_m1_app    IS 'Servicio de M1 (Atraccion y Vinculacion del Talento, Equipo G). Solo alcanza hera_m1.';
COMMENT ON ROLE hera_m2_app    IS 'Servicio de M2 (Personal, Estructura y Tiempo). Solo alcanza hera_m2.';
COMMENT ON ROLE hera_m3_app    IS 'Servicio de M3 (Desarrollo del Talento). Solo alcanza hera_m3.';
COMMENT ON ROLE hera_lectura   IS 'Analitica corporativa y auditoria: solo SELECT sobre hera_core, hera_m1, hera_m2 y hera_m3.';

-- Gestor en la nube (Neon): el dueno de la base no es superusuario. Para que los
-- scripts 03 y 04 puedan probar el aislamiento con SET ROLE, se le concede
-- pertenencia a los roles del ERP sin heredar sus privilegios. En un servidor
-- local conectado como postgres (superusuario) este bloque no hace nada.
DO $$
DECLARE r text;
BEGIN
    IF NOT (SELECT rolsuper FROM pg_roles WHERE rolname = current_user) THEN
        FOREACH r IN ARRAY ARRAY['hera_migracion','hera_core_app','hera_m1_app','hera_m2_app','hera_m3_app','hera_lectura'] LOOP
            EXECUTE format('GRANT %I TO %I WITH INHERIT FALSE, SET TRUE', r, current_user);
        END LOOP;
    END IF;
END $$;

-- Crear la base de datos hera_erp si no existe (compatible con pgAdmin y psql)
-- Si ya existe hera_erp y deseas recrearla limpia, ejecuta antes:
--   DROP DATABASE IF EXISTS hera_erp;
CREATE DATABASE hera_erp
    OWNER hera_migracion
    ENCODING 'UTF8'
    TEMPLATE template0;

COMMENT ON DATABASE hera_erp IS 'ERP HERA (M1 + M2 + M3 integrados bajo ADR-02) - Corporacion Norandina S.A.C.';
