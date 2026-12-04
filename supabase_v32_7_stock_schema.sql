-- GUMBO STORE V32.7 — Parte 1/3: estrutura de estoque, reservas e RPCs administrativas.
-- Execute primeiro. Faça backup do Supabase antes da migração.
-- A primeira execução zera o estoque físico de todos os produtos existentes, conforme solicitado.
-- Reexecuções NÃO zeram o estoque novamente.

BEGIN;

DO $precheck$
BEGIN
  IF to_regclass('public.products') IS NULL THEN RAISE EXCEPTION 'Tabela public.products não encontrada.'; END IF;
  IF to_regclass('public.orders') IS NULL THEN RAISE EXCEPTION 'Tabela public.orders não encontrada.'; END IF;
  IF to_regclass('public.order_items') IS NULL THEN RAISE EXCEPTION 'Tabela public.order_items não encontrada.'; END IF;
  IF to_regclass('public.payments') IS NULL THEN RAISE EXCEPTION 'Tabela public.payments não encontrada.'; END IF;
  IF to_regprocedure('public.is_admin()') IS NULL THEN RAISE EXCEPTION 'Função public.is_admin() não encontrada.'; END IF;
  IF to_regclass('public.store_settings') IS NULL THEN RAISE EXCEPTION 'Tabela public.store_settings não encontrada.'; END IF;
  IF EXISTS (SELECT required.column_name FROM (VALUES ('stock'),('active'),('name'),('updated_at'),('out_of_stock'),('game')) AS required(column_name) WHERE NOT EXISTS (SELECT 1 FROM information_schema.columns c WHERE c.table_schema='public' AND c.table_name='products' AND c.column_name=required.column_name)) THEN RAISE EXCEPTION 'A tabela products não contém as colunas necessárias ao estoque V32.7.'; END IF;
  IF EXISTS (
    SELECT required.column_name FROM (VALUES ('pix_key'),('delivery_bot_username'),('delivery_bot_url'),('join_open'),('updated_at')) AS required(column_name)
    WHERE NOT EXISTS (SELECT 1 FROM information_schema.columns c WHERE c.table_schema='public' AND c.table_name='store_settings' AND c.column_name=required.column_name)
  ) THEN RAISE EXCEPTION 'store_settings não possui as colunas esperadas pela configuração de entrega V32.6.'; END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='order_items' AND column_name='quantity') THEN RAISE EXCEPTION 'Coluna order_items.quantity não encontrada.'; END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='order_items' AND column_name='product_id') THEN RAISE EXCEPTION 'Coluna order_items.product_id não encontrada.'; END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='order_items' AND column_name='order_id') THEN RAISE EXCEPTION 'Coluna order_items.order_id não encontrada.'; END IF;
END
$precheck$;

-- Marcador privado para que a inicialização em zero aconteça apenas uma vez.
CREATE TABLE IF NOT EXISTS public.gumbo_stock_migration_state (
  migration_key text PRIMARY KEY,
  applied_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.gumbo_stock_migration_state ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.gumbo_stock_migration_state FROM PUBLIC, anon, authenticated;

ALTER TABLE public.products
  ALTER COLUMN stock SET DEFAULT 0,
  ADD COLUMN IF NOT EXISTS stock_reserved integer NOT NULL DEFAULT 0;
ALTER TABLE public.store_settings ADD COLUMN IF NOT EXISTS mm2_server_url text;

DO $initialize_stock$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.gumbo_stock_migration_state
    WHERE migration_key = 'v32_7_initial_zero_stock'
  ) THEN
    UPDATE public.products SET stock = 0, stock_reserved = 0;
    INSERT INTO public.gumbo_stock_migration_state(migration_key)
    VALUES ('v32_7_initial_zero_stock') ON CONFLICT DO NOTHING;
  END IF;
END
$initialize_stock$;

UPDATE public.products SET stock = 0 WHERE stock IS NULL OR stock < 0;
UPDATE public.products SET stock_reserved = 0 WHERE stock_reserved IS NULL OR stock_reserved < 0;
ALTER TABLE public.products ALTER COLUMN stock SET NOT NULL;
ALTER TABLE public.products ALTER COLUMN stock_reserved SET NOT NULL;

