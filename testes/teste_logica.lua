-- Testes da lógica pura. Roda dentro do REAPER (Lua embutido). Devolve função(pasta_dos_arquivos, escreve).
return function(DIR, out)
  local U, M = require("util"), require("modelo")
  local GP, GF, L, A, I, S = require("gp345"), require("gpif"), require("letra"), require("ascii"), require("midi"), require("sincronia")
  local ok, ruim = 0, 0
  local function testa(nome, cond, det) if cond then ok = ok + 1 else ruim = ruim + 1; out("FALHOU  " .. nome .. "  " .. tostring(det or "")) end end
  local function igual(nome, a, b) testa(nome, a == b, ("obtido=%s esperado=%s"):format(tostring(a), tostring(b))) end

  local function despeja(m)
    local r = { ("tempo %d"):format(math.floor(m.tempo)) }
    for i, c in ipairs(m.compassos) do
      r[#r + 1] = ("c%d %d/%d ini=%s fim=%s alt=%s sec=%s"):format(i, c.num, c.den, c.rep_ini and 1 or 0, c.rep_fim or 0, c.alt or 0, c.secao or "")
    end
    for _, p in ipairs(m.pistas) do
      r[#r + 1] = ("pista %s [%s]"):format(p.nome, table.concat(p.cordas, " "))
      for i, c in ipairs(p.compassos) do
        for _, b in ipairs(c.vozes[1]) do
          local ns = {}
          table.sort(b.notas, function(a, z) return a.corda < z.corda end)
          for _, n in ipairs(b.notas) do
            local bd = n.bend and n.bend.pontos
            local f = (n.pm and "p" or "") .. (n.hopo and "h" or "") .. (n.slide == 1 and "s" or "") .. (n.slide == 2 and "l" or "") .. (n.vib and "v" or "") ..
              (n.morta and "x" or "") .. (n.fantasma and "g" or "") .. (n.lig and "t" or "") .. (n.harm == "natural" and "n" or "") .. (n.harm == "pinch" and "q" or "") ..
              (n.letring and "L" or "") .. (n.trem and "T" or "") .. (n.acento and "a" or "") .. (bd and (bd[#bd][2] == 0 and "B" or "b") or "")
            ns[#ns + 1] = n.corda .. "." .. n.casa .. f
          end
          r[#r + 1] = ("%d @%.1f +%.1f %s %s%s"):format(i, b.ini, b.dur, #ns > 0 and table.concat(ns, "+") or "r", b.acorde or "", b.texto or "")
        end
      end
    end
    return table.concat(r, "\n") .. "\n"
  end
  local function compara(nome, obt, esp, troca)
    if troca then obt, esp = troca(obt), troca(esp) end
    if obt == esp then testa(nome, true) return end
    local a, b = U.linhas(obt), U.linhas(esp)
    for i = 1, math.max(#a, #b) do if a[i] ~= b[i] then testa(nome, false, ("linha %d\n   obtido:   %s\n   esperado: %s"):format(i, a[i], b[i])) return end end
  end
  local function le(n) local f = assert(io.open(DIR .. "/" .. n, "rb")); local s = f:read("a"); f:close(); return s end
  local relogio = reaper and reaper.time_precise or os.clock

  ---------------------------------------------------------------- importadores
  local esp, espG = le("riff.esperado.txt"), le("grande.esperado.txt")
  compara("gp5 5.10", despeja(GP.le(le("riff.gp5"))), esp)
  compara("gp5 5.00", despeja(GP.le(le("riff_500.gp5"))), esp)
  compara("gp4 4.06", despeja(GP.le(le("riff.gp4"))), esp)
  -- o GP3 não tem palm mute, vibrato, harmônico pinch, tremolo, acento nem slide ligado
  compara("gp3 3.00", despeja(GP.le(le("riff.gp3"))), esp, function(s)
    return (s:gsub("(%d%.%d+)(%a*)", function(n, f) return n .. f:gsub("l", "s"):gsub("[pvqTa]", "") end))
  end)
  compara("gp 7/8", despeja(GF.le_gp(le("riff.gp"))), esp)
  local t0 = relogio()
  local G1 = GP.le(le("grande.gp5"))
  local t1 = relogio()
  local G2 = GF.le_gp(le("grande.gp"))
  local t2 = relogio()
  compara("grande gp5", despeja(G1), espG)
  compara("grande gp", despeja(G2), espG)
  out(("  importar 200 compassos x 6 pistas: .gp5 %.0f ms, .gp %.0f ms"):format((t1 - t0) * 1000, (t2 - t1) * 1000))

  local d3 = GP.le(le("desencontrada.gp3"))
  compara("gp3 em Ré com 6/4 e 8/4", despeja(d3), le("desencontrada.esperado.txt"))
  igual("gp3 afinação guitarra/baixo", M.nome_afinacao(d3.pistas[1].cordas) .. " / " .. M.nome_afinacao(d3.pistas[4].cordas), "D G C F A D / D G C F")
  testa("gp3 bateria", d3.pistas[5].percussao and not d3.pistas[1].percussao)
  igual("gp3 armadura", d3.compassos[1].tom .. d3.compassos[22].tom, "-1-1")
  igual("gp3 andamentos", (function() local r = {} for _, t in ipairs(d3.tempos) do r[#r + 1] = t.compasso .. ":" .. t.bpm end return table.concat(r, " ") end)(), "9:168 15:200 17:126")
  igual("gp3 alavanca", d3.pistas[1].compassos[3].vozes[1][1].alavanca[2][2], -1.0)

  local mus = GP.le(le("riff.gp5"))
  igual("mudança de bpm", mus.tempos[1] and mus.tempos[1].compasso .. ":" .. mus.tempos[1].bpm, "12:120")
  igual("bpm no gp", (function() local g = GF.le_gp(le("riff.gp")); return g.tempos[1].compasso .. ":" .. g.tempos[1].bpm end)(), "12:120")

  ---------------------------------------------------------------- arquivos ruins: mensagem amigável, nunca estouro
  for _, n in ipairs({ "cortado.gp5", "lixo.gp5", "cortado.gp", "embaralhado.gp", "vazio.gp", "embaralhado.gp5" }) do
    local s = le(n)
    local f = n:match("gp5$") and GP.le or GF.le_gp
    local c, e = pcall(f, s)
    if n == "embaralhado.gp5" then testa(n, c or (type(e) == "table" and e.amigavel), e) -- pode até abrir com notas erradas
    else testa(n .. " recusado com mensagem", not c and type(e) == "table" and e.amigavel, tostring(e)) end
    if not c and type(e) == "table" then out("  " .. n .. " -> " .. e.amigavel:gsub("\n", " ")) end
  end
  for _, arq in ipairs({ "riff.gp5", "desencontrada.gp3" }) do -- 200 corrupções ao acaso em cada: sem erro interno nem laço sem fim
    local base, x, internos, prim = le(arq), 12345, 0, nil
    for _ = 1, 200 do
      local s = base
      for _ = 1, 6 do
        x = (x * 1103515245 + 12345) & 0x7fffffff; local p = x % #s + 1
        x = (x * 1103515245 + 12345) & 0x7fffffff; s = s:sub(1, p - 1) .. string.char(x >> 8 & 255) .. s:sub(p + 1)
      end
      local c, e = pcall(GP.le, s)
      if not c and not (type(e) == "table" and e.amigavel) then internos = internos + 1; prim = prim or tostring(e) end
    end
    testa("200 corrupções de " .. arq .. " sem erro interno", internos == 0, internos .. " " .. tostring(prim))
  end

  ---------------------------------------------------------------- repetições
  local function ordem(m, o) local r = {} for _, s in ipairs(M.expande(m, o)) do r[#r + 1] = s.c end return table.concat(r, " ") end
  igual("expansão do exemplo", ordem(mus), "1 2 1 3 4 5 6 7 8 9 8 9 10 11 12 13 14")
  igual("sem expandir", ordem(mus, { expandir = false }), "1 2 3 4 5 6 7 8 9 10 11 12 13 14")
  local function cs(t) return { compassos = t } end
  igual("repetição simples x3", ordem(cs { { rep_ini = true }, { rep_fim = 3 }, {} }), "1 2 1 2 1 2 3")
  igual("repetição sem início marcado", ordem(cs { {}, { rep_fim = 2 }, {}, { rep_fim = 2 } }), "1 2 1 2 3 4 3 4")
  igual("finais 1-2-3", ordem(cs { { rep_ini = true }, { alt = 3, rep_fim = 3 }, { alt = 4 }, {} }), "1 2 1 2 1 3 4")
  igual("final 1 com dois compassos", ordem(cs { { rep_ini = true }, { alt = 1 }, { rep_fim = 2 }, { alt = 2 }, {} }), "1 2 3 1 4 5")
  igual("final 2 também fecha", ordem(cs { { rep_ini = true }, { alt = 1, rep_fim = 2 }, { alt = 2, rep_fim = 2 }, {} }), "1 2 1 3 4")
  igual("D.C. al Fine", ordem(cs { {}, { alvos = { "Fine" } }, { saltos = { "DaCapoAlFine" } }, {} }), "1 2 3 1 2")
  igual("D.S. al Coda", ordem(cs { {}, { alvos = { "Segno" } }, { saltos = { "DaCoda" } }, { saltos = { "DaSegnoAlCoda" } }, { alvos = { "Coda" } }, {} }), "1 2 3 4 2 3 5 6")
  igual("D.C. usa o último final", ordem(cs { { rep_ini = true }, { alt = 1, rep_fim = 2 }, { alt = 2 }, { saltos = { "DaCapo" } }, {} }), "1 2 1 3 4 1 3 4 5")
  igual("repetição em um compasso só", ordem(cs { { rep_ini = true, rep_fim = 4 }, {} }), "1 1 1 1 2")

  local seq = M.expande(mus)
  local sil = M.silencios(mus, mus.pistas[1], seq, 4)
  igual("silêncio da guitarra 1", #sil == 1 and ("%d:%.0f>%d:%.0f"):format(sil[1].k0, sil[1].t0, sil[1].k1, sil[1].t1), "12:3840>15:0")

  ---------------------------------------------------------------- âncoras
  -- a tab tem 22 compassos; o projeto (4/4) tem 8 iguais, 10 no lugar dos 8 do meio, e depois 6 iguais
  do
    local function mapa(bpm) -- projeto todo em 4/4, começando em 0
      local q = 60 / bpm
      return { qn = function(t) return t / q end, t_qn = function(x) return x * q end, info = function() return 4, 4 end,
        tempo = function(m, b) return (m * 4 + b) * q end,
        compasso = function(t) local x = t / q; local m = math.floor(x / 4 + 1e-9); return m, x - m * 4, 4, 4 end }
    end
    local mp = mapa(120) -- 2 s por compasso
    local sq = M.expande(d3)
    local s = S.nova(d3, sq, { ancoras = { { c = 1, vez = 1, m = 2, b = 0 }, { c = 9, vez = 1, m = 10, b = 0 }, { c = 17, vez = 1, m = 20, b = 0 } } }, mp)
    local function em(t, o) local k, tk = (o or s):posicao(t); return ("%d+%.2f"):format(k, tk / M.PPQ) end
    igual("antes da 1ª âncora", em(2), "0+0.00")
    igual("na 1ª âncora", em(4), "1+0.00")
    igual("antes do trecho", em(4 + 7 * 2 + .5), "8+1.00")
    igual("na borda de entrada", em(20), "9+0.00")
    -- no trecho a tab tem 4 de 6/4, 2 de 4/4 e 2 de 8/4 = 48 semínimas; o projeto tem 10 compassos = 40 (fator 1,2; 0,5 s cada)
    igual("dentro: 5 s depois = 12 semínimas da tab", em(25), "11+0.00")
    igual("dentro, no 1º de 8/4", em(20 + 36 / 1.2 * .5), "15+4.00")
    igual("fim do trecho", em(40 - .5 / 1.2 * .5), "16+7.50")
    igual("na borda de saída", em(40), "17+0.00")
    igual("depois do trecho", em(40 + 3 * 2 + 1), "20+2.00")
    igual("último compasso", em(40 + 5 * 2 + 1.5), "22+3.00")
    local k = s:posicao(40 + 6 * 2 + .1); testa("depois do fim da tab", k > #sq, k)
    igual("tempo do fim", s:fim(), 52.0)
    for _, t in ipairs({ 4, 9.3, 20, 23.7, 31.4, 39.9, 40, 47.1 }) do
      local kk, tk = s:posicao(t); testa("ida e volta em " .. t, math.abs(s:tempo(kk, tk) - t) < 1e-6, s:tempo(kk, tk))
    end
    local _, nd, _, tr = s:divergencias()
    igual("trecho esticado avisado", #tr .. " " .. tr[1].k0 .. "-" .. tr[1].k1 .. " " .. tr[1].ct .. "x" .. tr[1].cp .. " " .. nd, "1 9-16 8x10 0")
    local s1 = S.nova(d3, sq, { ancoras = { { c = 1, vez = 1, m = 2, b = 0 } } }, mp)
    igual("uma âncora = compasso a compasso", (s1:posicao(4 + 15 * 2 + 1)), 16)
    local _, n1, p1 = s1:divergencias(); igual("uma âncora avisa fórmulas", n1 .. " " .. p1, "6 9")
    testa("âncora cruzada recusada", s:ancora(12, 3, 0)); igual("âncoras intactas", #s.cfg.ancoras, 3)
    testa("âncora nova aceita", s:ancora(13, 15, 2) == nil); igual("âncora em tempo quebrado", em(2 * 15 + 1), "13+0.00")
    s:apaga_ancora(13); igual("apagar âncora", #s.anc, 3)
    local sc = S.nova(d3, sq, { modo = "corrido", ancoras = { { c = 1, vez = 1, m = 2, b = 0 } } }, mp)
    igual("modo corrido", em(4 + (32 + 24 + 8 + 2) * .5, sc), "15+2.00")
    igual("sem âncora = compasso 1", (S.nova(d3, sq, {}, mp):posicao(2.1)), 2)
    igual("ajuste fino", em(20.25, S.nova(d3, sq, { ajuste_ms = 250, ancoras = { { c = 1, vez = 1, m = 2, b = 0 } } }, mp)), "9+0.00")
  end

  ---------------------------------------------------------------- ligação por nome
  local sug = M.sugere({ { id = "a", nome = "Guitarra L" }, { id = "b", nome = "SOLO gtr" }, { id = "c", nome = "Baixo Tajima" }, { id = "d", nome = "Voz principal" }, { id = "e", nome = "Bateria original" } }, mus.pistas)
  igual("sugestões", ("%s %s %s %s %s"):format(sug.a, sug.b, sug.c, sug.d, sug.e), "1 2 3 letra nil")
  sug = M.sugere({ { id = "a", nome = "GTR 1 esq" }, { id = "b", nome = "Guitarra 2 dir" }, { id = "c", nome = "BAIXO" }, { id = "d", nome = "VOX" }, { id = "e", nome = "Violão" } }, d3.pistas)
  igual("sugestões gp3", ("%s %s %s %s %s"):format(sug.a, sug.b, sug.c, sug.d, sug.e), "1 2 4 letra 3")

  ---------------------------------------------------------------- letra
  local ls = L.de_texto("[Verso]\nprimeira linha\n\nsegunda linha\r\n[Refrão]\nterceira")
  igual("letra texto", #ls .. tostring(ls[1].titulo) .. tostring(ls[3].espaco), "5truetrue")
  L.marca(ls, 2, 4, 0); L.marca(ls, 3, 5, 2.5); L.marca(ls, 5, 7, 0)
  local a, p = L.atual(ls, 5, 1); igual("linha atual", a .. ">" .. p, "2>3")
  a, p = L.atual(ls, 5, 2.5); igual("linha atual na marca", a .. ">" .. p, "3>5")
  L.marca(ls, 2, 6, 0); igual("remarcar apaga marcas fora de ordem", tostring(ls[3].m), "nil")
  local lrc = L.de_lrc("[ti:x]\n[offset:0]\n[00:02.00]um\n[00:04.50][00:08.00]dois\n", function(t) return t // 2, t % 2 * 2 end, 1)
  igual("lrc", ("%d %s %d %d %.1f"):format(#lrc, lrc[2].texto, lrc[1].m, lrc[2].m, lrc[2].b), "3 dois 1 2 3.0")
  -- antecedência: linha 1 vai de 2 a 4 s; linha 2 começa em 10 s, sem fim; linha 3 em 14 s; tempo = compasso * 2 + b
  local lf = L.de_lrc("[00:02.00]um\n[00:04.00]\n[00:10.00]dois\n[00:14.00]três\n", function(t) return t // 2, t % 2 end, 0)
  igual("lrc: tempo sem texto vira o fim da linha", ("%d %d %s"):format(#lf, lf[1].mf, tostring(lf[2].mf)), "3 2 nil")
  local function fase(t, antec) local x, y = L.atual(lf, t // 2, t % 2); local f, e = L.fase(lf, x, y, t, function(m, b) return m * 2 + b end, antec or 2); return tostring(f) .. tostring(e) end
  igual("letra antes da hora", table.concat({ fase(-.1), fase(0), fase(2), fase(3.9), fase(4), fase(7.9), fase(8), fase(10) }, " "), "nilnil 1vem 1canta 1canta 1feita 1feita 2vem 2canta")
  igual("letra antes da hora, sem fim marcado", table.concat({ fase(12.9), fase(13), fase(14), fase(99) }, " "), "2canta 3vem 3canta 3canta")
  igual("letra sem antecedência", table.concat({ fase(1.9, 0), fase(2, 0), fase(9.9, 0), fase(10, 0) }, " "), "nilnil 1canta 1feita 2canta")
  L.marca(lf, 1, 1, .5); igual("remarcar apaga o fim antigo", tostring(lf[1].mf), "nil")
  local lg = L.do_guitarpro(mus, seq)
  igual("letra embutida", lg and lg[1].texto .. "/" .. (lg[2] and lg[2].texto or "?"), "Esta linha é inventada/só pra testar a tela")

  ---------------------------------------------------------------- tab em texto
  local tx = A.le("[Riff]\ne|----------------|----------------|\nB|----------------|----5h7---------|\nG|----------------|------------9b11-|\nD|--2---2---------|----------------|\nA|--2---2---3p2---|--<12>----------|\nD|--0---0-------x-|----------------|\n", 4, 4)
  igual("ascii compassos/afinação", #tx.compassos .. " " .. M.nome_afinacao(tx.pistas[1].cordas) .. " " .. tostring(tx.compassos[1].secao), "2 D A D G B E Riff")
  local v1, v2 = tx.pistas[1].compassos[1].vozes[1], tx.pistas[1].compassos[2].vozes[1]
  igual("ascii notas", ("%d %d %s %s"):format(#v1, #v1[1].notas, tostring(v1[3].notas[1].hopo), tostring(v1[5].notas[1].morta)), "5 3 true true")
  igual("ascii técnicas", ("%s %s %.1f"):format(v2[1].notas[1].harm, tostring(v2[2].notas[1].hopo), v2[4].notas[1].bend.pontos[2][2]), "natural true 1.0")
  testa("ascii recusa texto comum", not pcall(A.le, "só um texto\nsem tab"))

  ---------------------------------------------------------------- MIDI: acorde, tercina, nota que atravessa a barra
  local comps, q = {}, 8
  for i = 1, 3 do local n = i == 2 and 5 or 4; comps[i] = { num = n, den = 4, qn0 = q, qn1 = q + n }; q = q + n end
  local nt = {}
  local function add(x, d, ...) for _, m in ipairs({ ... }) do nt[#nt + 1] = { qn0 = 8 + x, qn1 = 8 + x + d, midi = m } end end
  add(0, .48, 40); add(.5, .5, 43); add(1, .9, 45, 52, 57); add(2.02, .3, 47); add(2.34, .3, 48); add(2.66, .3, 50); add(3, 2, 52)
  local mi = I.converte(nt, comps, I.AFINACOES[1][2], "t")
  local d = {}
  for _, b in ipairs(mi.pistas[1].compassos[1].vozes[1]) do d[#d + 1] = b.val .. (b.tn and "t" or "") .. (b.pausa and "r" or "x" .. #b.notas) end
  igual("midi compasso 1", table.concat(d, " "), "8x1 8x1 4x3 8tx1 8tx1 8tx1 4x1")
  local b2 = mi.pistas[1].compassos[2].vozes[1]
  igual("midi ligadura na barra", tostring(b2[1].notas[1] and b2[1].notas[1].lig) .. " " .. b2[1].val .. " " .. tostring(b2[2].pausa), "true 4 true")
  local certo = true
  for _, c in ipairs(mi.pistas[1].compassos) do for _, b in ipairs(c.vozes[1]) do for _, n in ipairs(b.notas) do if n.midi ~= I.AFINACOES[1][2][n.corda] + n.casa then certo = false end end end end
  testa("midi alturas conferem", certo)

  ---------------------------------------------------------------- serialização e caminhos
  local vv = U.desserializa(U.desescapa(U.escapa(U.serializa({ a = 1, b = { "x|\n%", true, 2.5 }, c = false }))))
  igual("serialização", vv.a .. vv.b[1] .. tostring(vv.b[2]) .. vv.b[3] .. tostring(vv.c), "1x|\n%true2.5false")
  testa("desserializa lixo", U.desserializa("{s999:abc") == nil and U.desserializa("") == nil)
  igual("relativo dentro", U.relativo("/a/b/c/x.gp5", "/a/b"), "c/x.gp5")
  igual("relativo ao lado", U.relativo("/a/b/tabs/x.gp5", "/a/b/proj"), "../tabs/x.gp5")
  igual("volta ao absoluto", U.absoluto("../tabs/x.gp5", "/a/b/proj"), "/a/b/tabs/x.gp5")
  igual("relativo no Windows", U.relativo("C:\\a\\b\\c\\x.gp5", "C:\\a\\b"), "c/x.gp5")
  igual("relativo ao lado no Windows", U.relativo("C:\\a\\b\\tabs\\x.gp5", "C:\\a\\b\\proj"), "../tabs/x.gp5")
  igual("absoluto no Windows", U.absoluto("../tabs/x.gp5", "C:\\a\\b\\proj"), "C:\\a\\b/tabs/x.gp5")
  igual("fora fica absoluto", U.relativo("/z/x.gp5", "/a/b"), "/z/x.gp5")

  ---------------------------------------------------------------- símbolos musicais lidos do Reavura.otf (Windows)
  if reaper and reaper.GetOS():find("Win") then
    local f = require("reavura").abre(reaper.GetExePath() .. "/Plugins/Reavura.otf")
    testa("Reavura.otf lido", f)
    local ruins = {}
    for _, c in ipairs({ 0xE050, 0xE052, 0xE062, 0xE064, 0xE069, 0xE080, 0xE081, 0xE082, 0xE083, 0xE084, 0xE085, 0xE086, 0xE087, 0xE088, 0xE089, 0xE0A2, 0xE0A3, 0xE0A4, 0xE0A9,
      0xE240, 0xE241, 0xE242, 0xE243, 0xE244, 0xE245, 0xE260, 0xE261, 0xE262, 0xE4E3, 0xE4E4, 0xE4E5, 0xE4E6, 0xE4E7, 0xE4E8, 0xE4E9, 0xE610, 0xE612 }) do
      local area = 0
      for _, q in ipairs(f and f:faixas(c, 40) or {}) do area = area + q[3] * q[4] end
      if area < 10 or area > 1600 then ruins[#ruins + 1] = ("%X=%.0f"):format(c, area) end
    end
    testa("todos os símbolos usados têm desenho", #ruins == 0, table.concat(ruins, " "))
  end
  testa("sem a fonte, segue sem erro", require("reavura").abre(DIR .. "/nao_existe.otf") == nil and require("reavura").abre(DIR .. "/lixo.gp5") == nil)
  out(("LÓGICA: %d ok, %d falhas"):format(ok, ruim))
  return ruim
end
