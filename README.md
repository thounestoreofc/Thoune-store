# GUMBO STORE — instruções da versão V32

**IMPORTANTE:** para atualizar a loja publicada, siga `README_V32_ATUALIZACAO.md`. A versão V32.7 exige a pré-auditoria somente leitura e, depois, os três SQLs V32.7 na ordem documentada. Não execute todos os SQLs históricos em sequência. Os documentos antigos abaixo são o histórico das versões anteriores.

---

# Thoune Store v1029

Versão baseada na v1028, com correções no fluxo de entrega:
- Botão para copiar apenas o nome do bot de entrega.
- Botão “Entendi, aguardar entrega” fecha o painel e mantém o acompanhamento do pedido.
- Pedidos entregues permanecem disponíveis para o cliente, em vez de serem apagados do acompanhamento.
- Ao detectar a mudança para “Entregue”, o cliente vê a confirmação de conclusão e é direcionado ao painel de avaliação.

Mantenha os scripts SQL das versões anteriores já aplicados no Supabase. Esta versão não exige uma nova alteração SQL.


v1032: padroniza somente os ícones dos botões da barra superior com CSS, sem emojis/SVG nesses três controles, para aparência consistente em iPhone, Android e desktop.


## v1036 — avaliações
1. Antes de publicar, execute `supabase_v1036_reviews_customer_and_moderation.sql` no SQL Editor do Supabase.
2. Publique os arquivos deste ZIP mantendo a estrutura de pastas.
3. Teste com uma conta cliente e um pedido entregue. O envio fica pendente até aprovação administrativa. A rejeição exige motivo e tenta notificar o cliente.


## Atualização v1037 — avaliações
- Inclui `supabase_v1037_reviews_and_helpful_fix.sql`, migração conjunta para votos úteis e envio/moderação de avaliações.
- Execute esse SQL no Supabase SQL Editor antes de publicar os arquivos.
- O ZIP não altera o banco automaticamente; a migração precisa ser executada no projeto Supabase correto.


v1041: checkout sem login/e-mail, nome do Pix mantido, posição estimada da fila atualizada a cada 5s, posição real após criação do pedido, logo Roblox no campo, avaliações públicas mantidas com @ do TikTok e voto útil sem conta. Execute supabase_v1041_no_login_queue.sql no Supabase antes de publicar.

Thoune Store v1041 — SEM LOGIN PARA CLIENTES

Mudanças principais:
- Cliente não cria conta e não informa e-mail.
- Checkout exige TikTok, Roblox e nome do remetente do Pix.
- Nome do Pix continua salvo no pedido e no pagamento.
- Posição estimada da fila aparece antes da confirmação e atualiza a cada 5 segundos.
- Após criar o pedido, posição atual é exibida.
- Logo do Roblox aparece corretamente no campo.
- Erros do Supabase relacionados à função ausente são apresentados de forma amigável.
- Avaliações continuam públicas; identificação exibida é somente o @ do TikTok.
- Voto "Achou útil" continua funcionando sem conta, por token anônimo do navegador.
- Painel administrativo continua protegido por login.

IMPORTANTE:
Execute supabase_v1041_no_login_queue.sql no SQL Editor do Supabase antes de publicar a versão.

v1122: correção da fila de entrega. A posição agora considera somente pedidos com pagamento confirmado (`payment_confirmed`) ou aguardando entrega (`awaiting_delivery`). Pedidos aguardando Pix ou aguardando verificação não ocupam a fila de entrega. Execute `supabase_v1122_queue_fix.sql` no Supabase antes de publicar.


v1124: fila de entrega corrigida para contar somente payment_confirmed/awaiting_delivery; pedidos atuais em awaiting_payment/awaiting_verification recebem a posição relativa sem contar pedidos abandonados. Rolagem interna do catálogo agora exige ponteiro de desktop (hover/fine), evitando barra interna em celular. Execute supabase_v1124_queue_fix.sql no Supabase antes de testar.


## Gumbo Store V7 — anúncios em vídeo

Para ativar o novo gerenciador de anúncios, execute uma única vez `supabase_gumbo_ads_setup.sql` no SQL Editor do projeto Supabase da loja. O painel administrativo terá a opção **Anúncios**, onde é possível enviar, pausar/ativar e excluir vídeos. Os arquivos ficam no bucket `store-ads`, sem necessidade de gerar outro ZIP para trocar anúncios. O upload aceita MP4, WebM e MOV até 100 MB. A política de escrita exige sessão autenticada e `public.is_admin()`.

Publique todos os arquivos desta versão no GitHub Pages após executar o SQL. Consulte `NOTAS-v7-reforma-visual-anuncios.txt` para o checklist.

## Atualização v1170 — checkout e avaliações Gumbo Store

1. Publique todos os arquivos desta versão no GitHub Pages, mantendo os arquivos existentes.
2. No Supabase, abra **SQL Editor** e execute `supabase_v1170_public_checkout_settings_rpc.sql`. Essa função lê apenas os campos públicos necessários ao checkout e mantém a tabela administrativa `store_settings` protegida.
3. Depois da publicação, faça uma atualização forçada do site para limpar o cache.

A migração SQL é necessária para que a vitrine carregue a chave Pix e o usuário de entrega cadastrados no painel administrativo.


