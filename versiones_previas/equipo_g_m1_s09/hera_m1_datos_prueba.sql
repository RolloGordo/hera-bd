-- =============================================================================
-- HERA · Macromódulo M1 — EQUIPO G
-- Datos de prueba SINTÉTICOS (no corresponden a personas reales; ISO/IEC 27001, control 8.33)
-- Requisito: haber ejecutado antes hera_m1_equipo_g.sql
--
-- Recorre un proceso de selección completo: requisición → vacante → etapas → difusión →
-- candidatos → consentimiento → postulación → entrevista → panel → oferta → aprobación →
-- documentos de ingreso. Caso: auxiliar de almacén para la campaña de arándano.
-- Los códigos de M2 (PUE-, EMP-, DEP-, SED-, PER-, POS-) y de M3 (CMP-) son referencias
-- lógicas: en el sistema integrado se validan por la API de cada módulo.
-- =============================================================================

BEGIN;
SET ROLE equipo_g_m1;

INSERT INTO hera_m1.fuente_reclutamiento (id_fuente, nombre, tipo, costo_publicacion) VALUES
 ('FUE-000001', 'Portal de empleo HERA', 'PORTAL_PROPIO', 0.00),
 ('FUE-000002', 'Bolsa externa de empleo', 'BOLSA_EXTERNA', 150.00),
 ('FUE-000003', 'Referidos de colaboradores', 'REFERIDO', 0.00);

INSERT INTO hera_m1.plantilla_aviso (id_plantilla, nombre, texto, activa, id_puesto) VALUES
 ('PLA-000001', 'Aviso Auxiliar De Almacén',
  'Buscamos auxiliar de almacén para planta. Requisitos: secundaria completa y un año de experiencia en almacén.',
  true, 'PUE-000014');

INSERT INTO hera_m1.requisicion (id_requisicion, cantidad_posiciones, motivo, urgencia, justificacion, ruta_justificacion,
  fecha_registro, fecha_requerida, estado, fecha_validacion, motivo_rechazo, id_puesto, id_jefe_solicitante,
  id_departamento_solicitante) VALUES
 ('REQ-000001', 2, 'CAMPANA', 'ALTA', 'Campaña de arándano 2026: aumenta el volumen de despacho en la planta.', NULL,
  '2026-10-05 09:00:00-05', '2026-11-16', 'EN_PROCESO', '2026-10-06 10:30:00-05', NULL, 'PUE-000014', 'EMP-000102', 'DEP-000021'),
 ('REQ-000002', 1, 'REEMPLAZO', 'NORMAL', 'Reemplazo por término de contrato del analista de compras.', NULL,
  '2026-10-20 11:15:00-05', '2026-12-01', 'REGISTRADA', NULL, NULL, 'PUE-000020', 'EMP-000087', 'DEP-000008');

INSERT INTO hera_m1.vacante (id_vacante, titulo, descripcion, numero_plazas, formacion_minima, experiencia_anios,
  conocimientos_deseables, regimen, estado, fecha_publicacion, fecha_cierre, id_requisicion, id_sede) VALUES
 ('VAC-000001', 'Auxiliar de almacén — Planta Chao',
  'Recepción, almacenamiento y despacho de producto terminado durante la campaña.', 2, 'Secundaria completa', 1,
  'Control de inventarios; manejo de montacargas (deseable).', 'AGRARIO', 'EN_EVALUACION', '2026-10-07', '2026-10-21',
  'REQ-000001', 'SED-000003');

INSERT INTO hera_m1.etapa_evaluacion (id_etapa, tipo, orden, rol_responsable, es_eliminatoria, puntaje_minimo, id_vacante) VALUES
 ('ETA-000001', 'FILTRO_DOCUMENTAL', 1, 'ESPECIALISTA_SELECCION', true, 60.00, 'VAC-000001'),
 ('ETA-000002', 'PRUEBA_TECNICA', 2, 'JEFE_AREA', true, 65.00, 'VAC-000001'),
 ('ETA-000003', 'ENTREVISTA', 3, 'JEFE_AREA', false, 70.00, 'VAC-000001');

