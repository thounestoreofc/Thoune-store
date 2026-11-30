-- Gumbo Store v1180 — anúncios, estoque e proteção de avaliações por pedido.
-- Execute no SQL Editor do Supabase, no mesmo projeto conectado ao site.

-- ESTOQUE: mantém o produto ativo e cadastrado, mas impede compra quando marcado.
alter table public.products
  add column if not exists out_of_stock boolean not null default false;

create index if not exists products_active_stock_sort_idx
  on public.products (active, out_of_stock, sort_order);

-- ANÚNCIOS: garantir updated_at e registrar alterações de ativação para invalidar cache.
alter table public.store_ads
  add column if not exists updated_at timestamptz not null default now();

create or replace function public.gumbo_touch_store_ads_updated_at()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists gumbo_store_ads_updated_at on public.store_ads;
create trigger gumbo_store_ads_updated_at
before update on public.store_ads
for each row execute function public.gumbo_touch_store_ads_updated_at();

-- O realtime é complementar; o site também consulta novamente em intervalos regulares.
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (
       select 1 from pg_publication_tables
       where pubname = 'supabase_realtime'
         and schemaname = 'public'
         and tablename = 'store_ads'
     ) then
    execute 'alter publication supabase_realtime add table public.store_ads';
  end if;
exception when insufficient_privilege then
  raise notice 'Não foi possível adicionar store_ads à publicação realtime; a atualização periódica continuará funcionando.';
end;
$$;

-- AVALIAÇÕES: serializa envios concorrentes do mesmo pedido e valida o @ salvo nele.
create or replace function public.submit_guest_review(
  p_order_id uuid,
  p_tiktok_username text,
  p_rating integer,
  p_text text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_order public.orders%rowtype;
  v_tiktok text := trim(coalesce(p_tiktok_username, ''));
begin
  if p_order_id is null then raise exception 'Pedido não informado.'; end if;
  -- Dois envios simultâneos do mesmo pedido entram em sequência, nunca em corrida.
  perform pg_advisory_xact_lock(hashtextextended(p_order_id::text, 0));
  if p_rating is null or p_rating < 1 or p_rating > 5 then
    raise exception 'A nota deve estar entre 1 e 5.';
  end if;
  if p_text is null or length(trim(p_text)) < 3 then
    raise exception 'Escreva pelo menos 3 caracteres.';
  end if;
  if v_tiktok = '' then raise exception 'Usuário do TikTok não informado.'; end if;

  select * into v_order
  from public.orders
  where id = p_order_id and status = 'delivered';
  if not found then raise exception 'Só é possível avaliar pedidos entregues.'; end if;

  if lower(regexp_replace(coalesce(v_order.tiktok_username, ''), '^@', ''))
     <> lower(regexp_replace(v_tiktok, '^@', '')) then
    raise exception 'O usuário do TikTok não corresponde ao pedido.';
  end if;

  if exists (select 1 from public.reviews where order_id = p_order_id) then
    raise exception 'Este pedido já possui uma avaliação.';
  end if;

  insert into public.reviews(customer_id, order_id, tiktok_username, rating, text, status)
  values (null, p_order_id, v_tiktok, p_rating, trim(p_text), 'pending');

  return jsonb_build_object('success', true, 'status', 'pending');
end;
$$;

revoke all on function public.submit_guest_review(uuid,text,integer,text) from public;
grant execute on function public.submit_guest_review(uuid,text,integer,text) to anon, authenticated;

-- Índice único como segunda proteção contra duplicidade no mesmo pedido.
-- Se já houver duplicatas históricas, não interrompe a migração: o advisory lock
-- acima continua protegendo todos os novos envios e a consulta abaixo mostra os casos.
do $$
begin
  if exists (
    select 1 from public.reviews
    where order_id is not null
    group by order_id
    having count(*) > 1
  ) then
    raise notice 'Há pedidos com avaliações duplicadas antigas. O índice único não foi criado; os novos envios continuam serializados pela função.';
  else
    execute 'create unique index if not exists reviews_one_per_order_idx on public.reviews (order_id) where order_id is not null';
  end if;
end;
$$;

-- Verificação da migração.
select column_name, data_type, is_nullable
from information_schema.columns
where table_schema = 'public'
  and table_name = 'products'
  and column_name = 'out_of_stock';

select id, title, is_active, updated_at
from public.store_ads
order by sort_order, created_at desc;

select order_id, count(*) as reviews_for_order
from public.reviews
where order_id is not null
group by order_id
having count(*) > 1;
