# Gumbo Store — versão 1180

## O que mudou
- Anúncios: atualização periódica mais frequente, atualização em tempo real quando o Supabase Realtime estiver habilitado e invalidação de cache por `updated_at`.
- Fluxo de compra: vídeo de anúncio pausa ao abrir carrinho/checkout e retoma ao fechar os painéis.
- Avaliações: copiar/fechar o painel de entrega não abre mais a avaliação; ela só aparece quando o pedido realmente muda para `delivered`. A loja verifica novamente quando o cliente retorna à aba.
- Estoque: novo estado `out_of_stock`, com botão no administrativo. O produto continua cadastrado/ativo, mas fica indisponível para compra na vitrine. A opção de desativar continua independente.
- Pix: reposicionamento do QR e sobreposição transparente dos personagens para que Gumball e Darwin fiquem à frente do QR, sem deformar o código.
- Painel Pix: mais espaço entre posição na fila e total; detalhes recolhíveis com controles mais modernos.
- Avaliações: índice único impede duas avaliações para o mesmo pedido.

## SQL
1. Execute `supabase_v1180_gumbo_store_fixes.sql` no SQL Editor do Supabase.
2. Execute `SQL_DESATIVAR_TODAS_AS_MARRETAS.sql` somente se quiser desativar todas as marretas agora. Esse segundo arquivo é opcional e não apaga os produtos.

## Limite de arquivos
A versão foi mantida abaixo de 100 arquivos.

## Observação sobre identificação de clientes
Cada avaliação é vinculada ao UUID do pedido e o Supabase confere se o @TikTok informado corresponde ao @ salvo naquele pedido. Clientes em aparelhos/navegadores diferentes têm armazenamento local separado. Sem login, a recuperação automática em outro aparelho ou depois de limpar os dados do navegador não é possível; nesse caso, seria necessário um fluxo de recuperação por @ e código do pedido.
