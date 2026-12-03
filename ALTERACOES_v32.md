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
