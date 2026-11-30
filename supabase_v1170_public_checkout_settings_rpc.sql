-- Gumbo Store v1170 — leitura pública e segura das configurações necessárias ao checkout.
-- O checkout precisa mostrar a chave Pix e o usuário de entrega configurados no ADM.
-- Não libera SELECT público na tabela store_settings: expõe somente os campos abaixo.
-- Execute uma única vez no SQL Editor do projeto Supabase da Gumbo Store.

create or replace function public.get_public_checkout_settings()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select jsonb_build_object(
    'pix_key', coalesce(s.pix_key, ''),
    'delivery_bot_username', coalesce(s.delivery_bot_username, ''),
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

-- Verificação: deve retornar somente os dados públicos de checkout da configuração id=1.
select public.get_public_checkout_settings();
