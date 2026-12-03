-- =============================================================================
--  HERA — Human Enterprise Resource Assistant (BD Integrada M1 + M2 + M3)
--  PASO 3: Datos semilla sinteticos, acoplamiento por contratos y verificacion
--
--  EJECUCION:
--    Conectarse a la base "hera_erp" como superusuario (postgres) DESPUES de
--    ejecutar hera_01_ddl.sql y hera_02_privilegios.sql.
--    Compatible con pgAdmin 4 Query Tool y con psql (sin metacomandos \).
-- =============================================================================

SET client_min_messages = warning;

-- =============================================================================
--  1. NUCLEO DE PLATAFORMA (hera_core)
-- =============================================================================

INSERT INTO hera_core.usuario
    (usuario_id, persona_id, nombre_usuario, credencial_hash, tipo, estado, segundo_factor_activo, creado_por)
VALUES
    ('00000000-0000-0000-0000-000000000001', NULL, 'sistema',
     crypt('no_login', gen_salt('bf')), 'SERVICIO', 'ACTIVO', false, '00000000-0000-0000-0000-000000000001'),
    ('00000000-0000-0000-0000-000000000002', '50000000-0000-0000-0000-000000000001', 'evasquez',
     crypt('Demo_2026!', gen_salt('bf')), 'INTERNO', 'ACTIVO', true, '00000000-0000-0000-0000-000000000001'),
    ('00000000-0000-0000-0000-000000000003', '50000000-0000-0000-0000-000000000004', 'rponce',
     crypt('Demo_2026!', gen_salt('bf')), 'INTERNO', 'ACTIVO', false, '00000000-0000-0000-0000-000000000001');

INSERT INTO hera_core.rol (rol_id, codigo, nombre, es_sistema, creado_por) VALUES
    ('10000000-0000-0000-0000-000000000001', 'COLABORADOR',   'Colaborador',                            true, '00000000-0000-0000-0000-000000000001'),
    ('10000000-0000-0000-0000-000000000002', 'JEFE_AREA',     'Jefe o gerente de area',                 true, '00000000-0000-0000-0000-000000000001'),
    ('10000000-0000-0000-0000-000000000003', 'ANALISTA_PER',  'Analista de administracion de personal', true, '00000000-0000-0000-0000-000000000001'),
    ('10000000-0000-0000-0000-000000000005', 'ESP_CAPACIT',   'Especialista de capacitacion',           true, '00000000-0000-0000-0000-000000000001'),
    ('10000000-0000-0000-0000-000000000006', 'GERENTE_RRHH',  'Gerente de Recursos Humanos',            true, '00000000-0000-0000-0000-000000000001'),
    ('10000000-0000-0000-0000-000000000007', 'ADMIN_SISTEMA', 'Administrador del sistema',              true, '00000000-0000-0000-0000-000000000001');

INSERT INTO hera_core.permiso (recurso, accion, descripcion)
SELECT r.recurso, a.accion, NULL
  FROM (VALUES ('m2.empleado'), ('m2.asistencia'), ('m2.ausencia'),
               ('m3.evaluacion'), ('m3.capacitacion'), ('m3.sucesion'), ('core.usuario')) AS r(recurso)
 CROSS JOIN (VALUES ('LEER'::hera_core.accion_permiso), ('CREAR'), ('ACTUALIZAR'), ('APROBAR')) AS a(accion);

INSERT INTO hera_core.ambito_acceso (ambito_id, tipo, descripcion, creado_por) VALUES
    ('20000000-0000-0000-0000-000000000001', 'PROPIO',     'Solo el titular del usuario',       '00000000-0000-0000-0000-000000000001'),
    ('20000000-0000-0000-0000-000000000002', 'JERARQUICO', 'Rama jerarquica bajo la posicion',  '00000000-0000-0000-0000-000000000001'),
    ('20000000-0000-0000-0000-000000000003', 'GLOBAL',     'Todo el grupo empresarial',         '00000000-0000-0000-0000-000000000001');

INSERT INTO hera_core.usuario_rol (usuario_id, rol_id, ambito_id, vigente_desde, creado_por) VALUES
    ('00000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000006', '20000000-0000-0000-0000-000000000003', DATE '2026-01-01', '00000000-0000-0000-0000-000000000001'),
    ('00000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000002', '20000000-0000-0000-0000-000000000002', DATE '2026-01-01', '00000000-0000-0000-0000-000000000001');

-- =============================================================================
--  2. MACROMODULO 2 — CATALOGOS, ESTRUCTURA, PERSONAL Y TIEMPO (hera_m2)
-- =============================================================================

INSERT INTO hera_m2.modalidad_contrato (modalidad_contrato_id, codigo, nombre, requiere_fecha_fin, base_legal, orden) VALUES
    ('30000000-0000-0000-0000-000000000001', 'INDETERMINADO',  'Plazo indeterminado', false, 'D. Leg. 728', 1),
    ('30000000-0000-0000-0000-000000000002', 'PLAZO_FIJO',     'Sujeto a modalidad',  true,  'D. Leg. 728', 2),
    ('30000000-0000-0000-0000-000000000003', 'TIEMPO_PARCIAL', 'Tiempo parcial',      true,  'D. Leg. 728', 3),
    ('30000000-0000-0000-0000-000000000004', 'INTERMITENTE',   'Intermitente',        true,  'D. Leg. 728', 4),
    ('30000000-0000-0000-0000-000000000005', 'SUPLENCIA',      'Suplencia',           true,  'D. Leg. 728', 5);

INSERT INTO hera_m2.tipo_ausencia (tipo_ausencia_id, codigo, nombre, con_goce, requiere_saldo, requiere_documento, dias_maximos, es_sensible) VALUES
    ('31000000-0000-0000-0000-000000000001', 'VACACIONES',   'Vacaciones',        true,  true,  false, 30,   false),
    ('31000000-0000-0000-0000-000000000002', 'DESC_MEDICO',  'Descanso medico',   true,  false, true,  NULL, true),
    ('31000000-0000-0000-0000-000000000003', 'LIC_CON_GOCE', 'Licencia con goce', true,  false, true,  NULL, false),
    ('31000000-0000-0000-0000-000000000004', 'LIC_SIN_GOCE', 'Licencia sin goce', false, false, true,  NULL, false),
    ('31000000-0000-0000-0000-000000000005', 'PERMISO',      'Permiso especial',  true,  false, false, 3,    false);

INSERT INTO hera_m2.turno (turno_id, codigo, nombre, tipo, hora_entrada, hora_salida, minutos_refrigerio, tolerancia_minutos, cruza_medianoche, creado_por) VALUES
    ('32000000-0000-0000-0000-000000000001', 'ADM_GEN',  'Administrativo general', 'FIJO',     TIME '08:30', TIME '18:00', 60, 10, false, '00000000-0000-0000-0000-000000000001'),
    ('32000000-0000-0000-0000-000000000002', 'PLANTA_M', 'Planta manana',          'ROTATIVO', TIME '06:00', TIME '14:00', 45, 5,  false, '00000000-0000-0000-0000-000000000001'),
    ('32000000-0000-0000-0000-000000000003', 'PLANTA_T', 'Planta tarde',           'ROTATIVO', TIME '14:00', TIME '22:00', 45, 5,  false, '00000000-0000-0000-0000-000000000001'),
    ('32000000-0000-0000-0000-000000000004', 'PLANTA_N', 'Planta noche',           'ROTATIVO', TIME '22:00', TIME '06:00', 45, 5,  true,  '00000000-0000-0000-0000-000000000001'),
    ('32000000-0000-0000-0000-000000000005', 'TIENDA',   'Tienda partido',         'PARTIDO',  TIME '10:00', TIME '20:00', 90, 10, false, '00000000-0000-0000-0000-000000000001');

INSERT INTO hera_m2.empresa (empresa_id, razon_social, nombre_comercial, ruc, domicilio_fiscal, creado_por) VALUES
    ('40000000-0000-0000-0000-000000000001', 'Norandina Agro S.A.C.',                  'Norandina Agro',   '20100000001', 'Carretera Industrial km 8, Trujillo', '00000000-0000-0000-0000-000000000001'),
    ('40000000-0000-0000-0000-000000000002', 'Norandina Retail S.A.C.',                'Norandina Retail', '20100000002', 'Av. Espana 1450, Trujillo',           '00000000-0000-0000-0000-000000000001'),
    ('40000000-0000-0000-0000-000000000003', 'Norandina Servicios Compartidos S.A.C.', 'Norandina SSC',    '20100000003', 'Av. Larco 980, Trujillo',             '00000000-0000-0000-0000-000000000001');

INSERT INTO hera_m2.sede (sede_id, empresa_id, codigo, nombre, tipo, ciudad, latitud, longitud, radio_geocerca_metros, creado_por) VALUES
    ('41000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000001', 'PLANTA-01', 'Planta procesadora Moche', 'PLANTA',  'Trujillo', -8.170000, -79.010000, 300, '00000000-0000-0000-0000-000000000001'),
    ('41000000-0000-0000-0000-000000000002', '40000000-0000-0000-0000-000000000001', 'FUNDO-01',  'Fundo Chao',               'FUNDO',   'Viru',     -8.480000, -78.750000, 800, '00000000-0000-0000-0000-000000000001'),
    ('41000000-0000-0000-0000-000000000003', '40000000-0000-0000-0000-000000000002', 'TIENDA-01', 'Tienda Real Plaza',        'TIENDA',  'Trujillo', -8.115000, -79.035000, 120, '00000000-0000-0000-0000-000000000001'),
    ('41000000-0000-0000-0000-000000000004', '40000000-0000-0000-0000-000000000003', 'CORP-01',   'Oficina corporativa',      'OFICINA', 'Trujillo', -8.112000, -79.028000, 150, '00000000-0000-0000-0000-000000000001');

INSERT INTO hera_m2.centro_costo (centro_costo_id, empresa_id, codigo, nombre, creado_por) VALUES
    ('42000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000001', 'CC-PROD', 'Produccion',     '00000000-0000-0000-0000-000000000001'),
    ('42000000-0000-0000-0000-000000000002', '40000000-0000-0000-0000-000000000002', 'CC-VTAS', 'Ventas retail',  '00000000-0000-0000-0000-000000000001'),
    ('42000000-0000-0000-0000-000000000003', '40000000-0000-0000-0000-000000000003', 'CC-ADM',  'Administracion', '00000000-0000-0000-0000-000000000001');

