# GUMBO STORE — V32

## O que mudou
- Painel administrativo ampliado com relatório operacional de 7, 30 ou 90 dias, incluindo pedidos, vendas confirmadas, faturamento confirmado, produtos disponíveis e gráfico de movimento. O relatório é somente leitura e não exige migração adicional.
- O pedido convidado recebe um token privado aleatório além do UUID.
- O token é salvo no mesmo navegador para restaurar o pedido após fechar a aba.
- Consulta, cancelamento, comprovante, aviso de PIX e avaliação de pedidos novos exigem o token.
- O upload do comprovante passa a incluir o token no caminho do arquivo e é validado pelo Storage.
- A leitura pública de notificações é removida; cada cliente autenticado vê apenas as próprias.
- Pedidos antigos, criados antes da migração, continuam no fluxo legado por UUID para não perder compras em andamento. A proteção por token passa a valer para pedidos novos; depois que todos os pedidos antigos forem concluídos, será necessária uma etapa final para remover o acesso legado.
- Histórico da V32 inicial: o estoque era apenas uma marcação `out_of_stock`, sem baixa automática. Esse comportamento foi substituído pela V32.7 descrita ao final deste documento.
- O HTML usa uma nova versão de `app.js` para evitar cache da V31.

## Ordem de atualização
1. Publique todos os arquivos deste ZIP no mesmo repositório/pasta do GitHub Pages, substituindo os arquivos antigos.
2. Aguarde o site atualizar e feche abas antigas da loja que ainda estejam abertas.
3. Abra o site novamente e faça uma atualização forçada no navegador.
4. Faça a atualização em um horário sem clientes com checkout aberto; feche as abas antigas da loja antes da migração.
5. Antes de executar a migração, rode `thoune_supabase_audit_readonly.sql` no Supabase correto e confira as colunas, funções e políticas existentes. A auditoria é somente leitura. Se houver diferenças de estrutura ou funções ausentes, não execute a migração até revisar esses resultados.
6. O arquivo `supabase_v32_guest_order_security.sql` desta revisão contém a correção das expressões `regexp_replace` do bloco DO. Depois de confirmar que o schema corresponde às premissas do script e fazer backup, execute-o **uma única vez**.
7. Depois de executar, faça uma compra de teste com produto de teste e confira criação, token, PIX, upload do comprovante, cancelamento explícito antes do comprovante e restauração após fechar/reabrir a aba.

## Importante
- Não execute os SQLs antigos em sequência. Esta versão contém uma migração específica V32.
- Faça backup do banco antes da migração.
- Não apague pedidos antigos. A migração mantém os pedidos existentes sem token e os deixa usar as funções antigas até serem concluídos.
- Pedidos novos exigem o `app.js` V32. Por isso, publique o ZIP antes de executar o SQL. Clientes com a V31 aberta podem criar pedidos sem guardar o token; feche as sessões antigas antes da migração.
- O token fica no armazenamento local do navegador. Se o cliente limpar os dados do site ou trocar de aparelho, a recuperação por token não estará disponível nesse outro aparelho.
- Esta migração não altera a confirmação administrativa do PIX nem o estado de entrega.


## Revisão técnica de 03/12/2026
- O erro de escape no bloco DO foi corrigido no SQL desta pasta. A correção foi conferida textualmente; não foi possível executar a migração contra o banco remoto nesta etapa.
- O FAQ sobre saída do site foi atualizado para refletir a recuperação no mesmo navegador/aparelho.
- Não execute os SQL históricos V1170–V1201 em sequência. Para a V32, a migração de segurança é o `supabase_v32_guest_order_security.sql`, após auditoria somente leitura e backup.

## Atualização administrativa V32.2
- O relatório de desempenho consulta somente `orders` e `products`, sem trazer nomes, TikTok, Roblox, comprovantes ou outros dados pessoais.
- A consulta é limitada aos 1.000 pedidos mais recentes do período; o painel informa quando esse limite é atingido.
- Se a leitura do catálogo não estiver autorizada ou a coluna de disponibilidade ainda não existir, os indicadores de produto aparecem como indisponíveis sem impedir o restante do painel.


