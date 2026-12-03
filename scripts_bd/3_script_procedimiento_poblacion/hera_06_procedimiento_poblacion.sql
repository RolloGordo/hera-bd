-- =============================================================================
--  HERA — Human Enterprise Resource Assistant (BD Integrada M1 + M2 + M3)
--  PASO 4: Procedimientos almacenados de poblacion masiva
--
--  EJECUCION:
--    Conectarse a "hera_erp" como superusuario (postgres) o como el dueno de la
--    base en Neon (neondb_owner) DESPUES de los scripts 0 a 3. Luego:
--        CALL hera_core.sp_poblar_hera(200, 10, 6);
--    = 200 colaboradores nuevos, 10 dias habiles de marcaciones y 6 candidatos
--      por cada vacante abierta. Se puede ejecutar varias veces: los codigos
--      continuan la numeracion y los datos nuevos respetan todas las reglas.
--
--  Cada procedimiento pertenece al esquema que modifica (ADR-02):
--    hera_m2.sp_poblar_personal           M2  personas, posiciones, empleados, contratos, turnos, saldos y marcaciones
--    hera_m3.sp_sincronizar_empleado_ref  M3  Contrato 1: replica del directorio activo de M2
--    hera_m3.sp_poblar_ciclo_evaluacion   M3  ciclo de 180 grados, resultados y brechas
--    hera_m1.sp_poblar_reclutamiento      M1  requisicion -> vacante -> postulantes -> oferta -> contratacion
--    hera_core.sp_poblar_hera             Core orquestador: ejecuta todo en orden y muestra el conteo
-- =============================================================================

SET client_min_messages = notice;

-- =============================================================================
--  1. M2 — PERSONAL, ESTRUCTURA Y TIEMPO
-- =============================================================================
CREATE OR REPLACE PROCEDURE hera_m2.sp_poblar_personal(
    p_cantidad        integer,
    p_dias_marcacion  integer DEFAULT 10,
    p_semilla         double precision DEFAULT 0.42)
LANGUAGE plpgsql AS $$
DECLARE
    v_sistema   constant uuid := '00000000-0000-0000-0000-000000000001';
    v_clave     constant text := 'clave_de_demostracion_no_usar_en_produccion';
    v_fin       constant date := DATE '2026-11-27';            -- ultimo dia de marcaciones
    -- Plantilla de puestos para el personal generado: puesto, jefe (posicion), depto, centro de costo, sede, empresa, prefijo, turno
    v_plan      jsonb := '[
      {"puesto":"44000000-0000-0000-0000-000000000006","jefe":"45000000-0000-0000-0000-000000000004","depto":"43000000-0000-0000-0000-000000000004","cc":"42000000-0000-0000-0000-000000000001","sede":"41000000-0000-0000-0000-000000000001","empresa":"40000000-0000-0000-0000-000000000001","pre":"AGR","turno":"32000000-0000-0000-0000-000000000002","peso":45},
      {"puesto":"44000000-0000-0000-0000-000000000006","jefe":"45000000-0000-0000-0000-000000000004","depto":"43000000-0000-0000-0000-000000000004","cc":"42000000-0000-0000-0000-000000000001","sede":"41000000-0000-0000-0000-000000000002","empresa":"40000000-0000-0000-0000-000000000001","pre":"AGR","turno":"32000000-0000-0000-0000-000000000003","peso":25},
      {"puesto":"44000000-0000-0000-0000-000000000008","jefe":"45000000-0000-0000-0000-000000000011","depto":"43000000-0000-0000-0000-000000000005","cc":"42000000-0000-0000-0000-000000000002","sede":"41000000-0000-0000-0000-000000000003","empresa":"40000000-0000-0000-0000-000000000002","pre":"RET","turno":"32000000-0000-0000-0000-000000000005","peso":22},
      {"puesto":"44000000-0000-0000-0000-000000000002","jefe":"45000000-0000-0000-0000-000000000001","depto":"43000000-0000-0000-0000-000000000002","cc":"42000000-0000-0000-0000-000000000003","sede":"41000000-0000-0000-0000-000000000004","empresa":"40000000-0000-0000-0000-000000000003","pre":"SSC","turno":"32000000-0000-0000-0000-000000000001","peso":8}]';
    v_nombres_f text[] := ARRAY['Maria','Rosa','Carmen','Lucia','Ana','Sofia','Valeria','Camila','Diana','Paola','Gabriela','Milagros','Karen','Fiorella','Yesenia'];
    v_nombres_m text[] := ARRAY['Jose','Luis','Carlos','Miguel','Juan','Pedro','Jorge','Diego','Renzo','Kevin','Bryan','Cesar','Victor','Manuel','Raul'];
    v_apellidos text[] := ARRAY['Rodriguez','Sanchez','Garcia','Flores','Rojas','Diaz','Cruz','Vargas','Castillo','Reyes','Chavez','Ramirez','Torres','Mendoza','Gutierrez','Alvarez','Zavaleta','Benites','Alayo','Lujan','Polo','Bazan','Cueva','Gamboa','Ruiz'];
    v_item      jsonb;
    v_rnd       double precision;
    v_acum      integer;
    v_sexo      text;
    v_doc       text;
    v_persona   uuid;
    v_posicion  uuid;
    v_empleado  uuid;
    v_codigo    text;
    v_ingreso   date;
    v_dia       date;
    v_hin       time;
    v_hout      time;
    v_base_doc  integer;
    v_base_pos  integer;
    v_vacantes  integer := greatest(1, ceil(p_cantidad / 25.0)::int);
    v_modalidad text;
    i           integer;
