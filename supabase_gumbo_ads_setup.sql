-- Gumbo Store: armazenamento de anúncios em vídeo gerenciados pelo painel.
-- Execute uma única vez no Supabase SQL Editor do projeto correto.
-- O acesso de escrita depende da função public.is_admin() já usada pelo painel.

create table if not exists public.store_ads (
  id uuid primary key default gen_random_uuid(),
  title text not null default 'Anúncio da Gumbo Store',
  file_path text not null unique,
  public_url text not null,
  is_active boolean not null default true,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.store_ads enable row level security;

-- Permissões explícitas para a vitrine consultar os anúncios ativos.
grant usage on schema public to anon, authenticated;
grant select on table public.store_ads to anon, authenticated;

drop policy if exists "Public can read active Gumbo ads" on public.store_ads;
create policy "Public can read active Gumbo ads"
  on public.store_ads for select
  to anon, authenticated
  using (is_active = true);

drop policy if exists "Admins can read all Gumbo ads" on public.store_ads;
create policy "Admins can read all Gumbo ads"
  on public.store_ads for select
  to authenticated
  using (public.is_admin());

drop policy if exists "Admins can insert Gumbo ads" on public.store_ads;
create policy "Admins can insert Gumbo ads"
  on public.store_ads for insert
  to authenticated
  with check (public.is_admin());

drop policy if exists "Admins can update Gumbo ads" on public.store_ads;
create policy "Admins can update Gumbo ads"
  on public.store_ads for update
  to authenticated
  using (public.is_admin())
  with check (public.is_admin());

drop policy if exists "Admins can delete Gumbo ads" on public.store_ads;
create policy "Admins can delete Gumbo ads"
  on public.store_ads for delete
  to authenticated
  using (public.is_admin());

-- Bucket público apenas para reprodução dos vídeos na vitrine.
-- Upload, alteração e exclusão permanecem restritos a administradores.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('store-ads', 'store-ads', true, 104857600, array['video/mp4','video/webm','video/quicktime'])
on conflict (id) do update set
  public = true,
  file_size_limit = 104857600,
  allowed_mime_types = array['video/mp4','video/webm','video/quicktime'];

drop policy if exists "Public can view Gumbo ad videos" on storage.objects;
create policy "Public can view Gumbo ad videos"
  on storage.objects for select
  to anon, authenticated
  using (bucket_id = 'store-ads');

drop policy if exists "Admins can upload Gumbo ad videos" on storage.objects;
create policy "Admins can upload Gumbo ad videos"
  on storage.objects for insert
  to authenticated
  with check (bucket_id = 'store-ads' and public.is_admin());

drop policy if exists "Admins can update Gumbo ad videos" on storage.objects;
create policy "Admins can update Gumbo ad videos"
  on storage.objects for update
  to authenticated
  using (bucket_id = 'store-ads' and public.is_admin())
  with check (bucket_id = 'store-ads' and public.is_admin());

drop policy if exists "Admins can delete Gumbo ad videos" on storage.objects;
create policy "Admins can delete Gumbo ad videos"
  on storage.objects for delete
  to authenticated
  using (bucket_id = 'store-ads' and public.is_admin());

create index if not exists store_ads_active_sort_idx
  on public.store_ads (is_active, sort_order, created_at desc);

-- Verificação rápida após executar:
select id, title, is_active, created_at from public.store_ads order by sort_order, created_at desc;
