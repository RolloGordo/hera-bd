-- =============================================================================
--  HERA — Macromodulo 3 (hera_m3): Consultas rapidas por tabla y vista
--  Cada consulta muestra las columnas clave de la tabla y explica que se ve.
--  Ejecutar en pgAdmin 4 Query Tool conectado a "hera_erp".
-- =============================================================================

-- E1. empleado_ref: colaboradores replicados desde M2 (directorio local de M3)
SELECT codigo_empleado, nombre_completo, fecha_ingreso, estado, sincronizado_en
  FROM hera_m3.empleado_ref
 ORDER BY codigo_empleado;

-- E2. competencia: catalogo unico de competencias conductuales, tecnicas y de liderazgo
SELECT codigo, nombre, familia, activa
  FROM hera_m3.competencia
 ORDER BY codigo;

-- E3. nivel_dominio: descripcion de los niveles 1 a 5 por cada competencia
SELECT c.codigo, n.nivel, n.descriptor
  FROM hera_m3.nivel_dominio n
  JOIN hera_m3.competencia c USING (competencia_id)
 ORDER BY c.codigo, n.nivel;

-- E4. puesto_competencia: nivel requerido de cada competencia por puesto (puesto_id de M2)
SELECT pc.puesto_id, c.codigo, c.nombre, pc.nivel_requerido
  FROM hera_m3.puesto_competencia pc
  JOIN hera_m3.competencia c USING (competencia_id)
 ORDER BY pc.puesto_id, c.codigo;

-- E5. plantilla_evaluacion: plantillas 90/180/360 grados y si ya estan congeladas
SELECT nombre, tipo, congelada, creada_en
  FROM hera_m3.plantilla_evaluacion;

-- E6. criterio_plantilla: competencias y pesos (%) asignados a cada plantilla
SELECT p.nombre AS plantilla, c.codigo, c.nombre AS competencia, cp.ponderacion
  FROM hera_m3.criterio_plantilla cp
  JOIN hera_m3.plantilla_evaluacion p USING (plantilla_id)
  JOIN hera_m3.competencia c USING (competencia_id)
 ORDER BY cp.ponderacion DESC, c.codigo;

-- E7. ciclo_evaluacion: periodos de evaluacion, fechas, antiguedad minima y estado
SELECT nombre, fecha_apertura, fecha_cierre, antiguedad_minima_meses, estado, publicado_en
  FROM hera_m3.ciclo_evaluacion;

-- E8. participante_ciclo: empleados convocados al ciclo y excluidos (con motivo)
SELECT ci.nombre AS ciclo, e.codigo_empleado, e.nombre_completo, pc.estado, pc.motivo_exclusion
  FROM hera_m3.participante_ciclo pc
  JOIN hera_m3.ciclo_evaluacion ci USING (ciclo_id)
  JOIN hera_m3.empleado_ref e USING (empleado_id)
 ORDER BY e.codigo_empleado;

-- E9. evaluacion: formularios asignados (autoevaluacion, jefe, par, etc.) y su estado
SELECT ev.tipo, ev.estado, eval_do.nombre_completo AS evaluado, eval_dor.nombre_completo AS evaluador, ev.enviada_en
  FROM hera_m3.evaluacion ev
  JOIN hera_m3.empleado_ref eval_do  ON eval_do.empleado_id  = ev.evaluado_id
  JOIN hera_m3.empleado_ref eval_dor ON eval_dor.empleado_id = ev.evaluador_id
 ORDER BY eval_do.codigo_empleado, ev.tipo;

-- E10. respuesta_evaluacion: puntaje (1-5) y comentario registrado en cada evaluacion
SELECT ev.tipo, e.codigo_empleado AS evaluado, c.codigo AS competencia, r.puntaje, r.comentario
  FROM hera_m3.respuesta_evaluacion r
  JOIN hera_m3.evaluacion ev USING (evaluacion_id)
  JOIN hera_m3.empleado_ref e ON e.empleado_id = ev.evaluado_id
  JOIN hera_m3.competencia c USING (competencia_id)
 ORDER BY e.codigo_empleado, ev.tipo, c.codigo;

