# GuildaHub

Addon de guilda para **WoW: Forever** (interface 16001). Reúne em uma janela só o roster com funções, o banco de profissões e receitas, e a procura de grupo entre membros.

Tudo é trocado pelo canal de addon da guilda: só membros da sua guilda com o addon instalado veem os dados.

![Logo](GuildaHub-logo.png)

## Funções

- **Membros**: lista da guilda com nível, função (Tank / Healer / DPS), profissões e local, com filtros e botões de sussurrar e convidar.
- **Profissões**: quem tem cada profissão e em que nível, com busca por nome de receita.
- **Procurar Grupo**: anuncie que procura grupo ou que está montando um, escolha a masmorra e as funções, e veja os anúncios da guilda ao vivo.

## Instalação

- Pelo CurseForge: projeto [GuildaHub](https://www.curseforge.com/wow/addons/guildahub) (ID 1841395).
- Manual: copie a pasta `GuildaHub` deste repositório para `World of Warcraft\_forever_\Interface\AddOns\`.

No jogo, digite `/gh` para abrir. `/gh avisos` liga ou desliga os avisos de procura de grupo no chat.

## Estrutura

| Arquivo | Papel |
| --- | --- |
| `GuildaHub/Core.lua` | Dados salvos, eventos, utilitários e comando `/gh` |
| `GuildaHub/Comm.lua` | Fila de mensagens de addon no canal da guilda |
| `GuildaHub/Guild.lua` | Roster da guilda como o jogo informa |
| `GuildaHub/Profile.lua` | Perfil de cada membro: classe, nível, função, profissões e receitas |
| `GuildaHub/LFG.lua` | Anúncios de procura de grupo |
| `GuildaHub/UI.lua` | Janela principal e componentes compartilhados |
| `GuildaHub/Tabs/` | Uma aba por arquivo |
| `GuildaHub/Data.lua` | Lista de masmorras e atividades |

Cada aba se registra com `UI.AddTab`, então uma função nova entra como um arquivo novo em `Tabs/` mais uma linha no `.toc`.

## Limitações conhecidas

- O cliente bloqueia mensagens de addon dentro de instâncias; os anúncios saem quando o jogador sai da masmorra.
- A interface está só em português do Brasil.
- Não há interpretador Lua no fluxo de desenvolvimento: o teste é `/reload` dentro do jogo.

## Planejado

Agenda de raids, mural de pedidos, checagem de preparo para raid e DKP.

## Licença

[MIT](LICENSE)