INSERT INTO hera_m2.departamento (departamento_id, empresa_id, departamento_padre_id, codigo, nombre, nivel, creado_por) VALUES
    ('43000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000003', NULL,                                   'DIR',  'Direccion General', 0, '00000000-0000-0000-0000-000000000001'),
    ('43000000-0000-0000-0000-000000000002', '40000000-0000-0000-0000-000000000003', '43000000-0000-0000-0000-000000000001', 'RRHH', 'Recursos Humanos',  1, '00000000-0000-0000-0000-000000000001'),
    ('43000000-0000-0000-0000-000000000003', '40000000-0000-0000-0000-000000000001', NULL,                                   'OPER', 'Operaciones Agro',  0, '00000000-0000-0000-0000-000000000001'),
    ('43000000-0000-0000-0000-000000000004', '40000000-0000-0000-0000-000000000001', '43000000-0000-0000-0000-000000000003', 'PROD', 'Produccion',        1, '00000000-0000-0000-0000-000000000001'),
    ('43000000-0000-0000-0000-000000000005', '40000000-0000-0000-0000-000000000002', NULL,                                   'COM',  'Comercial Retail',  0, '00000000-0000-0000-0000-000000000001');

INSERT INTO hera_m2.puesto (puesto_id, codigo, nombre, familia, nivel, creado_por) VALUES
    ('44000000-0000-0000-0000-000000000001', 'GER-RRHH', 'Gerente de Recursos Humanos',  'Direccion',      5, '00000000-0000-0000-0000-000000000001'),
    ('44000000-0000-0000-0000-000000000002', 'ANA-PER',  'Analista de personal',         'Administracion', 3, '00000000-0000-0000-0000-000000000001'),
    ('44000000-0000-0000-0000-000000000003', 'ESP-SEL',  'Especialista de seleccion',    'Administracion', 3, '00000000-0000-0000-0000-000000000001'),
    ('44000000-0000-0000-0000-000000000004', 'ESP-CAP',  'Especialista de capacitacion', 'Administracion', 3, '00000000-0000-0000-0000-000000000001'),
    ('44000000-0000-0000-0000-000000000005', 'JEF-PROD', 'Jefe de produccion',           'Operaciones',    4, '00000000-0000-0000-0000-000000000001'),
    ('44000000-0000-0000-0000-000000000006', 'OPE-PROD', 'Operario de produccion',       'Operaciones',    1, '00000000-0000-0000-0000-000000000001'),
    ('44000000-0000-0000-0000-000000000007', 'JEF-TIEN', 'Jefe de tienda',               'Comercial',      4, '00000000-0000-0000-0000-000000000001'),
    ('44000000-0000-0000-0000-000000000008', 'ASE-VTAS', 'Asesor de ventas',             'Comercial',      2, '00000000-0000-0000-0000-000000000001');

INSERT INTO hera_m2.banda_salarial (puesto_id, minimo, maximo, moneda, vigente_desde, creado_por)
SELECT puesto_id,
       (nivel * 1800)::numeric(10,2),
       (nivel * 2600)::numeric(10,2),
       'PEN', DATE '2026-01-01', '00000000-0000-0000-0000-000000000001'
  FROM hera_m2.puesto;

INSERT INTO hera_m2.posicion (posicion_id, puesto_id, departamento_id, centro_costo_id, sede_id, reporta_a_posicion_id, codigo, estado, presupuestada_desde, creado_por) VALUES
    ('45000000-0000-0000-0000-000000000001', '44000000-0000-0000-0000-000000000001', '43000000-0000-0000-0000-000000000002', '42000000-0000-0000-0000-000000000003', '41000000-0000-0000-0000-000000000004', NULL,                                   'POS-0001', 'OCUPADA',       DATE '2026-01-01', '00000000-0000-0000-0000-000000000001'),
    ('45000000-0000-0000-0000-000000000002', '44000000-0000-0000-0000-000000000002', '43000000-0000-0000-0000-000000000002', '42000000-0000-0000-0000-000000000003', '41000000-0000-0000-0000-000000000004', '45000000-0000-0000-0000-000000000001', 'POS-0002', 'OCUPADA',       DATE '2026-01-01', '00000000-0000-0000-0000-000000000001'),
    ('45000000-0000-0000-0000-000000000003', '44000000-0000-0000-0000-000000000003', '43000000-0000-0000-0000-000000000002', '42000000-0000-0000-0000-000000000003', '41000000-0000-0000-0000-000000000004', '45000000-0000-0000-0000-000000000001', 'POS-0003', 'OCUPADA',       DATE '2026-01-01', '00000000-0000-0000-0000-000000000001'),
    ('45000000-0000-0000-0000-000000000004', '44000000-0000-0000-0000-000000000005', '43000000-0000-0000-0000-000000000004', '42000000-0000-0000-0000-000000000001', '41000000-0000-0000-0000-000000000001', NULL,                                   'POS-0004', 'OCUPADA',       DATE '2026-01-01', '00000000-0000-0000-0000-000000000001'),
    ('45000000-0000-0000-0000-000000000005', '44000000-0000-0000-0000-000000000006', '43000000-0000-0000-0000-000000000004', '42000000-0000-0000-0000-000000000001', '41000000-0000-0000-0000-000000000001', '45000000-0000-0000-0000-000000000004', 'POS-0005', 'OCUPADA',       DATE '2026-01-01', '00000000-0000-0000-0000-000000000001'),
    ('45000000-0000-0000-0000-000000000006', '44000000-0000-0000-0000-000000000006', '43000000-0000-0000-0000-000000000004', '42000000-0000-0000-0000-000000000001', '41000000-0000-0000-0000-000000000001', '45000000-0000-0000-0000-000000000004', 'POS-0006', 'VACANTE',       DATE '2026-06-01', '00000000-0000-0000-0000-000000000001'),
    ('45000000-0000-0000-0000-000000000007', '44000000-0000-0000-0000-000000000008', '43000000-0000-0000-0000-000000000005', '42000000-0000-0000-0000-000000000002', '41000000-0000-0000-0000-000000000003', NULL,                                   'POS-0007', 'VACANTE',       DATE '2026-06-01', '00000000-0000-0000-0000-000000000001'),
    ('45000000-0000-0000-0000-000000000008', '44000000-0000-0000-0000-000000000004', '43000000-0000-0000-0000-000000000002', '42000000-0000-0000-0000-000000000003', '41000000-0000-0000-0000-000000000004', '45000000-0000-0000-0000-000000000001', 'POS-0008', 'PRESUPUESTADA', DATE '2026-09-01', '00000000-0000-0000-0000-000000000001'),
    ('45000000-0000-0000-0000-000000000009', '44000000-0000-0000-0000-000000000006', '43000000-0000-0000-0000-000000000004', '42000000-0000-0000-0000-000000000001', '41000000-0000-0000-0000-000000000001', '45000000-0000-0000-0000-000000000004', 'POS-0009', 'OCUPADA',       DATE '2026-01-01', '00000000-0000-0000-0000-000000000001'),
    ('45000000-0000-0000-0000-000000000010', '44000000-0000-0000-0000-000000000006', '43000000-0000-0000-0000-000000000004', '42000000-0000-0000-0000-000000000001', '41000000-0000-0000-0000-000000000002', '45000000-0000-0000-0000-000000000004', 'POS-0010', 'OCUPADA',       DATE '2026-08-01', '00000000-0000-0000-0000-000000000001'),
    ('45000000-0000-0000-0000-000000000011', '44000000-0000-0000-0000-000000000007', '43000000-0000-0000-0000-000000000005', '42000000-0000-0000-0000-000000000002', '41000000-0000-0000-0000-000000000003', NULL,                                   'POS-0011', 'OCUPADA',       DATE '2026-01-01', '00000000-0000-0000-0000-000000000001');

INSERT INTO hera_m2.persona
    (persona_id, tipo_documento, numero_documento_cif, numero_documento_hash,
     nombres, apellido_paterno, apellido_materno, fecha_nacimiento, sexo, correo_personal, creado_por)
SELECT p.persona_id,
       'DNI',
       pgp_sym_encrypt(p.doc, 'clave_de_demostracion_no_usar_en_produccion'),
       encode(digest(p.doc || 'sal_documento', 'sha256'), 'hex'),
       p.nombres, p.paterno, p.materno, p.nacimiento, p.sexo, p.correo, '00000000-0000-0000-0000-000000000001'
  FROM (VALUES
    ('50000000-0000-0000-0000-000000000001'::uuid, '40000001', 'Elena',   'Vasquez',  'Rojas',   DATE '1982-04-12', 'F', 'elena.vasquez@ejemplo.pe'),
    ('50000000-0000-0000-0000-000000000002'::uuid, '40000002', 'Martin',  'Quiroz',   'Leon',    DATE '1990-09-03', 'M', 'martin.quiroz@ejemplo.pe'),
    ('50000000-0000-0000-0000-000000000003'::uuid, '40000003', 'Carmen',  'Ibanez',   'Solis',   DATE '1988-01-25', 'F', 'carmen.ibanez@ejemplo.pe'),
    ('50000000-0000-0000-0000-000000000004'::uuid, '40000004', 'Ricardo', 'Ponce',    'Huaman',  DATE '1979-11-30', 'M', 'ricardo.ponce@ejemplo.pe'),
    ('50000000-0000-0000-0000-000000000005'::uuid, '40000005', 'Lucia',   'Mendoza',  'Castro',  DATE '1995-06-18', 'F', 'lucia.mendoza@ejemplo.pe'),
    ('50000000-0000-0000-0000-000000000006'::uuid, '40000006', 'Ana',     'Torres',   'Leon',    DATE '1993-03-14', 'F', 'ana.torres@ejemplo.pe'),
    ('50000000-0000-0000-0000-000000000007'::uuid, '40000007', 'Jorge',   'Rojas',    'Diaz',    DATE '1997-10-08', 'M', 'jorge.rojas@ejemplo.pe'),
    ('50000000-0000-0000-0000-000000000008'::uuid, '40000008', 'Carla',   'Salazar',  'Ruiz',    DATE '1986-07-22', 'F', 'carla.salazar@ejemplo.pe')
  ) AS p(persona_id, doc, nombres, paterno, materno, nacimiento, sexo, correo);

INSERT INTO hera_m2.empleado
    (empleado_id, persona_id, empresa_id, posicion_id, codigo_planilla, fecha_ingreso, estado, correo_corporativo, creado_por)
