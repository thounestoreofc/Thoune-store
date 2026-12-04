> Histórico da V32 inicial. O modelo de estoque infinito descrito neste arquivo foi substituído pela implementação V32.7 em `README_V32_ATUALIZACAO.md`.

# Alterações V32 — segurança do checkout

1. Adicionado `guest_access_token` UUID em `orders`.
2. `create_guest_order` gera token aleatório e o retorna no JSON inicial.
3. Criadas sobrecargas com `p_access_token` para consulta do pedido, posição da fila, cancelamento, upload/vinculação de comprovante, solicitação de verificação do PIX, consulta de avaliação, envio de avaliação e atualização de perfil TikTok.
4. As funções antigas por UUID continuam disponíveis somente para pedidos legados com token nulo. Para pedidos novos, chamadas antigas são bloqueadas.
5. O upload no Storage valida pedido e token por meio de uma função `SECURITY DEFINER` mínima, sem liberar SELECT público na tabela `orders`; o banco também confirma que o arquivo existe.
6. A política pública de leitura de `notifications` foi removida; clientes autenticados leem apenas as próprias notificações e administradores continuam com acesso administrativo.
7. O app persiste o token junto ao ID do pedido e o inclui em todas as chamadas do fluxo de convidado.
8. A criação do pedido verifica `out_of_stock` em vez de depender da quantidade numérica de estoque, mantendo o modelo de estoque infinito da loja.
9. `app.js` recebeu cache-busting na página principal.

A migração é transacional e não apaga registros. Pedidos legados sem token continuam usando as funções antigas até serem concluídos; a remoção desse modo legado exige uma etapa posterior. Foi feita revisão estática do JavaScript e dos scripts inline HTML; a migração SQL ainda precisa ser executada no Supabase real para validar o schema e as permissões efetivas.


## Revisão estática complementar (03/12/2026)
- Corrigidas as expressões `regexp_replace` do bloco DO: o padrão agora procura quebras de linha reais em `pg_get_functiondef`, preservando `\\1` como referência ao grupo capturado e usando `\n` simples nas quebras da substituição.
- Corrigida a FAQ do site para não afirmar que sair da página cancela o pedido; agora explica a recuperação no mesmo navegador/aparelho e a limitação ao limpar dados/trocar de dispositivo.
- A revisão estática não substitui a execução da migração em um banco de homologação nem confirma a estrutura real, permissões, políticas antigas ou estado dos pedidos no Supabase.


## V32.2 — 03/12/2026
- Novo bloco “Desempenho da loja” no dashboard administrativo.
- Filtros de 7, 30 e 90 dias.
- Indicadores de pedidos, vendas confirmadas, faturamento confirmado e produtos disponíveis.
- Gráfico responsivo de pedidos agrupados em sete faixas.
- Consultas somente leitura, sem dados pessoais dos clientes e sem nova migração SQL.
- Limite de 1.000 pedidos por consulta, com aviso explícito no painel.


## V32.3 — Catálogo Murder Mystery 2
- Adicionada seleção de jogo no catálogo: Flee the Facility e Murder Mystery 2.
- O catálogo e as raridades são filtrados por jogo; produtos antigos sem game continuam tratados como FTF.
- Carrinho impede misturar itens dos dois jogos no mesmo pedido.
- Painel administrativo permite cadastrar/editar itens MM2 com categorias próprias.
- Link de servidor MM2 configurado uma única vez em Configurações de entrega, separado do bot FTF.
- O link MM2 fica em `store_settings` e só é liberado por RPC após confirmar o pagamento e validar o token privado do pedido.
- Nova migração `supabase_v32_3_mm2_catalog.sql` restringe `products.game` a `ftf`/`mm2`, adiciona `store_settings.mm2_server_url` e cria a RPC protegida de entrega.
- A migração ainda precisa ser aplicada no Supabase antes de configurar o servidor MM2.


## V32.4 — cores de raridade MM2
- Adicionada a categoria Chroma ao cadastro e filtro de MM2.
- Ordem do seletor/filtro: Chroma, Unique, Ancient, Godly, Vintage, Legendary, Rare, Uncommon e Common.
- Cores aplicadas nos cards, detalhe do produto e listagem administrativa: Chroma multicolorido; Unique amarelo; Ancient laranja; Godly rosa; Vintage índigo; Legendary vermelho; Rare azul; Uncommon verde; Common cinza.
- Nenhuma alteração de banco de dados/SQL nesta atualização.
