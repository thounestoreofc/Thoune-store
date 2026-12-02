# Gumbo Store V30 — recuperação de pedidos e anúncios

## Alterações no frontend

- O identificador do pedido ativo agora é mantido em `localStorage`, em vez de depender somente de `sessionStorage`.
- A identificação antiga usada nas versões V27–V29 é migrada automaticamente para a nova chave.
- Atualizar a página, fechar a aba ou alternar de aplicativo não é interpretado como cancelamento.
- O botão de fechar/voltar do checkout apenas oculta a tela. O pedido só é cancelado pelo botão explícito de cancelamento.
- Ao retornar ao site, a loja consulta `get_guest_order_status` e abre a etapa correspondente:
  - `awaiting_payment`: painel PIX com o total registrado no pedido;
  - `awaiting_verification`: aguardando conferência;
  - `payment_rejected`: painel de correção/reenvio;
  - `payment_confirmed` / `awaiting_delivery`: dados de entrega;
  - `delivered`: convite de avaliação, desde que ainda não exista avaliação.
- Quando o administrador confirma a entrega, a etapa de usuário de entrega deixa de ser a etapa ativa e a avaliação é aberta.
- Fechar o painel de espera ou de entrega não apaga a referência do pedido. Pular a avaliação ou enviar a avaliação encerra a pendência daquela compra.
- A posição do anúncio agora é salva em `localStorage`, permitindo recuperar o vídeo/posição após recarga ou fechamento da aba. A posição antiga da V29 é migrada automaticamente.
- O cache dos anúncios ativos continua sendo usado quando a consulta inicial retorna vazia temporariamente.

## Limites importantes

- A recuperação automática desta versão funciona no mesmo navegador e aparelho. Para recuperar uma compra em outro celular/computador, é necessário implementar no Supabase um código/link privado de recuperação, validado no backend.
- O frontend continua usando as RPCs já existentes (`get_guest_order_status`, `cancel_guest_order`, etc.). Não foi aplicada migração SQL nem alteradas tabelas/dados.
- A posição do anúncio é aproximada: navegadores podem suspender vídeos em segundo plano, e autoplay com áudio pode ser bloqueado. Ao retornar, o site tenta retomar a reprodução; não é possível manter vídeo tocando com a página/navegador fechado.
- Não foi possível confirmar o pedido já pago do cliente mencionado sem consultar o registro real no painel/Supabase. Ele deve permanecer com status confirmado e ser entregue manualmente, ou tratado diretamente com o cliente, sem solicitar um segundo Pix.

## Verificações realizadas

- `node --check app.js` — sintaxe JavaScript validada.
- Conferida a presença dos 13 arquivos `review-avatar-1.jpg` a `review-avatar-13.jpg`.
- Conferida a estrutura do ZIP e a quantidade de arquivos.
- Não foi executado teste de compra real contra o Supabase nem teste de navegador com pagamento real.
