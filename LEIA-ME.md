# Grim Riffer: manual

Mostra o que tocar **no ponto em que o REAPER está**. Parado, segue o cursor de edição; tocando ou gravando, segue a reprodução.
Cursor em 30 s = a tab já aparece no compasso de 30 s. Só grava ou arma faixa quando você clica.

## Instalar (uma vez)
1. No REAPER: **Actions > Show action list > New action > Load ReaScript…** e escolha `Instalar.lua`.
2. Rode a ação "Instalar.lua". Ela registra o Grim Riffer, instala o ícone e oferece um atalho de teclado.
3. **Botão na barra:** botão direito na barra de ferramentas do REAPER > **Customize toolbar… > Add…**, procure "Grim Riffer"
   e, em **Icon**, escolha `grim-riffer`. O botão fica aceso enquanto a janela está aberta.
4. Para prender a janela na tela do REAPER: **Ver > Acoplar a janela**.

Deixe a pasta onde está: o REAPER roda o programa a partir dela.

Para conhecer: abra `exemplo/Exemplo.RPP`, rode a ação e clique em pontos diferentes da linha do tempo.

## Usar numa música
1. **Abrir > Arquivo de tab** (ou arraste o arquivo para a janela). Aceita `.gp3 .gp4 .gp5 .gp .gpx`, tab em texto e MIDI de um item.
   Deixe o arquivo dentro da pasta do projeto: assim o projeto pode mudar de lugar sem perder a tab.
2. **Acerte o começo:** ponha o cursor do REAPER onde a tab começa, clique com o **botão direito** no compasso 1 da tab e escolha **Ancorar aqui**.
3. **Ligue as faixas:** Instrumento > Ligar faixas do REAPER às pistas da tab. Depois, armar a faixa já mostra a pista certa.
   Armar só a voz mostra a letra na tela inteira.

### Quando a gravação tem mais ou menos compassos que a tab
Ponha **uma âncora no começo e outra no fim do trecho diferente** (botão direito no compasso, com o cursor no lugar certo).
Entre as duas, a tab é esticada ou encolhida para caber e ganha uma linha verde tracejada. Depois da última, volta a andar 1 para 1.
As âncoras aparecem em **Sincronia**, onde dá para editar, apagar ou ajustar em milissegundos.

Aviso laranja "tab 6/4 · projeto 4/4": a fórmula do compasso é diferente nos dois lados. Confira se falta uma âncora ali.

**Sincronia > Aplicar BPM e compassos do arquivo** troca o mapa de tempo do projeto. Não use se o mapa foi feito em cima da gravação.

## Gravar sem sair da janela
A barra de baixo tem **Início, Parar, Tocar, Pausar, Gravar, Loop** e **Clique** (o metrônomo do REAPER).
- **Gravar** usa a faixa armada. Sem nenhuma armada, ele pergunta qual e arma; clique em Gravar de novo para começar.
- **Repetir um trecho:** botão direito num compasso > **Loop: começa neste compasso** e, no último, **Loop: termina neste compasso**.
  O trecho ganha uma faixa verde em cima. Durante a gravação, **Início** fica bloqueado.
- Para esconder a barra: **Ver > Controles do REAPER embaixo**.

## Letra
1. **Letra > Abrir arquivo** (`.txt` ou `.lrc`) ou **Colar letra** (por enquanto, colar só funciona no Mac). Uma linha por frase; `[Refrão]` vira título.
2. **Letra > Marcar do começo**, dê play com **P** e aperte **espaço** quando cada linha começar. Backspace desfaz, Esc termina.
3. **Ver > Letra embaixo da tab** mostra as duas juntas.

Cada linha aparece grande e branca **antes da hora**, com quatro bolinhas contando os tempos, e fica amarela quando é para cantar.
O padrão é 2 segundos; mude em **Letra > Mostrar cada linha antes da hora**. A linha atual não sai da tela antes de acabar.
No `.lrc`, um tempo sem texto (`[00:16.19]`) diz onde a linha anterior acaba.

Os tempos ficam presos ao compasso: se o BPM mudar, a letra acompanha.

## Atalhos (com a janela do Grim Riffer em foco)
No Windows, onde está Cmd use Ctrl.

| Ação | Como |
|---|---|
| Play/stop | espaço |
| Gravar / parar de gravar | Cmd+R |
| Voltar ao início | Home |
| Ligar/desligar o loop | `r` |
| Voltar para onde o cursor está | Esc |
| Levar o cursor do REAPER a um compasso | clique nele |
| Levar o cursor a uma nota | Shift + clique |
| Criar ou apagar âncora | botão direito no compasso |
| Tamanho | `+` e `-`, ou Cmd + rolagem |
| Espiar adiante (parado) | rolagem |
| Tema claro/escuro | `t` |
| Marcar letra | `m` |

As outras teclas devolvem o teclado ao REAPER; aperte de novo.

## Bom saber
- Tudo fica salvo dentro do projeto (`.RPP`): salve com Cmd+S.
- MusicXML e `.ptb` não abrem: exporte como `.gp5` ou `.gp`.
- Bateria aparece com o número MIDI da peça. Em **Ver > Partitura** fica mais legível.
- MIDI não guarda corda nem casa: a digitação é uma sugestão.
