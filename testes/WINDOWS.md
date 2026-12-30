# Grim Riffer no Windows

O que já foi conferido no Windows e o que ainda falta. Conferido no Windows 10 com REAPER 7.61 (x64), tela em 100%.

## 1. Testes automáticos
Precisa do REAPER 6 ou mais novo e do Python 3 (`py -m pip install pillow` é opcional, para as telas saírem em PNG).
```
py testes/roda.py
```
Se o REAPER estiver em outro lugar: `py testes/roda.py "D:/REAPER/reaper.exe"`. Tem que terminar em `TUDO CERTO`; leva cerca de um minuto.

O que o `roda.py` acerta no `reaper.ini` separado para o REAPER do Windows não parar em janela nenhuma (veja `INI`):
- `[audioconfig]` com `mode=4`: é o "Dummy Audio". Sem isso ele pergunta a placa de som e o teste nem começa.
- `vstpath64` numa pasta vazia: sem isso ele examina todos os plugins VST da máquina antes de abrir, o que pode passar de um minuto.

O aviso de licença aparece, mas não segura o teste. Use uma pasta de caminho curto: o Windows limita o caminho a 260 caracteres.

## 2. Telas
Compare `testes/saida/tela-tab.png` e `tela-letra.png` com `imagens/`.
- [x] Acentos certos e textos dentro dos botões (Segoe UI, e Arial na tab)
- [x] Fórmula de compasso, colchetes, claves e pausas com cara de partitura. No Windows o REAPER só carrega a fonte "Reavura" quando alguém abre
      a notação do editor MIDI; por isso `lib/reavura.lua` lê os contornos direto do `Plugins/Reavura.otf` dele
- [x] Disposição em 125% e 150%, com a escala forçada no código
- [ ] Nitidez numa tela que esteja mesmo em 125% ou 150% (o que o REAPER põe em `gfx.ext_retina`)

## 3. Colar tab e colar letra
- [x] Funciona, com acento, emoji e texto grande, e sem piscar janela preta. O PowerShell grava o texto num arquivo temporário, apagado logo depois:
      ler pela saída do `reaper.ExecProcess` trava acima de 4 KB

## 4. No REAPER, com `exemplo/Exemplo.RPP`
Conferido num REAPER com configuração separada e "Dummy Audio".
- [x] `Instalar.lua` registra a ação e copia os ícones; a ação abre a janela e fica marcada como ligada
- [ ] `Instalar.lua`: escolher o atalho na janela que ele oferece e pôr o ícone na barra de ferramentas
- [x] Abrir a tab: a janela abre na pasta do projeto, e soltar o arquivo na janela funciona (evento simulado, sem o Explorer)
- [x] Arquivo e pasta com acento e espaço no nome (os testes inteiros também passam dentro de `Músicas/Canção nº 1`)
- [x] Ctrl+R grava e para, espaço toca e para, Ctrl + rolagem muda o tamanho, e as outras teclas voltam para o REAPER
- [x] Acoplar a janela, fechar o REAPER e abrir de novo: ela volta acoplada
- [x] Tocar o exemplo inteiro (36 s): 31 quadros por segundo, o mais lento em 15 ms
- [ ] Tocar e gravar uma música longa com a placa de som de verdade
- [ ] Salvar no Windows um projeto com a tab dentro da pasta dele e abrir no Mac (o contrário funciona: o exemplo foi salvo no Mac)

## Regras
- O que mudar para o Windows não pode quebrar o Mac: rode os testes nos dois.
- `Teleprompter_Tab`, no código, é o nome antigo do app. Não troque: é a chave com que os projetos já salvos guardam a tab.
- Nada de tab ou letra de música protegida no repositório.
