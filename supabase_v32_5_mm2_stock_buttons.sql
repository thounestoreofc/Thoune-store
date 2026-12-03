-- GUMBO STORE V32.5 — suporte do catálogo MM2 e do botão Fora de estoque.
-- Migração aditiva e reexecutável: não remove nem altera pedidos, pagamentos ou produtos existentes.
-- Pré-requisito: a migração V32 de segurança já deve ter sido executada
-- (orders.guest_access_token precisa existir para liberar o link privado MM2).
-- Faça backup e execute no SQL Editor do projeto Supabase conectado à loja.

BEGIN;

-- 1) Garante as colunas usadas pelo cadastro e pelo controle de disponibilidade.
ALTER TABLE public.products
  ADD COLUMN IF NOT EXISTS game text NOT NULL DEFAULT 'ftf';

ALTER TABLE public.products
  ADD COLUMN IF NOT EXISTS out_of_stock boolean NOT NULL DEFAULT false;

-- Mantém itens antigos no FTF e normaliza os valores conhecidos.
UPDATE public.products
SET game = CASE
  WHEN lower(btrim(coalesce(game, ''))) IN ('mm2', 'murder mystery 2') THEN 'mm2'
  ELSE 'ftf'
END
WHERE game IS NULL
   OR btrim(game) = ''
   OR game <> lower(btrim(game))
   OR lower(btrim(game)) NOT IN ('ftf', 'mm2');

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.products'::regclass
      AND conname = 'products_game_allowed_check'
  ) THEN
    ALTER TABLE public.products
      ADD CONSTRAINT products_game_allowed_check
      CHECK (game IN ('ftf', 'mm2')) NOT VALID;
  END IF;
END $$;

ALTER TABLE public.products
  VALIDATE CONSTRAINT products_game_allowed_check;

CREATE INDEX IF NOT EXISTS products_game_active_stock_sort_idx
  ON public.products (game, active, out_of_stock, sort_order);

-- 2) Campo privado de configuração do link MM2.
ALTER TABLE public.store_settings
  ADD COLUMN IF NOT EXISTS mm2_server_url text;

-- 3) Impede aplicar o RPC se a migração de segurança V32 ainda não foi executada.
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'orders'
      AND column_name = 'guest_access_token'
  ) THEN
    RAISE EXCEPTION 'Pré-requisito ausente: execute primeiro a migração V32 de segurança após auditoria e backup. Nenhuma alteração foi confirmada.';
  END IF;
END $$;

-- 4) Libera o link do servidor apenas para o pedido correto, com token válido,
-- pagamento confirmado e pelo menos um item MM2.
CREATE OR REPLACE FUNCTION public.get_guest_order_delivery_link(
  p_order_id uuid,
  p_access_token uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_status text;
  v_url text;
BEGIN
  IF p_order_id IS NULL OR p_access_token IS NULL THEN
    RETURN jsonb_build_object('success', false, 'message', 'Credencial do pedido inválida.');
  END IF;

  SELECT o.status
    INTO v_status
  FROM public.orders o
  WHERE o.id = p_order_id
    AND o.guest_access_token = p_access_token;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('success', false, 'message', 'Pedido não encontrado.');
  END IF;

  IF v_status NOT IN ('payment_confirmed', 'awaiting_delivery', 'delivered')
     OR NOT EXISTS (
       SELECT 1 FROM public.payments p
       WHERE p.order_id = p_order_id AND p.status = 'confirmed'
     ) THEN
    RETURN jsonb_build_object('success', false, 'message', 'O pagamento ainda não foi confirmado.');
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.order_items oi
    JOIN public.products p ON p.id = oi.product_id
    WHERE oi.order_id = p_order_id
      AND p.game = 'mm2'
  ) THEN
    RETURN jsonb_build_object('success', false, 'message', 'Este pedido não contém itens de Murder Mystery 2.');
  END IF;

  SELECT ss.mm2_server_url
    INTO v_url
  FROM public.store_settings ss
  WHERE ss.id = 1;

  IF v_url IS NULL OR btrim(v_url) = '' THEN
    RETURN jsonb_build_object('success', false, 'message', 'O link do servidor MM2 ainda não foi configurado pela loja.');
  END IF;

  RETURN jsonb_build_object('success', true, 'url', v_url);
END;
$$;

REVOKE ALL ON FUNCTION public.get_guest_order_delivery_link(uuid, uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_guest_order_delivery_link(uuid, uuid) TO anon, authenticated;

COMMIT;
