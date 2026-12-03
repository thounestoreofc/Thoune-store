-- GUMBO STORE V32.3 — Murder Mystery 2 + link de servidor protegido
-- Pré-requisito: executar a migração de segurança V32 que cria orders.guest_access_token.
-- Execute após o backup e a auditoria somente leitura. Pode ser reexecutado.
BEGIN;

ALTER TABLE public.products
  ALTER COLUMN game SET DEFAULT 'ftf';

UPDATE public.products
SET game = CASE
  WHEN lower(btrim(game)) IN ('mm2', 'murder mystery 2') THEN 'mm2'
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
      CHECK (game IN ('ftf','mm2')) NOT VALID;
  END IF;
END $$;
ALTER TABLE public.products
  VALIDATE CONSTRAINT products_game_allowed_check;

ALTER TABLE public.store_settings
  ADD COLUMN IF NOT EXISTS mm2_server_url text;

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

  IF v_status NOT IN ('payment_confirmed', 'awaiting_delivery', 'delivered') THEN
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