BEGIN
    PERFORM setseed(p_semilla);
    SELECT count(*) INTO v_base_doc FROM hera_m2.persona;
    SELECT COALESCE(max(substr(codigo, 5)::int), 0) INTO v_base_pos FROM hera_m2.posicion WHERE codigo ~ '^POS-[0-9]+$';

    FOR i IN 1 .. p_cantidad + v_vacantes LOOP
        -- Elegir un perfil segun su peso
        v_rnd := random() * 100; v_acum := 0;
        FOR v_item IN SELECT * FROM jsonb_array_elements(v_plan) LOOP
            v_acum := v_acum + (v_item->>'peso')::int;
            EXIT WHEN v_rnd < v_acum;
        END LOOP;

        -- Posicion nueva bajo la jefatura correspondiente
        INSERT INTO hera_m2.posicion (puesto_id, departamento_id, centro_costo_id, sede_id, reporta_a_posicion_id,
                                      codigo, estado, presupuestada_desde, creado_por)
        VALUES ((v_item->>'puesto')::uuid, (v_item->>'depto')::uuid, (v_item->>'cc')::uuid, (v_item->>'sede')::uuid,
                (v_item->>'jefe')::uuid, 'POS-' || lpad((v_base_pos + i)::text, 4, '0'),
                (CASE WHEN i > p_cantidad THEN 'VACANTE' ELSE 'OCUPADA' END)::hera_m2.estado_posicion, DATE '2026-01-01', v_sistema)
        RETURNING posicion_id INTO v_posicion;

        CONTINUE WHEN i > p_cantidad;           -- las ultimas posiciones quedan VACANTES para M1

        -- Persona con documento cifrado y resumen para la busqueda por igualdad
        v_sexo := CASE WHEN random() < 0.5 THEN 'F' ELSE 'M' END;
        v_doc  := (45000000 + v_base_doc + i)::text;
        INSERT INTO hera_m2.persona (tipo_documento, numero_documento_cif, numero_documento_hash, nombres,
                                     apellido_paterno, apellido_materno, fecha_nacimiento, sexo, creado_por)
        VALUES ('DNI', pgp_sym_encrypt(v_doc, v_clave), encode(digest(v_doc || 'sal_documento', 'sha256'), 'hex'),
                CASE v_sexo WHEN 'F' THEN v_nombres_f[1 + floor(random() * 15)::int] ELSE v_nombres_m[1 + floor(random() * 15)::int] END,
                v_apellidos[1 + floor(random() * 25)::int], v_apellidos[1 + floor(random() * 25)::int],
                DATE '1975-01-01' + floor(random() * 9500)::int, v_sexo, v_sistema)
        RETURNING persona_id INTO v_persona;

        -- Empleado con codigo de planilla correlativo por empresa
        SELECT (v_item->>'pre') || '-' || lpad((COALESCE(max(substr(codigo_planilla, 5)::int), 0) + 1)::text, 4, '0')
          INTO v_codigo
          FROM hera_m2.empleado
         WHERE empresa_id = (v_item->>'empresa')::uuid AND codigo_planilla ~ ('^' || (v_item->>'pre') || '-[0-9]+$');

        v_ingreso := DATE '2018-01-01' + floor(random() * 3150)::int;     -- hasta set-2026
        INSERT INTO hera_m2.empleado (persona_id, empresa_id, posicion_id, codigo_planilla, fecha_ingreso, estado, creado_por)
        VALUES (v_persona, (v_item->>'empresa')::uuid, v_posicion, v_codigo, v_ingreso, 'ACTIVO', v_sistema)
        RETURNING empleado_id INTO v_empleado;

        v_modalidad := CASE WHEN random() < 0.6 THEN 'INDETERMINADO' ELSE 'PLAZO_FIJO' END;
        INSERT INTO hera_m2.contrato (empleado_id, modalidad_contrato_id, fecha_inicio, fecha_fin, remuneracion_cif,
                                      jornada_horas_semana, es_vigente, creado_por)
        SELECT v_empleado, m.modalidad_contrato_id, v_ingreso,
               CASE WHEN m.requiere_fecha_fin THEN (DATE '2027-01-01' + floor(random() * 365)::int) END,
               pgp_sym_encrypt((b.minimo + round((random() * (b.maximo - b.minimo))::numeric, 2))::text, v_clave),
               48.00, true, v_sistema
          FROM hera_m2.modalidad_contrato m
          JOIN hera_m2.banda_salarial b ON b.puesto_id = (v_item->>'puesto')::uuid AND b.activo
         WHERE m.codigo = v_modalidad;

        INSERT INTO hera_m2.asignacion_turno (empleado_id, turno_id, vigente_desde, dias_semana, creado_por)
        VALUES (v_empleado, (v_item->>'turno')::uuid, greatest(v_ingreso, DATE '2026-01-01'), '1111110', v_sistema);

        INSERT INTO hera_m2.saldo_ausencia (empleado_id, tipo_ausencia_id, periodo, dias_generados, dias_gozados,
                                            dias_disponibles, vigente_desde, creado_por)
        VALUES (v_empleado, '31000000-0000-0000-0000-000000000001', '2026-2027', 30, 0, 30, DATE '2026-01-01', v_sistema);

        -- Marcaciones de entrada y salida en los ultimos p_dias_marcacion dias habiles
        SELECT hora_entrada, hora_salida INTO v_hin, v_hout FROM hera_m2.turno WHERE turno_id = (v_item->>'turno')::uuid;
        FOR v_dia IN
            SELECT d::date FROM generate_series(v_fin - (p_dias_marcacion * 2), v_fin, interval '1 day') AS d
             WHERE extract(isodow FROM d) < 7
               AND d::date NOT IN (SELECT fecha FROM hera_m2.feriado f JOIN hera_m2.calendario_laboral c USING (calendario_id)
                                    WHERE c.empresa_id = (v_item->>'empresa')::uuid)
             ORDER BY d DESC LIMIT p_dias_marcacion
        LOOP
            INSERT INTO hera_m2.registro_marcacion (empleado_id, fecha_hora, tipo_movimiento, origen, sede_id, dentro_geocerca, creado_por)
            VALUES (v_empleado, (v_dia + v_hin + make_interval(mins => floor(random() * 12)::int - 4)) AT TIME ZONE 'America/Lima',
                    'ENTRADA', 'TERMINAL_SEDE', (v_item->>'sede')::uuid, true, v_sistema),
                   (v_empleado, (v_dia + v_hout + make_interval(mins => floor(random() * 15)::int)
                                 + CASE WHEN v_hout < v_hin THEN interval '1 day' ELSE interval '0' END) AT TIME ZONE 'America/Lima',
                    'SALIDA', 'TERMINAL_SEDE', (v_item->>'sede')::uuid, true, v_sistema);
        END LOOP;
    END LOOP;
    RAISE NOTICE 'M2: % colaboradores y % posiciones vacantes creados', p_cantidad, v_vacantes;
