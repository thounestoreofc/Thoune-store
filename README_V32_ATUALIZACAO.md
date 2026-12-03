# GUMBO STORE — V32

## O que mudou
- O pedido convidado recebe um token privado aleatório além do UUID.
- O token é salvo no mesmo navegador para restaurar o pedido após fechar a aba.
- Consulta, cancelamento, comprovante, aviso de PIX e avaliação de pedidos novos exigem o token.
- O upload do comprovante passa a incluir o token no caminho do arquivo e é validado pelo Storage.
- A leitura pública de notificações é removida; cada cliente autenticado vê apenas as próprias.
- Pedidos antigos, criados antes da migração, continuam no fluxo legado por UUID para não perder compras em andamento. A proteção por token passa a valer para pedidos novos; depois que todos os pedidos antigos forem concluídos, será necessária uma etapa final para remover o acesso legado.
- O estoque continua no modelo da loja: produtos podem ser marcados como `out_of_stock`; não há baixa automática de unidades.
- O HTML usa uma nova versão de `app.js` para evitar cache da V31.

## Ordem de atualização
1. Publique todos os arquivos deste ZIP no mesmo repositório/pasta do GitHub Pages, substituindo os arquivos antigos.
2. Aguarde o site atualizar e feche abas antigas da loja que ainda estejam abertas.
3. Abra o site novamente e faça uma atualização forçada no navegador.
4. Faça a atualização em um horário sem clientes com checkout aberto; feche as abas antigas da loja antes da migração.
5. No Supabase correto, abra SQL Editor e execute **uma única vez** `supabase_v32_guest_order_security.sql`.
6. Depois de executar, faça uma compra de teste de baixo valor ou com produto de teste e confira o fluxo de PIX, cancelamento sem comprovante e restauração após fechar/reabrir a aba.

## Importante
- Não execute os SQLs antigos em sequência. Esta versão contém uma migração específica V32.
- Faça backup do banco antes da migração.
- Não apague pedidos antigos. A migração mantém os pedidos existentes sem token e os deixa usar as funções antigas até serem concluídos.
- Pedidos novos exigem o `app.js` V32. Por isso, publique o ZIP antes de executar o SQL. Clientes com a V31 aberta podem criar pedidos sem guardar o token; feche as sessões antigas antes da migração.
- O token fica no armazenamento local do navegador. Se o cliente limpar os dados do site ou trocar de aparelho, a recuperação por token não estará disponível nesse outro aparelho.
- Esta migração não altera a confirmação administrativa do PIX nem o estado de entrega.