## Atualização v1180
Consulte `ALTERACOES_v1180.md` e execute a migração `supabase_v1180_gumbo_store_fixes.sql`. O arquivo `SQL_DESATIVAR_TODAS_AS_MARRETAS.sql` é opcional e desativa sem excluir os cadastros.

## Gumbo Store v26 — checkout isolado e segurança

- Barreira global em camada superior para carrinho, checkout, painéis e avaliação; o conteúdo da loja não recebe toques enquanto uma janela estiver aberta.
- Reprodução do anúncio pausada durante o checkout, sem desativar o anúncio; a reprodução é retomada ao sair do painel. A liberação de áudio ignora interações feitas dentro do checkout.
- Janelas reabrem no topo, mantendo a rolagem vertical disponível dentro do próprio painel.
- Carrinho temporariamente guardado durante a tentativa Pix e restaurado se o pedido for cancelado antes do envio do comprovante.
- O usuário de entrega não é mais incluído nas configurações públicas; a nova RPC de status só retorna esse dado depois do envio do comprovante ou da confirmação do pagamento pelo ADM.
- Cache local do último anúncio ativo para recuperar a exibição se a consulta ao Supabase falhar temporariamente.

**Migração obrigatória do Supabase:** execute `supabase_v1190_checkout_security.sql` no SQL Editor antes de publicar esta versão. Sem a migração, a função pública antiga pode continuar retornando o usuário de entrega.


## Gumbo Store v1191 — ajustes visuais, anúncios e valor do Pix

- Darwin lateral do QR Code substituído pela imagem fornecida, com fundo verde removido e transparência.
- Removido o X do cabeçalho do checkout; o fluxo mantém os controles inferiores de retorno/fechamento.
- Ocultado o cartão de placeholder da seção de avaliações.
- Cache do último anúncio preservado diante de resposta vazia/falha transitória; eventos Realtime invalidam o cache quando o administrador altera anúncios.
- A tela de pagamento não recebido exibe o total do pedido.
- Atualizada a RPC `get_guest_order_status` para retornar `total` e liberar o usuário de entrega apenas quando `payments.status = 'confirmed'`.

**Ação obrigatória no Supabase:** execute o arquivo `supabase_v1190_checkout_security.sql` atualizado uma vez no SQL Editor. Consulte `ALTERACOES_v1191.md`.


## Gumbo Store V28 / v1192 — isolamento de sessões, anúncios e painel ao vivo

- O identificador do pedido em andamento passou a usar `sessionStorage` por aba do navegador, evitando que duas abas do mesmo aparelho compartilhem automaticamente o mesmo pedido.
- Fechar a tela de Pix, pagamento recusado, espera ou entrega encerra a visualização daquela sessão; respostas antigas de consultas não podem reabrir a tela depois do fechamento.
- Cancelamento confirmado limpa a sessão visual e preserva o registro administrativo do pedido como cancelado. Os itens do carrinho continuam sendo restaurados somente após confirmação do Supabase.
- O anúncio continua reproduzindo sem áudio durante carrinho/checkout e tenta retomar sua posição aproximada após recarga/retorno na mesma aba.
- Atualizações periódicas do catálogo de anúncios preservam o vídeo atual em vez de reiniciar sempre no primeiro anúncio. A última lista válida fica disponível como fallback em falhas de rede.
- O painel ADM ganhou indicadores de visitantes/sessões online, sessões no carrinho/checkout, pedidos do dia, comprovantes aguardando conferência e vendas confirmadas do dia.
- A presença ao vivo usa Supabase Realtime Presence; as métricas contam sessões/abas conectadas, não pessoas únicas identificadas.

### Limites e validações necessárias
- Nenhum navegador executa vídeo continuamente depois que o site é fechado ou quando o sistema encerra/suspende o processo. A V28 salva a posição e tenta avançar o tempo estimado ao retornar na mesma aba; uma linha do tempo realmente global entre dispositivos exigiria agendamento/relógio no backend.
- O isolamento no `sessionStorage` separa abas e dispositivos no frontend, mas não substitui autorização por token no backend. As RPCs públicas atuais ainda recebem UUID do pedido; para uma barreira de acesso forte por cliente, será necessária uma migração coordenada de token por pedido em todas as RPCs relacionadas, após auditoria das definições remotas.
- A contagem online depende de Supabase Realtime Presence. Os indicadores de pedidos/vendas dependem de a sessão administrativa ter permissão de leitura na tabela `orders`; em caso de bloqueio, os cartões permanecem indisponíveis sem afetar o restante do painel.
- Não foi executado SQL nesta versão. As alterações são de frontend e usam as tabelas/RPCs existentes.


## Atualização V32.3 — catálogo MM2
A versão V32.3 adiciona Murder Mystery 2 como categoria de jogo na mesma loja. Antes de cadastrar/publicar itens MM2, faça a auditoria somente leitura e confirme o resultado; depois aplique primeiro a migração de segurança `supabase_v32_guest_order_security.sql` e, em seguida, uma vez o arquivo `supabase_v32_3_mm2_catalog.sql`, após conferir um backup. O arquivo adiciona `store_settings.mm2_server_url`, padroniza `products.game` (`ftf` ou `mm2`) e cria uma RPC que só libera o link MM2 após pagamento confirmado e validação do token do pedido. Não execute os SQLs históricos em sequência. Itens FTF antigos sem jogo definido continuam sendo tratados como FTF.