DO $constraints$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.products'::regclass AND conname='gumbo_products_stock_nonnegative') THEN
    ALTER TABLE public.products ADD CONSTRAINT gumbo_products_stock_nonnegative CHECK (stock >= 0) NOT VALID;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.products'::regclass AND conname='gumbo_products_stock_reserved_nonnegative') THEN
    ALTER TABLE public.products ADD CONSTRAINT gumbo_products_stock_reserved_nonnegative CHECK (stock_reserved >= 0) NOT VALID;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.products'::regclass AND conname='gumbo_products_stock_reserved_lte_stock') THEN
    ALTER TABLE public.products ADD CONSTRAINT gumbo_products_stock_reserved_lte_stock CHECK (stock_reserved <= stock) NOT VALID;
  END IF;
END
$constraints$;
ALTER TABLE public.products VALIDATE CONSTRAINT gumbo_products_stock_nonnegative;
ALTER TABLE public.products VALIDATE CONSTRAINT gumbo_products_stock_reserved_nonnegative;
ALTER TABLE public.products VALIDATE CONSTRAINT gumbo_products_stock_reserved_lte_stock;

CREATE TABLE IF NOT EXISTS public.product_stock_reservations (
  order_id uuid NOT NULL,
  product_id uuid NOT NULL,
  quantity integer NOT NULL CHECK (quantity > 0),
  status text NOT NULL DEFAULT 'reserved' CHECK (status IN ('reserved','consumed','released')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (order_id, product_id)
);
ALTER TABLE public.product_stock_reservations ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.product_stock_reservations FROM PUBLIC, anon, authenticated;
CREATE INDEX IF NOT EXISTS product_stock_reservations_product_status_idx
  ON public.product_stock_reservations(product_id, status);

CREATE TABLE IF NOT EXISTS public.product_stock_movements (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  order_id uuid NOT NULL,
  product_id uuid NOT NULL,
  quantity integer NOT NULL CHECK (quantity > 0),
  movement_type text NOT NULL CHECK (movement_type IN ('delivery')),
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(order_id, product_id, movement_type)
);
ALTER TABLE public.product_stock_movements ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.product_stock_movements FROM PUBLIC, anon, authenticated;

-- Toda inserção de item de pedido reserva estoque dentro da mesma transação.
-- O lock da linha do produto serializa compras simultâneas, inclusive entre jogos.
CREATE OR REPLACE FUNCTION public.gumbo_reserve_product_stock_on_order_item()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_stock integer;
  v_reserved integer;
  v_active boolean;
  v_out_of_stock boolean;
  v_name text;
  v_game text;
BEGIN
  IF NEW.order_id IS NULL OR NEW.product_id IS NULL OR NEW.quantity IS NULL OR NEW.quantity <= 0 THEN
    RAISE EXCEPTION 'Produto ou quantidade inválida para reserva de estoque.';
  END IF;

  SELECT p.stock, p.stock_reserved, p.active, coalesce(p.out_of_stock,false), p.name, coalesce(p.game,'ftf')
    INTO v_stock, v_reserved, v_active, v_out_of_stock, v_name, v_game
  FROM public.products p
  WHERE p.id = NEW.product_id
  FOR UPDATE;

  IF NOT FOUND OR v_active IS DISTINCT FROM true OR v_out_of_stock THEN
    RAISE EXCEPTION 'Produto não encontrado ou indisponível.';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.order_items oi
    JOIN public.products existing_product ON existing_product.id = oi.product_id
    WHERE oi.order_id = NEW.order_id
      AND oi.product_id <> NEW.product_id
      AND coalesce(existing_product.game,'ftf') <> v_game
  ) THEN
    RAISE EXCEPTION 'Um pedido não pode misturar produtos de Flee the Facility e Murder Mystery 2.';
  END IF;
  IF v_stock - v_reserved < NEW.quantity THEN
    RAISE EXCEPTION 'Estoque insuficiente para: % (disponível: %).', v_name, greatest(v_stock-v_reserved,0);
  END IF;

  UPDATE public.products
  SET stock_reserved = stock_reserved + NEW.quantity,
      updated_at = now()
  WHERE id = NEW.product_id;

  INSERT INTO public.product_stock_reservations(order_id, product_id, quantity, status)
  VALUES (NEW.order_id, NEW.product_id, NEW.quantity, 'reserved')
  ON CONFLICT (order_id, product_id) DO UPDATE
    SET quantity = product_stock_reservations.quantity + EXCLUDED.quantity,
        updated_at = now()
    WHERE public.product_stock_reservations.status = 'reserved';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'A reserva deste pedido já foi encerrada; não é possível adicionar itens.';
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.gumbo_reserve_product_stock_on_order_item() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS gumbo_reserve_stock_after_order_item_insert ON public.order_items;
CREATE TRIGGER gumbo_reserve_stock_after_order_item_insert
AFTER INSERT ON public.order_items
FOR EACH ROW EXECUTE FUNCTION public.gumbo_reserve_product_stock_on_order_item();

