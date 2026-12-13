-- Invisible spacer used to keep the outer widgets clear of the bar pill's
-- rounded ends. Place it first in `leading` or last in `trailing`.
function render(ctx)
    local settings = ctx.data.settings or {}
    local width = tonumber(settings.width) or 24
    return ui.box{ w = math.max(0, width), h = 1 }
end
