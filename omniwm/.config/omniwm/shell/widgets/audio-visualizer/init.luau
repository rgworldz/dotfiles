-- SPDX-License-Identifier: GPL-2.0-only
-- Right/long strip instance; drawing lives in shell/lib/av-bars.luau.
-- The host dedupes bar widgets by name, so the left side uses the
-- audio-visualizer-left wrapper id.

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