VALUES
    ('51000000-0000-0000-0000-000000000001', '50000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000003', '45000000-0000-0000-0000-000000000001', 'SSC-0001', DATE '2019-03-01', 'ACTIVO', 'evasquez@norandina.pe', '00000000-0000-0000-0000-000000000001'),
    ('51000000-0000-0000-0000-000000000002', '50000000-0000-0000-0000-000000000002', '40000000-0000-0000-0000-000000000003', '45000000-0000-0000-0000-000000000002', 'SSC-0002', DATE '2021-07-15', 'ACTIVO', 'mquiroz@norandina.pe',  '00000000-0000-0000-0000-000000000001'),
    ('51000000-0000-0000-0000-000000000003', '50000000-0000-0000-0000-000000000003', '40000000-0000-0000-0000-000000000003', '45000000-0000-0000-0000-000000000003', 'SSC-0003', DATE '2022-02-01', 'ACTIVO', 'cibanez@norandina.pe',  '00000000-0000-0000-0000-000000000001'),
    ('51000000-0000-0000-0000-000000000004', '50000000-0000-0000-0000-000000000004', '40000000-0000-0000-0000-000000000001', '45000000-0000-0000-0000-000000000004', 'AGR-0001', DATE '2015-05-04', 'ACTIVO', 'rponce@norandina.pe',   '00000000-0000-0000-0000-000000000001'),
    ('51000000-0000-0000-0000-000000000005', '50000000-0000-0000-0000-000000000005', '40000000-0000-0000-0000-000000000001', '45000000-0000-0000-0000-000000000005', 'AGR-0002', DATE '2024-08-19', 'ACTIVO', NULL,                    '00000000-0000-0000-0000-000000000001'),
    ('51000000-0000-0000-0000-000000000006', '50000000-0000-0000-0000-000000000006', '40000000-0000-0000-0000-000000000001', '45000000-0000-0000-0000-000000000009', 'AGR-0003', DATE '2022-04-10', 'ACTIVO', NULL,                    '00000000-0000-0000-0000-000000000001'),
    ('51000000-0000-0000-0000-000000000007', '50000000-0000-0000-0000-000000000007', '40000000-0000-0000-0000-000000000001', '45000000-0000-0000-0000-000000000010', 'AGR-0004', DATE '2026-08-01', 'ACTIVO', NULL,                    '00000000-0000-0000-0000-000000000001'),
    ('51000000-0000-0000-0000-000000000008', '50000000-0000-0000-0000-000000000008', '40000000-0000-0000-0000-000000000002', '45000000-0000-0000-0000-000000000011', 'RET-0001', DATE '2018-09-03', 'ACTIVO', 'csalazar@norandina.pe', '00000000-0000-0000-0000-000000000001');

INSERT INTO hera_m2.contrato
    (empleado_id, modalidad_contrato_id, fecha_inicio, fecha_fin, remuneracion_cif, jornada_horas_semana, es_vigente, creado_por)
VALUES
    ('51000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001', DATE '2019-03-01', NULL,              pgp_sym_encrypt('12000.00', 'clave_de_demostracion_no_usar_en_produccion'), 48.00, true, '00000000-0000-0000-0000-000000000001'),
    ('51000000-0000-0000-0000-000000000002', '30000000-0000-0000-0000-000000000001', DATE '2021-07-15', NULL,              pgp_sym_encrypt('5200.00',  'clave_de_demostracion_no_usar_en_produccion'), 48.00, true, '00000000-0000-0000-0000-000000000001'),
    ('51000000-0000-0000-0000-000000000003', '30000000-0000-0000-0000-000000000001', DATE '2022-02-01', NULL,              pgp_sym_encrypt('5400.00',  'clave_de_demostracion_no_usar_en_produccion'), 48.00, true, '00000000-0000-0000-0000-000000000001'),
    ('51000000-0000-0000-0000-000000000004', '30000000-0000-0000-0000-000000000001', DATE '2015-05-04', NULL,              pgp_sym_encrypt('7800.00',  'clave_de_demostracion_no_usar_en_produccion'), 48.00, true, '00000000-0000-0000-0000-000000000001'),
    ('51000000-0000-0000-0000-000000000005', '30000000-0000-0000-0000-000000000002', DATE '2024-08-19', DATE '2027-08-18', pgp_sym_encrypt('1600.00',  'clave_de_demostracion_no_usar_en_produccion'), 48.00, true, '00000000-0000-0000-0000-000000000001'),
    ('51000000-0000-0000-0000-000000000006', '30000000-0000-0000-0000-000000000001', DATE '2022-04-10', NULL,              pgp_sym_encrypt('1850.00',  'clave_de_demostracion_no_usar_en_produccion'), 48.00, true, '00000000-0000-0000-0000-000000000001'),
    ('51000000-0000-0000-0000-000000000007', '30000000-0000-0000-0000-000000000002', DATE '2026-08-01', DATE '2027-07-31', pgp_sym_encrypt('1500.00',  'clave_de_demostracion_no_usar_en_produccion'), 48.00, true, '00000000-0000-0000-0000-000000000001'),
    ('51000000-0000-0000-0000-000000000008', '30000000-0000-0000-0000-000000000001', DATE '2018-09-03', NULL,              pgp_sym_encrypt('7500.00',  'clave_de_demostracion_no_usar_en_produccion'), 48.00, true, '00000000-0000-0000-0000-000000000001');

INSERT INTO hera_m2.asignacion_turno (empleado_id, turno_id, vigente_desde, dias_semana, creado_por) VALUES
    ('51000000-0000-0000-0000-000000000001', '32000000-0000-0000-0000-000000000001', DATE '2026-01-01', '1111100', '00000000-0000-0000-0000-000000000001'),
    ('51000000-0000-0000-0000-000000000002', '32000000-0000-0000-0000-000000000001', DATE '2026-01-01', '1111100', '00000000-0000-0000-0000-000000000001'),
    ('51000000-0000-0000-0000-000000000003', '32000000-0000-0000-0000-000000000001', DATE '2026-01-01', '1111100', '00000000-0000-0000-0000-000000000001'),
    ('51000000-0000-0000-0000-000000000004', '32000000-0000-0000-0000-000000000002', DATE '2026-01-01', '1111110', '00000000-0000-0000-0000-000000000001'),
    ('51000000-0000-0000-0000-000000000005', '32000000-0000-0000-0000-000000000002', DATE '2026-01-01', '1111110', '00000000-0000-0000-0000-000000000001'),
    ('51000000-0000-0000-0000-000000000006', '32000000-0000-0000-0000-000000000002', DATE '2026-01-01', '1111110', '00000000-0000-0000-0000-000000000001'),
    ('51000000-0000-0000-0000-000000000007', '32000000-0000-0000-0000-000000000002', DATE '2026-08-01', '1111110', '00000000-0000-0000-0000-000000000001'),
    ('51000000-0000-0000-0000-000000000008', '32000000-0000-0000-0000-000000000005', DATE '2026-01-01', '1111110', '00000000-0000-0000-0000-000000000001');

INSERT INTO hera_m2.saldo_ausencia (empleado_id, tipo_ausencia_id, periodo, dias_generados, dias_gozados, dias_disponibles, vigente_desde, creado_por)
SELECT e.empleado_id, '31000000-0000-0000-0000-000000000001', '2026-2027', 30.00, 0.00, 30.00, DATE '2026-01-01', '00000000-0000-0000-0000-000000000001'
  FROM hera_m2.empleado e;

INSERT INTO hera_m2.calendario_laboral (calendario_id, empresa_id, anio, nombre, creado_por)
SELECT ('46000000-0000-0000-0000-00000000000' || row_number() OVER (ORDER BY empresa_id))::uuid,
       empresa_id, 2026, 'Calendario 2026', '00000000-0000-0000-0000-000000000001'
  FROM hera_m2.empresa;

INSERT INTO hera_m2.feriado (calendario_id, fecha, descripcion, creado_por)
SELECT c.calendario_id, f.fecha, f.descripcion, '00000000-0000-0000-0000-000000000001'
  FROM hera_m2.calendario_laboral c
 CROSS JOIN (VALUES
    (DATE '2026-07-28', 'Fiestas Patrias'),
    (DATE '2026-07-29', 'Fiestas Patrias'),
    (DATE '2026-08-30', 'Santa Rosa de Lima'),
    (DATE '2026-10-08', 'Combate de Angamos'),
    (DATE '2026-11-01', 'Todos los Santos'),
    (DATE '2026-12-08', 'Inmaculada Concepcion'),
    (DATE '2026-12-25', 'Navidad')
 ) AS f(fecha, descripcion);

-- Marcaciones de muestra (caen en particion 2026_10) y 1 solicitud de ausencia
INSERT INTO hera_m2.registro_marcacion (empleado_id, fecha_hora, tipo_movimiento, origen, sede_id, latitud, longitud, dentro_geocerca, creado_por) VALUES
    ('51000000-0000-0000-0000-000000000005', TIMESTAMPTZ '2026-10-15 06:01:00-05', 'ENTRADA', 'TERMINAL_SEDE', '41000000-0000-0000-0000-000000000001', -8.170100, -79.010200, true, '00000000-0000-0000-0000-000000000001'),
    ('51000000-0000-0000-0000-000000000005', TIMESTAMPTZ '2026-10-15 14:03:00-05', 'SALIDA',  'TERMINAL_SEDE', '41000000-0000-0000-0000-000000000001', -8.170100, -79.010200, true, '00000000-0000-0000-0000-000000000001');

INSERT INTO hera_m2.solicitud_ausencia
    (empleado_id, tipo_ausencia_id, fecha_desde, fecha_hasta, dias_solicitados, motivo, estado, aprobado_por, aprobado_en, creado_por)
VALUES (
    '51000000-0000-0000-0000-000000000006',
    '31000000-0000-0000-0000-000000000001',
    DATE '2026-10-20', DATE '2026-10-22', 3,
    'Descanso vacacional programado',
    'APROBADA',
    '51000000-0000-0000-0000-000000000004',
    TIMESTAMPTZ '2026-10-12 09:30:00-05',
    '00000000-0000-0000-0000-000000000001'
);

-- =============================================================================
--  3. ACOPLAMIENTO CONTRATO 1 (M2 -> M3):
--     Sincronizacion del directorio hera_m3.empleado_ref desde hera_m2.v_empleado_activo
-- =============================================================================

INSERT INTO hera_m3.empleado_ref
    (empleado_id, codigo_empleado, nombre_completo, puesto_id, departamento_id, empresa_id, jefe_empleado_id, fecha_ingreso, estado)
