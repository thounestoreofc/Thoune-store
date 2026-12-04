-- GUMBO STORE V32.7 — pré-auditoria SOMENTE LEITURA.
-- Execute antes das migrações. Não altera tabelas, dados, funções ou políticas.

-- 1) Colunas e tipos relevantes para estoque, checkout, pagamento e entrega.
SELECT table_name, column_name, data_type, is_nullable, column_default
FROM information_schema.columns
WHERE table_schema='public'
  AND table_name IN ('products','orders','order_items','payments','store_settings')
ORDER BY table_name, ordinal_position;

-- 2) Definição real das RPCs usadas pelo painel/checkout no banco conectado.
-- A definição de confirm_payment(uuid) não está incluída no ZIP recebido; revise-a aqui.
SELECT p.oid::regprocedure AS signature,
       p.prosecdef AS security_definer,
       pg_get_userbyid(p.proowner) AS owner,
       p.proacl AS execute_acl,
       pg_get_functiondef(p.oid) AS definition
FROM pg_proc p
JOIN pg_namespace n ON n.oid=p.pronamespace
WHERE n.nspname='public'
  AND p.proname IN (
    'confirm_payment', 'create_guest_order', 'create_order',
    'admin_mark_order_delivered', 'admin_cancel_order', 'admin_set_product_stock',
    'admin_set_product_out_of_stock', 'is_admin'
  )
ORDER BY p.proname, p.oid::regprocedure::text;

-- 3) Distribuição de pedidos por status (sem dados pessoais).
SELECT status, count(*) AS orders_count
FROM public.orders
GROUP BY status
ORDER BY status;

-- 4) Quantidade de produtos e saldos atuais por jogo.
SELECT coalesce(game,'ftf') AS game,
       count(*) AS products_count,
       count(*) FILTER (WHERE active IS TRUE) AS active_products,
       min(stock) AS min_stock,
       max(stock) AS max_stock
FROM public.products
GROUP BY coalesce(game,'ftf')
ORDER BY game;

-- 5) Políticas RLS das tabelas críticas.
SELECT schemaname, tablename, policyname, permissive, roles, cmd, qual, with_check
FROM pg_policies
WHERE schemaname='public'
  AND tablename IN ('products','orders','order_items','payments','store_settings')
ORDER BY tablename, cmd, policyname;

-- 6) Extensão de UUID usada pelo token de convidado.
SELECT extname, extversion
FROM pg_extension
WHERE extname IN ('pgcrypto','uuid-ossp');
