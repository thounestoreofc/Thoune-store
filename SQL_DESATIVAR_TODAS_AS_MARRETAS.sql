-- Gumbo Store — desativar todas as marretas sem apagar nenhum cadastro.
-- Execute somente quando quiser esconder todos os produtos da vitrine.
-- Os registros, imagens, preços, categorias e histórico permanecem no banco.

update public.products
set active = false
where deleted_at is null;

-- Conferência: deve listar os produtos preservados como inativos.
select id, name, active, out_of_stock, price
from public.products
where deleted_at is null
order by name;