SELECT v.empleado_id,
       v.codigo_planilla,
       v.nombres_completos,
       v.puesto_id,
       v.departamento_id,
       v.empresa_id,
       v.jefatura_empleado_id,
       v.fecha_ingreso,
       'ACTIVO'
  FROM hera_m2.v_empleado_activo v
 ORDER BY CASE WHEN v.jefatura_empleado_id IS NULL THEN 0 ELSE 1 END, v.codigo_planilla;

-- =============================================================================
--  4. MACROMODULO 3 (hera_m3) — ENLAZADO A LOS IDs REALES DE M2 Y CORE
-- =============================================================================

INSERT INTO hera_m3.competencia (codigo, nombre, familia, definicion) VALUES
    ('COMP-01', 'Liderazgo',                'Gestion',       'Dirige y desarrolla a su equipo hacia los objetivos del area.'),
    ('COMP-02', 'Orientacion a resultados', 'Gestion',       'Cumple metas con calidad, plazo y uso eficiente de recursos.'),
    ('COMP-03', 'Trabajo en equipo',        'Interpersonal', 'Colabora y comparte informacion para el logro comun.'),
    ('COMP-04', 'Calidad e inocuidad',      'Tecnica',       'Aplica los estandares de calidad e inocuidad del proceso.'),
    ('COMP-05', 'Comunicacion efectiva',    'Interpersonal', 'Transmite ideas con claridad y escucha activamente.');

INSERT INTO hera_m3.nivel_dominio (competencia_id, nivel, descriptor)
SELECT c.competencia_id, n.nivel, n.texto || ' en ' || lower(c.nombre)
  FROM hera_m3.competencia c
 CROSS JOIN (VALUES
    (1, 'Basico: conoce los conceptos y requiere guia permanente'),
    (2, 'En desarrollo: aplica con supervision ocasional'),
    (3, 'Competente: aplica de forma autonoma'),
    (4, 'Avanzado: resuelve situaciones complejas y orienta a otros'),
    (5, 'Experto: es referente y propone mejoras')
 ) AS n(nivel, texto);

-- Perfiles de competencia sobre los puestos reales de hera_m2.puesto (OPE-PROD y JEF-PROD)
INSERT INTO hera_m3.puesto_competencia (puesto_id, competencia_id, nivel_requerido)
SELECT '44000000-0000-0000-0000-000000000006'::uuid, competencia_id,
       CASE codigo
           WHEN 'COMP-01' THEN 3
           WHEN 'COMP-02' THEN 4
           WHEN 'COMP-03' THEN 3
           WHEN 'COMP-04' THEN 4
           ELSE 3
       END
  FROM hera_m3.competencia;

INSERT INTO hera_m3.puesto_competencia (puesto_id, competencia_id, nivel_requerido)
SELECT '44000000-0000-0000-0000-000000000005'::uuid, competencia_id, 4
  FROM hera_m3.competencia;

-- Plantilla 180 grados y Ciclo 2026-II para Norandina Agro (empresa_id real de hera_m2)
INSERT INTO hera_m3.plantilla_evaluacion (plantilla_id, nombre, tipo, creada_por)
VALUES ('70000000-0000-4000-8000-000000000001', 'Plantilla operativa 2026-II', 'GRADOS_180', '00000000-0000-0000-0000-000000000002');

INSERT INTO hera_m3.criterio_plantilla (plantilla_id, competencia_id, ponderacion)
SELECT '70000000-0000-4000-8000-000000000001', competencia_id,
       CASE codigo
           WHEN 'COMP-01' THEN 20
           WHEN 'COMP-02' THEN 25
           WHEN 'COMP-03' THEN 15
           WHEN 'COMP-04' THEN 25
           ELSE 15
       END
  FROM hera_m3.competencia;

INSERT INTO hera_m3.ciclo_evaluacion (ciclo_id, plantilla_id, nombre, empresa_id, fecha_apertura, fecha_cierre)
VALUES (
    '71000000-0000-4000-8000-000000000001',
    '70000000-0000-4000-8000-000000000001',
    'Ciclo de desempeno 2026-II - Norandina Agro',
    '40000000-0000-0000-0000-000000000001',
    DATE '2026-10-01',
    DATE '2026-11-30'
);

UPDATE hera_m3.plantilla_evaluacion
   SET congelada = true
 WHERE plantilla_id = '70000000-0000-4000-8000-000000000001';

-- Participantes de Norandina Agro replicados desde M2 (AGR-0002, AGR-0003; AGR-0004 excluido)
INSERT INTO hera_m3.participante_ciclo (ciclo_id, empleado_id, estado, motivo_exclusion) VALUES
    ('71000000-0000-4000-8000-000000000001', '51000000-0000-0000-0000-000000000005', 'PARTICIPANTE', NULL),
    ('71000000-0000-4000-8000-000000000001', '51000000-0000-0000-0000-000000000006', 'PARTICIPANTE', NULL),
    ('71000000-0000-4000-8000-000000000001', '51000000-0000-0000-0000-000000000007', 'EXCLUIDO',     'SIN_ANTIGUEDAD');

UPDATE hera_m3.ciclo_evaluacion
   SET estado = 'ABIERTO'
 WHERE ciclo_id = '71000000-0000-4000-8000-000000000001';

-- Evaluaciones 180° (autoevaluacion + jefe Ricardo Ponce 51000000...0004)
INSERT INTO hera_m3.evaluacion (evaluacion_id, ciclo_id, evaluado_id, evaluador_id, tipo, estado) VALUES
    ('72000000-0000-4000-8000-000000000001', '71000000-0000-4000-8000-000000000001', '51000000-0000-0000-0000-000000000005', '51000000-0000-0000-0000-000000000005', 'AUTOEVALUACION', 'BORRADOR'),
    ('72000000-0000-4000-8000-000000000002', '71000000-0000-4000-8000-000000000001', '51000000-0000-0000-0000-000000000005', '51000000-0000-0000-0000-000000000004', 'JEFE',           'BORRADOR'),
    ('72000000-0000-4000-8000-000000000003', '71000000-0000-4000-8000-000000000001', '51000000-0000-0000-0000-000000000006', '51000000-0000-0000-0000-000000000006', 'AUTOEVALUACION', 'BORRADOR'),
    ('72000000-0000-4000-8000-000000000004', '71000000-0000-4000-8000-000000000001', '51000000-0000-0000-0000-000000000006', '51000000-0000-0000-0000-000000000004', 'JEFE',           'BORRADOR');

INSERT INTO hera_m3.respuesta_evaluacion (evaluacion_id, competencia_id, puntaje, comentario)
SELECT e.evaluacion_id,
       c.competencia_id,
       CASE
           WHEN e.evaluado_id = '51000000-0000-0000-0000-000000000005' THEN
               CASE c.codigo WHEN 'COMP-02' THEN 2 WHEN 'COMP-05' THEN 2 ELSE 4 END
           ELSE
               CASE c.codigo WHEN 'COMP-04' THEN 2 ELSE 3 END
       END,
       'Evidencia registrada en el ciclo 2026-II'
  FROM hera_m3.evaluacion e
 CROSS JOIN hera_m3.competencia c;

UPDATE hera_m3.evaluacion
   SET estado = 'ENVIADA', enviada_en = now()
 WHERE ciclo_id = '71000000-0000-4000-8000-000000000001';

UPDATE hera_m3.ciclo_evaluacion
   SET estado = 'EN_CALIBRACION'
 WHERE ciclo_id = '71000000-0000-4000-8000-000000000001';

INSERT INTO hera_m3.resultado_competencia (ciclo_id, empleado_id, competencia_id, puntaje_final, nivel_alcanzado)
SELECT e.ciclo_id,
       e.evaluado_id,
       r.competencia_id,
       round(avg(r.puntaje)::numeric, 2),
       round(avg(r.puntaje))::smallint
  FROM hera_m3.evaluacion e
  JOIN hera_m3.respuesta_evaluacion r ON r.evaluacion_id = e.evaluacion_id
 WHERE e.ciclo_id = '71000000-0000-4000-8000-000000000001'
 GROUP BY e.ciclo_id, e.evaluado_id, r.competencia_id;

INSERT INTO hera_m3.ajuste_calibracion (resultado_id, puntaje_anterior, puntaje_nuevo, justificacion, ajustado_por)
SELECT r.resultado_id,
       r.puntaje_final,
       3.00,
       'Evidencia de auditoria interna de inocuidad aprobada en octubre',
       '00000000-0000-0000-0000-000000000002'
  FROM hera_m3.resultado_competencia r
  JOIN hera_m3.competencia c USING (competencia_id)
 WHERE r.empleado_id = '51000000-0000-0000-0000-000000000006'
   AND c.codigo = 'COMP-04';

UPDATE hera_m3.resultado_competencia r
   SET puntaje_final = 3.00, nivel_alcanzado = 3
  FROM hera_m3.competencia c
 WHERE c.competencia_id = r.competencia_id
   AND r.empleado_id = '51000000-0000-0000-0000-000000000006'
   AND c.codigo = 'COMP-04';

UPDATE hera_m3.resultado_competencia
   SET publicado = true
 WHERE ciclo_id = '71000000-0000-4000-8000-000000000001';

UPDATE hera_m3.ciclo_evaluacion
   SET estado = 'PUBLICADO', publicado_en = now()
 WHERE ciclo_id = '71000000-0000-4000-8000-000000000001';

INSERT INTO hera_m3.brecha_competencia (ciclo_id, empleado_id, competencia_id, nivel_requerido, nivel_alcanzado)
SELECT r.ciclo_id, r.empleado_id, r.competencia_id, pc.nivel_requerido, r.nivel_alcanzado
  FROM hera_m3.resultado_competencia r
  JOIN hera_m3.empleado_ref e ON e.empleado_id = r.empleado_id
  JOIN hera_m3.puesto_competencia pc ON pc.puesto_id = e.puesto_id AND pc.competencia_id = r.competencia_id
 WHERE r.ciclo_id = '71000000-0000-4000-8000-000000000001';

-- Cursos y recomendacion IA4 (trazada tambien en hera_core.decision_asistida)
INSERT INTO hera_m3.curso (curso_id, codigo, nombre, objetivos, modalidad, duracion_horas, costo_referencial, vigencia_meses) VALUES
    ('73000000-0000-4000-8000-000000000001', 'CUR-LID-01', 'Liderazgo de equipos operativos', 'Conducir equipos de campo con metas claras',    'PRESENCIAL', 16, 450, 24),
    ('73000000-0000-4000-8000-000000000002', 'CUR-RES-02', 'Gestion por resultados y KPI',    'Planificar, medir y cumplir metas operativas', 'MIXTA',      12, 380, 24),
    ('73000000-0000-4000-8000-000000000003', 'CUR-COM-03', 'Comunicacion asertiva en planta', 'Comunicar instrucciones y retroalimentacion',  'VIRTUAL',     8, 150, NULL);

