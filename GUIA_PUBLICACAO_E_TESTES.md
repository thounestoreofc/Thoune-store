# Guia rápido de publicação — Thoune Store

1. Baixe e extraia `Thoune-Store-corrigida-seguranca.zip`.
2. Mantenha os arquivos e caminhos como estão dentro de `v1139/`.
3. No GitHub, abra o repositório que já publica a loja e confira em Settings → Pages qual branch/pasta está configurada.
4. Se o Pages publica a raiz do repositório, copie o conteúdo de `v1139/` para a raiz; se publica `/docs` ou outra pasta, use a mesma pasta configurada. Não publique uma pasta extra `v1139/v1139`.
5. Faça commit e push. Aguarde o status do Pages concluir.
6. Teste primeiro em janela anônima: catálogo, navegação e imagens.
7. Entre no painel administrativo com a conta já autorizada e teste editar o preço de um produto existente. Salve, recarregue a página e confirme.
8. Cadastre produto somente com os dados reais fornecidos por você. Confirme se está ativo e aparece no catálogo.
9. Teste o checkout sem concluir pagamento real. Verifique que o Pix continua sendo exibido como antes.
10. Se aparecer erro de permissão no painel, não tente remover RLS: execute a auditoria SQL e confira as políticas e o papel admin.

**Importante:** não foi possível testar deploy nem integração com o Supabase remoto a partir deste ambiente. A publicação deve ser validada no seu repositório e projeto reais.


## Testes adicionais da V28
- Abra duas abas no mesmo navegador e confirme que os pedidos não compartilham o painel ativo.
- Feche Pix/espera/recusa/entrega/avaliação e confirme que a visualização encerrada não reaparece após recarga na mesma aba.
- Durante o checkout, confirme que o anúncio continua sem áudio; ao fechar a compra, confirme que o áudio pode voltar.
- Confira no ADM os cartões de visitantes online, compras em andamento, pedidos do dia, comprovantes pendentes e vendas confirmadas.
- A contagem ao vivo é de sessões/abas, não de pessoas únicas.
- Consulte `ALTERACOES_v1192.md` para os limites técnicos de execução de anúncios com o site fechado e para as etapas de segurança backend ainda necessárias.


## Atualização V32.3 — catálogo MM2
A versão V32.3 adiciona Murder Mystery 2 como categoria de jogo na mesma loja. Antes de cadastrar/publicar itens MM2, faça a auditoria somente leitura e confirme o resultado; depois aplique primeiro a migração de segurança `supabase_v32_guest_order_security.sql` e, em seguida, uma vez o arquivo `supabase_v32_3_mm2_catalog.sql`, após conferir um backup. O arquivo adiciona `store_settings.mm2_server_url`, padroniza `products.game` (`ftf` ou `mm2`) e cria uma RPC que só libera o link MM2 após pagamento confirmado e validação do token do pedido. Não execute os SQLs históricos em sequência. Itens FTF antigos sem jogo definido continuam sendo tratados como FTF.
