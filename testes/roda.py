#!/usr/bin/env python3
"""Roda todos os testes num REAPER separado, sem tocar na configuração nem nos projetos do seu.
Uso: python3 roda.py [caminho do programa REAPER]     (no Windows: py roda.py)
Deixa em testes/saida/: resultado.txt e as telas (PNG com Pillow instalado; senão, PPM)."""
import os, pathlib, shutil, subprocess, sys, time
AQUI = pathlib.Path(__file__).resolve().parent
SAIDA, CONF = AQUI / 'saida', AQUI / 'saida' / 'reaper-teste'
PADRAO = {'darwin': '/Applications/REAPER.app/Contents/MacOS/REAPER', 'win32': r'C:\Program Files\REAPER (x64)\reaper.exe'}
# sem tela de abertura, sem procurar atualização e podendo abrir junto com o REAPER do usuário
INI = '[reaper]\nmultinst=1\nsplash=0\nverchk=0\nloadlastproj=0\nundomaxmem=16\nwnd_w=560\nwnd_h=300\nwnd_x=100\nwnd_y=100\nwnd_state=0\n'
# sem "coreaudiobs", o REAPER do Mac para numa janela perguntando qual placa de som usar
if sys.platform == 'darwin': INI += 'coreaudiobs=512\ncoreaudioindevnew=<none>\ncoreaudiooutdevnew=<default system output>\n'
# no Windows ele faz a mesma pergunta sem [audioconfig] (mode=4 é "Dummy Audio"), e antes dela examina todos os plugins VST da máquina,
# o que leva mais de um minuto ou parar na ativação de algum: a pasta de VST aponta para um lugar vazio
if sys.platform == 'win32': INI += 'vstpath64=%s\nvstfullstate=49989\n[audioconfig]\nmode=4\ndummy_srate=44100\ndummy_blocksize=1024\n' % (CONF / 'sem-vst')


def main():
    prog = sys.argv[1] if len(sys.argv) > 1 else PADRAO.get(sys.platform) or shutil.which('reaper')
    if not prog or not os.path.exists(prog): sys.exit('Não achei o REAPER. Passe o caminho: python3 roda.py "<programa>"')
    shutil.rmtree(SAIDA, ignore_errors=True); CONF.mkdir(parents=True); (SAIDA / 'arq').mkdir()
    shutil.copytree(AQUI.parent / 'exemplo', SAIDA / 'exemplo')
    (CONF / 'reaper.ini').write_text(INI, encoding='utf-8')
    for s in (('gera_arquivos.py', SAIDA / 'arq'), ('esperado.py', SAIDA / 'arq'), ('gera_projeto.py', SAIDA / 'arq', SAIDA / 'arq')):
        subprocess.run([sys.executable, '-X', 'utf8', '-B', str(AQUI / s[0]), *map(str, s[1:])], check=True, stdout=subprocess.DEVNULL)
    args = ['-newinst', '-nosplash', '-ignoreerrors', '-cfgfile', str(CONF / 'reaper.ini'), '-new', str(AQUI / 'roda.lua')]
    app = prog.split('.app/')[0] + '.app' if '.app/' in prog else None
    # no Mac, abre escondido e sem roubar o teclado; o "open" sai logo, então o processo é achado pela pasta de configuração
    p = subprocess.Popen(['open', '-n', '-g', '-j', '-a', app, '--args', *args] if app else [prog, *args], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    res, fim = SAIDA / 'resultado.txt', time.time() + 180
    try:
        while not res.exists() and time.time() < fim and (app or p.poll() is None): time.sleep(.3)
    finally:
        # fecha só o REAPER que este programa abriu
        if app: subprocess.run(['pkill', '-f', 'cfgfile ' + str(CONF / 'reaper.ini')])
        elif p.poll() is None: p.kill(); p.wait() # sem esperar, o Windows ainda segura os arquivos da pasta de teste
    if not res.exists():
        a = SAIDA / 'andamento.txt'
        sys.exit('O REAPER de teste não respondeu. Veja se ele parou em alguma janela (licença, áudio, erro do script).\nEtapas: ' + (', '.join(a.read_text(encoding='utf-8').split('\n')[:-1]) if a.exists() else 'nem começou'))
    txt = res.read_text(encoding='utf-8'); print(txt, end='')
    try:
        from PIL import Image
        for f in SAIDA.glob('*.ppm'): Image.open(f).save(f.with_suffix('.png')); f.unlink()
    except ImportError: pass
    sys.exit(0 if 'TUDO CERTO' in txt else 1)


if __name__ == '__main__': main()