INSERT INTO hera_m3.curso_competencia (curso_id, competencia_id, nivel_alcanza)
SELECT '73000000-0000-4000-8000-000000000001'::uuid, competencia_id, 4 FROM hera_m3.competencia WHERE codigo = 'COMP-01'
UNION ALL
SELECT '73000000-0000-4000-8000-000000000002'::uuid, competencia_id, 4 FROM hera_m3.competencia WHERE codigo = 'COMP-02'
UNION ALL
SELECT '73000000-0000-4000-8000-000000000003'::uuid, competencia_id, 3 FROM hera_m3.competencia WHERE codigo = 'COMP-05';

INSERT INTO hera_core.decision_asistida
    (decision_id, componente, proveedor, version_servicio, esquema, entidad, entidad_id,
     entrada_resumen, resultado, uso_alternativa, decidido_por, decision, decidido_en)
SELECT '81000000-0000-4000-8000-000000000001',
       'IA4', 'Motor-Recomendador-HERA', '1.0', 'hera_m3', 'brecha_competencia', b.brecha_id,
       jsonb_build_object('competencia', 'COMP-02', 'brecha', b.brecha),
       jsonb_build_object('curso_codigo', 'CUR-RES-02', 'afinidad', 0.912),
       false,
       '00000000-0000-0000-0000-000000000003',
       'ACEPTADA',
       now()
  FROM hera_m3.brecha_competencia b
  JOIN hera_m3.competencia c ON c.competencia_id = b.competencia_id
 WHERE b.empleado_id = '51000000-0000-0000-0000-000000000005'::uuid
   AND c.codigo = 'COMP-02';

INSERT INTO hera_m3.recomendacion_curso (brecha_id, curso_id, afinidad, origen, justificacion, decision_asistida_id, aceptada)
SELECT b.brecha_id,
       '73000000-0000-4000-8000-000000000002',
       0.912,
       'IA4',
       'Brecha de 2 niveles en Orientacion a resultados; el curso desarrolla la competencia hasta el nivel 4',
       '81000000-0000-4000-8000-000000000001',
       true
  FROM hera_m3.brecha_competencia b
  JOIN hera_m3.competencia c ON c.competencia_id = b.competencia_id
 WHERE b.empleado_id = '51000000-0000-0000-0000-000000000005'::uuid
   AND c.codigo = 'COMP-02';

INSERT INTO hera_m3.plan_desarrollo (plan_id, empleado_id, ciclo_id, estado, aprobado_por, aprobado_en, aceptado_en)
VALUES (
    '74000000-0000-4000-8000-000000000001',
    '51000000-0000-0000-0000-000000000005',
    '71000000-0000-4000-8000-000000000001',
    'ACEPTADO',
    '51000000-0000-0000-0000-000000000004',
    now(),
    now()
);

INSERT INTO hera_m3.actividad_plan (actividad_id, plan_id, brecha_id, tipo, curso_id, descripcion, responsable_id, fecha_limite)
SELECT '75000000-0000-4000-8000-000000000001',
       '74000000-0000-4000-8000-000000000001',
       b.brecha_id,
       'CURSO',
       '73000000-0000-4000-8000-000000000002',
       'Llevar el curso Gestion por resultados y KPI',
       '51000000-0000-0000-0000-000000000005',
       DATE '2026-12-15'
  FROM hera_m3.brecha_competencia b
  JOIN hera_m3.competencia c ON c.competencia_id = b.competencia_id
 WHERE b.empleado_id = '51000000-0000-0000-0000-000000000005'::uuid
   AND c.codigo = 'COMP-02';

-- Presupuesto y programa sobre departamento_id real de Produccion Agro (43000000...0004)
INSERT INTO hera_m3.presupuesto_capacitacion (departamento_id, anio, monto_asignado, monto_comprometido)
VALUES ('43000000-0000-0000-0000-000000000004', 2026, 15000, 760);

INSERT INTO hera_m3.programa_capacitacion (programa_id, nombre, departamento_id, anio, creado_por)
VALUES (
    '76000000-0000-4000-8000-000000000001',
    'Programa de formacion Produccion Agro 2026',
    '43000000-0000-0000-0000-000000000004',
    2026,
    '00000000-0000-0000-0000-000000000002'
);

INSERT INTO hera_m3.sesion_capacitacion (sesion_id, programa_id, curso_id, inicio, fin, lugar_o_enlace, instructor, cupos, estado)
VALUES (
    '77000000-0000-4000-8000-000000000001',
    '76000000-0000-4000-8000-000000000001',
    '73000000-0000-4000-8000-000000000002',
    TIMESTAMP '2026-11-16 08:00',
    TIMESTAMP '2026-11-17 14:00',
    'Fundo Chao - Sala de capacitacion',
    'Ing. Marta Salas Rivas',
    2,
    'ABIERTA'
);

INSERT INTO hera_m3.inscripcion (inscripcion_id, sesion_id, empleado_id, actividad_id) VALUES
    ('78000000-0000-4000-8000-000000000001', '77000000-0000-4000-8000-000000000001', '51000000-0000-0000-0000-000000000005', '75000000-0000-4000-8000-000000000001'),
    ('78000000-0000-4000-8000-000000000002', '77000000-0000-4000-8000-000000000001', '51000000-0000-0000-0000-000000000006', NULL);

INSERT INTO hera_m3.asistencia_sesion (inscripcion_id, fecha, asistio, registrado_por) VALUES
    ('78000000-0000-4000-8000-000000000001', DATE '2026-11-16', true, '00000000-0000-0000-0000-000000000002'),
    ('78000000-0000-4000-8000-000000000001', DATE '2026-11-17', true, '00000000-0000-0000-0000-000000000002');

INSERT INTO hera_m3.nota_curso (inscripcion_id, nota, escala_maxima, fecha)
VALUES ('78000000-0000-4000-8000-000000000001', 16, 20, DATE '2026-11-17');

-- Emitir certificacion: dispara tg_certificacion_outbox y crea evento en hera_m3.evento_saliente
INSERT INTO hera_m3.certificacion (inscripcion_id, nota_obtenida, asistencia_pct)
VALUES ('78000000-0000-4000-8000-000000000001', 16, 100);

-- Matriz 9-box y Plan de sucesion sobre posiciones reales de hera_m2.posicion
INSERT INTO hera_m3.factor_matriz (eje, nombre, peso) VALUES
    ('DESEMPENO', 'Resultado del ciclo',     70),
    ('DESEMPENO', 'Cumplimiento del plan',   30),
    ('POTENCIAL', 'Agilidad de aprendizaje', 50),
    ('POTENCIAL', 'Aspiracion',              25),
    ('POTENCIAL', 'Compromiso',              25);

INSERT INTO hera_m3.ubicacion_matriz (ciclo_id, empleado_id, puntaje_desempeno, puntaje_potencial, banda_desempeno, banda_potencial, factores_aplicados)
SELECT '71000000-0000-4000-8000-000000000001',
       x.emp, x.pd, x.pp, x.bd, x.bp,
       (SELECT jsonb_agg(jsonb_build_object('eje', eje, 'factor', nombre, 'peso', peso))
          FROM hera_m3.factor_matriz
         WHERE activo)
  FROM (VALUES
      ('51000000-0000-0000-0000-000000000005'::uuid, 4.40, 4.50, 3, 3),
      ('51000000-0000-0000-0000-000000000006'::uuid, 3.00, 3.10, 2, 2)
  ) AS x(emp, pd, pp, bd, bp);

INSERT INTO hera_m3.plan_sucesion (plan_sucesion_id, nombre, vigente_desde, vigente_hasta)
VALUES ('79000000-0000-4000-8000-000000000001', 'Plan de sucesion 2027 - puestos criticos', DATE '2027-01-01', DATE '2027-12-31');

INSERT INTO hera_m3.puesto_critico (puesto_critico_id, plan_sucesion_id, posicion_id, titular_id, motivo_criticidad) VALUES
    ('7a000000-0000-4000-8000-000000000001', '79000000-0000-4000-8000-000000000001', '45000000-0000-0000-0000-000000000004', '51000000-0000-0000-0000-000000000004', 'Jefatura de produccion: continuidad de la campana de arandano'),
    ('7a000000-0000-4000-8000-000000000002', '79000000-0000-4000-8000-000000000001', '45000000-0000-0000-0000-000000000011', '51000000-0000-0000-0000-000000000008', 'Jefatura de tienda con mayor facturacion del norte');

INSERT INTO hera_m3.sucesor (puesto_critico_id, empleado_id, prioridad, preparacion)
VALUES ('7a000000-0000-4000-8000-000000000001', '51000000-0000-0000-0000-000000000005', 1, 'LISTO_AHORA');

UPDATE hera_m3.plan_sucesion
   SET estado = 'APROBADO',
       decidido_por = '00000000-0000-0000-0000-000000000002',
       decidido_en = now(),
       fundamento = 'Se aprueba; la jefatura de tienda queda en riesgo y se abre busqueda interna'
 WHERE plan_sucesion_id = '79000000-0000-4000-8000-000000000001';

-- =============================================================================
--  5. ACOPLAMIENTO CONTRATO 2 (M3 -> hera_core -> M2):
--     Despacho de certificaciones desde outbox de M3 hacia expediente digital de M2
-- =============================================================================

-- 5.1 Publicar eventos pendientes de hera_m3.evento_saliente en hera_core.evento_integracion
WITH despachados AS (
    INSERT INTO hera_core.evento_integracion
        (evento_id, tipo, esquema_origen, entidad_id, contenido, estado, intentos)
    SELECT es.evento_id,
           es.tipo,
           'hera_m3',
           es.agregado_id,
           es.payload,
           'PUBLICADO',
           1
      FROM hera_m3.evento_saliente es
     WHERE es.estado = 'PENDIENTE'
    RETURNING evento_id
)
UPDATE hera_m3.evento_saliente es
   SET estado = 'NOTIFICADO',
       intentos = intentos + 1,
       notificado_en = now()
  FROM despachados d
 WHERE es.evento_id = d.evento_id;

