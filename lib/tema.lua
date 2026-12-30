-- tema.lua: cores (0..1) e nomes de fonte.
local function c(h) return { (h >> 16 & 255) / 255, (h >> 8 & 255) / 255, (h & 255) / 255 } end
return {
  escuro = {
    fundo = c(0x14161B), painel = c(0x1D2027), linha = c(0x4B505C), barra = c(0x7C8393), numero = c(0xF4F6FA), apagado = c(0x8D94A3),
    fraco = c(0x5F6675), realce = c(0xFFB938), compasso = c(0x2F6FED), compasso_a = .20, cursor = c(0xFFB938), gravando = c(0xFF4D4D),
    secao = c(0x7CC4FF), aviso = c(0xFF9A3D), texto = c(0xE8EBF1), marca = c(0x14161B), botao = c(0x2A2E38), botao2 = c(0x3A4050), ancora = c(0x5BD6A0) },
  claro = {
    fundo = c(0xFBFBF9), painel = c(0xEDEEF0), linha = c(0xA9AEB8), barra = c(0x5A606C), numero = c(0x101216), apagado = c(0x5E6470),
    fraco = c(0x9AA0AB), realce = c(0xD9480F), compasso = c(0x2F6FED), compasso_a = .13, cursor = c(0xD9480F), gravando = c(0xD91E1E),
    secao = c(0x1257B8), aviso = c(0xB54708), texto = c(0x1B1E24), marca = c(0xFFFFFF), botao = c(0xDFE2E7), botao2 = c(0xCBD0D8), ancora = c(0x0E8F5B) },
}
