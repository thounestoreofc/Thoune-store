# GUMBO STORE v1191 — ajustes solicitados

## Alterações nesta versão
- Substituída a imagem lateral do Darwin pela imagem enviada pelo usuário, com o fundo verde removido e transparência preservada.
- Removido o botão X do cabeçalho do checkout; os controles de retorno/fechamento existentes no fluxo permanecem.
- Removido o placeholder vazio da seção de avaliações; avaliações aprovadas continuam sendo carregadas pelo Supabase.
- Melhorado o fallback de anúncios: o último anúncio válido fica em cache e é reaproveitado se a consulta inicial retornar vazia ou falhar. Alterações administrativas recebidas via Realtime invalidam o cache e respeitam pausa/exclusão.
- A tela de pagamento não recebido agora mostra o valor do Pix retornado pelo status do pedido.
- Atualizado `supabase_v1190_checkout_security.sql`: a RPC de status inclui `total` e só libera `delivery_bot_username` quando existir pagamento com `payments.status = 'confirmed'`. O envio de comprovante, isoladamente, não libera o nome.

## Ação necessária no Supabase
Execute uma vez o arquivo `supabase_v1190_checkout_security.sql` atualizado no SQL Editor do projeto Supabase conectado à loja. Isso atualiza a RPC usada para exibir o valor e aplicar a regra de liberação do nome do bot.

## Observações de validação
Os arquivos foram inspecionados e as alterações estáticas foram verificadas. O fluxo real de checkout, permissões do Supabase, Realtime e reprodução dos vídeos dependem de teste no projeto Supabase publicado e em dispositivo/navegador real; não são declarados como validados apenas pela edição local.
