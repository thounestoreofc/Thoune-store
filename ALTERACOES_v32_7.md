# GUMBO STORE V32.7

- Substituído o estoque infinito por quantidade física real e quantidade reservada, por produto.
- FTF e MM2 continuam separados pelo campo `products.game`; cada item tem seu próprio saldo, e o trigger também impede misturar jogos no mesmo pedido no banco.
- Primeira migração inicializa todos os produtos com estoque zero, sem zerar novamente nas reexecuções.
- O catálogo e o painel mostram apenas o saldo disponível (`stock - stock_reserved`).
- A criação de pedidos reserva estoque dentro da transação por trigger; compras simultâneas não podem ultrapassar o saldo.
- `admin_set_product_stock` agora existe e permite definir/repor saldo disponível sem sobrescrever reservas ativas.
- `admin_set_product_out_of_stock` continua exigindo administrador.
- Cancelamento autenticado pelo token e cancelamento administrativo de pedidos sem pagamento confirmado liberam reservas.
- Entrega exige admin e pagamento confirmado, baixa estoque físico uma única vez e grava movimento de auditoria.
- Repetir a entrega não desconta novamente.
- A RPC de configurações de entrega V32.6 foi preservada.

## SQL (ordem obrigatória)
0. `supabase_v32_7_preflight_readonly.sql` (somente leitura; revisar o banco antes do backup/migração).
1. `supabase_v32_7_stock_schema.sql`
2. `supabase_v32_7_checkout_reservations.sql`
3. `supabase_v32_7_delivery_stock.sql`

Não execute `supabase_v32_6_admin_stock_delivery_fix.sql` depois da V32.7, pois ele substitui a função de entrega pela versão anterior sem baixa de estoque.

## Limites de validação
Validação estática local somente. A execução contra o Supabase remoto, teste concorrente real, confirmação PIX e entrega real dependem de aplicar os SQL e executar os cenários no projeto Supabase da loja.
