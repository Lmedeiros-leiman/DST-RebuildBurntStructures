local pt = locale == "pt" or locale == "br"
local function T(en, br)
    return pt and br or en
end

name = T("Rebuild Burnt Structures", "Reconstruir Estruturas Queimadas")
description = T(
    "Burnt structures can be rebuilt through the same \"add materials\" menu as Pearl's house, for part of their recipe: the burnable parts at a discount and one of each rare part. Stone and metal survived the fire and are free.\n\nItems that fall out of a burning container still catch fire, but smolder for a fixed time (30 seconds by default) before bursting into flames, so there's time to save them.",
    "Estruturas queimadas podem ser reconstruídas pelo mesmo menu de \"adicionar materiais\" da casa da Pearl, por parte da receita: as partes que queimam com desconto e uma de cada parte rara. Pedra e metal sobreviveram ao fogo e saem de graça.\n\nItens que caem de um container em chamas ainda pegam fogo, mas soltam fumaça por um tempo fixo (30 segundos por padrão) antes de virar chamas, dando tempo de salvá-los."
)
author = "Frytura"
version = "0.1.0"

api_version = 10
dst_compatible = true
dont_starve_compatible = false
reign_of_giants_compatible = false

-- The rebuild menu reads its slots from CONSTRUCTION_PLANS on the client.
all_clients_require_mod = true
client_only_mod = false

server_filter_tags = { "rebuild", "burnt" }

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
        label = T("Burnable parts cost", "Custo das partes que queimam"),
        hover = T("Share of each burnable ingredient to pay, rounded down, at least 1. Rare parts cost 1, stone and metal are free.",
            "Parte de cada ingrediente que queima a pagar, arredondada para baixo, no mínimo 1. Partes raras custam 1, pedra e metal saem de graça."),
        options = {
            { description = "25%", data = 0.25 },
            { description = "50%", data = 0.5 },
            { description = "75%", data = 0.75 },
            { description = "100%", data = 1 },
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