## Atualização V32.3 — catálogo MM2
A versão V32.3 adiciona Murder Mystery 2 como categoria de jogo na mesma loja. Antes de cadastrar/publicar itens MM2, faça a auditoria somente leitura e confirme o resultado; depois aplique primeiro a migração de segurança `supabase_v32_guest_order_security.sql` e, em seguida, uma vez o arquivo `supabase_v32_3_mm2_catalog.sql`, após conferir um backup. O arquivo adiciona `store_settings.mm2_server_url`, padroniza `products.game` (`ftf` ou `mm2`) e cria uma RPC que só libera o link MM2 após pagamento confirmado e validação do token do pedido. Não execute os SQLs históricos em sequência. Itens FTF antigos sem jogo definido continuam sendo tratados como FTF.


### V32.3 — fluxo por jogo
- FTF e MM2 aparecem em abas na mesma loja.
- O carrinho não permite misturar jogos.
- O admin cadastra os produtos MM2 e configura o link privado global em Configurações de entrega.
- O link MM2 fica protegido no banco e a RPC só o retorna com token válido após pagamento confirmado.
- O link do bot FTF permanece separado do link do servidor MM2.

### Atualização V32.5 — raridades MM2 e disponibilidade
- O formulário administrativo agora oferece as nove raridades MM2 em botões coloridos (Chroma, Unique, Ancient, Godly, Vintage, Legendary, Rare, Uncommon e Common), mantendo os botões FTF separados.
- O botão Fora de estoque agora confirma a atualização retornada pelo Supabase e informa quando a linha não foi alterada por permissão/RLS.
- O SQL `supabase_v32_5_mm2_stock_buttons.sql` garante as colunas `products.game`, `products.out_of_stock` e `store_settings.mm2_server_url`, além do índice e RPC de liberação do servidor MM2.
- Pré-requisito: `orders.guest_access_token` já deve existir pela migração V32. Faça auditoria somente leitura e backup antes de executar. O script é aditivo e reexecutável; não execute SQL histórico em sequência.


### Instruções de publicação V32.5
1. Faça backup do Supabase.
2. Confirme que a migração V32 de segurança já foi executada e que `orders.guest_access_token` existe.
3. Publique os arquivos deste pacote no GitHub Pages, substituindo os correspondentes.
4. Execute uma única vez `supabase_v32_5_mm2_stock_buttons.sql` no Supabase. O script é reexecutável e substitui a etapa de estrutura MM2 da V32.3; não é necessário executar os SQLs históricos V1170–V1201.
5. No painel, cadastre um item MM2, confirme que aparece na aba MM2, teste Fora de estoque e Disponível, e faça um pedido de teste antes de abrir vendas.

Se o SQL interromper com a mensagem de pré-requisito V32, não tente remover a verificação: a migração de segurança deve ser revisada e aplicada primeiro.


## Atualização V32.6 — correção de estoque e entrega administrativa
- O botão Fora de estoque passa a chamar uma RPC administrativa protegida, sem depender de uma política UPDATE antiga da tabela products.
- O registro de entrega passa a usar uma RPC administrativa protegida que exige pagamento confirmado e evita falhas de UPDATE direto em orders.
- As configurações de entrega (PIX, bot FTF, link do bot, servidor MM2 e entrada aberta) passam a ser salvas por RPC administrativa protegida.
- O painel identifica os itens MM2 com ícone e rótulo próprios na fila de pedidos.
- Depois de publicar os arquivos, execute `supabase_v32_6_admin_stock_delivery_fix.sql` uma vez no Supabase, após backup. A migração é transacional e não apaga dados.
- A entrega de itens dentro do Roblox continua sendo manual; o painel registra a entrega depois que ela foi realizada. O link privado MM2 é liberado ao cliente apenas após pagamento confirmado e validação do token do pedido.


## Atualização V32.7 — estoque real, reservas concorrentes e entrega

Esta atualização substitui o comportamento de estoque infinito por estoque numérico real, mantendo os catálogos independentes por produto/jogo (`products.game = 'ftf'` ou `'mm2'`). Na primeira execução da Parte 1, todos os produtos existentes começam com estoque físico zero. Reexecuções não zeram novamente os valores.

