# Proposta: faixa de idade e limite de tempo

## Decidido (1º/12/2026)

Brian respondeu as três perguntas do fim:

1. **Duas faixas:** 4 e 5 anos, e 6 e 7 anos.
2. **Data de nascimento na primeira abertura**, e o app calcula a idade (em vez
   de só escolher a idade, como a seção 1 propunha). A idade sobe sozinha no
   aniversário. Dá para pular, e para mudar ou remover na Área dos pais. A data
   fica só no aparelho.
3. **Sem limite de tempo de tela:** os pais cuidam disso por conta própria. A
   seção 4 fica de fora.

A seção 2 (jogos e níveis por faixa) foi feita como está na tabela. A seção 3
(conteúdo novo para 6 e 7 anos) continua para depois.

O texto abaixo é a proposta original.

## O problema

Hoje o app mostra os 9 jogos para qualquer idade, e todo jogo começa no nível 1.
Para quem tem 4 anos, "Qual sílaba falta?" e "Montar a palavra" pedem leitura de
sílabas que ainda não chegou. Para quem tem 7, os níveis 1 e 2 de quase tudo são
fáceis demais, e o conteúdo acaba no nível 6 (contar até 20, palavras de 3
sílabas).

O código já tem metade do caminho: cada jogo tem `ageRange` no
`game_registry.dart`, e existe `getGamesForAge(age)`, que ninguém usa ainda. Os
`ageRange` atuais vão de 3 a 6, e o README também diz "3 a 6 anos", mas o público
é de 4 a 7.

## 1. Como escolher a idade

- **Onde:** na Área dos pais, que já tem o bloqueio. Uma linha "Idade da
  criança" com quatro botões grandes: 4, 5, 6, 7 anos.
- **Quando:** na primeira vez que o app abre, o adulto escolhe a idade (passando
  pelo bloqueio). Dá para pular; sem idade, vale o comportamento de hoje.
- **O que muda:** só o que aparece primeiro e o nível onde cada jogo começa. Nada
  fica proibido: um jogo "acima da idade" continua na tela, só que mais para o
  fim, e os níveis continuam abrindo com 2 estrelas como hoje.
- **Sem data de nascimento:** só a idade, guardada no aparelho. Assim não há dado
  pessoal e o adulto ajusta quando a criança fizer aniversário (ou o app sobe a
  idade sozinho um ano depois de escolhida, se preferir).

## 2. Jogos e níveis por faixa

Duas faixas bastam: **4 e 5 anos** (ainda não lê) e **6 e 7 anos** (começando a
ler, já conta e soma).

| Jogo | 4–5 anos | 6–7 anos |
|---|---|---|
| Jogo da Memória | começa no 1 | começa no 3 |
| Qual é a letra? | começa no 1 | começa no 3 |
| Quantos tem? | começa no 1 | começa no 3 |
| Colorir | começa no 1 | começa no 3 |
| Quebra-cabeça | começa no 1 | começa no 3 |
| Na caixa certa | começa no 1 | começa no 2 |
| Qual sílaba falta? | fim da lista | começa no 1, no topo |
| Montar a palavra | fim da lista | começa no 1, no topo |
| Quarto da Mia | sempre | sempre |

"Começa no 3" quer dizer que os níveis 1 a 3 já vêm abertos; os de baixo
continuam lá para quem quiser voltar.

Novos `ageRange` sugeridos, para `getGamesForAge` ordenar a tela inicial:
Memória, Letra, Quantos tem, Colorir, Quebra-cabeça e Quarto `[4, 7]`; Na caixa
certa `[4, 7]`; Sílaba e Montar a palavra `[5, 7]`.

## 3. Conteúdo novo para 6 e 7 anos (para depois)

O nível 6 de hoje acaba cedo para quem tem 7 anos. Ideias de níveis 7 e 8, sem
jogo novo:

- **Quantos tem?:** somar dois grupos ("2 maçãs e 3 maçãs, quantas são?"), até 10
  e depois até 20.
- **Montar a palavra:** palavras de 4 sílabas e palavras com sílabas de 3 letras
  (BRA, TRE).
- **Qual é a letra?:** ouvir uma palavra e tocar a letra com que ela começa.
- **Colorir:** cobrir palavras inteiras, que já existem no nível 5, com letra
  minúscula.

## 4. Limite de tempo de tela

- **Onde:** também na Área dos pais: "Tempo por dia" com Sem limite, 15, 30, 45 e
  60 minutos. Padrão: sem limite.
- **Como avisa:** a Mia avisa por voz 5 minutos antes ("Falta pouquinho para a
  gente descansar!"). No fim, o jogo em andamento termina a rodada, e a tela
  inicial mostra a Mia dormindo, sem botões de jogo. Só o adulto, pelo bloqueio,
  libera mais tempo hoje.
- **O que conta:** só o tempo com um jogo aberto; o relógio zera à meia-noite.
- **Tamanho:** cabe num PR separado, do mesmo porte do bloqueio dos pais
  (contador no `ProgressStore`, uma tela de descanso e testes).

## O que falta decidir

1. Duas faixas (4–5 e 6–7) ou uma por idade?
2. Pedir a idade na primeira abertura ou só deixar na Área dos pais?
3. Fazer o limite de tempo agora ou depois da faixa de idade?
