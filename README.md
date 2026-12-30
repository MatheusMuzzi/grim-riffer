<img src="icones/logo.png" width="140" align="right" alt="A Morte de capuz, com cara de palheta, e uma guitarra no lugar da foice">

# Grim Riffer

**Don't fear the riffer.** Teleprompter de tab, partitura e letra para o REAPER. ([English](#in-english))

Abra a tab ou a letra, aperte Gravar e toque. A tela acompanha o REAPER.

![Tab com o cursor no ponto em que o projeto está](imagens/tab.png)

- Tab, partitura ou letra no ponto exato do projeto, parado, tocando ou gravando
- Abre `.gp3 .gp4 .gp5 .gp .gpx`, tab em texto, MIDI, `.txt` e `.lrc`
- Gravar, tocar, pausar, repetir um trecho e metrônomo na própria janela
- Mostra sozinho a pista do instrumento que está armado para gravar
- A letra aparece antes da hora de cantar
- Lua puro: não precisa de SWS, ReaImGui nem de outra extensão

![Letra em tela cheia quando só a voz está armada](imagens/letra.png)

## Instalar
1. Baixe a pasta inteira (**Code > Download ZIP**) e guarde num lugar fixo.
2. No REAPER, abra **Actions > Show action list > New action > Load ReaScript…** e escolha `Instalar.lua`.
3. Rode a ação. Ela oferece um atalho e instala o ícone para a barra de ferramentas.

**Manual:** [LEIA-ME.md](LEIA-ME.md). **Para conhecer:** abra `exemplo/Exemplo.RPP`.

Testado no REAPER 7.86 para Mac (Apple Silicon) e no 7.61 para Windows 10. Linux ainda não foi testado; o que falta conferir no Windows está em [testes/WINDOWS.md](testes/WINDOWS.md).

## In English

A dockable teleprompter for REAPER: tablature, notation or lyrics that follow the edit cursor, playback and recording through the project tempo map. Opens Guitar Pro 3–8 files, text tabs, MIDI items, `.txt` and `.lrc`, and has record, play, pause, loop and metronome buttons. Pure Lua, no extensions needed.

To install, keep the folder in a fixed place, load `Instalar.lua` from REAPER's action list and run it. The interface is in Brazilian Portuguese for now. Tested on REAPER 7.86 (macOS) and 7.61 (Windows 10).

## Contribuir

O código está em `lib/`. Para rodar os testes: `python3 testes/roda.py`. Ele abre um REAPER separado e não mexe no seu.
Não envie tabs nem letras de músicas protegidas: use os exemplos de `exemplo/`, que são originais.

Licença: [MIT](LICENSE). O REAPER é um programa comercial da Cockos; este projeto não tem ligação com a empresa.
