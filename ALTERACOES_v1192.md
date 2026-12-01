# GUMBO STORE V28 / v1192 — alterações e plano de validação

## Base utilizada
Arquivo recebido: `GumboStore-v27-atualizado.zip`. A estrutura original HTML/CSS/JavaScript + Supabase foi mantida. O ZIP de origem continha 73 arquivos; esta atualização mantém o projeto abaixo de 100 arquivos.

## Correções aplicadas

### 1. Sessão de compra por aba
- O identificador do pedido ativo passou do `localStorage` compartilhado entre abas para `sessionStorage`, que é isolado por aba e sobrevive à atualização da mesma aba.
- O identificador legado da V27 é migrado uma única vez para a primeira aba que atualizar o site; as outras abas não herdam automaticamente esse pedido.
- Isso reduz a possibilidade de duas compras abertas em abas diferentes do mesmo navegador compartilharem o mesmo pedido ativo.
- Não foi criado login tradicional nem coletado identificador pessoal do dispositivo.

### 2. Fechamento definitivo da visualização
- Fechar a tela Pix antes do envio do comprovante tenta cancelar o pedido no Supabase e só restaura o carrinho após confirmação.
- Fechar pagamento recusado tenta cancelar se o cancelamento ainda estiver permitido.
- Fechar a tela de espera, a tela de entrega ou a avaliação encerra a visualização daquela sessão/aba e interrompe o polling.
- A sessão registra localmente o último pedido dispensado, impedindo que a mesma aba o reabra após recarga.
- Respostas de consultas iniciadas antes do fechamento são ignoradas por token de sessão.
- O histórico do pedido não é apagado: pedidos cancelados continuam registrados no Supabase para controle administrativo/auditoria.

### 3. Anúncios
- O vídeo não é pausado ao abrir carrinho/checkout; o áudio é silenciado enquanto a área de compra está aberta e restaurado ao sair.
- O player permanece sem controles, Picture-in-Picture e ações de interação do visitante.
- A posição e o anúncio atual são preservados durante atualizações periódicas, em vez de reiniciar sempre no primeiro item.
- A última lista válida de anúncios continua disponível como fallback em falhas de consulta/rede.
- A mesma aba salva a posição aproximada do vídeo e tenta compensar o tempo decorrido ao retornar.

**Limite técnico:** um site estático não consegue manter um vídeo efetivamente executando quando nenhum navegador está aberto ou quando Android/navegador encerra o processo. A V28 retoma a posição aproximada na mesma aba; sincronização global exata entre todos os clientes exigiria uma linha do tempo persistida no backend e duração/ordenação dos anúncios.

### 4. Painel administrativo
- Cartões de monitoramento: visitantes/sessões online, sessões com carrinho/checkout aberto, pedidos registrados hoje, comprovantes aguardando conferência e vendas confirmadas hoje.
- A presença usa Supabase Realtime Presence e não coleta nomes, TikTok, Roblox ou outros dados pessoais.
- A contagem é de sessões/abas conectadas, não de pessoas únicas. Um visitante com duas abas pode contar como duas sessões.
- Os dados de pedidos/vendas são consultados na tabela `orders`; se as políticas atuais impedirem a leitura, os cartões não terão dados, sem bloquear o restante do painel.

## O que não foi alterado
- Catálogo, produtos, imagens, preços, raridades e carrinho.
- Checkout Pix, QR Code, chave Pix e envio de comprovante.
- Estrutura de pedidos, pagamentos, fila e avaliações.
- Funções SQL, políticas RLS, tabelas e dados existentes.
- Login e permissões administrativas.

## Segurança — importante
O isolamento por `sessionStorage` é uma melhoria de separação no navegador, não uma autenticação forte do cliente. As RPCs atuais continuam aceitando UUID de pedido como referência pública. Para segurança backend por sessão, será necessário criar token aleatório por pedido, armazenar somente hash no banco e exigir o token em todas as RPCs públicas do fluxo (status, cancelamento, comprovante, verificação e avaliação). Isso deve ser feito como migração única e coordenada, depois de conferir as definições reais já instaladas no Supabase. Não foi inventada uma migração parcial nesta versão para não quebrar pedidos e integrações existentes.

## Testes locais realizados
- `node --check app.js` — aprovado.
- Extração do módulo JavaScript inline de `admin.html` e `node --check` — aprovado.
- `node --check cart.js` e `node --check ui.js` — aprovados.
- Conferência do inventário do ZIP e dos arquivos alterados — concluída.

## Testes que precisam ocorrer no site/Supabase publicado
1. Abrir duas abas do site no mesmo navegador, criar pedidos de teste diferentes e confirmar que cada aba mantém seu próprio fluxo.
2. Criar pedido Pix e fechar antes de enviar comprovante: o pedido deve ser cancelado no banco e o carrinho restaurado sem recarregar.
3. Enviar comprovante, avançar para espera, fechar e abrir outro pedido: a tela antiga não deve reaparecer nessa aba.
4. Testar pagamento recusado: fechar/cancelar e iniciar nova compra sem atualização manual.
5. Confirmar que o anúncio permanece sem áudio durante o checkout e retoma o som ao sair.
6. Atualizar a página com um anúncio ativo e verificar se a lista/vídeo retorna; testar também uma falha temporária de rede.
7. Entrar no ADM e verificar os indicadores. Se algum cartão mostrar indisponibilidade, revisar as permissões administrativas da tabela `orders` e a disponibilidade do Supabase Realtime.
8. Testar em Android e em computador/tablet.

## SQL
Nenhum SQL novo é exigido pela V28. Não execute novamente as migrações antigas apenas por causa deste ZIP. A segurança por token no backend e a sincronização global da linha do tempo dos anúncios ficam como etapas separadas, pois dependem de auditoria e alteração coordenada do Supabase.