END $$;

-- =============================================================================
--  2. M3 — CONTRATO 1: REPLICA DEL DIRECTORIO ACTIVO DE M2 (idempotente)
--     Primero sin jefe y luego con la jefatura inmediata, para no depender del orden.
-- =============================================================================
CREATE OR REPLACE PROCEDURE hera_m3.sp_sincronizar_empleado_ref()
LANGUAGE plpgsql AS $$
BEGIN
    INSERT INTO hera_m3.empleado_ref
        (empleado_id, codigo_empleado, nombre_completo, puesto_id, departamento_id, empresa_id, jefe_empleado_id, fecha_ingreso, estado)
    SELECT v.empleado_id, v.codigo_planilla, v.nombres_completos, v.puesto_id, v.departamento_id,
           v.empresa_id, NULL, v.fecha_ingreso, 'ACTIVO'
      FROM hera_m2.v_empleado_activo v
    ON CONFLICT (empleado_id) DO UPDATE
       SET nombre_completo = EXCLUDED.nombre_completo,
           puesto_id       = EXCLUDED.puesto_id,
           departamento_id = EXCLUDED.departamento_id,
           estado          = 'ACTIVO',
           sincronizado_en = now();

    UPDATE hera_m3.empleado_ref r
       SET jefe_empleado_id = v.jefatura_empleado_id
      FROM hera_m2.v_empleado_activo v
     WHERE v.empleado_id = r.empleado_id
       AND r.jefe_empleado_id IS DISTINCT FROM v.jefatura_empleado_id;