-- O valor recebido pelo painel representa unidades DISPONÍVEIS para novas compras.
-- O total físico inclui também as unidades já reservadas por pedidos em andamento.
CREATE OR REPLACE FUNCTION public.admin_set_product_stock(p_product_id uuid, p_stock integer)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_reserved integer;
  v_total bigint;
BEGIN
  IF NOT coalesce(public.is_admin(), false) THEN RAISE EXCEPTION 'Acesso negado: somente administradores podem alterar estoque.'; END IF;
  IF p_product_id IS NULL OR p_stock IS NULL OR p_stock < 0 THEN RAISE EXCEPTION 'Produto ou quantidade de estoque inválida.'; END IF;

  SELECT stock_reserved INTO v_reserved FROM public.products WHERE id = p_product_id FOR UPDATE;
  IF NOT FOUND THEN RETURN jsonb_build_object('success',false,'message','Produto não encontrado.'); END IF;
  v_total := p_stock::bigint + v_reserved::bigint;
  IF v_total > 2147483647 THEN RAISE EXCEPTION 'Quantidade de estoque excede o limite permitido.'; END IF;

  UPDATE public.products
  SET stock = v_total::integer,
      updated_at = now()
  WHERE id = p_product_id;

  RETURN jsonb_build_object('success',true,'stock',v_total,'stock_reserved',v_reserved,'available_stock',p_stock);
END;
$$;
REVOKE ALL ON FUNCTION public.admin_set_product_stock(uuid,integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_set_product_stock(uuid,integer) TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_set_product_out_of_stock(p_product_id uuid, p_out_of_stock boolean)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_stock integer;
  v_reserved integer;
BEGIN
  IF NOT coalesce(public.is_admin(), false) THEN RAISE EXCEPTION 'Acesso negado: somente administradores podem alterar disponibilidade.'; END IF;
  IF p_product_id IS NULL OR p_out_of_stock IS NULL THEN RAISE EXCEPTION 'Produto ou disponibilidade inválida.'; END IF;

  SELECT stock, stock_reserved INTO v_stock, v_reserved
  FROM public.products WHERE id = p_product_id FOR UPDATE;
  IF NOT FOUND THEN RETURN jsonb_build_object('success',false,'message','Produto não encontrado.'); END IF;
  IF NOT p_out_of_stock AND v_stock <= v_reserved THEN
    RETURN jsonb_build_object('success',false,'message','Reponha o estoque antes de marcar este produto como disponível.');
  END IF;

  UPDATE public.products SET out_of_stock = p_out_of_stock, updated_at = now() WHERE id = p_product_id;
  RETURN jsonb_build_object('success',true,'out_of_stock',p_out_of_stock,'available_stock',greatest(v_stock-v_reserved,0));
END;
$$;
REVOKE ALL ON FUNCTION public.admin_set_product_out_of_stock(uuid,boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_set_product_out_of_stock(uuid,boolean) TO authenticated;


-- Mantém a gravação administrativa das configurações de entrega da V32.6.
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
  IF NOT FOUND THEN RAISE EXCEPTION 'Registro principal de store_settings (id = 1) não encontrado.'; END IF;
  RETURN jsonb_build_object('success', true);
END;
$$;
REVOKE ALL ON FUNCTION public.admin_save_delivery_settings(text,text,text,text,boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_save_delivery_settings(text,text,text,text,boolean) TO authenticated;

COMMIT;

-- Verificação pós-etapa: todos os produtos devem começar com estoque físico zero.
SELECT id, name, game, stock, stock_reserved, greatest(stock-stock_reserved,0) AS available_stock
FROM public.products
ORDER BY game, sort_order, name;
