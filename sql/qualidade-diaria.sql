-- Auditoria SP2: indicadores de destino pela última consolidação disponível.
-- Instalação somente de função de leitura. Não altera dados operacionais.
BEGIN;
CREATE OR REPLACE FUNCTION public.sp2_painel_qualidade_dia(p_dia date, p_turno text)
RETURNS TABLE (
  disponivel boolean,
  avaliados bigint,
  divergencias_detectadas bigint,
  divergencias_abertas bigint
)
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path TO pg_catalog, public, pg_temp
AS $$
DECLARE
  inicio timestamp;
  fim timestamp;
BEGIN
  IF auth.uid() IS DISTINCT FROM 'c70d6249-8f22-4d24-8967-16b7fb9c63db'::uuid THEN
    RAISE EXCEPTION 'Acesso não autorizado' USING ERRCODE = '42501';
  END IF;
  IF p_dia IS NULL OR p_turno IS NULL OR p_turno NOT IN ('GERAL','T1','T2','T3') THEN
    RAISE EXCEPTION 'Data ou turno inválido';
  END IF;
  IF p_dia > ((now() AT TIME ZONE 'America/Sao_Paulo') - interval '6 hours')::date
     OR NOT EXISTS (
       SELECT 1 FROM public.sp2_controle_retencao c
       WHERE c.id=1 AND p_dia >= c.data_minima_recalculo
     ) THEN
    RETURN QUERY SELECT false, NULL::bigint, NULL::bigint, NULL::bigint;
    RETURN;
  END IF;
  inicio := p_dia + CASE p_turno
    WHEN 'T2' THEN interval '14 hours'
    WHEN 'T3' THEN interval '22 hours'
    ELSE interval '6 hours' END;
  fim := p_dia + CASE p_turno
    WHEN 'T1' THEN interval '14 hours'
    WHEN 'T2' THEN interval '22 hours'
    ELSE interval '30 hours' END;
  RETURN QUERY
  SELECT true,
    count(DISTINCT v.awb),
    count(DISTINCT v.awb) FILTER (WHERE v.situacao='DIVERGENTE'),
    count(DISTINCT v.awb) FILTER (
      WHERE v.situacao='DIVERGENTE'
        AND v.situacao_final IN ('DIVERGENTE','LOCALIZADO')
    )
  FROM public.sp2_auditoria_integrada v
  WHERE v.data_consolidacao >= inicio AND v.data_consolidacao < fim
    AND v.situacao IN ('CORRETO','DIVERGENTE');
END;
$$;
REVOKE ALL ON FUNCTION public.sp2_painel_qualidade_dia(date,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.sp2_painel_qualidade_dia(date,text) TO authenticated;
COMMIT;

-- Teste somente de leitura como administrador, sem persistir a identidade.
BEGIN;
SET LOCAL "request.jwt.claim.sub" = 'c70d6249-8f22-4d24-8967-16b7fb9c63db';
SELECT * FROM public.sp2_painel_qualidade_dia(DATE '2026-12-05','GERAL');
ROLLBACK;