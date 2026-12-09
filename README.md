# Xadrez África ♟

Comunidade digital para aproximar jogadores, clubes e amantes do xadrez africano.

## Stack inicial
- Frontend estático HTML/CSS/JavaScript (compatível com GitHub Pages).
- Supabase Auth para contas e sessões.
- Supabase Postgres para perfis, partidas e ratings.
- RLS ativo nas tabelas públicas.

## Supabase
O frontend usa o projeto dedicado `reqmzwtktbvysihascrz` e uma chave **publishable**. Esta chave é concebida para uso no browser; nunca colocar aqui `service_role` ou uma secret key.

Tabelas iniciais:
- `profiles`
- `games`
- `player_ratings`

## Publicação
O repositório pode ser publicado como site estático pelo GitHub Pages. Em Settings → Pages, selecionar **Deploy from a branch**, branch `main`, pasta `/ (root)`, e guardar. URL esperada: https://luciobendinhaadao.github.io/Xadrez-frica-/

## Nota
A aplicação está numa primeira estrutura funcional. As políticas de acesso e o fluxo de validação de resultados/rankings devem ser endurecidos antes de disponibilizar partidas classificadas em produção.
