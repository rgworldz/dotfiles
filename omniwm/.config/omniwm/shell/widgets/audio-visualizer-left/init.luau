-- SPDX-License-Identifier: GPL-2.0-only
-- Left-side twin of audio-visualizer (own widget id; see
-- ../audio-visualizer/init.luau). Configure with reverse = true so the
-- spectrum reads continuously across the island pill (low bands nearest
-- the pill on both sides).

local av = require("../lib/av-bars")

function render(ctx)
    return av.render(ctx)
end

function popout(ctx)
    return av.popout(ctx)
end

function trigger(ctx, event)
    if event.name == "toggle-av" then
        av.toggle(ctx, event.value == "on")
    end
end
