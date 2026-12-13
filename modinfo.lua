local pt = locale == "pt" or locale == "br"
local function T(en, br)
    return pt and br or en
end

name = T("Rebuild Burnt Structures", "Reconstruir Estruturas Queimadas")
description = T(
    "Burnt structures can be rebuilt through the same \"add materials\" menu as Pearl's house, for part of the recipe: cheap, never free. Boards and logs cost half, stone and nitre a quarter, gold, nightmare fuel and other valuable parts half rounded up. A part hammering would give back in full isn't charged, and a rebuild costs at least 1 item. Tents and salt licks come back with the uses they had, plus a few.",
    "Estruturas queimadas podem ser reconstruídas pelo mesmo menu de \"adicionar materiais\" da casa da Pearl, por parte da receita: barato, nunca de graça. Tábuas e toras custam metade, pedra e salitre um quarto, ouro, combustível do pesadelo e outras partes valiosas metade arredondada para cima. Uma parte que martelar devolveria inteira não é cobrada, e reconstruir custa no mínimo 1 item. Barracas e lambedores de sal voltam com os usos que tinham, mais alguns."
)
author = "Frytura"
version = "0.2.1"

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
        hover = T("Starting share of each ingredient: burnable parts rounded down, valuable parts rounded up, stone and nitre half of that. Parts hammering gives back aren't charged; at least 1 item.",
            "Parte inicial de cada ingrediente: partes que queimam arredondadas para baixo, partes valiosas para cima, pedra e salitre metade disso. Partes que martelar devolve não são cobradas; no mínimo 1 item."),
        options = {
            { description = "25%", data = 0.25 },
            { description = "35%", data = 0.35 },
            { description = "50%", data = 0.5 },
            { description = "75%", data = 0.75 },
        },
        default = 0.5,
    },
    -- Spilled-item smolder is switched off (see SMOLDER_ENABLED in modmain.lua
    -- for why); its option is kept here, commented out, for when it returns.
    --[[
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
    ]]
}