END $$;

-- =============================================================================
--  3. M3 — CICLO DE EVALUACION DE 180 GRADOS CON RESULTADOS Y BRECHAS
-- =============================================================================
CREATE OR REPLACE PROCEDURE hera_m3.sp_poblar_ciclo_evaluacion(
    p_nombre     varchar,
    p_empresa_id uuid,
    p_apertura   date,
    p_cierre     date)
LANGUAGE plpgsql AS $$
DECLARE
    v_plantilla constant uuid := '70000000-0000-4000-8000-000000000001';   -- plantilla operativa congelada
    v_ciclo     uuid;
BEGIN
    INSERT INTO hera_m3.ciclo_evaluacion (plantilla_id, nombre, empresa_id, fecha_apertura, fecha_cierre)
    VALUES (v_plantilla, p_nombre, p_empresa_id, p_apertura, p_cierre)
    RETURNING ciclo_id INTO v_ciclo;

    -- Participantes: la antiguedad minima (3 meses) excluye a los ingresos recientes (RN-38)
    INSERT INTO hera_m3.participante_ciclo (ciclo_id, empleado_id, estado, motivo_exclusion)
    SELECT v_ciclo, r.empleado_id,
           CASE WHEN r.fecha_ingreso > p_apertura - interval '3 months' THEN 'EXCLUIDO' ELSE 'PARTICIPANTE' END::hera_m3.estado_participante,
           CASE WHEN r.fecha_ingreso > p_apertura - interval '3 months' THEN 'SIN_ANTIGUEDAD' END::hera_m3.motivo_exclusion
      FROM hera_m3.empleado_ref r
     WHERE r.estado = 'ACTIVO' AND r.empresa_id = p_empresa_id AND r.jefe_empleado_id IS NOT NULL;

    UPDATE hera_m3.ciclo_evaluacion SET estado = 'ABIERTO' WHERE ciclo_id = v_ciclo;

    -- Autoevaluacion y evaluacion del jefe inmediato
    INSERT INTO hera_m3.evaluacion (ciclo_id, evaluado_id, evaluador_id, tipo, estado)
    SELECT v_ciclo, p.empleado_id, x.evaluador, x.tipo::hera_m3.tipo_evaluacion, 'BORRADOR'
      FROM hera_m3.participante_ciclo p
      JOIN hera_m3.empleado_ref r ON r.empleado_id = p.empleado_id
     CROSS JOIN LATERAL (VALUES (p.empleado_id, 'AUTOEVALUACION'), (r.jefe_empleado_id, 'JEFE')) AS x(evaluador, tipo)
     WHERE p.ciclo_id = v_ciclo AND p.estado = 'PARTICIPANTE';

    -- Respuestas por cada competencia de la plantilla (la autoevaluacion suele ser algo mas alta)
    INSERT INTO hera_m3.respuesta_evaluacion (evaluacion_id, competencia_id, puntaje, comentario)
    SELECT e.evaluacion_id, cp.competencia_id,
           least(5, greatest(1, round(2.4 + random() * 2.4 + CASE e.tipo WHEN 'AUTOEVALUACION' THEN 0.4 ELSE 0 END)))::smallint,
           'Registrado por el procedimiento de poblacion'
      FROM hera_m3.evaluacion e
      JOIN hera_m3.criterio_plantilla cp ON cp.plantilla_id = v_plantilla
     WHERE e.ciclo_id = v_ciclo;

    UPDATE hera_m3.evaluacion SET estado = 'ENVIADA', enviada_en = p_cierre - 5 WHERE ciclo_id = v_ciclo;
    UPDATE hera_m3.ciclo_evaluacion SET estado = 'EN_CALIBRACION' WHERE ciclo_id = v_ciclo;

    -- Resultado ponderado: 60 % jefe y 40 % autoevaluacion
    INSERT INTO hera_m3.resultado_competencia (ciclo_id, empleado_id, competencia_id, puntaje_final, nivel_alcanzado, publicado)
    SELECT v_ciclo, e.evaluado_id, r.competencia_id,
           round(sum(r.puntaje * CASE e.tipo WHEN 'JEFE' THEN 0.6 ELSE 0.4 END), 2),
           round(sum(r.puntaje * CASE e.tipo WHEN 'JEFE' THEN 0.6 ELSE 0.4 END))::smallint, true
      FROM hera_m3.evaluacion e
      JOIN hera_m3.respuesta_evaluacion r ON r.evaluacion_id = e.evaluacion_id
     WHERE e.ciclo_id = v_ciclo
     GROUP BY e.evaluado_id, r.competencia_id;

    UPDATE hera_m3.ciclo_evaluacion SET estado = 'PUBLICADO', publicado_en = now() WHERE ciclo_id = v_ciclo;

    -- Brechas frente al perfil del puesto (hera_m3.puesto_competencia)
    INSERT INTO hera_m3.brecha_competencia (ciclo_id, empleado_id, competencia_id, nivel_requerido, nivel_alcanzado)
    SELECT v_ciclo, rc.empleado_id, rc.competencia_id, pc.nivel_requerido, rc.nivel_alcanzado
      FROM hera_m3.resultado_competencia rc
      JOIN hera_m3.empleado_ref er ON er.empleado_id = rc.empleado_id
      JOIN hera_m3.puesto_competencia pc ON pc.puesto_id = er.puesto_id AND pc.competencia_id = rc.competencia_id
     WHERE rc.ciclo_id = v_ciclo;

    RAISE NOTICE 'M3: ciclo "%" publicado', p_nombre;
