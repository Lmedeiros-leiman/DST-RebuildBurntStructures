local pt = locale == "pt" or locale == "br"
local function T(en, br)
    return pt and br or en
end

name = T("Rebuild Burnt Structures", "Reconstruir Estruturas Queimadas")
description = T(
    "Burnt structures can be rebuilt through the same \"add materials\" menu as Pearl's house, for at most what hammering the remains and crafting a new one costs (at least 1 item). Nothing is free: stone and nitre cost a quarter, gold and nightmare fuel half. Tents and salt licks come back with the uses they had, plus a few.\n\nItems that fall out of a burning container still catch fire, but smolder for a fixed time (30 seconds by default) before bursting into flames, so there's time to save them.",
    "Estruturas queimadas podem ser reconstruídas pelo mesmo menu de \"adicionar materiais\" da casa da Pearl, por no máximo o que custa martelar os restos e construir de novo (no mínimo 1 item). Nada sai de graça: pedra e salitre custam um quarto, ouro e combustível do pesadelo metade. Barracas e lambedores de sal voltam com os usos que tinham, mais alguns.\n\nItens que caem de um container em chamas ainda pegam fogo, mas soltam fumaça por um tempo fixo (30 segundos por padrão) antes de virar chamas, dando tempo de salvá-los."
)
author = "Frytura"
version = "0.2.0"

api_version = 10
dst_compatible = true
dont_starve_compatible = false
reign_of_giants_compatible = false

-- The rebuild menu reads its slots from CONSTRUCTION_PLANS on the client.
all_clients_require_mod = true
client_only_mod = false

server_filter_tags = { "rebuild", "burnt" }

icon_atlas = "modicon.xml"
icon = "modicon.tex"

configuration_options = {
    {
        name = "rebuild",
        label = T("Rebuild burnt structures", "Reconstruir estruturas queimadas"),
        hover = T("A burnt structure with a recipe offers Rebuild.", "Uma estrutura queimada que tem receita oferece Reconstruir."),
        options = {
            { description = T("On", "Ligado"), data = true },
            { description = T("Off", "Desligado"), data = false },
        },
        default = true,
    },
    {
        name = "cost_percent",
        label = T("Rebuild cost", "Custo da reconstrução"),
        hover = T("Share of each ingredient to pay: burnable parts rounded down, valuable parts rounded up, stone and nitre half of that. At most vanilla's hammer-and-craft cost, at least 1 item.",
            "Parte de cada ingrediente a pagar: partes que queimam arredondadas para baixo, partes valiosas para cima, pedra e salitre metade disso. No máximo o custo de martelar e construir no vanilla, no mínimo 1 item."),
        options = {
            { description = "25%", data = 0.25 },
            { description = "35%", data = 0.35 },
            { description = "50%", data = 0.5 },
            { description = "75%", data = 0.75 },
        },
        default = 0.5,
    },
    {
        name = "smolder_time",
        label = T("Spilled item smolder time", "Tempo de fumaça dos itens derramados"),
        hover = T("Items that fall out of a burning container smolder this long before bursting into flames, whatever the fire around them.",
            "Itens que caem de um container em chamas soltam fumaça por esse tempo antes de virar chamas, seja qual for o fogo em volta."),
        options = {
            { description = T("Off", "Desligado"), data = 0 },
            { description = "15s", data = 15 },
            { description = "30s", data = 30 },
            { description = "60s", data = 60 },
        },
        default = 30,
    },
}
