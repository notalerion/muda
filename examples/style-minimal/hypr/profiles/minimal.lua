local function paint(ctx)
    ctx.set_config({ general = { col = {
        active_border   = "rgb(" .. ctx.look.accent:sub(2) .. ")",
        inactive_border = "rgb(3a514a)",
    } } })
end

return {
    config = {
        general    = { border_size = 2, gaps_in = 5, gaps_out = 10 },
        decoration = { rounding = 12 },
    },
    apply   = paint,
    restyle = paint,
}
