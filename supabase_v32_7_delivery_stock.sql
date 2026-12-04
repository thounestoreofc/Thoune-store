-- GUMBO STORE V32.7 — Parte 3/3: baixa de estoque na entrega concluída.
-- Execute depois das Partes 1 e 2. Mantém autenticação admin e confirmação de pagamento.

BEGIN;

DO $precheck$
BEGIN
  IF to_regclass('public.product_stock_reservations') IS NULL OR to_regclass('public.product_stock_movements') IS NULL THEN
    RAISE EXCEPTION 'Execute primeiro as Partes 1 e 2 do estoque.';
  END IF;
  IF to_regprocedure('public.is_admin()') IS NULL THEN RAISE EXCEPTION 'Função public.is_admin() não encontrada.'; END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='orders' AND column_name='delivered_at') THEN
    RAISE EXCEPTION 'Coluna orders.delivered_at ausente.';
  END IF;
  IF EXISTS (
    SELECT required.table_name, required.column_name
    FROM (VALUES
      ('orders','status'),('orders','customer_id'),('orders','updated_at'),
      ('payments','order_id'),('payments','status'),
      ('order_items','order_id'),('order_items','product_id'),('order_items','quantity'),
      ('products','stock'),('products','stock_reserved'),('products','updated_at')
    ) AS required(table_name,column_name)
    WHERE NOT EXISTS (
      SELECT 1 FROM information_schema.columns c
      WHERE c.table_schema='public' AND c.table_name=required.table_name AND c.column_name=required.column_name
    )
  ) THEN RAISE EXCEPTION 'O schema não contém todas as colunas usadas pela RPC de entrega V32.7.'; END IF;
END
$precheck$;

CREATE OR REPLACE FUNCTION public.admin_mark_order_delivered(p_order_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_order record;
  v_item record;
  v_reservation record;
  v_stock integer;
  v_reserved integer;
  v_has_reservation boolean := false;
  v_customer_id uuid;
BEGIN
  IF NOT coalesce(public.is_admin(),false) THEN
    RAISE EXCEPTION 'Acesso negado: somente administradores podem registrar entregas.';
  END IF;
  IF p_order_id IS NULL THEN RAISE EXCEPTION 'Pedido não informado.'; END IF;

  SELECT o.id, o.status, o.customer_id
    INTO v_order
  FROM public.orders o
  WHERE o.id=p_order_id
  FOR UPDATE;
  IF NOT FOUND THEN RETURN jsonb_build_object('success',false,'message','Pedido não encontrado.'); END IF;

  -- Idempotência: uma entrega já concluída nunca desconta estoque novamente.
  IF v_order.status='delivered' THEN
    RETURN jsonb_build_object('success',true,'status','delivered','already_delivered',true,'customer_id',v_order.customer_id);
  END IF;
  IF v_order.status NOT IN ('awaiting_delivery','payment_confirmed') THEN
    RETURN jsonb_build_object('success',false,'message','O pedido não está aguardando entrega. Status atual: '||coalesce(v_order.status,'indefinido')||'.');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.payments p WHERE p.order_id=p_order_id AND p.status='confirmed') THEN
    RETURN jsonb_build_object('success',false,'message','O pagamento ainda não foi confirmado.');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.order_items oi WHERE oi.order_id=p_order_id) THEN
    RETURN jsonb_build_object('success',false,'message','O pedido não possui itens para entregar.');
  END IF;

  -- Agrupa linhas repetidas e processa os produtos em ordem estável.
  FOR v_item IN
    SELECT oi.product_id, sum(oi.quantity)::integer AS quantity
    FROM public.order_items oi
    WHERE oi.order_id=p_order_id
    GROUP BY oi.product_id
    ORDER BY oi.product_id
  LOOP
    IF v_item.product_id IS NULL OR v_item.quantity IS NULL OR v_item.quantity <= 0 THEN
      RAISE EXCEPTION 'O pedido contém item sem produto ou quantidade válida.';
    END IF;

    SELECT r.quantity, r.status
      INTO v_reservation
    FROM public.product_stock_reservations r
    WHERE r.order_id=p_order_id AND r.product_id=v_item.product_id
    FOR UPDATE;
    v_has_reservation := FOUND;

    SELECT p.stock, p.stock_reserved
      INTO v_stock, v_reserved
    FROM public.products p
    WHERE p.id=v_item.product_id
    FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Produto % do pedido não existe mais no catálogo.', v_item.product_id; END IF;

    IF v_has_reservation AND v_reservation.status='reserved' THEN
      IF v_reservation.quantity <> v_item.quantity THEN
        RAISE EXCEPTION 'A reserva do produto % não corresponde à quantidade do pedido.', v_item.product_id;
      END IF;
      IF v_stock < v_item.quantity OR v_reserved < v_item.quantity THEN
        RAISE EXCEPTION 'Estoque reservado inconsistente para o produto %.', v_item.product_id;
      END IF;

      UPDATE public.products
      SET stock = stock - v_item.quantity,
          stock_reserved = stock_reserved - v_item.quantity,
          updated_at = now()
      WHERE id=v_item.product_id;

      UPDATE public.product_stock_reservations
      SET status='consumed', updated_at=now()
      WHERE order_id=p_order_id AND product_id=v_item.product_id AND status='reserved';
    ELSIF v_has_reservation THEN
      RAISE EXCEPTION 'A reserva do produto % já foi encerrada e não pode ser consumida novamente.', v_item.product_id;
    ELSE
      -- Compatibilidade para pedidos antigos, criados antes da implantação de reservas.
      -- Nunca consome unidades já reservadas para outros pedidos.
      IF v_stock - v_reserved < v_item.quantity THEN
        RAISE EXCEPTION 'Estoque disponível insuficiente para concluir a entrega do produto %.', v_item.product_id;
      END IF;
      UPDATE public.products
      SET stock = stock - v_item.quantity,
          updated_at = now()
      WHERE id=v_item.product_id;
    END IF;

    INSERT INTO public.product_stock_movements(order_id,product_id,quantity,movement_type)
    VALUES (p_order_id,v_item.product_id,v_item.quantity,'delivery');
  END LOOP;

  UPDATE public.orders
  SET status='delivered', delivered_at=coalesce(delivered_at,now()), updated_at=now()
  WHERE id=p_order_id
  RETURNING customer_id INTO v_customer_id;

  RETURN jsonb_build_object('success',true,'status','delivered','customer_id',v_customer_id,'stock_deducted',true);
END;
$$;
REVOKE ALL ON FUNCTION public.admin_mark_order_delivered(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_mark_order_delivered(uuid) TO authenticated;

COMMIT;

-- Conferência: a RPC deve ser SECURITY DEFINER e somente authenticated pode executá-la.
SELECT p.oid::regprocedure AS function_signature, p.prosecdef AS security_definer
FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
WHERE n.nspname='public' AND p.proname='admin_mark_order_delivered';
