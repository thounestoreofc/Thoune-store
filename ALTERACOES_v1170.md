# Gumbo Store — atualização v1170

## O que foi alterado

- Unificação do checkout e das janelas de pagamento com o azul-escuro do painel de avaliações, removendo o destaque esverdeado.
- Resumo dos itens do pedido com miniatura, nome, quantidade e preço total por item.
- Textos longos do checkout e do pagamento organizados em blocos expansíveis para reduzir a poluição visual.
- Aviso de comprovante obrigatório destacado, com o restante das orientações recolhidas.
- Arte de referência enviada pelo usuário aplicada ao redor do QR Code.
- Quatro imagens enviadas pelo usuário adicionadas como avatares aleatórios nas avaliações; a vitrine deixa de usar a foto do perfil do TikTok como avatar do cartão.
- Convite de avaliação sem botão X e sem fechamento ao tocar no fundo. O cliente pode enviar a avaliação ou usar **Pular avaliação**.
- Ao enviar com sucesso, o convite fecha automaticamente; ao pular, o convite não volta a aparecer para aquele pedido. A prevenção de avaliações duplicadas continua dependendo da validação já existente no Supabase.
- Textos e identificação do painel de avaliação atualizados para Gumbo Store.
- Leitura da chave Pix e do usuário de entrega corrigida por uma função RPC pública restrita, sem conceder leitura pública direta da tabela administrativa.

## Passo obrigatório no Supabase

Execute o arquivo `supabase_v1170_public_checkout_settings_rpc.sql` no SQL Editor do projeto Supabase. Sem essa função, o site não consegue ler com segurança a chave Pix e o usuário de entrega salvos no painel administrativo.

Depois, publique os arquivos do ZIP no repositório GitHub Pages e atualize o site limpando o cache do navegador.

## Observação

A atualização dos arquivos foi validada sintaticamente no JavaScript. A conexão real com o Supabase e o fluxo completo de compra precisam ser confirmados no projeto publicado após executar a migração SQL, pois dependem das configurações e dos dados reais da conta.
