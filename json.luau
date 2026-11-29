--!strict
-- The contract has no JSON service for process output, so this decodes what Engram's MCP
-- server writes (Go's `encoding/json`) and quotes the strings the plugin sends.

local json = {}

local MAX_DEPTH = 64

local ESCAPES: { [string]: string } = {
    ['"'] = '"',
    ["\\"] = "\\",
    ["/"] = "/",
    b = "\b",
    f = "\f",
    n = "\n",
    r = "\r",
    t = "\t",
}

local function skipSpace(s: string, i: number): number
    return (string.find(s, "[^ \t\r\n]", i)) or #s + 1
end

local function decodeString(s: string, i: number): (string, number)
    local parts: { string } = {}
    local from = i + 1
    while true do
        local at = string.find(s, '["\\]', from)
        if at == nil then
            error("unterminated string")
        end
        table.insert(parts, string.sub(s, from, at - 1))
        if string.sub(s, at, at) == '"' then
            return table.concat(parts), at + 1
        end
        local escape = string.sub(s, at + 1, at + 1)
        if escape == "u" then
            local code = tonumber(string.sub(s, at + 2, at + 5), 16)
            if code == nil then
                error("bad unicode escape")
            end
            from = at + 6
            if code >= 0xD800 and code <= 0xDBFF and string.sub(s, from, from + 1) == "\\u" then
                local low = tonumber(string.sub(s, from + 2, from + 5), 16)
                if low ~= nil and low >= 0xDC00 and low <= 0xDFFF then
                    code = 0x10000 + (code - 0xD800) * 0x400 + (low - 0xDC00)
                    from += 6
                end
            end
            if code >= 0xD800 and code <= 0xDFFF then
                code = 0xFFFD
            end
            table.insert(parts, utf8.char(code))
        else
            local plain = ESCAPES[escape]
            if plain == nil then
                error("bad escape")
            end
            table.insert(parts, plain)
            from = at + 2
        end
    end
end

local function decodeValue(s: string, i: number, depth: number): (any, number)
    if depth > MAX_DEPTH then
        error("too deep")
    end
    i = skipSpace(s, i)
    local c = string.sub(s, i, i)
    if c == '"' then
        return decodeString(s, i)
    elseif c == "{" then
        local object: { [string]: any } = {}
        i = skipSpace(s, i + 1)
        if string.sub(s, i, i) == "}" then
            return object, i + 1
        end
        while true do
            i = skipSpace(s, i)
            if string.sub(s, i, i) ~= '"' then
                error("expected a key")
            end
            local key, afterKey = decodeString(s, i)
            i = skipSpace(s, afterKey)
            if string.sub(s, i, i) ~= ":" then
                error("expected a colon")
            end
            local value, afterValue = decodeValue(s, i + 1, depth + 1)
            object[key] = value
            i = skipSpace(s, afterValue)
            local sep = string.sub(s, i, i)
            if sep == "}" then
                return object, i + 1
            elseif sep ~= "," then
                error("expected a comma")
            end
            i += 1
        end
    elseif c == "[" then
        local array: { any } = {}
        local count = 0
        i = skipSpace(s, i + 1)
        if string.sub(s, i, i) == "]" then
            return array, i + 1
        end
        while true do
            local value, afterValue = decodeValue(s, i, depth + 1)
            count += 1
            array[count] = value
            i = skipSpace(s, afterValue)
            local sep = string.sub(s, i, i)
            if sep == "]" then
                return array, i + 1
            elseif sep ~= "," then
                error("expected a comma")
            end
            i += 1
        end
    elseif string.sub(s, i, i + 3) == "true" then
        return true, i + 4
    elseif string.sub(s, i, i + 4) == "false" then
        return false, i + 5
    elseif string.sub(s, i, i + 3) == "null" then
        return nil, i + 4
    end
    local first, last = string.find(s, "^-?%d+%.?%d*", i)
    if first == nil or last == nil then
        error("unexpected character")
    end
    local _, exponent = string.find(s, "^[eE][+-]?%d+", last + 1)
    local stop = exponent or last
    return tonumber(string.sub(s, i, stop)), stop + 1
end

-- The decoded value, or nil when `source` isn't one whole JSON value. JSON `null` reads nil.
function json.decode(source: string): any
    local ok, value = pcall(function(): any
        local decoded, after = decodeValue(source, 1, 1)
        if skipSpace(source, after) <= #source then
            error("trailing text")
        end
        return decoded
    end)
    return if ok then value else nil
end

-- `text` as a JSON string literal, quotes included.
function json.quote(text: string): string
    local escaped = string.gsub(text, '[%c"\\]', function(c: string): string
        if c == '"' or c == "\\" then
            return "\\" .. c
        end
        return string.format("\\u%04x", string.byte(c))
    end)
    return '"' .. escaped .. '"'
end

return json