INSERT INTO hera_m1.difusion_convocatoria (id_vacante, id_fuente, fecha_difusion, costo) VALUES
 ('VAC-000001', 'FUE-000001', '2026-10-07', 0.00),
 ('VAC-000001', 'FUE-000002', '2026-10-08', 150.00);

INSERT INTO hera_m1.competencia_vacante (id_vacante, id_competencia, nivel_requerido) VALUES
 ('VAC-000001', 'CMP-000004', 3),
 ('VAC-000001', 'CMP-000009', 2);

INSERT INTO hera_m1.candidato (id_candidato, correo, telefono, estado, ruta_cv, id_persona) VALUES
 ('CAN-000001', 'lucia.ramos@correo.pe', '+51987654321', 'EN_PROCESO', 'cv/CAN-000001.pdf', 'PER-000501'),
 ('CAN-000002', 'jorge.paredes@correo.pe', '+51912345678', 'EN_PROCESO', 'cv/CAN-000002.pdf', 'PER-000502'),
 ('CAN-000003', 'ana.villena@correo.pe', NULL, 'DESCARTADO', 'cv/CAN-000003.docx', 'PER-000503');

INSERT INTO hera_m1.consentimiento_datos (id_consentimiento, finalidad, version_texto, otorgado_en, vigente_hasta,
  revocado_en, id_candidato) VALUES
 ('CNS-000001', 'Evaluación de la postulación y banco de talento (Ley 29733).', 'v2026.1', '2026-10-08 20:14:00-05', '2027-10-08', NULL, 'CAN-000001'),
 ('CNS-000002', 'Evaluación de la postulación y banco de talento (Ley 29733).', 'v2026.1', '2026-10-09 08:41:00-05', '2027-10-09', NULL, 'CAN-000002'),
 ('CNS-000003', 'Evaluación de la postulación y banco de talento (Ley 29733).', 'v2026.1', '2026-10-09 12:03:00-05', '2027-10-09', NULL, 'CAN-000003');

INSERT INTO hera_m1.postulacion (id_postulacion, fecha_postulacion, puntaje_compatibilidad, estado, motivo_descarte,
  comentario_descarte, id_candidato, id_vacante, id_fuente) VALUES
 ('PST-000001', '2026-10-08 20:15:00-05', 86.50, 'FINALISTA', NULL, NULL, 'CAN-000001', 'VAC-000001', 'FUE-000001'),
 ('PST-000002', '2026-10-09 08:42:00-05', 74.00, 'EN_EVALUACION', NULL, NULL, 'CAN-000002', 'VAC-000001', 'FUE-000003'),
 ('PST-000003', '2026-10-09 12:04:00-05', 41.25, 'DESCARTADA', 'NO_CUMPLE_PERFIL', 'No acredita secundaria completa.',
  'CAN-000003', 'VAC-000001', 'FUE-000002');

INSERT INTO hera_m1.entrevista (id_entrevista, fecha_programada, duracion_minutos, modalidad, lugar_o_enlace,
  fecha_realizada, puntaje_consolidado, resultado, id_postulacion, id_etapa) VALUES
 ('ENT-000001', '2026-10-15 10:00:00-05', 45, 'PRESENCIAL', 'Planta Chao, oficina de Recursos Humanos',
  '2026-10-15 10:05:00-05', 82.50, 'APROBADO', 'PST-000001', 'ETA-000003'),
 ('ENT-000002', '2026-10-16 15:00:00-05', 45, 'VIRTUAL', 'https://reuniones.norandina.pe/sel-0002',
  NULL, NULL, NULL, 'PST-000002', 'ETA-000003');