END $$;

-- =============================================================================
--  4. M1 — RECLUTAMIENTO COMPLETO SOBRE LAS POSICIONES DISPONIBLES DE M2
--     Por cada posicion VACANTE o PRESUPUESTADA sin requisicion activa:
--     requisicion validada -> vacante publicada -> etapas y difusion -> candidatos
--     con consentimiento -> postulaciones con puntaje IA2 (trazado en hera_core)
--     -> entrevista y panel -> oferta dentro de la banda -> aprobaciones ->
--     aceptacion -> documentos verificados -> CONTRATADA (Contrato 4 hacia M2).
-- =============================================================================
CREATE OR REPLACE PROCEDURE hera_m1.sp_poblar_reclutamiento(
    p_candidatos_por_vacante integer DEFAULT 6,
    p_fecha_base             date    DEFAULT DATE '2026-11-02',
    p_semilla                double precision DEFAULT 0.17)
LANGUAGE plpgsql AS $$
DECLARE
    v_sistema    constant uuid := '00000000-0000-0000-0000-000000000001';
    v_especial   constant uuid := '00000000-0000-0000-0000-000000000004';      -- usuario de la especialista
    v_emp_esp    constant uuid := '51000000-0000-0000-0000-000000000003';      -- Carmen Ibanez (M2)
    v_gerente    constant uuid := '51000000-0000-0000-0000-000000000001';      -- Elena Vasquez (M2)
    v_clave      constant text := 'clave_de_demostracion_no_usar_en_produccion';
    v_nombres    text[] := ARRAY['Andrea','Bruno','Claudia','Daniel','Elsa','Fabian','Gisela','Hugo','Iris','Javier','Katia','Leonardo','Marisol','Nicolas','Olga','Patricio','Rocio','Sergio','Tania','Ulises'];
    v_apellidos  text[] := ARRAY['Quispe','Huaman','Mamani','Vasquez','Arroyo','Ibanez','Salinas','Moreno','Paredes','Valdivia','Leon','Cabrera','Ortiz','Ponce','Campos'];
    p            hera_m1.posicion_ref%ROWTYPE;
    v_req        uuid;
    v_vac        uuid;
    v_etapa      uuid;
    v_cand       uuid;
    v_post       uuid;
    v_ent        uuid;
    v_ofe        uuid;
    v_mejor      uuid;
    v_fuente     uuid;
    v_n          integer;
    v_doc        text;
    v_puntaje    numeric(5,2);
    v_vacantes   integer := 0;
    v_indet      boolean;
    j            integer;
