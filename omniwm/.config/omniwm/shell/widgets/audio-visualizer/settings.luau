-- SPDX-License-Identifier: GPL-2.0-only

return {
    options = {
        bars = {
            type = "number",
            title = "Bars",
            default = 32,
            min = 3,
            max = 96,
            step = 1,
        },
        barWidth = {
            type = "number",
            title = "Bar width",
            default = 4,
            min = 1,
            max = 16,
            step = 0.5,
        },
        fillWidth = {
            type = "number",
            title = "Fill width px (0 = intrinsic)",
            default = 0,
            min = 0,
            max = 4000,
            step = 10,
        },
        height = {
            type = "number",
            title = "Max height px (0 = auto)",
            default = 0,
            min = 0,
            max = 400,
            step = 1,
        },
        color = {
            type = "string",
            title = "Color (role or #rrggbb, flat mode only)",
            default = "accent",
            maxLength = 64,
        },
        flame = {
            type = "boolean",
            title = "Flame tongues (off = flat bars)",
            default = true,
        },
        sensitivity = {
            type = "number",
            title = "Sensitivity",
            default = 1.2,
            min = 0.3,
            max = 3,
            step = 0.05,
        },
    },
}
