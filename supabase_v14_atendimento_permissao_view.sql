-- Gumbo Store V14 — leitura pública do status de atendimento.
-- A aplicação atualiza somente public.store_settings.
-- public_store_settings é usada pela vitrine como VIEW de leitura.
-- Execute no SQL Editor do projeto Supabase da Gumbo Store.

GRANT USAGE ON SCHEMA public TO anon, authenticated;
GRANT SELECT ON TABLE public.public_store_settings TO anon, authenticated;

-- Verificação: deve retornar a linha id=1 e o valor atual de online.
SELECT id, online FROM public.public_store_settings WHERE id = 1;
