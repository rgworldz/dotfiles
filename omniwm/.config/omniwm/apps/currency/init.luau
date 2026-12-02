-- Unit & Currency Converter for OmniWM

local CACHE_TTL_SECONDS = 3 * 3600
local DEFAULT_CURRENCY = "MYR"

local function format_number(value: number): string
    if value ~= value or math.abs(value) == math.huge then
        return "—"
    end
    local abs_val = math.abs(value)
    if abs_val == 0 then
        return "0"
    elseif abs_val >= 1000 then
        return string.format("%.2f", value)
    elseif abs_val >= 1 then
        local s = string.format("%.4f", value)
        s = s:gsub("0+$", ""):gsub("%.$", "")
        -- Keep at least 2 decimals for typical currency-like values if needed, or clean
        return s
    else
        local s = string.format("%.6f", value)
        return s:gsub("0+$", ""):gsub("%.$", "")
    end
end

local function format_money(value: number): string
    if value ~= value or math.abs(value) == math.huge then
        return "—"
    end
    if math.abs(value) >= 1 then
        return string.format("%.2f", value)
    end
    local s = string.format("%.4f", value)
    return s:gsub("0+$", ""):gsub("%.$", "")
end

-- Unit definitions: each category maps normalized unit -> factor to base unit
local UNIT_CATEGORIES = {
    length = {
        base = "m",
        units = {
            mm = 0.001, millimeter = 0.001, millimeters = 0.001,
            cm = 0.01, centimeter = 0.01, centimeters = 0.01,
            m = 1, meter = 1, meters = 1, metre = 1, metres = 1,
            km = 1000, kilometer = 1000, kilometers = 1000, kilometre = 1000, kilometres = 1000,
            ["in"] = 0.0254, inch = 0.0254, inches = 0.0254,
            ft = 0.3048, foot = 0.3048, feet = 0.3048,
            yd = 0.9144, yard = 0.9144, yards = 0.9144,
            mi = 1609.344, mile = 1609.344, miles = 1609.344,
            nmi = 1852,
        },
    },
    weight = {
        base = "g",
        units = {
            mg = 0.001, milligram = 0.001, milligrams = 0.001,
            g = 1, gram = 1, grams = 1,
            kg = 1000, kilogram = 1000, kilograms = 1000,
            t = 1000000, ton = 1000000, tonne = 1000000, tonnes = 1000000,
            oz = 28.349523125, ounce = 28.349523125, ounces = 28.349523125,
            lb = 453.59237, lbs = 453.59237, pound = 453.59237, pounds = 453.59237,
            st = 6350.29318, stone = 6350.29318,
        },
    },
    data = {
        base = "b",
        units = {
            bit = 0.125, bits = 0.125,
            b = 1, byte = 1, bytes = 1,
            kb = 1000, mb = 1e6, gb = 1e9, tb = 1e12, pb = 1e15,
            kib = 1024, mib = 1024 ^ 2, gib = 1024 ^ 3, tib = 1024 ^ 4, pib = 1024 ^ 5,
        },
    },
    time = {
        base = "s",
        units = {
            ms = 0.001, millisecond = 0.001, milliseconds = 0.001,
            s = 1, sec = 1, second = 1, seconds = 1,
            min = 60, mins = 60, minute = 60, minutes = 60,
            h = 3600, hr = 3600, hrs = 3600, hour = 3600, hours = 3600,
            d = 86400, day = 86400, days = 86400,
            wk = 604800, week = 604800, weeks = 604800,
            mo = 2629746, month = 2629746, months = 2629746,
            yr = 31556952, year = 31556952, years = 31556952,
        },
    },
    speed = {
        base = "mps",
        units = {
            mps = 1, ["m/s"] = 1,
            kph = 1 / 3.6, kmh = 1 / 3.6, ["km/h"] = 1 / 3.6,
            mph = 0.44704,
            kn = 0.514444, knot = 0.514444, knots = 0.514444,
            fps = 0.3048, ["ft/s"] = 0.3048,
        },
    },
    area = {
        base = "m2",
        units = {
            mm2 = 1e-6, cm2 = 1e-4, m2 = 1, sqm = 1, km2 = 1e6,
            ha = 10000, hectare = 10000, hectares = 10000,
            acre = 4046.8564224, acres = 4046.8564224,
            sqft = 0.09290304, ft2 = 0.09290304,
            sqin = 0.00064516, in2 = 0.00064516,
            sqyd = 0.83612736, yd2 = 0.83612736,
            sqmi = 2589988.110336, mi2 = 2589988.110336,
        },
    },
    volume = {
        base = "l",
        units = {
            ml = 0.001, l = 1, liter = 1, liters = 1, litre = 1, litres = 1,
            cm3 = 0.001, m3 = 1000,
            gal = 3.785411784, gallon = 3.785411784, gallons = 3.785411784,
            qt = 0.946352946, quart = 0.946352946,
            pt = 0.473176473, pint = 0.473176473,
            cup = 0.2365882365, cups = 0.2365882365,
            floz = 0.0295735295625,
            tbsp = 0.01478676478125,
            tsp = 0.00492892159375,
        },
    },
}

