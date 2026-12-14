-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

return {
    options = {
        indicator = {
            type = "choice",
            title = "Workspace indicator",
            default = "pills",
            choices = { "pills", "underline", "dots", "numbers", "minimal" },
        },
        compact = {
            type = "boolean",
            title = "Compact workspace groups",
            default = false,
        },
        occupiedBackground = {
            type = "boolean",
            title = "Highlight occupied workspaces",
            default = false,
        },
        showColumnGroups = {
            type = "boolean",
            title = "Show Niri column groups",
            default = false,
        },
        trail = {
            type = "boolean",
            title = "Jelly trail when switching workspaces",
            default = false,
        },
        trailSpeed = {
            type = "number",
            title = "Jelly trail speed",
            default = 1,
            min = 1,
            max = 4,
            step = 0.25,
        },
    },
}
