# GUMBO STORE V32.5

- Raridades MM2 no cadastro administrativo passaram de um select simples para botões coloridos no mesmo padrão de interação do formulário FTF.
- Seleção de raridade MM2 sincronizada com o valor salvo em `products.category`, inclusive ao editar itens existentes.
- Botão Fora de estoque atualizado para verificar o retorno do Supabase (`id` e `out_of_stock`), detectar ausência de linha atualizada e orientar sobre SQL/RLS.
- Confirmação e mensagens de estoque agora identificam corretamente marretas FTF ou itens MM2.
- Novo SQL aditivo `supabase_v32_5_mm2_stock_buttons.sql`: garante colunas `game`, `out_of_stock`, `mm2_server_url`, constraint e índice; atualiza RPC para liberar link somente com token válido, pedido MM2 e pagamento confirmado.

## Segurança e execução
- Não apaga produtos, pedidos, pagamentos ou avaliações.
- Exige que a migração V32 de segurança já tenha criado `orders.guest_access_token`.
- Fazer backup e revisar auditoria antes de executar no Supabase.
- Não foi possível testar contra o banco remoto nesta etapa.