local TEMP_ALIASES = {
    c = "C", celsius = "C", centigrade = "C",
    f = "F", fahrenheit = "F",
    k = "K", kelvin = "K",
}

local CURRENCY_SYMBOLS = {
    ["$"] = "USD",
    ["€"] = "EUR",
    ["£"] = "GBP",
    ["¥"] = "JPY",
    ["₹"] = "INR",
    ["₩"] = "KRW",
    ["₱"] = "PHP",
    ["฿"] = "THB",
    ["rm"] = "MYR",
    ["s$"] = "SGD",
    ["a$"] = "AUD",
    ["c$"] = "CAD",
    ["hk$"] = "HKD",
    ["nz$"] = "NZD",
}

local function find_unit_category(unit: string): (string?, number?)
    local u = string.lower(unit)
    if TEMP_ALIASES[u] then
        return "temperature", 1
    end
    for cat_name, cat in pairs(UNIT_CATEGORIES) do
        local factor = cat.units[u]
        if factor then
            return cat_name, factor
        end
    end
    return nil, nil
end

local function convert_temperature(amount: number, from_u: string, to_u: string): number?
    local f = TEMP_ALIASES[string.lower(from_u)]
    local t = TEMP_ALIASES[string.lower(to_u)]
    if not f or not t then
        return nil
    end
    local celsius = amount
    if f == "F" then
        celsius = (amount - 32) * 5 / 9
    elseif f == "K" then
        celsius = amount - 273.15
    end
    if t == "C" then
        return celsius
    elseif t == "F" then
        return celsius * 9 / 5 + 32
    elseif t == "K" then
        return celsius + 273.15
    end
    return nil
end

