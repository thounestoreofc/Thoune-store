-- GUMBO STORE V32 — proteção dos pedidos de convidados por token privado.
-- Execute SOMENTE depois de publicar o app.js V32 e fazer backup do Supabase.
-- Migração transacional: preserva pedidos antigos (token NULL) e protege novos pedidos.
-- Não apaga pedidos, pagamentos, comprovantes ou avaliações.

BEGIN;

-- 1) Credencial privada por pedido. O token é aleatório e não é retornado por SELECT público.
ALTER TABLE public.orders
  ADD COLUMN IF NOT EXISTS guest_access_token uuid;

-- Garante a coluna usada pelo painel para pausar um produto sem excluí-lo.
ALTER TABLE public.products
  ADD COLUMN IF NOT EXISTS out_of_stock boolean NOT NULL DEFAULT false;

CREATE INDEX IF NOT EXISTS orders_guest_access_token_idx
  ON public.orders (id, guest_access_token);

-- 2) Criação do pedido: mantém o fluxo sem login e devolve o token uma única vez ao navegador.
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
  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' OR jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'Carrinho vazio';
  END IF;

  SELECT coalesce(online, false) INTO v_store_online
  FROM public.store_settings WHERE id = 1;
  IF NOT coalesce(v_store_online, false) THEN
    RAISE EXCEPTION 'A loja está offline no momento';
  END IF;

  SELECT coalesce(discount_percent, 0), coalesce(discount_active, false), discount_event
    INTO v_discount_percent, v_discount_active, v_discount_event
  FROM public.store_settings WHERE id = 1;

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_items) LOOP
    BEGIN
      v_product_id := (v_item->>'product_id')::uuid;
      v_quantity := (v_item->>'quantity')::integer;
    EXCEPTION WHEN invalid_text_representation THEN
      RAISE EXCEPTION 'Produto ou quantidade inválida';
    END;
    IF v_quantity IS NULL OR v_quantity <= 0 THEN RAISE EXCEPTION 'Quantidade inválida'; END IF;

    SELECT name, price, coalesce(discount_percent, 0), coalesce(discount_active, false), event_name
      INTO v_product_name, v_product_price, v_product_discount_percent, v_product_discount_active, v_product_event
    FROM public.products
    WHERE id = v_product_id AND active = true AND coalesce(out_of_stock, false) = false
    FOR SHARE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Produto não encontrado ou indisponível'; END IF;

    IF v_product_discount_active AND v_product_discount_percent > 0 THEN
      IF v_product_discount_percent > 100 THEN RAISE EXCEPTION 'Desconto individual inválido para: %', v_product_name; END IF;
      v_effective_price := round(v_product_price * (1 - v_product_discount_percent / 100), 2);
    ELSIF v_discount_active AND v_discount_percent > 0 AND (v_discount_event IS NULL OR v_discount_event = v_product_event) THEN
      IF v_discount_percent > 100 THEN RAISE EXCEPTION 'Desconto global inválido'; END IF;
      v_effective_price := round(v_product_price * (1 - v_discount_percent / 100), 2);
    ELSE
      v_effective_price := v_product_price;
    END IF;
    v_total := v_total + (v_effective_price * v_quantity);
  END LOOP;

  v_total := round(v_total, 2);

  INSERT INTO public.orders (
    customer_id, status, total, pix_name, delivery_username, tiktok_username, guest_access_token
  ) VALUES (
    NULL, 'awaiting_payment', v_total, v_pix_name, v_roblox, v_tiktok, v_access_token
  ) RETURNING id INTO v_order_id;

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_items) LOOP
    v_product_id := (v_item->>'product_id')::uuid;
    v_quantity := (v_item->>'quantity')::integer;
    SELECT name, price, coalesce(discount_percent, 0), coalesce(discount_active, false), event_name
      INTO v_product_name, v_product_price, v_product_discount_percent, v_product_discount_active, v_product_event
    FROM public.products
    WHERE id = v_product_id AND active = true AND coalesce(out_of_stock, false) = false;
    IF NOT FOUND THEN RAISE EXCEPTION 'Produto indisponível: %', v_product_id; END IF;

    IF v_product_discount_active AND v_product_discount_percent > 0 THEN
      v_effective_price := round(v_product_price * (1 - v_product_discount_percent / 100), 2);
    ELSIF v_discount_active AND v_discount_percent > 0 AND (v_discount_event IS NULL OR v_discount_event = v_product_event) THEN
      v_effective_price := round(v_product_price * (1 - v_discount_percent / 100), 2);
    ELSE
      v_effective_price := v_product_price;
    END IF;

    INSERT INTO public.order_items (order_id, product_id, product_name, product_price, quantity)
    VALUES (v_order_id, v_product_id, v_product_name, v_effective_price, v_quantity);
  END LOOP;

  INSERT INTO public.payments (order_id, method, pix_name, status)
  VALUES (v_order_id, 'pix', v_pix_name, 'pending');

  RETURN jsonb_build_object(
    'success', true,
    'order_id', v_order_id,
    'guest_access_token', v_access_token,
    'total', v_total,
    'status', 'awaiting_payment'
  );