BEGIN
    PERFORM setseed(p_semilla);
    CALL hera_m1.sp_sincronizar_posicion_ref();                 -- Contrato 3

    FOR p IN SELECT * FROM hera_m1.posicion_ref pr
              WHERE pr.estado IN ('VACANTE','PRESUPUESTADA') AND pr.jefe_empleado_id IS NOT NULL
                AND NOT EXISTS (SELECT 1 FROM hera_m1.oferta_laboral o
                                 WHERE o.posicion_id = pr.posicion_id AND o.estado NOT IN ('RECHAZADA','CADUCADA','ANULADA'))
              ORDER BY pr.codigo_posicion
    LOOP
        v_vacantes := v_vacantes + 1;

        INSERT INTO hera_m1.requisicion (puesto_id, departamento_id, jefe_solicitante_id, cantidad_posiciones, motivo, urgencia,
                                         justificacion, fecha_registro, fecha_requerida, estado, fecha_validacion, creado_por)
        VALUES (p.puesto_id, p.departamento_id, p.jefe_empleado_id, 1,
                (CASE WHEN p.estado = 'PRESUPUESTADA' THEN 'NUEVA' ELSE 'REEMPLAZO' END)::hera_m1.motivo_requisicion,
                (ARRAY['NORMAL','ALTA','CRITICA'])[1 + floor(random() * 3)::int]::hera_m1.urgencia_requisicion,
                'Cobertura de la posicion ' || p.codigo_posicion || ' (' || p.puesto_nombre || ').',
                p_fecha_base - 4, p_fecha_base + 30, 'EN_PROCESO', p_fecha_base - 3, v_especial)
        RETURNING requisicion_id INTO v_req;

        INSERT INTO hera_m1.vacante (requisicion_id, sede_id, titulo, descripcion, numero_plazas, formacion_minima,
                                     experiencia_anios, regimen, estado, fecha_publicacion, fecha_cierre, creado_por)
        VALUES (v_req, p.sede_id, initcap(p.puesto_nombre) || ' — ' || p.codigo_posicion,
                'Convocatoria para cubrir la posicion ' || p.codigo_posicion || '.', 1, 'Secundaria completa', 1,
                CASE WHEN p.puesto_codigo IN ('OPE-PROD','JEF-PROD') THEN 'AGRARIO' ELSE 'GENERAL' END::hera_m1.regimen_laboral,
                'PUBLICADA', p_fecha_base, p_fecha_base + 14, v_especial)
        RETURNING vacante_id INTO v_vac;

        INSERT INTO hera_m1.etapa_evaluacion (vacante_id, tipo, orden, rol_responsable, es_eliminatoria, puntaje_minimo, creado_por)
        VALUES (v_vac, 'FILTRO_DOCUMENTAL', 1, 'ESPECIALISTA_SELECCION', true, 60, v_especial),
               (v_vac, 'ENTREVISTA',        2, 'JEFE_AREA',              false, 70, v_especial);
        SELECT etapa_id INTO v_etapa FROM hera_m1.etapa_evaluacion WHERE vacante_id = v_vac AND orden = 2;

        INSERT INTO hera_m1.difusion_convocatoria (vacante_id, fuente_id, fecha_difusion, costo)
        SELECT v_vac, f.fuente_id, p_fecha_base, f.costo_publicacion
          FROM hera_m1.fuente_reclutamiento f WHERE f.tipo IN ('PORTAL_PROPIO','BOLSA_EXTERNA');

        -- Candidatos nuevos, consentimiento y postulacion con IA2
        v_mejor := NULL;
        FOR j IN 1 .. p_candidatos_por_vacante LOOP
            SELECT count(*) + 1 INTO v_n FROM hera_m1.candidato;
            v_doc := (72000000 + v_n)::text;
            INSERT INTO hera_m1.candidato (tipo_documento, numero_documento_cif, numero_documento_hash, nombres,
                                           apellido_paterno, apellido_materno, fecha_nacimiento, sexo, correo, telefono,
                                           ruta_cv, datos_extraidos, datos_confirmados_en, estado, creado_por)
            VALUES ('DNI', pgp_sym_encrypt(v_doc, v_clave), encode(digest(v_doc || 'sal_documento', 'sha256'), 'hex'),
                    v_nombres[1 + floor(random() * 20)::int], v_apellidos[1 + floor(random() * 15)::int],
                    v_apellidos[1 + floor(random() * 15)::int], DATE '1985-01-01' + floor(random() * 6500)::int,
                    CASE WHEN random() < 0.5 THEN 'F' ELSE 'M' END,
                    'postulante' || lpad(v_n::text, 5, '0') || '@correo.pe', '+519' || lpad((10000000 + v_n)::text, 8, '0'),
                    'cv/CAN-' || lpad(v_n::text, 6, '0') || '.pdf',
                    jsonb_build_object('formacion', 'Secundaria completa', 'experiencia_anios', floor(random() * 6)::int),
                    p_fecha_base + 1, 'EN_PROCESO', v_sistema)
            RETURNING candidato_id INTO v_cand;

            INSERT INTO hera_m1.consentimiento_datos (candidato_id, finalidad, version_texto, otorgado_en, vigente_hasta, creado_por)
            VALUES (v_cand, 'Evaluacion de la postulacion y banco de talento (Ley 29733).', 'v2026.1',
                    p_fecha_base + 1, p_fecha_base + 365, v_sistema);

            SELECT fuente_id INTO v_fuente FROM hera_m1.fuente_reclutamiento ORDER BY random() LIMIT 1;
            v_puntaje := round((35 + random() * 60)::numeric, 2);

            INSERT INTO hera_m1.postulacion (candidato_id, vacante_id, fuente_id, fecha_postulacion, creado_por)
            VALUES (v_cand, v_vac, v_fuente, p_fecha_base + 1 + floor(random() * 10)::int, v_sistema)
            RETURNING postulacion_id INTO v_post;

            INSERT INTO hera_core.decision_asistida (componente, proveedor, version_servicio, esquema, entidad, entidad_id,
                                                     entrada_resumen, resultado, decidido_por, decision, decidido_en)
            VALUES ('IA2', 'Motor-Compatibilidad-HERA', '1.0', 'hera_m1', 'postulacion', v_post,
                    jsonb_build_object('atributos_excluidos', jsonb_build_array('fecha_nacimiento','sexo')),
                    jsonb_build_object('puntaje', v_puntaje), v_especial, 'ACEPTADA', now());

            UPDATE hera_m1.postulacion
               SET puntaje_compatibilidad = v_puntaje,
                   decision_asistida_id   = (SELECT decision_id FROM hera_core.decision_asistida WHERE entidad_id = v_post),
                   estado = CASE WHEN v_puntaje < 50 THEN 'DESCARTADA' ELSE 'PRESELECCIONADA' END::hera_m1.estado_postulacion,
                   motivo_descarte = CASE WHEN v_puntaje < 50 THEN 'NO_CUMPLE_PERFIL' END::hera_m1.motivo_descarte
             WHERE postulacion_id = v_post;
        END LOOP;

        UPDATE hera_m1.candidato c SET estado = 'BANCO_TALENTO'
          FROM hera_m1.postulacion x WHERE x.candidato_id = c.candidato_id AND x.vacante_id = v_vac AND x.estado = 'DESCARTADA';
        UPDATE hera_m1.vacante SET estado = 'EN_EVALUACION' WHERE vacante_id = v_vac;
        UPDATE hera_m1.postulacion SET estado = 'EN_EVALUACION' WHERE vacante_id = v_vac AND estado = 'PRESELECCIONADA';

        -- El mejor puntaje pasa a entrevista con el jefe de la posicion y la especialista
        SELECT postulacion_id INTO v_mejor FROM hera_m1.postulacion
         WHERE vacante_id = v_vac AND estado = 'EN_EVALUACION' ORDER BY puntaje_compatibilidad DESC LIMIT 1;
        CONTINUE WHEN v_mejor IS NULL;

        INSERT INTO hera_m1.entrevista (postulacion_id, etapa_id, fecha_programada, modalidad, lugar_o_enlace, creado_por)
        VALUES (v_mejor, v_etapa, (p_fecha_base + 16) + TIME '10:00', 'PRESENCIAL', 'Oficina de Recursos Humanos de la sede', v_especial)
        RETURNING entrevista_id INTO v_ent;

        INSERT INTO hera_m1.panel_evaluador (entrevista_id, empleado_id, es_responsable, puntaje, recomienda, enviada_en, creado_por)
        VALUES (v_ent, p.jefe_empleado_id, true,  round((76 + random() * 20)::numeric, 2), true, (p_fecha_base + 16) + TIME '11:00', v_especial),
               (v_ent, v_emp_esp,          false, round((72 + random() * 20)::numeric, 2), true, (p_fecha_base + 16) + TIME '11:15', v_especial);

        UPDATE hera_m1.postulacion SET estado = 'FINALISTA' WHERE postulacion_id = v_mejor;

        -- Oferta dentro de la banda (o un monto de referencia si el puesto no tiene banda), aprobacion en dos niveles
        v_indet := random() < 0.5;
        INSERT INTO hera_m1.oferta_laboral (postulacion_id, posicion_id, remuneracion_ofrecida, fecha_inicio_prevista,
                                            tipo_contrato, duracion_meses, jornada_horas_semana, vence_en, creado_por)
        VALUES (v_mejor, p.posicion_id, COALESCE(round(p.banda_minimo * 1.08, 2), 1500), p_fecha_base + 29,
                CASE WHEN v_indet THEN 'INDETERMINADO' ELSE 'SUJETO_A_MODALIDAD' END::hera_m1.tipo_contrato_oferta,
                CASE WHEN v_indet THEN NULL ELSE 6 END, 48, (p_fecha_base + 22) + TIME '23:59', v_especial)
        RETURNING oferta_id INTO v_ofe;

        INSERT INTO hera_m1.aprobacion_oferta (oferta_id, nivel_aprobacion, empleado_id, decision, fecha_decision)
        VALUES (v_ofe, 1, p.jefe_empleado_id, 'APROBADA', (p_fecha_base + 18) + TIME '09:00'),
               (v_ofe, 2, v_gerente,          'APROBADA', (p_fecha_base + 18) + TIME '16:00');

        UPDATE hera_m1.oferta_laboral SET estado = 'APROBADA' WHERE oferta_id = v_ofe;
        UPDATE hera_m1.oferta_laboral SET estado = 'ENVIADA'  WHERE oferta_id = v_ofe;
        UPDATE hera_m1.oferta_laboral SET estado = 'ACEPTADA', fecha_respuesta = (p_fecha_base + 20) + TIME '18:00' WHERE oferta_id = v_ofe;

        INSERT INTO hera_m1.documento_ingreso (oferta_id, tipo_documento, es_obligatorio, ruta_archivo, estado, fecha_carga, creado_por)
        SELECT v_ofe, t.tipo, t.obl, 'ingreso/' || v_ofe || '/' || lower(t.tipo) || '.pdf', 'CARGADO', (p_fecha_base + 21) + TIME '19:00', v_sistema
          FROM (VALUES ('DNI', true), ('ANTECEDENTES', true), ('DECLARACION_JURADA', true), ('CUENTA_SUELDO', false)) AS t(tipo, obl);

        -- Al verificar el ultimo obligatorio: CONTRATADA y evento CONTRATACION_FINALIZADA
        UPDATE hera_m1.documento_ingreso SET estado = 'VERIFICADO' WHERE oferta_id = v_ofe AND es_obligatorio;
    END LOOP;

    -- Contrato 4: M1 -> hera_core -> M2, acuse y replica actualizada
    CALL hera_m1.sp_publicar_eventos();
    CALL hera_core.sp_entregar_contrataciones_m2();
    CALL hera_m1.sp_registrar_acuse_contratacion();
    CALL hera_m1.sp_sincronizar_posicion_ref();

    RAISE NOTICE 'M1: % procesos de seleccion completos (% candidatos por vacante)', v_vacantes, p_candidatos_por_vacante;
