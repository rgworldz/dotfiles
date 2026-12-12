-- SPDX-License-Identifier: GPL-2.0-only

return {
    options = {
        active = {
            type = "boolean",
            title = "Active",
            default = true,
        },
        bars = {
            type = "number",
            title = "Bars",
            default = 16,
            min = 3,
            max = 96,
            step = 1,
        },
        fill = {
            type = "boolean",
            title = "Fill center bar space (center slot)",
            default = false,
        },
        reverse = {
            type = "boolean",
            title = "Reverse band order (left-side strip)",
            default = false,
        },
        shift = {
            type = "number",
            title = "Shift px toward/under island (signed)",
            default = 0,
            min = -400,
            max = 400,
            step = 1,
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
        barWidth = {
            type = "number",
            title = "Bar width",
            default = 3,
            min = 1,
            max = 16,
            step = 0.5,
        },
        gap = {
            type = "number",
            title = "Gap between bars",
            default = 2,
            min = 0,
            max = 12,
            step = 0.5,
        },
        color = {
            type = "string",
            title = "Color (role or #rrggbbaa)",
            default = "accent",
            maxLength = 64,
        },
        sensitivity = {
            type = "number",
            title = "Sensitivity",
            default = 1,
            min = 0.3,
            max = 3,
            step = 0.05,
        },
        mirrored = {
            type = "boolean",
            title = "Mirror bars around the baseline",
            default = false,
        },
        hideWhenSilent = {
            type = "boolean",
            title = "Hide when spectrum access is denied",
            default = false,
        },
    },
}
