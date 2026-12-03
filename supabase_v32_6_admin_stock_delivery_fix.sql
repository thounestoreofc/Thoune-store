-- GUMBO STORE V32.6 — correção segura do botão Fora de estoque e registro de entrega.
-- Requer a função public.is_admin() e as tabelas/colunas da estrutura V32.
-- Não remove dados, produtos, pedidos, pagamentos, comprovantes ou avaliações.

BEGIN;

DO $precheck$
BEGIN
  IF to_regclass('public.products') IS NULL THEN
    RAISE EXCEPTION 'Tabela public.products não encontrada. Nenhuma alteração aplicada.';
  END IF;
  IF to_regclass('public.orders') IS NULL THEN
    RAISE EXCEPTION 'Tabela public.orders não encontrada. Nenhuma alteração aplicada.';
  END IF;
  IF to_regclass('public.store_settings') IS NULL THEN
    RAISE EXCEPTION 'Tabela public.store_settings não encontrada. Nenhuma alteração aplicada.';
  END IF;
  IF to_regprocedure('public.is_admin()') IS NULL THEN
    RAISE EXCEPTION 'Função public.is_admin() não encontrada. Nenhuma alteração aplicada.';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='products' AND column_name='out_of_stock'
  ) THEN
    ALTER TABLE public.products ADD COLUMN out_of_stock boolean NOT NULL DEFAULT false;
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='orders' AND column_name='delivered_at'
  ) THEN
    RAISE EXCEPTION 'Coluna orders.delivered_at não encontrada. Revise a versão do banco antes de continuar.';
  END IF;
  IF EXISTS (
    SELECT required.column_name
    FROM (VALUES ('pix_key'), ('delivery_bot_username'), ('delivery_bot_url'), ('join_open'), ('updated_at')) AS required(column_name)
    WHERE NOT EXISTS (
      SELECT 1 FROM information_schema.columns c
      WHERE c.table_schema='public' AND c.table_name='store_settings' AND c.column_name=required.column_name
    )
  ) THEN
    RAISE EXCEPTION 'A tabela store_settings não possui todas as colunas necessárias para as configurações de entrega.';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='products' AND column_name='updated_at'
  ) THEN
    RAISE EXCEPTION 'Coluna products.updated_at não encontrada. Revise a versão do banco antes de continuar.';
  END IF;
END
$precheck$;

ALTER TABLE public.products ADD COLUMN IF NOT EXISTS out_of_stock boolean NOT NULL DEFAULT false;
ALTER TABLE public.store_settings ADD COLUMN IF NOT EXISTS mm2_server_url text;

-- Atualiza disponibilidade por RPC administrativa para não depender de uma política
-- UPDATE permissiva/antiga em products. A função nunca pode ser chamada por visitante.
CREATE OR REPLACE FUNCTION public.admin_set_product_out_of_stock(
  p_product_id uuid,
  p_out_of_stock boolean
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_value boolean;
BEGIN
  IF NOT coalesce(public.is_admin(), false) THEN
    RAISE EXCEPTION 'Acesso negado: somente administradores podem alterar a disponibilidade.';
  END IF;
  IF p_product_id IS NULL OR p_out_of_stock IS NULL THEN
    RAISE EXCEPTION 'Produto ou disponibilidade inválida.';
  END IF;

  UPDATE public.products
  SET out_of_stock = p_out_of_stock,
      updated_at = now()
  WHERE id = p_product_id
  RETURNING out_of_stock INTO v_value;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('success', false, 'message', 'Produto não encontrado.');
  END IF;

  RETURN jsonb_build_object('success', true, 'out_of_stock', v_value);
END;
$$;
REVOKE ALL ON FUNCTION public.admin_set_product_out_of_stock(uuid, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_set_product_out_of_stock(uuid, boolean) TO authenticated;


-- Salva as configurações de entrega por RPC administrativa, incluindo o servidor MM2.
CREATE OR REPLACE FUNCTION public.admin_save_delivery_settings(
  p_pix_key text,
  p_delivery_bot_username text,
  p_delivery_bot_url text,
  p_mm2_server_url text,
  p_join_open boolean
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT coalesce(public.is_admin(), false) THEN
    RAISE EXCEPTION 'Acesso negado: somente administradores podem alterar as configurações de entrega.';
  END IF;

  UPDATE public.store_settings
  SET pix_key = nullif(btrim(coalesce(p_pix_key, '')), ''),
      delivery_bot_username = nullif(btrim(coalesce(p_delivery_bot_username, '')), ''),
      delivery_bot_url = nullif(btrim(coalesce(p_delivery_bot_url, '')), ''),
      mm2_server_url = nullif(btrim(coalesce(p_mm2_server_url, '')), ''),
      join_open = coalesce(p_join_open, join_open),
      updated_at = now()
  WHERE id = 1;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Registro principal de store_settings (id = 1) não encontrado.';
  END IF;

  RETURN jsonb_build_object('success', true);
END;
$$;
REVOKE ALL ON FUNCTION public.admin_save_delivery_settings(text, text, text, text, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_save_delivery_settings(text, text, text, text, boolean) TO authenticated;

-- Registra a entrega via RPC administrativa. A função exige pagamento confirmado
-- e evita falhas causadas por políticas RLS antigas em UPDATE direto de orders.
CREATE OR REPLACE FUNCTION public.admin_mark_order_delivered(p_order_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_customer_id uuid;
  v_status text;
BEGIN
  IF NOT coalesce(public.is_admin(), false) THEN
    RAISE EXCEPTION 'Acesso negado: somente administradores podem registrar entregas.';
  END IF;
  IF p_order_id IS NULL THEN
    RAISE EXCEPTION 'Pedido não informado.';
  END IF;

  UPDATE public.orders o
  SET status = 'delivered',
      delivered_at = coalesce(o.delivered_at, now()),
      updated_at = now()
  WHERE o.id = p_order_id
    AND o.status IN ('awaiting_delivery', 'payment_confirmed')
    AND EXISTS (
      SELECT 1 FROM public.payments p
      WHERE p.order_id = o.id AND p.status = 'confirmed'
    )
  RETURNING o.customer_id, o.status INTO v_customer_id, v_status;

  IF NOT FOUND THEN
    RETURN jsonb_build_object(
      'success', false,
      'message', 'Pedido não encontrado, já concluído ou sem pagamento confirmado.'
    );
  END IF;

  RETURN jsonb_build_object(
    'success', true,
    'status', v_status,
    'customer_id', v_customer_id
  );
END;
$$;
REVOKE ALL ON FUNCTION public.admin_mark_order_delivered(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_mark_order_delivered(uuid) TO authenticated;

COMMIT;

-- Conferência das RPCs instaladas (não altera dados).
SELECT p.oid::regprocedure AS funcao, p.prosecdef AS security_definer
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public'
  AND p.proname IN ('admin_set_product_out_of_stock', 'admin_mark_order_delivered', 'admin_save_delivery_settings')
ORDER BY p.proname;