END $$;

-- =============================================================================
--  5. ORQUESTADOR (hera_core)
-- =============================================================================
CREATE OR REPLACE PROCEDURE hera_core.sp_poblar_hera(
    p_empleados              integer DEFAULT 200,
    p_dias_marcacion         integer DEFAULT 10,
    p_candidatos_por_vacante integer DEFAULT 6)
LANGUAGE plpgsql AS $$
DECLARE
    v_ronda integer;
    r       record;
BEGIN
    SELECT count(*) + 1 INTO v_ronda FROM hera_m3.ciclo_evaluacion WHERE nombre LIKE 'Ciclo poblado%';

    CALL hera_m2.sp_poblar_personal(p_empleados, p_dias_marcacion, 0.42 + v_ronda / 100.0);   -- M2
    CALL hera_m3.sp_sincronizar_empleado_ref();                                               -- Contrato 1
    CALL hera_m3.sp_poblar_ciclo_evaluacion('Ciclo poblado ' || v_ronda || ' - Norandina Agro',
                                            '40000000-0000-0000-0000-000000000001',
                                            DATE '2026-10-01', DATE '2026-11-30');            -- M3
    CALL hera_m1.sp_poblar_reclutamiento(p_candidatos_por_vacante, DATE '2026-11-02',
                                         0.17 + v_ronda / 100.0);                             -- M1 + Contrato 3 y 4
    CALL hera_m3.sp_sincronizar_empleado_ref();                                               -- los contratados llegan a M3

    FOR r IN
        SELECT * FROM (VALUES
            ('hera_m2.empleado',             (SELECT count(*) FROM hera_m2.empleado)),
            ('hera_m2.contrato',             (SELECT count(*) FROM hera_m2.contrato)),
            ('hera_m2.registro_marcacion',   (SELECT count(*) FROM hera_m2.registro_marcacion)),
            ('hera_m3.empleado_ref',         (SELECT count(*) FROM hera_m3.empleado_ref)),
            ('hera_m3.evaluacion',           (SELECT count(*) FROM hera_m3.evaluacion)),
            ('hera_m3.respuesta_evaluacion', (SELECT count(*) FROM hera_m3.respuesta_evaluacion)),
            ('hera_m3.brecha_competencia',   (SELECT count(*) FROM hera_m3.brecha_competencia)),
            ('hera_m1.vacante',              (SELECT count(*) FROM hera_m1.vacante)),
            ('hera_m1.candidato',            (SELECT count(*) FROM hera_m1.candidato)),
            ('hera_m1.postulacion',          (SELECT count(*) FROM hera_m1.postulacion)),
            ('hera_m1.oferta_laboral',       (SELECT count(*) FROM hera_m1.oferta_laboral)),
            ('hera_core.evento_integracion', (SELECT count(*) FROM hera_core.evento_integracion))) AS t(tabla, filas)
    LOOP
        RAISE NOTICE '%: % filas', rpad(r.tabla, 30), r.filas;
    END LOOP;
END $$;

COMMENT ON PROCEDURE hera_core.sp_poblar_hera(integer, integer, integer) IS
    'Orquestador de poblacion: M2 personal -> Contrato 1 -> M3 ciclo -> M1 reclutamiento (Contratos 3 y 4) -> Contrato 1.';
