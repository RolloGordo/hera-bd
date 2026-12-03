-- =============================================================================
--  HERA — Consultas de prueba y verificacion de contratos (M1 <-> M2 <-> M3)
--  Ejecutar en pgAdmin 4 Query Tool conectado a la base "hera_erp"
-- =============================================================================

-- 1. Confirmar ADR-02: cero claves foraneas fisicas entre esquemas
SELECT count(*) AS fk_entre_esquemas
  FROM pg_constraint k
  JOIN pg_class a ON a.oid = k.conrelid  JOIN pg_namespace na ON na.oid = a.relnamespace
  JOIN pg_class b ON b.oid = k.confrelid JOIN pg_namespace nb ON nb.oid = b.relnamespace
 WHERE k.contype = 'f' AND na.nspname <> nb.nspname;

-- 2. Probar que cada modulo esta bloqueado para entrar al esquema del otro
--    (ver resultados en la pestana "Messages" de pgAdmin)
DO $q$ BEGIN
    SET LOCAL ROLE hera_m3_app;
    PERFORM count(*) FROM hera_m2.empleado;
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'Bloqueo M3 -> M2 OK: %', SQLERRM;
END $q$;

DO $q$ BEGIN
    SET LOCAL ROLE hera_m1_app;
    PERFORM count(*) FROM hera_m2.empleado;
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'Bloqueo M1 -> M2 OK: %', SQLERRM;
END $q$;

DO $q$ BEGIN
    SET LOCAL ROLE hera_m3_app;
    PERFORM count(*) FROM hera_m1.candidato;
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'Bloqueo M3 -> M1 OK: %', SQLERRM;
END $q$;

DO $q$ BEGIN
    SET LOCAL ROLE hera_m2_app;
    PERFORM count(*) FROM hera_m3.evaluacion;
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'Bloqueo M2 -> M3 OK: %', SQLERRM;
END $q$;

-- 3. Contrato 1 (M2 -> M3): comparar fuente oficial (M2) vs replica local (M3)
SELECT m2.codigo_planilla,
       m2.nombres_completos,
       m2.puesto_nombre,
       m3.estado AS estado_en_m3,
       m3.sincronizado_en
  FROM hera_m2.v_empleado_activo m2
  LEFT JOIN hera_m3.empleado_ref m3 ON m3.empleado_id = m2.empleado_id
 ORDER BY m2.codigo_planilla;

-- 4. Contrato 2 (M3 -> Core -> M2): certificado emitido -> outbox -> bus -> expediente M2
SELECT r.codigo_empleado,
       r.nombre_completo,
       c.codigo_verificable,
       c.nota_obtenida,
       c.asistencia_pct,
       es.estado AS outbox_m3,
       ev.estado AS bus_core,
       doc.tipo  AS documento_m2,
       doc.ruta_archivo,
       doc.vence_en
  FROM hera_m3.certificacion c
  JOIN hera_m3.inscripcion i            ON i.inscripcion_id = c.inscripcion_id
  JOIN hera_m3.empleado_ref r           ON r.empleado_id    = i.empleado_id
  JOIN hera_m3.evento_saliente es       ON es.agregado_id   = c.certificacion_id
  JOIN hera_core.evento_integracion ev  ON ev.evento_id     = es.evento_id
  JOIN hera_m2.documento_expediente doc ON doc.empleado_id  = r.empleado_id
 WHERE doc.tipo = 'CERTIFICACION_CAPACITACION';

-- 5. Brechas de competencias (M3) cruzadas con puesto y departamento reales (M2)
SELECT e.codigo_planilla,
       r.nombre_completo,
       d.nombre  AS departamento,
       p.nombre  AS puesto,
       co.nombre AS competencia,
       b.nivel_requerido,
       b.nivel_alcanzado,
       b.brecha,
       b.significativa
  FROM hera_m3.brecha_competencia b
  JOIN hera_m3.empleado_ref r ON r.empleado_id    = b.empleado_id
  JOIN hera_m3.competencia co ON co.competencia_id = b.competencia_id
  JOIN hera_m2.empleado e     ON e.empleado_id    = b.empleado_id
  JOIN hera_m2.posicion pos   ON pos.posicion_id  = e.posicion_id
  JOIN hera_m2.puesto p       ON p.puesto_id      = pos.puesto_id
  JOIN hera_m2.departamento d ON d.departamento_id = pos.departamento_id
 WHERE b.brecha > 0
 ORDER BY b.brecha DESC, e.codigo_planilla;