### O que foi implementado
- Campo `products.stock_reserved` para separar unidades reservadas de unidades físicas disponíveis.
- O catálogo e o painel exibem `stock - stock_reserved`; quando o valor é zero, mostram “Sem estoque”.
- Toda inserção em `order_items` passa por um trigger transacional que bloqueia a linha do produto, verifica disponibilidade, impede misturar FTF e MM2 no mesmo pedido e reserva a quantidade. Isso serializa compras simultâneas e impede que pedidos ultrapassem o estoque, sem baixar o estoque físico na criação.
- A RPC administrativa `admin_set_product_stock` permite definir/reposicionar a quantidade disponível. A quantidade informada é o saldo disponível para novas compras; as reservas existentes são preservadas.
- A RPC `admin_set_product_out_of_stock` permanece protegida por `is_admin()` e agora existe no SQL de estoque.
- O cancelamento com token libera a reserva do pedido. O painel também ganhou a ação administrativa “Cancelar e liberar estoque” para pedidos ainda sem pagamento confirmado, evitando que pedidos abandonados bloqueiem unidades indefinidamente.
- `admin_mark_order_delivered` exige administrador, status elegível e pagamento confirmado. Na entrega, baixa exatamente as unidades do pedido e consome a reserva na mesma transação. Chamadas repetidas retornam `already_delivered` e não repetem a baixa.
- Pedidos antigos, anteriores ao sistema de reservas, mantêm a assinatura de cancelamento legado protegida pela V32 e podem ser entregues se houver saldo disponível não reservado. Pedidos antigos já marcados como entregues não são recalculados automaticamente.
- A gravação das configurações de entrega da V32.6 continua preservada pela RPC `admin_save_delivery_settings`.

### Ordem obrigatória dos SQL
1. Execute `supabase_v32_7_preflight_readonly.sql` no projeto Supabase correto e revise a definição real de `confirm_payment(uuid)`, as colunas, os status e as políticas. Essa consulta é somente leitura.
2. Faça backup do projeto Supabase correto.
3. Confirme que as migrações de segurança V32 e catálogo MM2 V32.5 foram aplicadas e que `orders.guest_access_token`, `products.game`, `products.out_of_stock` e `store_settings.mm2_server_url` existem.
4. Publique os arquivos deste ZIP no GitHub Pages.
5. Execute `supabase_v32_7_stock_schema.sql`.
6. Execute `supabase_v32_7_checkout_reservations.sql`.
7. Execute `supabase_v32_7_delivery_stock.sql`.
8. Atualize o painel, cadastre estoque de teste para produtos FTF e MM2 e faça os testes descritos abaixo.

**Não execute `supabase_v32_6_admin_stock_delivery_fix.sql` nem reaplique migrações históricas de estoque (especialmente `supabase_v1119_estoque_infinito.sql`) depois das três etapas V32.7. O SQL V32.6 recria a RPC de entrega sem a baixa de estoque; o SQL V1119 foi criado para estoque infinito e altera o fluxo antigo de confirmação. Esses arquivos permanecem no pacote apenas como histórico.**

### Testes operacionais necessários no Supabase real
- Estoque inicial zero para todos os produtos após a primeira execução da Parte 1.
- Reposição e edição de quantidade no painel para um produto FTF e um MM2.
- Criar pedidos simultâneos para a última unidade: somente um deve conseguir reservar.
- Tentar pedir mais unidades do que o saldo: a RPC deve falhar sem criar pedido parcial.
- Cancelar um pedido com token: a reserva deve ser liberada.
- Cancelar um pedido sem pagamento pelo painel: a reserva deve ser liberada; pedidos com pagamento confirmado devem ser recusados.
- Confirmar pagamento e entregar: `stock` e `stock_reserved` devem diminuir pela quantidade exata, e deve existir um movimento `delivery` por produto.
- Repetir a RPC de entrega: deve retornar `already_delivered` sem nova baixa.
- Tentar entregar sem pagamento confirmado: a RPC deve negar.
- Repetir os testes separadamente com produtos FTF e MM2.

Se a definição real de `confirm_payment(uuid)` ou o schema do preflight diferirem das premissas da loja, pare antes de executar as migrações e revise o resultado. A auditoria local e os testes estáticos não substituem a execução das migrações e os testes de concorrência no projeto Supabase real. Não foi fornecido acesso administrativo ao banco remoto nesta etapa.