-- E11. resultado_competencia: puntaje final consolidado y nivel alcanzado por colaborador
SELECT e.codigo_empleado, e.nombre_completo, c.codigo, rc.puntaje_final, rc.nivel_alcanzado, rc.publicado
  FROM hera_m3.resultado_competencia rc
  JOIN hera_m3.empleado_ref e USING (empleado_id)
  JOIN hera_m3.competencia c USING (competencia_id)
 ORDER BY e.codigo_empleado, c.codigo;

-- E12. ajuste_calibracion: historial auditable de ajustes hechos durante la calibracion
SELECT e.codigo_empleado, c.codigo, ac.puntaje_anterior, ac.puntaje_nuevo, ac.justificacion, ac.ajustado_en
  FROM hera_m3.ajuste_calibracion ac
  JOIN hera_m3.resultado_competencia rc USING (resultado_id)
  JOIN hera_m3.empleado_ref e USING (empleado_id)
  JOIN hera_m3.competencia c USING (competencia_id);

-- E13. brecha_competencia: diferencia (requerido - alcanzado) y marca de brecha significativa (>= 2)
SELECT e.codigo_empleado, c.nombre AS competencia, b.nivel_requerido, b.nivel_alcanzado, b.brecha, b.significativa
  FROM hera_m3.brecha_competencia b
  JOIN hera_m3.empleado_ref e USING (empleado_id)
  JOIN hera_m3.competencia c USING (competencia_id)
 ORDER BY b.brecha DESC, e.codigo_empleado;

-- E14. plan_desarrollo: plan individual por ciclo, estado, aprobacion del jefe y aceptacion
SELECT e.codigo_empleado, e.nombre_completo, pd.estado, pd.aprobado_en, pd.aceptado_en
  FROM hera_m3.plan_desarrollo pd
  JOIN hera_m3.empleado_ref e USING (empleado_id);

-- E15. curso: catalogo de cursos, modalidad, duracion, costo y requisitos de aprobacion
SELECT codigo, nombre, modalidad, duracion_horas, costo_referencial, nota_minima, asistencia_minima_pct, vigencia_meses
  FROM hera_m3.curso
 ORDER BY codigo;

-- E16. curso_competencia: que competencias desarrolla cada curso y hasta que nivel
SELECT cu.codigo AS curso, co.codigo AS competencia, cc.nivel_alcanza
  FROM hera_m3.curso_competencia cc
  JOIN hera_m3.curso cu USING (curso_id)
  JOIN hera_m3.competencia co USING (competencia_id)
 ORDER BY cu.codigo;

-- E17. programa_capacitacion: programas anuales de formacion por area o corporativos
SELECT nombre, departamento_id, anio
  FROM hera_m3.programa_capacitacion;

-- E18. presupuesto_capacitacion: monto asignado vs comprometido por area y anio
SELECT departamento_id, anio, monto_asignado, monto_comprometido
  FROM hera_m3.presupuesto_capacitacion;

-- E19. sesion_capacitacion: fechas, instructor, cupos totales/ocupados y estado de cada sesion
SELECT cu.nombre AS curso, s.inicio, s.fin, s.instructor, s.cupos, s.cupos_ocupados, s.estado
  FROM hera_m3.sesion_capacitacion s
  JOIN hera_m3.curso cu USING (curso_id);

-- E20. actividad_plan: acciones concretas dentro del plan de desarrollo (curso, mentoria, etc.)
SELECT e.codigo_empleado, ap.tipo, ap.descripcion, ap.fecha_limite, ap.estado
  FROM hera_m3.actividad_plan ap
  JOIN hera_m3.empleado_ref e ON e.empleado_id = ap.responsable_id;

-- E21. inscripcion: colaboradores inscritos o en lista de espera en una sesion
SELECT cu.codigo AS curso, e.codigo_empleado, e.nombre_completo, i.estado, i.solicitada_en
  FROM hera_m3.inscripcion i
  JOIN hera_m3.sesion_capacitacion s USING (sesion_id)
  JOIN hera_m3.curso cu USING (curso_id)
  JOIN hera_m3.empleado_ref e USING (empleado_id);