-- 6. Recomendacion IA4 (M3) enlazada con la bitacora de decision asistida (Core)
SELECT r.codigo_empleado,
       r.nombre_completo,
       cu.nombre AS curso_recomendado,
       rc.afinidad,
       rc.justificacion,
       da.componente,
       da.decision,
       da.decidido_en
  FROM hera_m3.recomendacion_curso rc
  JOIN hera_m3.brecha_competencia b   ON b.brecha_id   = rc.brecha_id
  JOIN hera_m3.empleado_ref r         ON r.empleado_id = b.empleado_id
  JOIN hera_m3.curso cu               ON cu.curso_id   = rc.curso_id
  JOIN hera_core.decision_asistida da ON da.decision_id = rc.decision_asistida_id;

-- 7. Vistas de indicadores de M3
SELECT * FROM hera_m3.v_avance_ciclo;
SELECT * FROM hera_m3.v_cierre_brechas;
SELECT * FROM hera_m3.v_horas_formacion;
SELECT * FROM hera_m3.v_cobertura_sucesion;

-- 8. Organigrama legible de M2 (quien reporta a quien)
SELECT pos_raiz.codigo AS jefe_posicion,
       pos_sub.codigo  AS sub_posicion,
       p_sub.nombre    AS puesto_subordinado,
       o.nivel
  FROM hera_m2.v_organigrama o
  JOIN hera_m2.posicion pos_raiz ON pos_raiz.posicion_id = o.raiz
  JOIN hera_m2.posicion pos_sub  ON pos_sub.posicion_id  = o.posicion_id
  JOIN hera_m2.puesto p_sub      ON p_sub.puesto_id      = pos_sub.puesto_id
 WHERE o.nivel > 0
 ORDER BY pos_raiz.codigo, pos_sub.codigo;

-- 9. Prueba reversible de alta en M2 -> sincronizacion hacia M3 (no deja basura gracias a ROLLBACK)
BEGIN;
INSERT INTO hera_m2.persona
    (persona_id, tipo_documento, numero_documento_cif, numero_documento_hash,
     nombres, apellido_paterno, fecha_nacimiento, sexo, creado_por)
VALUES (
    '50000000-0000-0000-0000-000000000099', 'DNI',
    pgp_sym_encrypt('49999999', 'demo'),
    encode(digest('49999999sal', 'sha256'), 'hex'),
    'Sofia', 'Vega', DATE '1996-05-10', 'F', '00000000-0000-0000-0000-000000000001'
);

INSERT INTO hera_m2.empleado
    (empleado_id, persona_id, empresa_id, posicion_id, codigo_planilla, fecha_ingreso, estado, creado_por)
VALUES (
    '51000000-0000-0000-0000-000000000099',
    '50000000-0000-0000-0000-000000000099',
    '40000000-0000-0000-0000-000000000001',
    '45000000-0000-0000-0000-000000000006',
    'AGR-9099', DATE '2026-11-01', 'ACTIVO', '00000000-0000-0000-0000-000000000001'
);

INSERT INTO hera_m3.empleado_ref
    (empleado_id, codigo_empleado, nombre_completo, puesto_id, departamento_id, empresa_id, jefe_empleado_id, fecha_ingreso, estado)
SELECT v.empleado_id, v.codigo_planilla, v.nombres_completos, v.puesto_id, v.departamento_id, v.empresa_id, v.jefatura_empleado_id, v.fecha_ingreso, 'ACTIVO'
  FROM hera_m2.v_empleado_activo v
 WHERE NOT EXISTS (SELECT 1 FROM hera_m3.empleado_ref r WHERE r.empleado_id = v.empleado_id);

SELECT codigo_empleado, nombre_completo, estado, sincronizado_en
  FROM hera_m3.empleado_ref
 WHERE codigo_empleado = 'AGR-9099';
ROLLBACK;

-- =============================================================================
--  PRUEBAS DEL MACROMODULO 1 (Equipo G)
-- =============================================================================

-- 10. Contrato 3 (M2 -> M1): la replica de posiciones coincide con M2 (estado y banda)
SELECT pr.codigo_posicion, pr.puesto_nombre, pr.estado AS estado_en_m1, pos.estado AS estado_en_m2,
       pr.banda_minimo, pr.banda_maximo,
       (pr.estado = pos.estado::text) AS sincronizada
  FROM hera_m1.posicion_ref pr
  JOIN hera_m2.posicion pos ON pos.posicion_id = pr.posicion_id
 ORDER BY pr.codigo_posicion;

