-- GUMBO STORE V32.7 — Parte 2/3: checkout protegido e liberação em cancelamento.
-- Execute depois de supabase_v32_7_stock_schema.sql.

BEGIN;

DO $precheck$
BEGIN
  IF to_regclass('public.product_stock_reservations') IS NULL THEN RAISE EXCEPTION 'Execute primeiro a Parte 1 do estoque.'; END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='orders' AND column_name='guest_access_token') THEN
    RAISE EXCEPTION 'Coluna orders.guest_access_token ausente. Execute a migração de segurança V32 antes desta etapa.';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='orders' AND column_name='delivery_username') THEN RAISE EXCEPTION 'Coluna orders.delivery_username ausente.'; END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='orders' AND column_name='tiktok_username') THEN RAISE EXCEPTION 'Coluna orders.tiktok_username ausente.'; END IF;
  IF EXISTS (
    SELECT required.table_name, required.column_name
    FROM (VALUES
      ('orders','customer_id'),('orders','status'),('orders','total'),('orders','pix_name'),('orders','updated_at'),
      ('products','active'),('products','name'),('products','price'),('products','stock'),('products','stock_reserved'),
      ('products','out_of_stock'),('products','discount_percent'),('products','discount_active'),('products','event_name'),
      ('store_settings','online'),('store_settings','discount_percent'),('store_settings','discount_active'),('store_settings','discount_event'),
      ('order_items','product_name'),('order_items','product_price'),('payments','order_id'),('payments','method'),('payments','pix_name'),('payments','status'),('payments','payment_proof_path')
    ) AS required(table_name,column_name)
    WHERE NOT EXISTS (
      SELECT 1 FROM information_schema.columns c
      WHERE c.table_schema='public' AND c.table_name=required.table_name AND c.column_name=required.column_name
    )
  ) THEN RAISE EXCEPTION 'O schema não contém todas as colunas usadas pelo checkout V32.7. Confira a auditoria antes de continuar.'; END IF;
END
$precheck$;