-- Parse queries like:
-- "$100usd to myr", "$100", "100 usd in myr", "100usd->myr", "5km to mi", "-40c to f"
local function parse_query(text: string): (number?, string?, string?, boolean)
    local raw = string.gsub(text, ",", "")
    raw = string.gsub(raw, "^%s+", ""):gsub("%s+$", "")
    if raw == "" then
        return nil, nil, nil, false
    end

    -- Check leading currency symbol (e.g. $, €, £, ¥, RM, S$, A$, etc.)
    local sym_currency = nil
    local lower_raw = string.lower(raw)
    for _, prefix in ipairs({ "hk$", "nz$", "s$", "a$", "c$", "rm", "$", "€", "£", "¥", "₹", "₩", "₱", "฿" }) do
        if string.sub(lower_raw, 1, #prefix) == prefix then
            local rest = string.sub(raw, #prefix + 1)
            -- Only treat as symbol if followed by a number (possibly with spaces)
            if string.match(rest, "^%s*[%-]?[%d%.]") then
                sym_currency = CURRENCY_SYMBOLS[prefix]
                raw = string.gsub(rest, "^%s+", "")
                break
            end
        end
    end

    -- Match: <number> [from_unit] [to|in|->|=>] <to_unit>
    local num_str, from_u, sep, to_u = string.match(raw, "^([%-]?[%d%.]+)%s*([%a%d/]*)%s+(to|in|->|=>)%s+([%a%d/]+)$")
    if not num_str then
        num_str, from_u, to_u = string.match(raw, "^([%-]?[%d%.]+)%s*([%a%d/]*)%s*%->%s*([%a%d/]+)$")
    end
    if not num_str then
        num_str, from_u, to_u = string.match(raw, "^([%-]?[%d%.]+)%s*([%a%d/]*)%s+([%a%d/]+)$")
    end

    -- Implicit target: e.g. "$100" or "100usd" or "$100usd"
    if not num_str then
        num_str, from_u = string.match(raw, "^([%-]?[%d%.]+)%s*([%a%d/]*)$")
        if num_str then
            local amount = tonumber(num_str)
            if not amount then
                return nil, nil, nil, false
            end
            local resolved_from = if from_u and from_u ~= "" then from_u else sym_currency
            if resolved_from and #resolved_from == 3 and not find_unit_category(resolved_from) then
                return amount, string.upper(resolved_from), DEFAULT_CURRENCY, true
            end
        end
        return nil, nil, nil, false
    end

    local amount = tonumber(num_str)
    if not amount then
        return nil, nil, nil, false
    end

    local resolved_from = if from_u and from_u ~= "" then from_u else sym_currency
    if not resolved_from or resolved_from == "" or not to_u or to_u == "" then
        return nil, nil, nil, false
    end

    return amount, resolved_from, to_u, false
end

local function fail(instance, message: string)
    instance.state.error = message
    instance.state.detail = nil
end

local function set_success(instance, plain_value: string, display_unit: string, detail_text: string, query: string)
    instance.state.plain_result = plain_value
    instance.state.result = plain_value .. " " .. display_unit
    instance.state.detail = detail_text
    instance.state.error = nil
    omniwm.store.set("query", query)
end

local function copy_result(instance)
    local plain = instance.state.plain_result
    if not plain or plain == "" or plain == "—" then
        return
    end
    omniwm.clipboard.copy(plain)
    instance.state.detail = "Copied " .. plain .. " to clipboard"
end

local function apply_currency_rates(instance, amount: number, from_code: string, to_code: string, rates: { [string]: number }, label: string, query: string)
    local rate = rates[to_code]
    if type(rate) ~= "number" then
        fail(instance, "Unknown currency: " .. to_code)
        instance.state.result = nil
        instance.state.plain_result = nil
        return
    end
    local converted = amount * rate
    local detail = string.format("1 %s = %s %s · %s", from_code, format_money(rate), to_code, label)
    set_success(instance, format_money(converted), to_code, detail, query)
end

local function convert(instance, query: string, allow_network: boolean)
    local amount, from_u, to_u = parse_query(query)
    if not amount or not from_u or not to_u then
        if allow_network then
            fail(instance, "Try: $100usd to myr, 5km to mi, 72f to c")
            instance.state.result = nil
            instance.state.plain_result = nil
        end
        return
    end

    -- 1. Check physical / digital unit conversion
    local from_cat, from_factor = find_unit_category(from_u)
    local to_cat, to_factor = find_unit_category(to_u)

    if from_cat and to_cat then
        if from_cat ~= to_cat then
            fail(instance, "Cannot convert " .. from_u .. " (" .. from_cat .. ") to " .. to_u .. " (" .. to_cat .. ")")
            instance.state.result = nil
            instance.state.plain_result = nil
            return
        end
        local converted: number?
        if from_cat == "temperature" then
            converted = convert_temperature(amount, from_u, to_u)
        elseif from_factor and to_factor then
            converted = amount * from_factor / to_factor
        end
        if converted then
            local unit_label = if from_cat == "temperature" then ("°" .. string.upper(string.sub(to_u, 1, 1))) else to_u
            set_success(instance, format_number(converted), unit_label, from_cat:sub(1, 1):upper() .. from_cat:sub(2) .. " conversion", query)
        end
        return
    end

    if from_cat or to_cat then
        if allow_network then
            fail(instance, "Incompatible units: " .. from_u .. " and " .. to_u)
            instance.state.result = nil
            instance.state.plain_result = nil
        end
        return
    end

    -- 2. Currency conversion
    local from_code = string.upper(from_u)
    local to_code = string.upper(to_u)
    if #from_code ~= 3 or #to_code ~= 3 then
        if allow_network then
            fail(instance, "Unknown unit or currency: " .. from_u .. " / " .. to_u)
            instance.state.result = nil
            instance.state.plain_result = nil
        end
        return
    end

    if from_code == to_code then
        set_success(instance, format_money(amount), to_code, "Same currency", query)
        return
    end

    local cache_key = "rates_" .. from_code
    local cached = omniwm.store.get(cache_key)
    local now = os.time()
    if type(cached) == "table" and type(cached.rates) == "table" and type(cached.timestamp) == "number" then
        if (now - cached.timestamp) < CACHE_TTL_SECONDS then
            apply_currency_rates(instance, amount, from_code, to_code, cached.rates, "Cached rate", query)
            return
        end
    end

    if not allow_network then
        if type(cached) == "table" and type(cached.rates) == "table" then
            apply_currency_rates(instance, amount, from_code, to_code, cached.rates, "Cached (press Enter to refresh)", query)
        else
            instance.state.detail = "Press Enter to fetch live rate…"
            instance.state.error = nil
        end
        return
    end

    instance.state.error = nil
    instance.state.detail = "Fetching live rate…"
    local url = "https://open.er-api.com/v6/latest/" .. from_code
    local request, err = omniwm.http({
        url = url,
        response = "json",
        timeout = 15,
        maxBytes = 131072,
    }, function(result)
        local json = result.json
        if result.ok and type(json) == "table" and json.result == "success" and type(json.rates) == "table" then
            omniwm.store.set(cache_key, {
                timestamp = os.time(),
                rates = json.rates,
            })
            apply_currency_rates(instance, amount, from_code, to_code, json.rates, "Live rate", query)
        else
            -- Fallback to stale cache if offline
            if type(cached) == "table" and type(cached.rates) == "table" then
                apply_currency_rates(instance, amount, from_code, to_code, cached.rates, "Offline (stale cache)", query)
                return
            end
            local message = result.error
            if message == "network_not_approved" then
                message = "Allow open.er-api.com, then convert again."
            elseif message == "http_status" then
                message = "No rate for " .. from_code .. " to " .. to_code .. "."
            end
            fail(instance, message or "Request failed")
        end
    end)
    if not request then
        fail(instance, err or "Could not start the request")
    end
end

return {
    views = {
        window = function(ctx)
            local query = if ctx.state.query ~= nil then ctx.state.query else (omniwm.store.get("query") or "")
            local width = math.max(0, ctx.view.w - 40)
            local has_result = ctx.instance.state.plain_result ~= nil and ctx.instance.state.plain_result ~= ""
            return ui.column{ w = ctx.view.w, h = ctx.view.h, pad = 20, gap = 12, center = false, fill = "background",
                ui.text{ text = "Converter", size = 22, color = "foreground" },
                ui.row{ gap = 10,
                    ui.input{
                        key = "query",
                        w = math.max(0, width - 110),
                        h = 36,
                        text = query,
                        placeholder = "$100usd to myr · 5km to mi · 72f to c",
                        color = "foreground",
                        focus = true,
                        onChange = function(next, event)
                            local text = event.text or ""
                            next.state.query = text
                            convert(next.instance, text, false)
                        end,
                        onCommit = function(next, event)
                            local text = event.text or next.state.query or ""
                            next.state.query = text
                            if next.instance.state.plain_result and next.instance.state.plain_result ~= "" then
                                copy_result(next.instance)
                            else
                                convert(next.instance, text, true)
                            end
                        end,
                    },
                    ui.stack{ w = 100, h = 36, fill = "accent", radius = 8,
                        onClick = function(next)
                            convert(next.instance, next.state.query or query, true)
                        end,
                        ui.text{ text = "Convert", color = "foreground", size = 14 } },
                },
                ui.row{ gap = 12,
                    ui.text{
                        text = ctx.instance.state.result or "",
                        size = 28,
                        color = "foreground",
                    },
                    if has_result then
                        ui.stack{ w = 72, h = 28, fill = "secondaryBackground", radius = 6,
                            onClick = function(next)
                                copy_result(next.instance)
                            end,
                            ui.text{ text = "Copy", color = "foreground", size = 12 } }
                    else nil,
                },
                ui.text{
                    text = ctx.instance.state.error or ctx.instance.state.detail or "Supports currency ($100usd to myr), length, weight, temp, data, time, speed, area, volume.",
                    w = width,
                    wrap = true,
                    size = 13,
                    color = "secondaryForeground",
                },
            }
        end,
    },
}
