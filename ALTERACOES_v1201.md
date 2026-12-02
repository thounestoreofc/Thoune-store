# GUMBO STORE V31 — primeira etapa da reconstrução

Esta etapa parte do ZIP V30 recebido. Ela não é declarada como versão final de lançamento: o backend Supabase ainda precisa ser auditado antes de substituir as RPCs de pedidos e permissões.

## O que foi implementado nesta etapa

### Recuperação da sessão de compra
- A recuperação do pedido é tentada na inicialização e quando o visitante retorna ao site.
- Foram adicionados gatilhos para `pageshow`, retorno de foco, retorno da visibilidade da página e reconexão à internet.
- Consultas simultâneas de recuperação são agrupadas para evitar respostas duplicadas concorrentes.
- A consulta de status não apaga a referência local do pedido quando ocorre erro de rede ou uma resposta incompleta.
- A consulta de status em segundo plano impede sobreposição de chamadas enquanto uma chamada anterior ainda está em andamento.

### Anúncios
- Ao retornar ao site, a loja tenta sincronizar novamente a campanha.
- Eventos simultâneos de foco/visibilidade são agrupados para evitar várias recargas concorrentes.
- O cache local de anúncios existente continua sendo preservado em falhas transitórias.

### Avaliações
- Foram incorporadas as nove imagens adicionais enviadas nesta conversa, mantendo a ordem de envio.
- As novas imagens entram na rotação das imagens ilustrativas das avaliações, junto das imagens que já existiam.
- Não foram substituídas nem apagadas as imagens antigas.

## Auditoria de banco obrigatória antes da etapa de segurança

O arquivo `thoune_supabase_audit_readonly.sql` contém consultas somente de leitura para mostrar:
- tabelas, colunas e tipos atuais;
- RLS e políticas;
- privilégios de `anon`, `authenticated` e `PUBLIC`;
- funções `SECURITY DEFINER`, assinaturas, permissões e definições;
- políticas do Storage;
- existência de administradores.

**Esse arquivo não altera o banco.** Execute-o no SQL Editor do projeto Supabase conectado à loja e guarde os resultados. Não execute ainda os SQLs antigos de versões diferentes em sequência: há funções recriadas por mais de uma migração e a ordem errada pode reabrir permissões ou quebrar o checkout.

## Problemas estruturais identificados na base V30 que ainda exigem migração backend

1. As RPCs públicas de status, cancelamento, envio de comprovante e avaliação recebem UUID do pedido sem uma credencial secreta de posse. UUID não deve ser tratado como autorização.
2. A RPC pública de status retorna dados do pedido com base somente no UUID. A próxima etapa precisa emitir um token aleatório de recuperação no momento da criação do pedido, guardar apenas seu hash no banco e validar o token em cada operação pública do cliente.
3. O upload do comprovante usa um caminho que contém o UUID do pedido. A política atual do Storage permite inserção anônima no bucket e precisa ser substituída por uma política vinculada a um token/fluxo validado.
4. A confirmação de pagamento e a liberação do usuário de entrega precisam continuar sendo decisões exclusivas do administrador autenticado, no servidor.
5. É necessário conferir o schema real antes de criar constraints, índices, funções ou políticas novas. Não presumir que todas as migrações V10xx–V12xx foram aplicadas.

## Testes locais desta etapa

- Sintaxe dos módulos JavaScript validada com Node em modo ES module.
- ZIP validado com `testzip()` após empacotamento.
- Referências às 22 imagens de avaliação verificadas.
- Verificação de arquivos locais referenciados por `index.html`, `admin.html`, CSS e JavaScript.
- Nenhum teste de pagamento real, RLS remoto ou publicação GitHub foi alegado.

## O que falta para a versão de lançamento

- Migração de pedidos para token privado de recuperação e autorização de cada RPC pública.
- Revisão completa das políticas RLS de pedidos, itens, pagamentos, avaliações, perfis e configurações.
- Revisão do Storage de comprovantes.
- Idempotência de criação/cancelamento/confirmação para evitar pedidos duplicados e estados presos.
- Revisão da transição de estados de pedido, pagamento, entrega e avaliação.
- Revisão de todas as operações administrativas e registro de auditoria.
- Testes integrados no Supabase real e testes de navegador em Android/iOS/desktop.