-- 5.2 Consumidor de M2: incorpora la certificacion al expediente del empleado en hera_m2.documento_expediente
WITH consumidos AS (
    INSERT INTO hera_m2.documento_expediente
        (empleado_id, tipo, clasificacion, ruta_archivo, fecha_documento, vence_en, creado_por)
    SELECT (ev.contenido->>'empleado_id')::uuid,
           'CERTIFICACION_CAPACITACION',
           'INTERNO',
           'certificaciones/' || (ev.contenido->>'curso') || '_' || (ev.contenido->>'codigo_verificable') || '.pdf',
           (ev.contenido->>'emitida_en')::date,
           NULLIF(ev.contenido->>'vigente_hasta', '')::date,
           '00000000-0000-0000-0000-000000000001'
      FROM hera_core.evento_integracion ev
     WHERE ev.tipo = 'CERTIFICACION_OBTENIDA'
       AND ev.estado = 'PUBLICADO'
    RETURNING empleado_id
)
UPDATE hera_core.evento_integracion
   SET estado = 'CONSUMIDO',
       consumido_en = now()
 WHERE tipo = 'CERTIFICACION_OBTENIDA'
   AND estado = 'PUBLICADO'
   AND (contenido->>'empleado_id')::uuid IN (SELECT empleado_id FROM consumidos);

-- =============================================================================
--  7. MACROMODULO 1 (hera_m1) — SEMILLA ENLAZADA A LOS IDs REALES DE M2, M3 Y CORE
--     Equipo G. Caso: operario de produccion para la campana de arandano.
--     Recorre el proceso completo: requisicion -> vacante -> etapas -> difusion ->
--     candidatos -> consentimiento -> postulacion (IA2) -> entrevista y panel ->
--     oferta -> aprobaciones -> aceptacion -> documentos -> CONTRATADA.
-- =============================================================================

-- 7.1 Nucleo: rol y usuario de la especialista de seleccion y permisos de M1
INSERT INTO hera_core.rol (rol_id, codigo, nombre, es_sistema, creado_por) VALUES
    ('10000000-0000-0000-0000-000000000004', 'ESP_SELECCION', 'Especialista de seleccion', true, '00000000-0000-0000-0000-000000000001');

INSERT INTO hera_core.usuario
    (usuario_id, persona_id, nombre_usuario, credencial_hash, tipo, estado, segundo_factor_activo, creado_por)
VALUES
    ('00000000-0000-0000-0000-000000000004', '50000000-0000-0000-0000-000000000003', 'cibanez',
     crypt('Demo_2026!', gen_salt('bf')), 'INTERNO', 'ACTIVO', true, '00000000-0000-0000-0000-000000000001');

INSERT INTO hera_core.usuario_rol (usuario_id, rol_id, ambito_id, vigente_desde, creado_por) VALUES
    ('00000000-0000-0000-0000-000000000004', '10000000-0000-0000-0000-000000000004', '20000000-0000-0000-0000-000000000003', DATE '2026-01-01', '00000000-0000-0000-0000-000000000001');

INSERT INTO hera_core.permiso (recurso, accion)
SELECT r.recurso, a.accion
  FROM (VALUES ('m1.requisicion'), ('m1.vacante'), ('m1.postulacion'), ('m1.oferta')) AS r(recurso)
 CROSS JOIN (VALUES ('LEER'::hera_core.accion_permiso), ('CREAR'), ('ACTUALIZAR'), ('APROBAR')) AS a(accion);

INSERT INTO hera_core.rol_permiso (rol_id, permiso_id, creado_por)
SELECT '10000000-0000-0000-0000-000000000004', permiso_id, '00000000-0000-0000-0000-000000000001'
  FROM hera_core.permiso WHERE recurso LIKE 'm1.%' AND accion <> 'APROBAR';

-- 7.2 Contrato 3 (M2 -> M1): replica de posiciones, puestos y bandas salariales
CALL hera_m1.sp_sincronizar_posicion_ref();

-- 7.3 Catalogos de M1
INSERT INTO hera_m1.fuente_reclutamiento (fuente_id, nombre, tipo, costo_publicacion, creado_por) VALUES
    ('60000000-0000-4000-8000-000000000001', 'Portal de empleo HERA',      'PORTAL_PROPIO',   0.00, '00000000-0000-0000-0000-000000000004'),
    ('60000000-0000-4000-8000-000000000002', 'Bolsa externa de empleo',    'BOLSA_EXTERNA', 150.00, '00000000-0000-0000-0000-000000000004'),
    ('60000000-0000-4000-8000-000000000003', 'Referidos de colaboradores', 'REFERIDO',        0.00, '00000000-0000-0000-0000-000000000004'),
    ('60000000-0000-4000-8000-000000000004', 'Feria laboral UPAO',         'FERIA_LABORAL',  80.00, '00000000-0000-0000-0000-000000000004');

INSERT INTO hera_m1.plantilla_aviso (puesto_id, nombre, texto, creado_por) VALUES
    ('44000000-0000-0000-0000-000000000006', 'Aviso operario de produccion',
     'Buscamos operarios de produccion para la campana de {cultivo} en {sede}. Requisitos: secundaria completa y {experiencia} de experiencia.',
     '00000000-0000-0000-0000-000000000004'),
    ('44000000-0000-0000-0000-000000000008', 'Aviso asesor de ventas',
     'Buscamos asesores de ventas para {sede}. Requisitos: secundaria completa y gusto por la atencion al cliente.',
     '00000000-0000-0000-0000-000000000004');

-- 7.4 Requisiciones del jefe de produccion (Ricardo Ponce) y de la jefa de tienda (Carla Salazar)
INSERT INTO hera_m1.requisicion
    (requisicion_id, puesto_id, departamento_id, jefe_solicitante_id, cantidad_posiciones, motivo, urgencia,
     justificacion, fecha_registro, fecha_requerida, estado, fecha_validacion, motivo_rechazo, creado_por)
VALUES
    ('61000000-0000-4000-8000-000000000001', '44000000-0000-0000-0000-000000000006', '43000000-0000-0000-0000-000000000004',
     '51000000-0000-0000-0000-000000000004', 1, 'CAMPANA', 'ALTA',
     'Campana de arandano 2026: aumenta el volumen de proceso en la planta de Moche.',
     TIMESTAMPTZ '2026-10-05 09:00-05', DATE '2026-11-16', 'EN_PROCESO', TIMESTAMPTZ '2026-10-06 10:30-05', NULL,
     '00000000-0000-0000-0000-000000000003'),
    ('61000000-0000-4000-8000-000000000002', '44000000-0000-0000-0000-000000000008', '43000000-0000-0000-0000-000000000005',
     '51000000-0000-0000-0000-000000000008', 1, 'NUEVA', 'NORMAL',
     'Apertura del turno noche en la tienda Real Plaza por campana navidena.',
     TIMESTAMPTZ '2026-11-02 11:15-05', DATE '2026-12-01', 'VALIDADA', TIMESTAMPTZ '2026-11-03 09:00-05', NULL,
     '00000000-0000-0000-0000-000000000004'),
    ('61000000-0000-4000-8000-000000000003', '44000000-0000-0000-0000-000000000007', '43000000-0000-0000-0000-000000000005',
     '51000000-0000-0000-0000-000000000008', 1, 'NUEVA', 'NORMAL',
     'Segunda jefatura para la tienda Real Plaza.',
     TIMESTAMPTZ '2026-11-04 16:40-05', DATE '2026-12-15', 'RECHAZADA', NULL,
     'Sin posicion presupuestada para el puesto JEF-TIEN (validacion contra M2)',
     '00000000-0000-0000-0000-000000000004');

-- 7.5 Vacante publicada, etapas, competencias (catalogo de M3) y difusion
INSERT INTO hera_m1.vacante
    (vacante_id, requisicion_id, sede_id, titulo, descripcion, numero_plazas, formacion_minima, experiencia_anios,
     conocimientos_deseables, regimen, estado, fecha_publicacion, fecha_cierre, creado_por)
VALUES
    ('62000000-0000-4000-8000-000000000001', '61000000-0000-4000-8000-000000000001', '41000000-0000-0000-0000-000000000001',
     'Operario de produccion — Planta Moche (campana de arandano)',
     'Recepcion, seleccion y empaque de fruta fresca durante la campana.', 1, 'Secundaria completa', 1,
     'Buenas practicas de manufactura; inocuidad alimentaria.', 'AGRARIO', 'PUBLICADA',
     DATE '2026-10-07', DATE '2026-10-21', '00000000-0000-0000-0000-000000000004'),
    ('62000000-0000-4000-8000-000000000002', '61000000-0000-4000-8000-000000000002', '41000000-0000-0000-0000-000000000003',
     'Asesor de ventas — Tienda Real Plaza', 'Atencion al cliente y caja en el turno noche.', 1,
     'Secundaria completa', 0, NULL, 'GENERAL', 'BORRADOR', NULL, NULL, '00000000-0000-0000-0000-000000000004');

INSERT INTO hera_m1.etapa_evaluacion (etapa_id, vacante_id, tipo, orden, rol_responsable, es_eliminatoria, puntaje_minimo, creado_por) VALUES
    ('63000000-0000-4000-8000-000000000001', '62000000-0000-4000-8000-000000000001', 'FILTRO_DOCUMENTAL', 1, 'ESPECIALISTA_SELECCION', true,  60, '00000000-0000-0000-0000-000000000004'),
    ('63000000-0000-4000-8000-000000000002', '62000000-0000-4000-8000-000000000001', 'PRUEBA_TECNICA',    2, 'JEFE_AREA',              true,  65, '00000000-0000-0000-0000-000000000004'),
    ('63000000-0000-4000-8000-000000000003', '62000000-0000-4000-8000-000000000001', 'ENTREVISTA',        3, 'JEFE_AREA',              false, 70, '00000000-0000-0000-0000-000000000004');

INSERT INTO hera_m1.competencia_vacante (vacante_id, competencia_id, nivel_requerido)
SELECT '62000000-0000-4000-8000-000000000001', c.competencia_id,
       CASE c.codigo WHEN 'COMP-04' THEN 3 ELSE 2 END
  FROM hera_m3.competencia c
 WHERE c.codigo IN ('COMP-03', 'COMP-04');

INSERT INTO hera_m1.difusion_convocatoria (vacante_id, fuente_id, fecha_difusion, costo) VALUES
    ('62000000-0000-4000-8000-000000000001', '60000000-0000-4000-8000-000000000001', DATE '2026-10-07',   0.00),
    ('62000000-0000-4000-8000-000000000001', '60000000-0000-4000-8000-000000000002', DATE '2026-10-08', 150.00);

