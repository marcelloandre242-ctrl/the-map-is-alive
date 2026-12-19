# The Map Is Alive

Survival RPG cooperativo para Roblox, jogado sobre as costas de **Mossback**, um gigante vivo que reage ao que os jogadores fazem.

Equipes de até 8 jogadores coletam recursos, fabricam ferramentas, constroem uma fortaleza, sobrevivem às noites e invasões, exploram cavernas e chefes e purificam ilhas corrompidas ao longo de uma campanha em 5 capítulos.

> Status: **em desenvolvimento**. Este repositório contém o código Luau do jogo; mapa, modelos, terreno e interface montada ficam no place do Roblox.

## Destaques técnicos

- **Servidor autoritativo**: o cliente só envia pedidos. O servidor valida alcance, ângulo, recarga, custo e nível antes de qualquer mudança, com limite de taxa por jogador e por remote (*token bucket*, `Server/Util.luau`).
- **Persistência segura**: perfil do jogador e mundo da equipe em DataStores separados, com `UpdateAsync`, trava de sessão, número de revisão, `BindToClose` e migração de schema versionada (`PlayerDataService`, `TeamWorldService`).
- **Multiplayer**: lobby com filas e grupos, convites e servidores reservados via `TeleportService` e `MemoryStoreService` (`LobbyService`, `PartyService`, `MatchSessionService`, `MatchTransport`, `QueueCore`), com testes de unidade em `ServerStorage/UnitTest`.
- **Progressão RPG**: 4 classes, árvores de talento (3 ramos × 5 nós), atributos centralizados em `Shared/Stats` e números de balanceamento em `Shared/BalanceConfig`.
- **Mundo vivo**: humor do gigante, eventos (espirro, coceira), corrupção dinâmica e purificação por ilha.
- **Conteúdo orientado a dados**: itens, receitas, construções, classes, armas, missões e ilhas em módulos de definição.
- **Desempenho**: `StreamingEnabled` com modelos persistentes, teleporte com *stream* prévio e efeitos visuais só no cliente.
- **Localização**: interface em 8 idiomas (`Shared/Locales`).

## Estrutura

```
src/
  ReplicatedStorage/Shared/        definições, configuração, remotes e localização (cliente + servidor)
  ServerScriptService/Server/      Main (bootstrap), Util, TargetRegistry, Events/
  ServerScriptService/Server/Services/   45 serviços de jogo (Init/Start com dependências injetadas)
  ServerStorage/Dev/               builders de mundo usados em modo Edit (terreno, vila, masmorras...)
  ServerStorage/UnitTest/          testes de unidade do matchmaking
  StarterPlayer/StarterPlayerScripts/   ClientMain + controllers de UI, combate, FX, câmera e áudio
```

`Server/Main` inicia os serviços numa ordem fixa: cada serviço expõe `Init(deps)` e `Start()`. O `PlayerDataService` inicia por último.

## Como rodar localmente

Requer [Roblox Studio](https://create.roblox.com/) e [Rojo](https://rojo.space/) 7.

```bash
rojo serve default.project.json
```

No Studio, conecte o plugin do Rojo ao servidor. Os scripts são sincronizados nos serviços correspondentes; o projeto usa `$ignoreUnknownInstances`, então o conteúdo do place (mapa, modelos, UI) é preservado.

Para persistência real no Studio, ative *Game Settings → Security → Enable Studio Access to API Services*.

## Tecnologias

Luau (strict / nonstrict) · Roblox Studio · DataStoreService · MemoryStoreService · TeleportService · AnalyticsService · Rojo

## Autor

Marcello André de Almeida · [github.com/marcelloandre242-ctrl](https://github.com/marcelloandre242-ctrl)