-- Preserva o fluxo público sem login, o token privado do pedido, PIX e descontos.
-- Não faz lock compartilhado antes da reserva: o trigger da Parte 1 bloqueia e
-- valida cada produto com FOR UPDATE, evitando deadlocks de atualização de estoque.
CREATE OR REPLACE FUNCTION public.create_guest_order(
  p_items jsonb,
  p_tiktok_username text,
  p_delivery_username text,
  p_pix_name text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_order_id uuid;
  v_access_token uuid := gen_random_uuid();
  v_item jsonb;
  v_product_id uuid;
  v_quantity integer;
  v_product_name text;
  v_product_price numeric;
  v_effective_price numeric;
  v_total numeric := 0;
  v_discount_percent numeric := 0;
  v_discount_active boolean := false;
  v_discount_event text := null;
  v_product_event text := null;
  v_product_discount_percent numeric := 0;
  v_product_discount_active boolean := false;
  v_tiktok text := trim(coalesce(p_tiktok_username, ''));
  v_roblox text := trim(coalesce(p_delivery_username, ''));
  v_pix_name text := trim(coalesce(p_pix_name, ''));
  v_store_online boolean := false;
BEGIN
  IF v_tiktok = '' THEN RAISE EXCEPTION 'Usuário do TikTok é obrigatório'; END IF;
  IF v_roblox = '' THEN RAISE EXCEPTION 'Usuário do Roblox é obrigatório'; END IF;
  IF v_pix_name = '' THEN RAISE EXCEPTION 'Nome do remetente do Pix é obrigatório'; END IF;
  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' OR jsonb_array_length(p_items) = 0 THEN RAISE EXCEPTION 'Carrinho vazio'; END IF;

  SELECT coalesce(online,false) INTO v_store_online FROM public.store_settings WHERE id = 1;
  IF NOT coalesce(v_store_online,false) THEN RAISE EXCEPTION 'A loja está offline no momento'; END IF;

  SELECT coalesce(discount_percent,0), coalesce(discount_active,false), discount_event
    INTO v_discount_percent, v_discount_active, v_discount_event
  FROM public.store_settings WHERE id = 1;
  IF v_discount_percent < 0 OR v_discount_percent > 100 THEN RAISE EXCEPTION 'Percentual de desconto global inválido'; END IF;

  -- Validar os identificadores/quantidades antes de qualquer gravação.
  FOR v_item IN SELECT value FROM jsonb_array_elements(p_items) LOOP
    IF NOT (v_item ? 'product_id') OR NOT (v_item ? 'quantity') THEN RAISE EXCEPTION 'Item do carrinho inválido'; END IF;
    BEGIN
      v_product_id := (v_item->>'product_id')::uuid;
      v_quantity := (v_item->>'quantity')::integer;
    EXCEPTION WHEN invalid_text_representation THEN RAISE EXCEPTION 'Produto ou quantidade inválida';
    END;
    IF v_quantity IS NULL OR v_quantity <= 0 THEN RAISE EXCEPTION 'Quantidade inválida'; END IF;
  END LOOP;

  -- Bloqueio determinístico dos produtos evita deadlock em carrinhos com vários itens.
  FOR v_product_id IN
    SELECT DISTINCT (value->>'product_id')::uuid
    FROM jsonb_array_elements(p_items)
    ORDER BY 1
  LOOP
    PERFORM 1 FROM public.products p
    WHERE p.id = v_product_id AND p.active = true AND coalesce(p.out_of_stock,false) = false
    FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Produto não encontrado ou indisponível.'; END IF;
  END LOOP;

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_items) LOOP
    v_product_id := (v_item->>'product_id')::uuid;
    v_quantity := (v_item->>'quantity')::integer;
    SELECT name, price, coalesce(discount_percent,0), coalesce(discount_active,false), event_name
      INTO v_product_name, v_product_price, v_product_discount_percent, v_product_discount_active, v_product_event
    FROM public.products
    WHERE id = v_product_id AND active = true AND coalesce(out_of_stock,false) = false;
    IF NOT FOUND THEN RAISE EXCEPTION 'Produto indisponível: %', v_product_id; END IF;

    IF v_product_discount_active AND v_product_discount_percent > 0 THEN
      IF v_product_discount_percent > 100 THEN RAISE EXCEPTION 'Desconto individual inválido para: %', v_product_name; END IF;
      v_effective_price := round(v_product_price * (1 - v_product_discount_percent / 100), 2);
    ELSIF v_discount_active AND v_discount_percent > 0 AND (v_discount_event IS NULL OR v_discount_event = v_product_event) THEN
      v_effective_price := round(v_product_price * (1 - v_discount_percent / 100), 2);
    ELSE
      v_effective_price := v_product_price;
    END IF;
    v_total := v_total + (v_effective_price * v_quantity);
  END LOOP;
  v_total := round(v_total, 2);

  INSERT INTO public.orders(customer_id,status,total,pix_name,delivery_username,tiktok_username,guest_access_token)
  VALUES (NULL,'awaiting_payment',v_total,v_pix_name,v_roblox,v_tiktok,v_access_token)
  RETURNING id INTO v_order_id;

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_items) LOOP
    v_product_id := (v_item->>'product_id')::uuid;
    v_quantity := (v_item->>'quantity')::integer;
    SELECT name, price, coalesce(discount_percent,0), coalesce(discount_active,false), event_name
      INTO v_product_name, v_product_price, v_product_discount_percent, v_product_discount_active, v_product_event
    FROM public.products WHERE id = v_product_id AND active = true AND coalesce(out_of_stock,false) = false;
    IF NOT FOUND THEN RAISE EXCEPTION 'Produto indisponível: %', v_product_id; END IF;

    IF v_product_discount_active AND v_product_discount_percent > 0 THEN
      v_effective_price := round(v_product_price * (1 - v_product_discount_percent / 100), 2);
    ELSIF v_discount_active AND v_discount_percent > 0 AND (v_discount_event IS NULL OR v_discount_event = v_product_event) THEN
      v_effective_price := round(v_product_price * (1 - v_discount_percent / 100), 2);
    ELSE
      v_effective_price := v_product_price;
    END IF;

    INSERT INTO public.order_items(order_id,product_id,product_name,product_price,quantity)
    VALUES (v_order_id,v_product_id,v_product_name,v_effective_price,v_quantity);
    -- O trigger gumbo_reserve_product_stock_on_order_item valida disponibilidade e reserva atomicamente.
  END LOOP;

  INSERT INTO public.payments(order_id,method,pix_name,status)
  VALUES (v_order_id,'pix',v_pix_name,'pending');

  RETURN jsonb_build_object('success',true,'order_id',v_order_id,'guest_access_token',v_access_token,'total',v_total,'status','awaiting_payment');