-- 7.6 Candidatos (documento cifrado como en hera_m2.persona) y consentimiento (Ley 29733)
INSERT INTO hera_m1.candidato
    (candidato_id, tipo_documento, numero_documento_cif, numero_documento_hash, nombres, apellido_paterno,
     apellido_materno, fecha_nacimiento, sexo, correo, telefono, ruta_cv, datos_extraidos, datos_confirmados_en,
     estado, creado_por)
SELECT x.id, 'DNI',
       pgp_sym_encrypt(x.doc, 'clave_de_demostracion_no_usar_en_produccion'),
       encode(digest(x.doc || 'sal_documento', 'sha256'), 'hex'),
       x.nombres, x.paterno, x.materno, x.nacimiento, x.sexo, x.correo, x.telefono, x.cv,
       x.ia1, x.confirmado, 'EN_PROCESO', '00000000-0000-0000-0000-000000000001'
  FROM (VALUES
    ('64000000-0000-4000-8000-000000000001'::uuid, '70000101', 'Lucia',  'Ramos',   'Vera',   DATE '1998-02-11', 'F',
     'lucia.ramos@correo.pe',   '+51987654321', 'cv/CAN-000001.pdf',
     '{"formacion":"Secundaria completa; tecnico en industrias alimentarias","experiencia_anios":2,"cursos":["BPM","HACCP basico"],"idiomas":["Espanol"]}'::jsonb,
     TIMESTAMPTZ '2026-10-08 20:20-05'),
    ('64000000-0000-4000-8000-000000000002'::uuid, '70000102', 'Jorge',  'Paredes', 'Lujan',  DATE '1995-07-23', 'M',
     'jorge.paredes@correo.pe', '+51912345678', 'cv/CAN-000002.pdf',
     '{"formacion":"Secundaria completa","experiencia_anios":1,"cursos":["Montacargas"],"idiomas":["Espanol"]}'::jsonb,
     TIMESTAMPTZ '2026-10-09 08:50-05'),
    ('64000000-0000-4000-8000-000000000003'::uuid, '70000103', 'Ana',    'Villena', 'Rios',   DATE '2001-12-02', 'F',
     'ana.villena@correo.pe',   NULL,           'cv/CAN-000003.docx',
     '{"formacion":"Secundaria incompleta","experiencia_anios":0,"cursos":[],"idiomas":["Espanol"]}'::jsonb,
     TIMESTAMPTZ '2026-10-09 12:10-05')
  ) AS x(id, doc, nombres, paterno, materno, nacimiento, sexo, correo, telefono, cv, ia1, confirmado);

INSERT INTO hera_m1.consentimiento_datos (candidato_id, finalidad, version_texto, otorgado_en, vigente_hasta, creado_por)
SELECT candidato_id, 'Evaluacion de la postulacion y banco de talento (Ley 29733).', 'v2026.1',
       TIMESTAMPTZ '2026-10-08 20:14-05', DATE '2027-10-31', '00000000-0000-0000-0000-000000000001'
  FROM hera_m1.candidato;

-- 7.7 Postulaciones con el puntaje de IA2 trazado en hera_core.decision_asistida
INSERT INTO hera_m1.postulacion
    (postulacion_id, candidato_id, vacante_id, fuente_id, fecha_postulacion, creado_por)
VALUES
    ('65000000-0000-4000-8000-000000000001', '64000000-0000-4000-8000-000000000001', '62000000-0000-4000-8000-000000000001', '60000000-0000-4000-8000-000000000001', TIMESTAMPTZ '2026-10-08 20:15-05', '00000000-0000-0000-0000-000000000001'),
    ('65000000-0000-4000-8000-000000000002', '64000000-0000-4000-8000-000000000002', '62000000-0000-4000-8000-000000000001', '60000000-0000-4000-8000-000000000003', TIMESTAMPTZ '2026-10-09 08:42-05', '00000000-0000-0000-0000-000000000001'),
    ('65000000-0000-4000-8000-000000000003', '64000000-0000-4000-8000-000000000003', '62000000-0000-4000-8000-000000000001', '60000000-0000-4000-8000-000000000002', TIMESTAMPTZ '2026-10-09 12:04-05', '00000000-0000-0000-0000-000000000001');

INSERT INTO hera_core.decision_asistida
    (decision_id, componente, proveedor, version_servicio, esquema, entidad, entidad_id,
     entrada_resumen, resultado, uso_alternativa, decidido_por, decision, decidido_en)
SELECT ('82000000-0000-4000-8000-00000000000' || right(p.postulacion_id::text, 1))::uuid,
       'IA2', 'Motor-Compatibilidad-HERA', '1.0', 'hera_m1', 'postulacion', p.postulacion_id,
       jsonb_build_object('vacante', v.codigo, 'competencias', 2, 'atributos_excluidos', jsonb_build_array('fecha_nacimiento','sexo')),
       jsonb_build_object('puntaje', x.puntaje, 'explicacion', x.explicacion),
       false, '00000000-0000-0000-0000-000000000004', 'ACEPTADA', p.fecha_postulacion + interval '2 hours'
  FROM hera_m1.postulacion p
  JOIN hera_m1.vacante v ON v.vacante_id = p.vacante_id
  JOIN (VALUES ('65000000-0000-4000-8000-000000000001'::uuid, 86.50, 'Formacion tecnica afin, 2 anos de experiencia y cursos de BPM y HACCP'),
               ('65000000-0000-4000-8000-000000000002'::uuid, 74.00, 'Cumple la formacion y el ano de experiencia minima'),
               ('65000000-0000-4000-8000-000000000003'::uuid, 41.25, 'No acredita secundaria completa'))
       AS x(id, puntaje, explicacion) ON x.id = p.postulacion_id;

UPDATE hera_m1.postulacion p
   SET puntaje_compatibilidad = (d.resultado->>'puntaje')::numeric,
       decision_asistida_id   = d.decision_id,
       estado                 = 'PRESELECCIONADA'
  FROM hera_core.decision_asistida d
 WHERE d.entidad_id = p.postulacion_id AND d.componente = 'IA2';

UPDATE hera_m1.postulacion
   SET estado = 'DESCARTADA', motivo_descarte = 'NO_CUMPLE_PERFIL', comentario_descarte = 'No acredita secundaria completa.'
 WHERE postulacion_id = '65000000-0000-4000-8000-000000000003';
UPDATE hera_m1.candidato SET estado = 'BANCO_TALENTO' WHERE candidato_id = '64000000-0000-4000-8000-000000000003';

UPDATE hera_m1.vacante SET estado = 'EN_EVALUACION' WHERE vacante_id = '62000000-0000-4000-8000-000000000001';
UPDATE hera_m1.postulacion SET estado = 'EN_EVALUACION'
 WHERE postulacion_id IN ('65000000-0000-4000-8000-000000000001', '65000000-0000-4000-8000-000000000002');

-- 7.8 Entrevistas y panel evaluador (empleados reales de M2); la ficha consolida el puntaje
INSERT INTO hera_m1.entrevista
    (entrevista_id, postulacion_id, etapa_id, fecha_programada, duracion_minutos, modalidad, lugar_o_enlace, creado_por)
VALUES
    ('66000000-0000-4000-8000-000000000001', '65000000-0000-4000-8000-000000000001', '63000000-0000-4000-8000-000000000003',
     TIMESTAMPTZ '2026-10-15 10:00-05', 45, 'PRESENCIAL', 'Planta Moche, oficina de Recursos Humanos', '00000000-0000-0000-0000-000000000004'),
    ('66000000-0000-4000-8000-000000000002', '65000000-0000-4000-8000-000000000002', '63000000-0000-4000-8000-000000000003',
     TIMESTAMPTZ '2026-10-16 15:00-05', 45, 'VIRTUAL', 'https://reuniones.norandina.pe/sel-0002', '00000000-0000-0000-0000-000000000004');

INSERT INTO hera_m1.panel_evaluador (entrevista_id, empleado_id, es_responsable, creado_por) VALUES
    ('66000000-0000-4000-8000-000000000001', '51000000-0000-0000-0000-000000000004', true,  '00000000-0000-0000-0000-000000000004'),
    ('66000000-0000-4000-8000-000000000001', '51000000-0000-0000-0000-000000000003', false, '00000000-0000-0000-0000-000000000004'),
    ('66000000-0000-4000-8000-000000000002', '51000000-0000-0000-0000-000000000004', true,  '00000000-0000-0000-0000-000000000004');

UPDATE hera_m1.panel_evaluador
   SET puntaje = 85.00, recomienda = true, comentario = 'Domina BPM y control de calidad en linea.', enviada_en = TIMESTAMPTZ '2026-10-15 11:00-05'
 WHERE entrevista_id = '66000000-0000-4000-8000-000000000001' AND empleado_id = '51000000-0000-0000-0000-000000000004';
UPDATE hera_m1.panel_evaluador
   SET puntaje = 80.00, recomienda = true, enviada_en = TIMESTAMPTZ '2026-10-15 11:20-05'
 WHERE entrevista_id = '66000000-0000-4000-8000-000000000001' AND empleado_id = '51000000-0000-0000-0000-000000000003';

UPDATE hera_m1.postulacion SET estado = 'FINALISTA' WHERE postulacion_id = '65000000-0000-4000-8000-000000000001';

-- 7.9 Oferta sobre la posicion vacante POS-0006 (banda validada contra M2), aprobaciones y aceptacion
INSERT INTO hera_m1.oferta_laboral
    (oferta_id, postulacion_id, posicion_id, remuneracion_ofrecida, fecha_inicio_prevista, tipo_contrato,
     duracion_meses, jornada_horas_semana, beneficios, vence_en, creado_por)
VALUES
    ('67000000-0000-4000-8000-000000000001', '65000000-0000-4000-8000-000000000001', '45000000-0000-0000-0000-000000000006',
     1850.00, DATE '2026-11-16', 'SUJETO_A_MODALIDAD', 4, 48, 'Movilidad y alimentacion en planta.',
     TIMESTAMPTZ '2026-10-24 23:59-05', '00000000-0000-0000-0000-000000000004');

