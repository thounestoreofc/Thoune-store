# GUMBO STORE V32.7 — relatório de testes locais

Data: 04/12/2026

## Aprovados
- `node --check app.js`
- `node --check ui.js`
- `node --check cart.js`
- `node --check config.js`
- `node --check demo-products.js`
- Scripts inline de `index.html`: sintaxe JavaScript aprovada.
- Scripts inline de `admin.html`: sintaxe JavaScript aprovada.
- Referências de estoque no frontend/painel: cards, detalhe do produto, adição ao carrinho, formulário administrativo e dashboard usam saldo disponível (`stock - stock_reserved`).
- Conferência estática das migrações: blocos dollar-quoted balanceados, transações BEGIN/COMMIT presentes, RPCs administrativas/checkout/entrega/cancelamento incluídas e bloqueio de mistura FTF/MM2 no trigger.
- ZIP de saída: teste de integridade `unzip -t` aprovado.

## Simulação lógica de concorrência
Foi simulada a regra de reserva serializada com 12 checkouts disputando 4 unidades: 4 reservas foram aceitas e 8 rejeitadas; o total reservado permaneceu igual ao estoque. Essa simulação valida a regra lógica, não substitui um teste concorrente real no PostgreSQL.

## Não executados (dependem do Supabase real)
- Parser/execução das migrações no PostgreSQL do projeto.
- RPC `confirm_payment(uuid)` e transição real do pagamento.
- Compra real FTF e MM2, upload de comprovante e aprovação Pix.
- Concorrência simultânea real no Supabase.
- Cancelamento real com token e liberação de reserva.
- Cancelamento administrativo de pedido sem pagamento confirmado e liberação de reserva.
- Entrega real e repetição da RPC no banco remoto.
- Verificação efetiva das políticas RLS e dos papéis `anon`/`authenticated`/administrador.

**Não considerar o site pronto para vendas até executar as três migrações V32.7 e concluir os testes reais acima.**
