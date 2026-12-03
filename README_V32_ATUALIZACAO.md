# GUMBO STORE — V32

## O que mudou
- Painel administrativo ampliado com relatório operacional de 7, 30 ou 90 dias, incluindo pedidos, vendas confirmadas, faturamento confirmado, produtos disponíveis e gráfico de movimento. O relatório é somente leitura e não exige migração adicional.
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