INSERT INTO hera_m1.panel_evaluador (id_empleado, id_entrevista, puntaje, comentario, recomienda, es_responsable, enviada_en) VALUES
 ('EMP-000102', 'ENT-000001', 85.00, 'Conoce el control de inventarios y el uso de fichas kárdex.', true, true, '2026-10-15 11:00:00-05'),
 ('EMP-000310', 'ENT-000001', 80.00, NULL, true, false, '2026-10-15 11:20:00-05');

INSERT INTO hera_m1.oferta_laboral (id_oferta, remuneracion_ofrecida, fecha_inicio_prevista, tipo_contrato, duracion_meses,
  jornada_horas_semana, beneficios, vence_en, estado, fecha_respuesta, id_postulacion, id_posicion) VALUES
 ('OFE-000001', 1450.00, '2026-11-16', 'SUJETO_A_MODALIDAD', 4, 48.00, 'Movilidad y alimentación en planta.',
  '2026-10-24 23:59:00-05', 'ENVIADA', NULL, 'PST-000001', 'POS-000231');

INSERT INTO hera_m1.aprobacion_oferta (id_empleado, id_oferta, nivel_aprobacion, decision, fecha_decision, comentario) VALUES
 ('EMP-000102', 'OFE-000001', 1, 'APROBADA', '2026-10-17 09:10:00-05', NULL),
 ('EMP-000015', 'OFE-000001', 2, 'APROBADA', '2026-10-17 16:45:00-05', 'Dentro de la banda salarial del puesto.');

INSERT INTO hera_m1.documento_ingreso (id_documento_ingreso, tipo_documento, es_obligatorio, ruta_archivo, estado,
  fecha_carga, observacion, id_oferta) VALUES
 ('DIN-000001', 'DNI', true, 'ingreso/OFE-000001/dni.pdf', 'CARGADO', '2026-10-18 19:30:00-05', NULL, 'OFE-000001'),
 ('DIN-000002', 'ANTECEDENTES', true, NULL, 'PENDIENTE', NULL, NULL, 'OFE-000001');

-- Las secuencias continúan después de los códigos cargados
SELECT setval('hera_m1.seq_fuente_reclutamiento', 3), setval('hera_m1.seq_plantilla_aviso', 1),
       setval('hera_m1.seq_requisicion', 2), setval('hera_m1.seq_vacante', 1),
       setval('hera_m1.seq_etapa_evaluacion', 3), setval('hera_m1.seq_candidato', 3),
       setval('hera_m1.seq_consentimiento_datos', 3), setval('hera_m1.seq_postulacion', 3),
       setval('hera_m1.seq_entrevista', 2), setval('hera_m1.seq_oferta_laboral', 1),
       setval('hera_m1.seq_documento_ingreso', 2);

RESET ROLE;
COMMIT;

-- Verificación: filas por tabla
SET ROLE equipo_g_m1;
SELECT 'requisicion' AS tabla, count(*) AS filas FROM hera_m1.requisicion
UNION ALL SELECT 'vacante', count(*) FROM hera_m1.vacante
UNION ALL SELECT 'etapa_evaluacion', count(*) FROM hera_m1.etapa_evaluacion
UNION ALL SELECT 'candidato', count(*) FROM hera_m1.candidato
UNION ALL SELECT 'postulacion', count(*) FROM hera_m1.postulacion
UNION ALL SELECT 'entrevista', count(*) FROM hera_m1.entrevista
UNION ALL SELECT 'oferta_laboral', count(*) FROM hera_m1.oferta_laboral
UNION ALL SELECT 'auditoria', count(*) FROM hera_m1.auditoria;

-- Consulta de ejemplo: lista priorizada de postulantes de la vacante (lo que ve el especialista)
SELECT p.id_postulacion, c.correo, p.puntaje_compatibilidad, p.estado
FROM hera_m1.postulacion p JOIN hera_m1.candidato c ON c.id_candidato = p.id_candidato
WHERE p.id_vacante = 'VAC-000001'
ORDER BY p.puntaje_compatibilidad DESC;
RESET ROLE;
