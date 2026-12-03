-- =============================================================================
--  HERA — Macromodulo 1 (hera_m1): Consultas rapidas por tabla y vista
--  Equipo G. Cada consulta muestra las columnas clave de la tabla.
--  Ejecutar en pgAdmin 4 Query Tool o en el SQL Editor de Neon, base "hera_erp".
-- =============================================================================

-- G1. posicion_ref: replica de posiciones de M2 con puesto, jefe y banda (Contrato 3)
SELECT codigo_posicion, puesto_codigo, puesto_nombre, estado, banda_minimo, banda_maximo, sincronizado_en
  FROM hera_m1.posicion_ref ORDER BY codigo_posicion;

-- G2. requisicion: pedidos de personal, urgencia y resultado de la validacion contra M2
SELECT codigo, motivo, urgencia, cantidad_posiciones, fecha_requerida, estado, motivo_rechazo
  FROM hera_m1.requisicion ORDER BY codigo;

-- G3. vacante: convocatorias, regimen, plazo y estado
SELECT codigo, titulo, numero_plazas, regimen, estado, fecha_publicacion, fecha_cierre
  FROM hera_m1.vacante ORDER BY codigo;

-- G4. plantilla_aviso: texto base del aviso por puesto
SELECT codigo, nombre, left(texto, 80) AS texto FROM hera_m1.plantilla_aviso ORDER BY codigo;

-- G5. etapa_evaluacion: pipeline de cada vacante y umbral de aprobacion
SELECT v.codigo AS vacante, e.orden, e.tipo, e.rol_responsable, e.es_eliminatoria, e.puntaje_minimo
  FROM hera_m1.etapa_evaluacion e JOIN hera_m1.vacante v USING (vacante_id) ORDER BY v.codigo, e.orden;

-- G6. fuente_reclutamiento: canales y costo de publicacion
SELECT codigo, nombre, tipo, costo_publicacion FROM hera_m1.fuente_reclutamiento ORDER BY codigo;

-- G7. candidato: datos de contacto (el documento esta cifrado) y lo extraido por IA1
SELECT codigo, nombres, apellido_paterno, correo, estado, datos_extraidos->>'formacion' AS formacion_ia1,
       datos_confirmados_en IS NOT NULL AS confirmado_por_humano, persona_id IS NOT NULL AS enlazado_a_m2
  FROM hera_m1.candidato ORDER BY codigo LIMIT 20;

-- G8. consentimiento_datos: autorizacion de tratamiento (Ley 29733)
SELECT c.codigo AS candidato, cd.codigo, cd.version_texto, cd.otorgado_en, cd.vigente_hasta, cd.revocado_en
  FROM hera_m1.consentimiento_datos cd JOIN hera_m1.candidato c USING (candidato_id) ORDER BY cd.codigo LIMIT 20;

-- G9. postulacion: puntaje IA2, estado y motivo de descarte
SELECT p.codigo, v.codigo AS vacante, p.puntaje_compatibilidad, p.estado, p.motivo_descarte
  FROM hera_m1.postulacion p JOIN hera_m1.vacante v USING (vacante_id) ORDER BY v.codigo, p.puntaje_compatibilidad DESC LIMIT 30;

-- G10. entrevista: programacion, puntaje consolidado del panel y resultado
SELECT codigo, fecha_programada, modalidad, puntaje_consolidado, resultado FROM hera_m1.entrevista ORDER BY codigo;

-- G11. panel_evaluador: fichas de cada evaluador (empleados de M2)
SELECT en.codigo AS entrevista, pe.empleado_id, pe.es_responsable, pe.puntaje, pe.recomienda, pe.enviada_en
  FROM hera_m1.panel_evaluador pe JOIN hera_m1.entrevista en USING (entrevista_id) ORDER BY en.codigo;

-- G12. oferta_laboral: condiciones, estado y respuesta del candidato
SELECT codigo, remuneracion_ofrecida, tipo_contrato, duracion_meses, fecha_inicio_prevista, estado, fecha_respuesta
  FROM hera_m1.oferta_laboral ORDER BY codigo;

-- G13. aprobacion_oferta: niveles de aprobacion
SELECT o.codigo AS oferta, a.nivel_aprobacion, a.decision, a.fecha_decision, a.comentario
  FROM hera_m1.aprobacion_oferta a JOIN hera_m1.oferta_laboral o USING (oferta_id) ORDER BY o.codigo, a.nivel_aprobacion;

-- G14. documento_ingreso: documentos cargados y verificados
SELECT o.codigo AS oferta, d.tipo_documento, d.es_obligatorio, d.estado, d.fecha_carga
  FROM hera_m1.documento_ingreso d JOIN hera_m1.oferta_laboral o USING (oferta_id) ORDER BY o.codigo, d.tipo_documento;

-- G15. competencia_vacante: competencias del catalogo de M3 que exige la vacante
SELECT v.codigo AS vacante, cv.competencia_id, cv.nivel_requerido
  FROM hera_m1.competencia_vacante cv JOIN hera_m1.vacante v USING (vacante_id);

-- G16. difusion_convocatoria: canales donde se publico cada vacante y su costo
SELECT v.codigo AS vacante, f.nombre AS canal, d.fecha_difusion, d.costo
  FROM hera_m1.difusion_convocatoria d JOIN hera_m1.vacante v USING (vacante_id)
  JOIN hera_m1.fuente_reclutamiento f USING (fuente_id) ORDER BY v.codigo LIMIT 20;

-- G17. evento_saliente: bandeja de salida CONTRATACION_FINALIZADA hacia M2 (Contrato 4)
SELECT tipo, estado, intentos, creado_en, notificado_en, payload->>'postulacion' AS postulacion, payload->>'oferta' AS oferta
  FROM hera_m1.evento_saliente ORDER BY creado_en;

-- G18. auditoria: ultimas operaciones registradas por el disparador
SELECT tabla, operacion, usuario_bd, fecha_hora FROM hera_m1.auditoria ORDER BY auditoria_id DESC LIMIT 15;

-- Vistas de M1
SELECT * FROM hera_m1.v_lista_priorizada ORDER BY vacante, prioridad LIMIT 20;
SELECT * FROM hera_m1.v_indicadores_reclutamiento ORDER BY vacante;
