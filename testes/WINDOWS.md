# Deixar o Grim Riffer pronto para o Windows

Até agora ele só rodou no Mac. Esta é a lista do que conferir, na ordem. Trabalhe num ramo `windows` e abra um pull request.

## 1. Testes automáticos
Precisa do REAPER 6 ou mais novo e do Python 3 (`py -m pip install pillow` é opcional, para as telas saírem em PNG).
```
py testes/roda.py
```
Se o REAPER estiver em outro lugar: `py testes/roda.py "D:/REAPER/reaper.exe"`. Tem que terminar em `TUDO CERTO`.
O próprio `roda.py` nunca rodou no Windows. Se ele parar em "nem começou", o REAPER de teste deve estar numa janela perguntando a placa de som.
No Mac isso se resolveu com três linhas de áudio no `reaper.ini` (veja `INI` no `roda.py`). No Windows, descubra as linhas equivalentes: escolha "Dummy Audio" uma vez nesse REAPER separado e olhe o que ele gravou no `reaper.ini` dele.

## 2. Olhar as telas
Compare `testes/saida/tela-tab.png` e `tela-letra.png` com `imagens/`:
- acentos certos e textos dentro dos botões (no Windows a fonte é Segoe UI, e Arial na tab);
- fórmula de compasso com cara de partitura: ela usa a fonte "Reavura", que vem com o REAPER;
- nitidez em tela com escala de 125% e 150% (`gfx.ext_retina`).

## 3. O que já se sabe que falta
- **Colar tab e colar letra:** só funciona no Mac (`area_transferencia`, em `lib/app.lua`). Ideia: `reaper.ExecProcess` com o `Get-Clipboard` do PowerShell, em UTF-8 e sem piscar janela preta.

## 4. Conferir à mão, no REAPER de verdade
Use `exemplo/Exemplo.RPP`.
- [ ] `Instalar.lua`: a ação aparece, o atalho funciona e o ícone entra na barra de ferramentas
- [ ] Abrir a tab pelo menu (a janela abre na pasta do projeto?) e arrastando o arquivo
- [ ] Arquivo e pasta com acento e espaço no nome, por exemplo `C:\Músicas\Canção nº 1\tab.gp5`
- [ ] Ctrl+R grava, espaço toca, Ctrl + rolagem muda o tamanho, e as outras teclas voltam para o REAPER
- [ ] Acoplar a janela, fechar o REAPER e abrir de novo: ela volta no mesmo lugar
- [ ] Salvar um projeto com a tab dentro da pasta dele e abrir no Mac (e o contrário)
- [ ] Tocar uma música inteira sem travar

## Regras
- O que mudar para o Windows não pode quebrar o Mac: rode os testes nos dois.
- `Teleprompter_Tab`, no código, é o nome antigo do app. Não troque: é a chave com que os projetos já salvos guardam a tab.
- Nada de tab ou letra de música protegida no repositório.