-- E22. asistencia_sesion: control diario de asistencia por participante
SELECT e.codigo_empleado, a.fecha, a.asistio
  FROM hera_m3.asistencia_sesion a
  JOIN hera_m3.inscripcion i USING (inscripcion_id)
  JOIN hera_m3.empleado_ref e USING (empleado_id)
 ORDER BY a.fecha;

-- E23. nota_curso: calificacion final obtenida en la sesion
SELECT e.codigo_empleado, n.nota, n.escala_maxima, n.fecha
  FROM hera_m3.nota_curso n
  JOIN hera_m3.inscripcion i USING (inscripcion_id)
  JOIN hera_m3.empleado_ref e USING (empleado_id);

-- E24. certificacion: certificados emitidos con codigo verificable y fecha de vencimiento
SELECT e.codigo_empleado, c.codigo_verificable, c.nota_obtenida, c.asistencia_pct, c.emitida_en, c.vigente_hasta
  FROM hera_m3.certificacion c
  JOIN hera_m3.inscripcion i USING (inscripcion_id)
  JOIN hera_m3.empleado_ref e USING (empleado_id);

-- E25. evento_saliente: bandeja de salida (outbox) con notificaciones de M3 hacia M2
SELECT tipo, estado, intentos, creado_en, notificado_en, payload
  FROM hera_m3.evento_saliente
 ORDER BY creado_en DESC;

-- E26. recomendacion_curso: cursos sugeridos por IA4 o regla alternativa para cerrar brechas
SELECT e.codigo_empleado, cu.nombre AS curso, rc.afinidad, rc.origen, rc.justificacion, rc.aceptada
  FROM hera_m3.recomendacion_curso rc
  JOIN hera_m3.brecha_competencia b USING (brecha_id)
  JOIN hera_m3.empleado_ref e USING (empleado_id)
  JOIN hera_m3.curso cu USING (curso_id);

-- E27. factor_matriz: criterios y pesos usados para calcular la matriz de 9 cuadrantes
SELECT eje, nombre, peso, activo
  FROM hera_m3.factor_matriz
 ORDER BY eje, peso DESC;

-- E28. ubicacion_matriz: posicion de cada colaborador en la matriz 9-box (cuadrante 1..9)
SELECT e.codigo_empleado, e.nombre_completo, u.puntaje_desempeno, u.puntaje_potencial, u.cuadrante, u.factores_aplicados
  FROM hera_m3.ubicacion_matriz u
  JOIN hera_m3.empleado_ref e USING (empleado_id)
 ORDER BY u.cuadrante DESC;

-- E29. propuesta_alto_potencial: propuestas/discrepancias de jefes sobre altos potenciales
SELECT e.codigo_empleado, p.justificacion, p.discrepancia, p.propuesto_en
  FROM hera_m3.propuesta_alto_potencial p
  JOIN hera_m3.empleado_ref e USING (empleado_id);

-- E30. plan_sucesion: planes de sucesion, vigencia, estado y fundamento de aprobacion
SELECT nombre, vigente_desde, vigente_hasta, estado, decidido_en, fundamento
  FROM hera_m3.plan_sucesion;

-- E31. puesto_critico: posiciones clave protegidas en el plan y su titular actual
SELECT ps.nombre AS plan, pc.posicion_id, e.nombre_completo AS titular_actual, pc.motivo_criticidad
  FROM hera_m3.puesto_critico pc
  JOIN hera_m3.plan_sucesion ps USING (plan_sucesion_id)
  LEFT JOIN hera_m3.empleado_ref e ON e.empleado_id = pc.titular_id;

-- E32. sucesor: candidatos propuestos para cubrir cada puesto critico y su nivel de preparacion
SELECT pc.motivo_criticidad, e.codigo_empleado, e.nombre_completo AS sucesor, s.prioridad, s.preparacion
  FROM hera_m3.sucesor s
  JOIN hera_m3.puesto_critico pc USING (puesto_critico_id)
  JOIN hera_m3.empleado_ref e USING (empleado_id)
 ORDER BY s.prioridad;

-- Vistas de indicadores de M3
SELECT * FROM hera_m3.v_avance_ciclo;
SELECT * FROM hera_m3.v_cierre_brechas;
SELECT * FROM hera_m3.v_horas_formacion;
SELECT * FROM hera_m3.v_cobertura_sucesion;