END;
$$;
REVOKE ALL ON FUNCTION public.create_guest_order(jsonb,text,text,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_guest_order(jsonb,text,text,text) TO anon, authenticated;

-- Cancelamento autenticado pelo token privado: encerra também a reserva do pedido.
CREATE OR REPLACE FUNCTION public.cancel_guest_order(p_order_id uuid, p_access_token uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_status text;
  v_proof_path text;
  v_reservation record;
BEGIN
  IF p_order_id IS NULL OR p_access_token IS NULL THEN
    RETURN jsonb_build_object('success',false,'message','Credencial do pedido inválida.');
  END IF;

  SELECT o.status, p.payment_proof_path
    INTO v_status, v_proof_path
  FROM public.orders o
  LEFT JOIN public.payments p ON p.order_id = o.id
  WHERE o.id = p_order_id AND o.guest_access_token = p_access_token
  FOR UPDATE OF o;
  IF NOT FOUND THEN RETURN jsonb_build_object('success',false,'message','Pedido não encontrado ou credencial inválida.'); END IF;

  IF v_status IN ('cancelled','canceled') THEN
    RETURN jsonb_build_object('success',true,'status','cancelled','already_cancelled',true);
  END IF;
  IF nullif(trim(coalesce(v_proof_path,'')),'') IS NOT NULL THEN
    RETURN jsonb_build_object('success',false,'status',v_status,'message','Este pedido já possui comprovante enviado. Fale com a loja para receber ajuda.');
  END IF;
  IF v_status NOT IN ('awaiting_payment','payment_rejected','awaiting_verification') THEN
    RETURN jsonb_build_object('success',false,'status',v_status,'message','Este pedido já saiu da etapa de pagamento e não pode ser cancelado por aqui.');
  END IF;

  UPDATE public.orders SET status='cancelled', updated_at=now()
  WHERE id=p_order_id AND guest_access_token=p_access_token;

  FOR v_reservation IN
    SELECT r.product_id, r.quantity
    FROM public.product_stock_reservations r
    WHERE r.order_id=p_order_id AND r.status='reserved'
    ORDER BY r.product_id
    FOR UPDATE
  LOOP
    UPDATE public.products
    SET stock_reserved = stock_reserved - v_reservation.quantity,
        updated_at = now()
    WHERE id = v_reservation.product_id
      AND stock_reserved >= v_reservation.quantity;
    IF NOT FOUND THEN RAISE EXCEPTION 'Falha ao liberar a reserva de estoque do pedido %.', p_order_id; END IF;

    UPDATE public.product_stock_reservations
    SET status='released', updated_at=now()
    WHERE order_id=p_order_id AND product_id=v_reservation.product_id AND status='reserved';
  END LOOP;

  RETURN jsonb_build_object('success',true,'status','cancelled');
END;
$$;
REVOKE ALL ON FUNCTION public.cancel_guest_order(uuid,uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.cancel_guest_order(uuid,uuid) TO anon, authenticated;
-- A assinatura antiga sem token permanece sob a proteção de compatibilidade V32:
-- ela só pode operar pedidos legados cujo guest_access_token seja NULL.

-- Cancelamento administrativo para pedidos abandonados/rejeitados: libera reserva
-- sem depender do token privado do cliente e nunca cancela pagamento confirmado.
CREATE OR REPLACE FUNCTION public.admin_cancel_order(p_order_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_status text;
  v_reservation record;
BEGIN
  IF NOT coalesce(public.is_admin(),false) THEN RAISE EXCEPTION 'Acesso negado: somente administradores podem cancelar pedidos.'; END IF;
  IF p_order_id IS NULL THEN RAISE EXCEPTION 'Pedido não informado.'; END IF;

  SELECT o.status INTO v_status
  FROM public.orders o WHERE o.id=p_order_id FOR UPDATE;
  IF NOT FOUND THEN RETURN jsonb_build_object('success',false,'message','Pedido não encontrado.'); END IF;
  IF v_status IN ('cancelled','canceled') THEN
    RETURN jsonb_build_object('success',true,'status','cancelled','already_cancelled',true);
  END IF;
  IF v_status NOT IN ('awaiting_payment','awaiting_verification','payment_rejected') THEN
    RETURN jsonb_build_object('success',false,'message','Somente pedidos sem pagamento confirmado podem ser cancelados por esta ação.');
  END IF;
  IF EXISTS (SELECT 1 FROM public.payments p WHERE p.order_id=p_order_id AND p.status='confirmed') THEN
    RETURN jsonb_build_object('success',false,'message','Este pedido possui pagamento confirmado e não pode ser cancelado por esta ação.');
  END IF;

  UPDATE public.orders SET status='cancelled', updated_at=now() WHERE id=p_order_id;

  FOR v_reservation IN
    SELECT r.product_id, r.quantity
    FROM public.product_stock_reservations r
    WHERE r.order_id=p_order_id AND r.status='reserved'
    ORDER BY r.product_id
    FOR UPDATE
  LOOP
    UPDATE public.products
    SET stock_reserved=stock_reserved-v_reservation.quantity, updated_at=now()
    WHERE id=v_reservation.product_id AND stock_reserved>=v_reservation.quantity;
    IF NOT FOUND THEN RAISE EXCEPTION 'Falha ao liberar reserva do pedido %.',p_order_id; END IF;
    UPDATE public.product_stock_reservations
    SET status='released', updated_at=now()
    WHERE order_id=p_order_id AND product_id=v_reservation.product_id AND status='reserved';
  END LOOP;

  RETURN jsonb_build_object('success',true,'status','cancelled');
END;
$$;
REVOKE ALL ON FUNCTION public.admin_cancel_order(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_cancel_order(uuid) TO authenticated;

COMMIT;

-- Verificação: as assinaturas seguras devem existir.
SELECT to_regprocedure('public.create_guest_order(jsonb,text,text,text)') AS checkout_rpc,
       to_regprocedure('public.cancel_guest_order(uuid,uuid)') AS cancel_rpc;
