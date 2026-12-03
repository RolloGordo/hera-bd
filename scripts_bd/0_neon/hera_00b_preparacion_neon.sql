-- =============================================================================
--  HERA — Preparacion de la base hera_erp en Neon (gestor en la nube)
--  Solo para Neon. En un servidor local, conectado como postgres, se omite.
--
--  En Neon no existe un superusuario: el dueno del proyecto es neondb_owner.
--  Despues de hera_00_roles_y_bd.sql (que crea hera_erp con dueno hera_migracion):
--    1. Conectarse a la base hera_erp como neondb_owner y ejecutar este archivo.
--    2. Ejecutar los scripts 01, 02, 03 y 06 anteponiendo:  SET ROLE hera_migracion;
--       Asi todos los objetos quedan a nombre de hera_migracion, como en un
--       servidor local, y las pruebas con SET LOCAL ROLE funcionan igual.
-- =============================================================================

-- La descripcion de la base la registra su dueno
SET ROLE hera_migracion;
COMMENT ON DATABASE hera_erp IS 'ERP HERA (M1 + M2 + M3 integrados bajo ADR-02) - Corporacion Norandina S.A.C.';
-- neondb_owner conserva su conexion cuando hera_02 retira el acceso a PUBLIC
GRANT CONNECT, TEMPORARY ON DATABASE hera_erp TO neondb_owner;
-- Solo para instalar las extensiones: neondb_owner (miembro de neon_superuser) puede crearlas
GRANT CREATE ON DATABASE hera_erp TO neondb_owner;
GRANT CREATE ON SCHEMA public TO neondb_owner;
RESET ROLE;

CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS btree_gist;
CREATE EXTENSION IF NOT EXISTS pg_trgm;
CREATE EXTENSION IF NOT EXISTS unaccent;

-- Se retira el permiso temporal: desde aqui solo hera_migracion define objetos
SET ROLE hera_migracion;
REVOKE CREATE ON SCHEMA public FROM neondb_owner;
REVOKE CREATE ON DATABASE hera_erp FROM neondb_owner;
RESET ROLE;

SELECT extname AS extension, extversion AS version FROM pg_extension ORDER BY extname;