-- 11. Contrato 4 (M1 -> Core -> M2 -> M3): cada contratacion de M1 tiene su empleado en M2
--     y su registro en el directorio de M3
SELECT pst.codigo AS postulacion, c.codigo AS candidato, es.estado AS outbox_m1, ev.estado AS bus_core,
       e.codigo_planilla AS empleado_m2, e.fecha_ingreso, pos.codigo AS posicion, pos.estado AS estado_posicion,
       (c.persona_id = e.persona_id) AS acuse_en_m1, r.codigo_empleado AS directorio_m3
  FROM hera_m1.postulacion pst
  JOIN hera_m1.candidato c             ON c.candidato_id = pst.candidato_id
  JOIN hera_m1.evento_saliente es      ON es.agregado_id = pst.postulacion_id
  JOIN hera_core.evento_integracion ev ON ev.evento_id = es.evento_id
  JOIN hera_m2.empleado e              ON e.empleado_id = (ev.contenido->>'empleado_id_m2')::uuid
  JOIN hera_m2.posicion pos            ON pos.posicion_id = e.posicion_id
  LEFT JOIN hera_m3.empleado_ref r     ON r.empleado_id = e.empleado_id
 WHERE pst.estado = 'CONTRATADA'
 ORDER BY e.codigo_planilla;

-- 12. Trazabilidad de IA2: cada puntaje de compatibilidad tiene su decision en hera_core
SELECT p.codigo, p.puntaje_compatibilidad, d.componente, d.decision, d.resultado->>'puntaje' AS puntaje_core,
       d.entrada_resumen->'atributos_excluidos' AS atributos_excluidos
  FROM hera_m1.postulacion p
  JOIN hera_core.decision_asistida d ON d.decision_id = p.decision_asistida_id
 ORDER BY p.codigo
 LIMIT 15;

-- 13. Reglas de negocio de M1: cada intento debe responder con un error del motor.
--     Se ejecutan dentro de un bloque que captura el error (no deja datos).
DO $q$
DECLARE
    v_post uuid := '65000000-0000-4000-8000-000000000002';
BEGIN
    BEGIN   -- RN-M1-12: oferta fuera de la banda salarial del puesto (POS-0007, asesor de ventas)
        INSERT INTO hera_m1.oferta_laboral (postulacion_id, posicion_id, remuneracion_ofrecida, fecha_inicio_prevista,
                                            tipo_contrato, vence_en, creado_por)
        VALUES (v_post, '45000000-0000-0000-0000-000000000007', 9000, DATE '2026-12-01', 'INDETERMINADO', now(),
                '00000000-0000-0000-0000-000000000004');
        RAISE NOTICE 'FALLA: se acepto una oferta fuera de banda';
    EXCEPTION WHEN check_violation THEN RAISE NOTICE 'RN-M1-12 OK: %', SQLERRM; END;

    BEGIN   -- RN-M1-02: postular a una vacante que no esta publicada
        INSERT INTO hera_m1.postulacion (candidato_id, vacante_id, fuente_id, creado_por)
        VALUES ('64000000-0000-4000-8000-000000000003', '62000000-0000-4000-8000-000000000002',
                '60000000-0000-4000-8000-000000000001', '00000000-0000-0000-0000-000000000001');
        RAISE NOTICE 'FALLA: se acepto una postulacion a una vacante en BORRADOR';
    EXCEPTION WHEN check_violation THEN RAISE NOTICE 'RN-M1-02 OK: %', SQLERRM; END;

    BEGIN   -- Llave candidata: el correo del candidato es unico
        INSERT INTO hera_m1.candidato (numero_documento_cif, numero_documento_hash, nombres, apellido_paterno,
                                       fecha_nacimiento, correo, ruta_cv, creado_por)
        VALUES ('\x00', 'hash-de-prueba', 'Prueba', 'Duplicada', DATE '2000-01-01', 'lucia.ramos@correo.pe',
                'cv/prueba.pdf', '00000000-0000-0000-0000-000000000001');
        RAISE NOTICE 'FALLA: se acepto un correo duplicado';
    EXCEPTION WHEN unique_violation THEN RAISE NOTICE 'Correo duplicado OK: %', SQLERRM; END;

    BEGIN   -- descarte sin motivo
        UPDATE hera_m1.postulacion SET estado = 'DESCARTADA' WHERE postulacion_id = v_post;
        RAISE NOTICE 'FALLA: se descarto sin motivo';
    EXCEPTION WHEN check_violation THEN RAISE NOTICE 'Descarte sin motivo OK: %', SQLERRM; END;
END $q$;

-- 14. Lista priorizada (CU-M1-08) e indicadores de reclutamiento (CU-M1-17)
SELECT * FROM hera_m1.v_lista_priorizada ORDER BY vacante, prioridad LIMIT 20;
SELECT * FROM hera_m1.v_indicadores_reclutamiento ORDER BY vacante;