INSERT INTO hera_m1.aprobacion_oferta (oferta_id, nivel_aprobacion, empleado_id, decision, fecha_decision, comentario) VALUES
    ('67000000-0000-4000-8000-000000000001', 1, '51000000-0000-0000-0000-000000000004', 'APROBADA', TIMESTAMPTZ '2026-10-17 09:10-05', NULL),
    ('67000000-0000-4000-8000-000000000001', 2, '51000000-0000-0000-0000-000000000001', 'APROBADA', TIMESTAMPTZ '2026-10-17 16:45-05', 'Dentro de la banda salarial del puesto.');

UPDATE hera_m1.oferta_laboral SET estado = 'APROBADA' WHERE oferta_id = '67000000-0000-4000-8000-000000000001';
UPDATE hera_m1.oferta_laboral SET estado = 'ENVIADA'  WHERE oferta_id = '67000000-0000-4000-8000-000000000001';
UPDATE hera_m1.oferta_laboral SET estado = 'ACEPTADA', fecha_respuesta = TIMESTAMPTZ '2026-10-19 18:05-05'
 WHERE oferta_id = '67000000-0000-4000-8000-000000000001';

-- 7.10 Documentos de ingreso: al verificarse el ultimo obligatorio, la postulacion pasa a
--      CONTRATADA y el disparador escribe CONTRATACION_FINALIZADA en la bandeja de salida
INSERT INTO hera_m1.documento_ingreso (oferta_id, tipo_documento, es_obligatorio, ruta_archivo, estado, fecha_carga, creado_por) VALUES
    ('67000000-0000-4000-8000-000000000001', 'DNI',                true,  'ingreso/OFE-000001/dni.pdf',          'CARGADO', TIMESTAMPTZ '2026-10-20 19:30-05', '00000000-0000-0000-0000-000000000001'),
    ('67000000-0000-4000-8000-000000000001', 'ANTECEDENTES',       true,  'ingreso/OFE-000001/antecedentes.pdf', 'CARGADO', TIMESTAMPTZ '2026-10-21 08:10-05', '00000000-0000-0000-0000-000000000001'),
    ('67000000-0000-4000-8000-000000000001', 'DECLARACION_JURADA', true,  'ingreso/OFE-000001/dj.pdf',           'CARGADO', TIMESTAMPTZ '2026-10-21 08:12-05', '00000000-0000-0000-0000-000000000001'),
    ('67000000-0000-4000-8000-000000000001', 'CUENTA_SUELDO',      false, NULL,                                  'PENDIENTE', NULL,                             '00000000-0000-0000-0000-000000000001');

UPDATE hera_m1.documento_ingreso SET estado = 'VERIFICADO'
 WHERE oferta_id = '67000000-0000-4000-8000-000000000001' AND es_obligatorio;

-- =============================================================================
--  8. ACOPLAMIENTO CONTRATO 4 (M1 -> hera_core -> M2) Y CADENA HACIA M3
--     La contratacion de M1 crea el colaborador en M2; el Contrato 1 lo replica en M3.
-- =============================================================================
CALL hera_m1.sp_publicar_eventos();                 -- 8.1 bandeja de M1 -> evento_integracion
CALL hera_core.sp_entregar_contrataciones_m2();     -- 8.2 M2 crea persona, empleado, contrato y turno
CALL hera_m1.sp_registrar_acuse_contratacion();     -- 8.3 el candidato queda enlazado a su Persona de M2
CALL hera_m1.sp_sincronizar_posicion_ref();         -- 8.4 POS-0006 figura OCUPADA en la replica de M1

-- 8.5 Contrato 1 (M2 -> M3): la nueva colaboradora llega al directorio de M3
INSERT INTO hera_m3.empleado_ref
    (empleado_id, codigo_empleado, nombre_completo, puesto_id, departamento_id, empresa_id, jefe_empleado_id, fecha_ingreso, estado)
SELECT v.empleado_id, v.codigo_planilla, v.nombres_completos, v.puesto_id, v.departamento_id,
       v.empresa_id, v.jefatura_empleado_id, v.fecha_ingreso, 'ACTIVO'
  FROM hera_m2.v_empleado_activo v
 WHERE NOT EXISTS (SELECT 1 FROM hera_m3.empleado_ref r WHERE r.empleado_id = v.empleado_id);

-- Secuencias: siguen despues de los codigos cargados (no se usan valores fijos)

-- =============================================================================
--  6. PRUEBAS DE AISLAMIENTO ADR-02 (RNF-36) Y VERIFICACION CRUZADA
-- =============================================================================

DO $$ BEGIN
    SET LOCAL ROLE hera_m3_app;
    PERFORM count(*) FROM hera_m2.empleado;
    RAISE NOTICE 'AISLAMIENTO FALLA: hera_m3_app leyo hera_m2.empleado';
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'AISLAMIENTO OK: hera_m3_app no puede leer hera_m2.empleado directamente (%)', SQLERRM;
END $$;

DO $$ BEGIN
    SET LOCAL ROLE hera_m1_app;
    PERFORM count(*) FROM hera_m2.posicion;
    RAISE NOTICE 'AISLAMIENTO FALLA: hera_m1_app leyo hera_m2.posicion';
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'AISLAMIENTO OK: hera_m1_app no puede leer hera_m2.posicion directamente (%)', SQLERRM;
END $$;

DO $$ BEGIN
    SET LOCAL ROLE hera_m2_app;
    PERFORM count(*) FROM hera_m3.evaluacion;
    RAISE NOTICE 'AISLAMIENTO FALLA: hera_m2_app leyo hera_m3.evaluacion';
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'AISLAMIENTO OK: hera_m2_app no puede leer hera_m3.evaluacion directamente (%)', SQLERRM;
END $$;

-- Consultas integradas ejecutadas como hera_lectura (rol corporativo de solo lectura)
SET ROLE hera_lectura;

-- 6.1 Conteo de objetos por esquema
SELECT table_schema AS esquema,
       count(*) FILTER (WHERE table_type = 'BASE TABLE') AS tablas,
       count(*) FILTER (WHERE table_type = 'VIEW')       AS vistas
  FROM information_schema.tables
 WHERE table_schema IN ('hera_core', 'hera_m1', 'hera_m2', 'hera_m3')
 GROUP BY table_schema
 ORDER BY table_schema;

-- 6.2 Verificacion de Contrato 1 (M2 -> M3): paridad directorio activo vs replica
SELECT v.codigo_planilla,
       v.nombres_completos,
       v.puesto_nombre,
       r.estado          AS estado_en_m3,
       r.sincronizado_en AS ultima_sincronizacion
  FROM hera_m2.v_empleado_activo v
  LEFT JOIN hera_m3.empleado_ref r ON r.empleado_id = v.empleado_id
 ORDER BY v.codigo_planilla;

-- 6.3 Verificacion de brechas significativas cruzadas con estructura de M2
SELECT e.codigo_planilla,
       r.nombre_completo,
       d.nombre AS departamento_m2,
       p.nombre AS puesto_m2,
       c.nombre AS competencia,
       b.nivel_requerido,
       b.nivel_alcanzado,
       b.brecha,
       b.significativa
  FROM hera_m3.brecha_competencia b
  JOIN hera_m3.empleado_ref r  ON r.empleado_id = b.empleado_id
  JOIN hera_m3.competencia c   ON c.competencia_id = b.competencia_id
  JOIN hera_m2.empleado e      ON e.empleado_id = b.empleado_id
  JOIN hera_m2.posicion pos    ON pos.posicion_id = e.posicion_id
  JOIN hera_m2.puesto p        ON p.puesto_id = pos.puesto_id
  JOIN hera_m2.departamento d  ON d.departamento_id = pos.departamento_id
 WHERE b.brecha > 0
 ORDER BY b.brecha DESC, e.codigo_planilla;

-- 6.4 Verificacion de Contrato 2 (M3 -> Core -> M2): trazabilidad de certificacion en expediente
SELECT e.codigo_planilla,
       r.nombre_completo,
       cert.codigo_verificable,
       cert.nota_obtenida,
       es.estado         AS estado_outbox_m3,
       ev.estado         AS estado_bus_core,
       doc.tipo          AS tipo_doc_en_m2,
       doc.ruta_archivo  AS archivo_en_m2,
       doc.vence_en
  FROM hera_m3.certificacion cert
  JOIN hera_m3.inscripcion ins         ON ins.inscripcion_id = cert.inscripcion_id
  JOIN hera_m3.empleado_ref r          ON r.empleado_id = ins.empleado_id
  JOIN hera_m3.evento_saliente es      ON es.agregado_id = cert.certificacion_id
  JOIN hera_core.evento_integracion ev ON ev.evento_id = es.evento_id
  JOIN hera_m2.empleado e              ON e.empleado_id = ins.empleado_id
  JOIN hera_m2.documento_expediente doc ON doc.empleado_id = e.empleado_id
 WHERE doc.tipo = 'CERTIFICACION_CAPACITACION';

-- 6.5 Vistas de indicadores de M3 y organigrama de M2
SELECT * FROM hera_m3.v_avance_ciclo;
SELECT * FROM hera_m3.v_cierre_brechas;
SELECT * FROM hera_m3.v_horas_formacion;
SELECT * FROM hera_m3.v_cobertura_sucesion;
SELECT raiz, posicion_id, nivel FROM hera_m2.v_organigrama ORDER BY raiz, nivel;

-- 6.6 Contrato 4 (M1 -> Core -> M2 -> M3): de la contratacion en M1 al directorio de M3
SELECT pst.codigo                          AS postulacion_m1,
       c.nombres || ' ' || c.apellido_paterno AS candidato,
       es.estado                           AS outbox_m1,
       ev.estado                           AS bus_core,
       e.codigo_planilla                   AS empleado_m2,
       pos.codigo                          AS posicion_m2,
       pos.estado                          AS estado_posicion,
       r.codigo_empleado                   AS directorio_m3
  FROM hera_m1.postulacion pst
  JOIN hera_m1.candidato c             ON c.candidato_id = pst.candidato_id
  JOIN hera_m1.evento_saliente es      ON es.agregado_id = pst.postulacion_id
  JOIN hera_core.evento_integracion ev ON ev.evento_id = es.evento_id
  JOIN hera_m2.empleado e              ON e.empleado_id = (ev.contenido->>'empleado_id_m2')::uuid
  JOIN hera_m2.posicion pos            ON pos.posicion_id = e.posicion_id
  LEFT JOIN hera_m3.empleado_ref r     ON r.empleado_id = e.empleado_id;

-- 6.7 Lista priorizada e indicadores de M1
SELECT * FROM hera_m1.v_lista_priorizada ORDER BY vacante, prioridad;
SELECT * FROM hera_m1.v_indicadores_reclutamiento;

RESET ROLE;