END;
$$;

REVOKE ALL ON FUNCTION public.create_guest_order(jsonb,text,text,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_guest_order(jsonb,text,text,text) TO anon, authenticated;

-- Helper interno: compara a credencial sem expor a coluna do token.
CREATE OR REPLACE FUNCTION public.gumbo_guest_order_token_valid(p_order_id uuid, p_access_token uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.orders o
    WHERE o.id = p_order_id
      AND o.guest_access_token IS NOT NULL
      AND o.guest_access_token = p_access_token
  );
$$;
REVOKE ALL ON FUNCTION public.gumbo_guest_order_token_valid(uuid,uuid) FROM PUBLIC;

-- Validador mínimo para a política do Storage. SECURITY DEFINER é necessário
-- porque visitantes anon não têm SELECT direto na tabela orders.
CREATE OR REPLACE FUNCTION public.gumbo_guest_payment_path_valid(p_order_id uuid, p_access_token uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.orders o
    WHERE o.id = p_order_id
      AND o.guest_access_token IS NOT DISTINCT FROM p_access_token
  );
$$;
REVOKE ALL ON FUNCTION public.gumbo_guest_payment_path_valid(uuid,uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.gumbo_guest_payment_path_valid(uuid,uuid) TO anon, authenticated;

-- 3) Consultas protegidas do pedido e da fila.
CREATE OR REPLACE FUNCTION public.get_guest_order_status(p_order_id uuid, p_access_token uuid)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT jsonb_build_object(
    'found', true,
    'id', o.id,
    'status', o.status,
    'total', o.total,
    'tiktok_username', o.tiktok_username,
    'rejection_reason', o.rejection_reason,
    'delivered_at', o.delivered_at,
    'delivery_bot_username', CASE
      WHEN EXISTS (
        SELECT 1 FROM public.payments p
        WHERE p.order_id = o.id AND p.status = 'confirmed'
      ) THEN coalesce((SELECT s.delivery_bot_username FROM public.store_settings s WHERE s.id = 1), '')
      ELSE NULL
    END,
    'queue_position', CASE
      WHEN o.status IN ('awaiting_payment','awaiting_verification','payment_confirmed','awaiting_delivery') THEN (
        SELECT count(*) + 1
        FROM public.orders prior
        WHERE prior.status IN ('payment_confirmed','awaiting_delivery')
          AND (prior.created_at < o.created_at OR (prior.created_at = o.created_at AND prior.id < o.id))
      ) ELSE 0 END
  )
  FROM public.orders o
  WHERE o.id = p_order_id AND o.guest_access_token = p_access_token;
$$;
REVOKE ALL ON FUNCTION public.get_guest_order_status(uuid,uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_guest_order_status(uuid,uuid) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.get_guest_order_queue_position(p_order_id uuid, p_access_token uuid)
RETURNS integer
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT CASE
    WHEN NOT EXISTS (SELECT 1 FROM public.orders o WHERE o.id = p_order_id AND o.guest_access_token = p_access_token) THEN 0
    WHEN NOT EXISTS (SELECT 1 FROM public.orders o WHERE o.id = p_order_id AND o.status IN ('awaiting_payment','awaiting_verification','payment_confirmed','awaiting_delivery')) THEN 0
    ELSE (
      SELECT (count(*) + 1)::integer
      FROM public.orders o
      JOIN public.orders target ON target.id = p_order_id AND target.guest_access_token = p_access_token
      WHERE o.status IN ('payment_confirmed','awaiting_delivery')
        AND (o.created_at < target.created_at OR (o.created_at = target.created_at AND o.id < target.id))
    ) END;
$$;
REVOKE ALL ON FUNCTION public.get_guest_order_queue_position(uuid,uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_guest_order_queue_position(uuid,uuid) TO anon, authenticated;

-- 4) Ações do comprador exigem o token privado.
CREATE OR REPLACE FUNCTION public.cancel_guest_order(p_order_id uuid, p_access_token uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_status text;
  v_proof_path text;
BEGIN
  SELECT o.status, p.payment_proof_path
    INTO v_status, v_proof_path
  FROM public.orders o
  LEFT JOIN public.payments p ON p.order_id = o.id
  WHERE o.id = p_order_id AND o.guest_access_token = p_access_token
  FOR UPDATE OF o;
  IF NOT FOUND THEN RETURN jsonb_build_object('success', false, 'message', 'Pedido não encontrado ou credencial inválida.'); END IF;
  IF v_status IN ('cancelled','canceled') THEN RETURN jsonb_build_object('success', true, 'status', 'cancelled', 'already_cancelled', true); END IF;
  IF nullif(trim(coalesce(v_proof_path,'')), '') IS NOT NULL THEN
    RETURN jsonb_build_object('success', false, 'status', v_status, 'message', 'Este pedido já possui comprovante enviado. Fale com a loja para receber ajuda.');
  END IF;
  IF v_status NOT IN ('awaiting_payment','payment_rejected','awaiting_verification') THEN
    RETURN jsonb_build_object('success', false, 'status', v_status, 'message', 'Este pedido já saiu da etapa de pagamento e não pode ser cancelado por aqui.');
  END IF;
  UPDATE public.orders SET status = 'cancelled', updated_at = now()
  WHERE id = p_order_id AND guest_access_token = p_access_token
    AND status IN ('awaiting_payment','payment_rejected','awaiting_verification');
  RETURN jsonb_build_object('success', true, 'status', 'cancelled');
END;
$$;
REVOKE ALL ON FUNCTION public.cancel_guest_order(uuid,uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.cancel_guest_order(uuid,uuid) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.submit_guest_payment_proof(p_order_id uuid, p_proof_path text, p_access_token uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_path text := trim(coalesce(p_proof_path,''));
  v_payment_id uuid;
BEGIN
  IF NOT public.gumbo_guest_order_token_valid(p_order_id, p_access_token) THEN
    RAISE EXCEPTION 'Pedido não encontrado ou credencial inválida.';
  END IF;
  IF v_path = '' OR v_path NOT LIKE p_order_id::text || '/' || p_access_token::text || '/%' THEN
    RAISE EXCEPTION 'Comprovante inválido ou não pertence a este pedido.';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM storage.objects so WHERE so.bucket_id = 'payment-proofs' AND so.name = v_path) THEN
    RAISE EXCEPTION 'O arquivo do comprovante não foi encontrado no armazenamento.';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.orders
    WHERE id = p_order_id AND guest_access_token = p_access_token
      AND status IN ('awaiting_payment','awaiting_verification','payment_rejected')
  ) THEN RAISE EXCEPTION 'Pedido não pode receber comprovante neste momento.'; END IF;

  SELECT id INTO v_payment_id FROM public.payments WHERE order_id = p_order_id LIMIT 1;
  IF v_payment_id IS NULL THEN RAISE EXCEPTION 'Pagamento do pedido não foi encontrado.'; END IF;

  UPDATE public.payments SET payment_proof_path = v_path, status = 'pending', updated_at = now()
  WHERE id = v_payment_id;
  UPDATE public.orders SET status = 'awaiting_verification', rejection_reason = NULL, updated_at = now()
  WHERE id = p_order_id AND guest_access_token = p_access_token AND status = 'payment_rejected';
  RETURN jsonb_build_object('success', true, 'status', 'awaiting_verification');
END;
$$;
REVOKE ALL ON FUNCTION public.submit_guest_payment_proof(uuid,text,uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.submit_guest_payment_proof(uuid,text,uuid) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.request_guest_payment_verification(p_order_id uuid, p_access_token uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_proof_path text;
  v_updated integer;
BEGIN
  IF NOT public.gumbo_guest_order_token_valid(p_order_id, p_access_token) THEN
    RAISE EXCEPTION 'Pedido não encontrado ou credencial inválida.';
  END IF;
  SELECT p.payment_proof_path INTO v_proof_path
  FROM public.payments p WHERE p.order_id = p_order_id LIMIT 1;
  IF nullif(trim(coalesce(v_proof_path,'')), '') IS NULL
     OR v_proof_path NOT LIKE p_order_id::text || '/' || p_access_token::text || '/%'
     OR NOT EXISTS (SELECT 1 FROM storage.objects so WHERE so.bucket_id = 'payment-proofs' AND so.name = v_proof_path) THEN
    RETURN jsonb_build_object('success', false, 'message', 'O comprovante do Pix é obrigatório antes de avisar a loja.');
  END IF;
  UPDATE public.orders SET status = 'awaiting_verification', rejection_reason = NULL, updated_at = now()
  WHERE id = p_order_id AND guest_access_token = p_access_token
    AND status IN ('awaiting_payment','payment_rejected');
  GET DIAGNOSTICS v_updated = ROW_COUNT;
  IF v_updated = 0 THEN
    IF EXISTS (SELECT 1 FROM public.orders WHERE id = p_order_id AND guest_access_token = p_access_token AND status = 'awaiting_verification') THEN
      RETURN jsonb_build_object('success', true, 'status', 'awaiting_verification');
    END IF;
    RAISE EXCEPTION 'Pedido não encontrado ou não pode ser enviado para verificação.';
  END IF;
  RETURN jsonb_build_object('success', true, 'status', 'awaiting_verification');
END;
$$;
REVOKE ALL ON FUNCTION public.request_guest_payment_verification(uuid,uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.request_guest_payment_verification(uuid,uuid) TO anon, authenticated;

-- 5) Avaliação e atualização do perfil TikTok também exigem o token.
CREATE OR REPLACE FUNCTION public.get_guest_review_status(p_order_id uuid, p_access_token uuid)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT jsonb_build_object('has_review', EXISTS (
    SELECT 1 FROM public.reviews r WHERE r.order_id = p_order_id
  ))
  WHERE EXISTS (SELECT 1 FROM public.orders o WHERE o.id = p_order_id AND o.guest_access_token = p_access_token);
$$;
REVOKE ALL ON FUNCTION public.get_guest_review_status(uuid,uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_guest_review_status(uuid,uuid) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.submit_guest_review(
  p_order_id uuid, p_tiktok_username text, p_rating integer, p_text text, p_access_token uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_order public.orders%rowtype;
  v_tiktok text := trim(coalesce(p_tiktok_username,''));
BEGIN
  IF NOT public.gumbo_guest_order_token_valid(p_order_id, p_access_token) THEN RAISE EXCEPTION 'Pedido não encontrado ou credencial inválida.'; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(p_order_id::text, 0));
  IF p_rating IS NULL OR p_rating < 1 OR p_rating > 5 THEN RAISE EXCEPTION 'A nota deve estar entre 1 e 5.'; END IF;
  IF p_text IS NULL OR length(trim(p_text)) < 3 THEN RAISE EXCEPTION 'Escreva pelo menos 3 caracteres.'; END IF;
  IF v_tiktok = '' THEN RAISE EXCEPTION 'Usuário do TikTok não informado.'; END IF;

  SELECT * INTO v_order FROM public.orders
  WHERE id = p_order_id AND guest_access_token = p_access_token AND status = 'delivered';
  IF NOT FOUND THEN RAISE EXCEPTION 'Só é possível avaliar pedidos entregues.'; END IF;
  IF lower(regexp_replace(coalesce(v_order.tiktok_username,''), '^@', ''))
     <> lower(regexp_replace(v_tiktok, '^@', '')) THEN
    RAISE EXCEPTION 'O usuário do TikTok não corresponde ao pedido.';
  END IF;
  IF EXISTS (SELECT 1 FROM public.reviews WHERE order_id = p_order_id) THEN RAISE EXCEPTION 'Este pedido já possui uma avaliação.'; END IF;

  INSERT INTO public.reviews (
    customer_id, order_id, tiktok_username, tiktok_display_name,
    tiktok_profile_url, tiktok_avatar, rating, text, status
  ) VALUES (
    NULL, p_order_id, v_tiktok, v_order.tiktok_display_name,
    v_order.tiktok_profile_url, v_order.tiktok_avatar, p_rating, trim(p_text), 'pending'
  );
  RETURN jsonb_build_object('success', true, 'status', 'pending');
END;
$$;
REVOKE ALL ON FUNCTION public.submit_guest_review(uuid,text,integer,text,uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.submit_guest_review(uuid,text,integer,text,uuid) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.update_guest_tiktok_profile(
  p_order_id uuid, p_tiktok_username text, p_tiktok_display_name text,
  p_tiktok_profile_url text, p_tiktok_avatar text, p_access_token uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_order public.orders%rowtype;
  v_username text := lower(regexp_replace(trim(coalesce(p_tiktok_username,'')), '^@', ''));
  v_order_username text;
BEGIN
  SELECT * INTO v_order FROM public.orders
  WHERE id = p_order_id AND guest_access_token = p_access_token;
  IF NOT FOUND THEN RAISE EXCEPTION 'Pedido não encontrado ou credencial inválida.'; END IF;
  v_order_username := lower(regexp_replace(trim(coalesce(v_order.tiktok_username,'')), '^@', ''));
  IF v_username = '' OR v_username <> v_order_username THEN RAISE EXCEPTION 'O TikTok informado não corresponde ao pedido.'; END IF;
  UPDATE public.orders SET
    tiktok_display_name = NULLIF(trim(coalesce(p_tiktok_display_name,'')), ''),
    tiktok_profile_url = NULLIF(trim(coalesce(p_tiktok_profile_url,'')), ''),
    tiktok_avatar = NULLIF(trim(coalesce(p_tiktok_avatar,'')), ''),
    updated_at = now()
  WHERE id = p_order_id AND guest_access_token = p_access_token;
  RETURN jsonb_build_object('success', true);
END;
$$;
REVOKE ALL ON FUNCTION public.update_guest_tiktok_profile(uuid,text,text,text,text,uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.update_guest_tiktok_profile(uuid,text,text,text,text,uuid) TO anon, authenticated;

-- 6) Mantém o acesso aos pedidos antigos (token NULL), mas bloqueia o uso das
-- funções antigas por UUID nos pedidos criados depois desta migração.
DO $$
DECLARE
  v_signature text;
  v_oid regprocedure;
  v_definition text;
  v_updated text;
  v_signatures text[] := ARRAY[
    'public.cancel_guest_order(uuid)',
    'public.submit_guest_payment_proof(uuid,text)',
    'public.request_guest_payment_verification(uuid)',
    'public.submit_guest_review(uuid,text,integer,text)',
    'public.update_guest_tiktok_profile(uuid,text,text,text,text)'
  ];
BEGIN
  FOREACH v_signature IN ARRAY v_signatures LOOP
    v_oid := to_regprocedure(v_signature);
    IF v_oid IS NOT NULL THEN
      v_definition := pg_get_functiondef(v_oid);
      v_updated := regexp_replace(
        v_definition,
        E'(\\n[[:space:]]*BEGIN\\n)',
        E'\\1  IF EXISTS (SELECT 1 FROM public.orders WHERE id = p_order_id AND guest_access_token IS NOT NULL) THEN\\n    RAISE EXCEPTION ''Use a credencial privada deste pedido.'';\\n  END IF;\\n',
        'i'
      );
      IF v_updated = v_definition THEN
        RAISE EXCEPTION 'Não foi possível proteger automaticamente a função antiga %; nenhuma parte da migração será aplicada.', v_signature;
      END IF;
      EXECUTE v_updated;
    END IF;
  END LOOP;
END;
$$;

-- Consultas antigas ficam limitadas a pedidos legados sem token.
CREATE OR REPLACE FUNCTION public.get_guest_order_status(p_order_id uuid)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT jsonb_build_object(
    'found', true, 'id', o.id, 'status', o.status, 'total', o.total,
    'tiktok_username', o.tiktok_username, 'rejection_reason', o.rejection_reason,
    'delivered_at', o.delivered_at,
    'delivery_bot_username', CASE WHEN EXISTS (
      SELECT 1 FROM public.payments p WHERE p.order_id = o.id AND p.status = 'confirmed'
    ) THEN coalesce((SELECT s.delivery_bot_username FROM public.store_settings s WHERE s.id = 1), '') ELSE NULL END,
    'queue_position', CASE WHEN o.status IN ('awaiting_payment','awaiting_verification','payment_confirmed','awaiting_delivery') THEN (
      SELECT count(*) + 1 FROM public.orders prior
      WHERE prior.status IN ('payment_confirmed','awaiting_delivery')
        AND (prior.created_at < o.created_at OR (prior.created_at = o.created_at AND prior.id < o.id))
    ) ELSE 0 END
  )
  FROM public.orders o WHERE o.id = p_order_id AND o.guest_access_token IS NULL;
$$;
REVOKE ALL ON FUNCTION public.get_guest_order_status(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_guest_order_status(uuid) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.get_guest_review_status(p_order_id uuid)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT jsonb_build_object('has_review', EXISTS (
    SELECT 1 FROM public.reviews r WHERE r.order_id = p_order_id
  ))
  WHERE EXISTS (SELECT 1 FROM public.orders o WHERE o.id = p_order_id AND o.guest_access_token IS NULL);
$$;
REVOKE ALL ON FUNCTION public.get_guest_review_status(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_guest_review_status(uuid) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.get_guest_order_queue_position(p_order_id uuid)
RETURNS integer
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT CASE
    WHEN NOT EXISTS (SELECT 1 FROM public.orders o WHERE o.id = p_order_id AND o.guest_access_token IS NULL) THEN 0
    WHEN NOT EXISTS (SELECT 1 FROM public.orders o WHERE o.id = p_order_id AND o.status IN ('awaiting_payment','awaiting_verification','payment_confirmed','awaiting_delivery')) THEN 0
    ELSE (SELECT (count(*) + 1)::integer FROM public.orders o JOIN public.orders target ON target.id = p_order_id
      WHERE o.status IN ('payment_confirmed','awaiting_delivery')
        AND (o.created_at < target.created_at OR (o.created_at = target.created_at AND o.id < target.id)))
  END;
$$;
REVOKE ALL ON FUNCTION public.get_guest_order_queue_position(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_guest_order_queue_position(uuid) TO anon, authenticated;

-- 7) Notificações: não são públicas; cada cliente autenticado lê apenas as próprias.
DROP POLICY IF EXISTS notifications_public_read ON public.notifications;
DROP POLICY IF EXISTS notifications_customer_read ON public.notifications;
CREATE POLICY notifications_customer_read
ON public.notifications
FOR SELECT
TO authenticated
USING (customer_id = auth.uid() OR public.is_admin());

-- 8) O Storage privado aceita comprovante de pedido antigo no formato antigo,
-- ou pedido novo somente quando o segundo segmento do caminho é o token correto.
DROP POLICY IF EXISTS "guest can upload payment proofs" ON storage.objects;
CREATE POLICY "guest can upload payment proofs"
ON storage.objects
FOR INSERT
TO anon, authenticated
WITH CHECK (
  bucket_id = 'payment-proofs'
  AND lower(storage.extension(name)) IN ('jpg','jpeg','png','webp','gif','heic','heif')
  AND (
    CASE
      WHEN name ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[^/]+$'
        THEN public.gumbo_guest_payment_path_valid(split_part(name, '/', 1)::uuid, NULL)
      WHEN name ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[^/]+$'
        THEN public.gumbo_guest_payment_path_valid(split_part(name, '/', 1)::uuid, split_part(name, '/', 2)::uuid)
      ELSE false
    END
  )
);

-- Política RESTRICTIVE: impede que outra política permissiva antiga abra uploads
-- públicos fora dos caminhos vinculados a pedidos válidos.
DROP POLICY IF EXISTS gumbo_payment_proof_token_guard ON storage.objects;
CREATE POLICY gumbo_payment_proof_token_guard
ON storage.objects
AS RESTRICTIVE
FOR INSERT
TO anon, authenticated
WITH CHECK (
  bucket_id = 'payment-proofs'
  AND lower(storage.extension(name)) IN ('jpg','jpeg','png','webp','gif','heic','heif')
  AND CASE
    WHEN name ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[^/]+$'
      THEN public.gumbo_guest_payment_path_valid(split_part(name, '/', 1)::uuid, NULL)
    WHEN name ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[^/]+$'
      THEN public.gumbo_guest_payment_path_valid(split_part(name, '/', 1)::uuid, split_part(name, '/', 2)::uuid)
    ELSE false
  END
);

COMMIT;

-- Atualiza o cache de funções do PostgREST após criar as novas sobrecargas.
NOTIFY pgrst, 'reload schema';

-- Conferência: pedidos novos devem ter token; pedidos antigos permanecem NULL.
SELECT
  count(*) FILTER (WHERE guest_access_token IS NOT NULL) AS pedidos_com_token,
  count(*) FILTER (WHERE guest_access_token IS NULL) AS pedidos_legados
FROM public.orders;
