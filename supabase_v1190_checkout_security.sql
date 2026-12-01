-- Gumbo Store v1190 — proteção do usuário de entrega no checkout público.
-- Execute UMA vez no SQL Editor do mesmo projeto Supabase conectado à loja.
-- O usuário do bot deixa de ser enviado nas configurações públicas e só é
-- incluído no status de um pedido depois que o comprovante for enviado ou
-- que o pagamento for confirmado pelo painel administrativo.

-- 1) Configurações públicas: chave Pix e opções do checkout continuam disponíveis,
-- mas o nome de usuário do bot NÃO é mais retornado nesta RPC.
create or replace function public.get_public_checkout_settings()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select jsonb_build_object(
    'pix_key', coalesce(s.pix_key, ''),
    'delivery_bot_url', coalesce(s.delivery_bot_url, ''),
    'join_open', coalesce(s.join_open, true),
    'discount_percent', coalesce(s.discount_percent, 0),
    'discount_active', coalesce(s.discount_active, false),
    'discount_event', coalesce(s.discount_event, '')
  )
  from public.store_settings as s
  where s.id = 1;
$$;

revoke all on function public.get_public_checkout_settings() from public;
grant execute on function public.get_public_checkout_settings() to anon, authenticated;

-- 2) Status público do pedido: não retorna delivery_username (usuário Roblox do
-- comprador) nem o usuário do bot antes do comprovante ou da confirmação.
-- O bot é liberado se existir comprovante vinculado OU se o pagamento estiver
-- confirmado/na fila de entrega. O dado vem diretamente da configuração ADM.
create or replace function public.get_guest_order_status(p_order_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select jsonb_build_object(
    'found', true,
    'id', o.id,
    'status', o.status,
    'tiktok_username', o.tiktok_username,
    'rejection_reason', o.rejection_reason,
    'delivered_at', o.delivered_at,
    'delivery_bot_username', case
      when o.status in ('payment_confirmed', 'awaiting_delivery', 'delivered')
        or exists (
          select 1 from public.payments p
          where p.order_id = o.id
            and nullif(trim(coalesce(p.payment_proof_path, '')), '') is not null
        )
        then coalesce((select s.delivery_bot_username from public.store_settings s where s.id = 1), '')
      else null
    end,
    'queue_position', case
      when o.status in ('awaiting_payment', 'awaiting_verification', 'payment_confirmed', 'awaiting_delivery') then (
        select count(*) + 1
        from public.orders prior
        where prior.status in ('payment_confirmed', 'awaiting_delivery')
          and (
            prior.created_at < o.created_at
            or (prior.created_at = o.created_at and prior.id < o.id)
          )
      )
      else 0
    end
  )
  from public.orders o
  where o.id = p_order_id;
$$;

revoke all on function public.get_guest_order_status(uuid) from public;
grant execute on function public.get_guest_order_status(uuid) to anon, authenticated;

-- 3) Conferência: a primeira RPC NÃO deve conter delivery_bot_username.
select public.get_public_checkout_settings();

-- 4) Conferência manual de segurança:
-- Para pedidos sem comprovante e ainda não confirmados, o campo
-- delivery_bot_username retornado por get_guest_order_status deve ser null.
-- Depois que payment_proof_path for preenchido, ou após payment_confirmed /
-- awaiting_delivery / delivered, deve conter o usuário cadastrado no ADM.
