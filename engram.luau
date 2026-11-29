--!strict
-- Read-only MCP calls in the active project's directory, over a fresh stdio process.
-- Only mem_search and mem_get_observation are used.

local json = require("./json")
local config = require("./config")

local engram = {}

engram.LIMIT = 20 -- Engram's own ceiling for one search.

local TIMEOUT_S = 30

-- Engram 3.4 has no "list recent with ids" tool. Its search matches substrings, newest update
-- first, whenever a term is shorter than 3 characters; every observation type holds a vowel,
-- so this lists the project's most recently updated memories.
local RECENT_QUERY = "a e i o u"

local INITIALIZE =
    '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"rune-engram-memory","version":"1.0.0"}}}'
local INITIALIZED = '{"jsonrpc":"2.0","method":"notifications/initialized"}'

export type Item = {
    id: number,
    title: string,
    kind: string,
    preview: string,
    truncated: boolean,
    scope: string,
    topic: string?,
    pinned: boolean,
    needsReview: boolean,
}

export type Record = {
    content: string,
    created: string?,
    revisions: string?,
}

-- `code` picks the message the view shows.
export type Failure = { code: string }

export type ListReply = { project: string?, items: { Item }?, failure: Failure? }
export type DetailReply = { record: Record?, failure: Failure? }

local function text(value: any): string
    return if type(value) == "string" then value else ""
end

-- One tool call over a fresh MCP session: the reply's envelope, or why there is none.
local function call(
    Process: ProcessService,
    directory: string,
    tool: string,
    arguments: string
): ({ [string]: any }?, Failure?)
    local request =
        `\{"jsonrpc":"2.0","id":2,"method":"tools/call","params":\{"name":{json.quote(tool)},"arguments":{arguments}}}`
    local out = Process:RunAsync({
        program = config.program,
        args = config.args,
        env = config.env,
        cwd = directory,
        stdin = `{INITIALIZE}\n{INITIALIZED}\n{request}\n`,
        timeout = TIMEOUT_S,
        encoding = "utf8",
    })
    if out.timedOut then
        return nil, { code = "timeout" }
    end
    if out.error ~= nil then
        return nil, { code = "start" }
    end
    for line in string.gmatch(out.stdout, "[^\r\n]+") do
        local message = json.decode(line)
        if type(message) == "table" and message.id == 2 then
            local result = message.result
            if type(result) ~= "table" or type(result.content) ~= "table" or type(result.content[1]) ~= "table" then
                return nil, { code = "protocol" }
            end
            local envelope = json.decode(text(result.content[1].text))
            if result.isError == true then
                local code = if type(envelope) == "table" then text(envelope.error_code) else ""
                if code == "unknown_project" or code == "ambiguous_project" then
                    return nil, { code = code :: string }
                end
                return nil, { code = "engram" }
            end
            if type(envelope) ~= "table" then
                return nil, { code = "protocol" }
            end
            return envelope, nil
        end
    end
    -- Do not expose potentially sensitive process output in the UI.
    return nil, { code = if out.code == 0 then "protocol" else "transport" }
end

local function item(raw: any): Item?
    if type(raw) ~= "table" or type(raw.id) ~= "number" then
        return nil
    end
    local topic = text(raw.topic_key)
    return {
        id = raw.id,
        title = text(raw.title),
        kind = text(raw.type),
        preview = text(raw.preview),
        truncated = raw.truncated == true,
        scope = text(raw.scope),
        topic = if topic ~= "" then topic else nil,
        pinned = raw.pinned == true,
        needsReview = raw.state == "needs_review",
    }
end

-- The project's memories: the latest ones for an empty `query`, else the matches. Yields.
function engram.listAsync(Process: ProcessService, directory: string, query: string): ListReply
    local recent = query == ""
    local searched = json.quote(if recent then RECENT_QUERY else query)
    local mode = if recent then ',"match_mode":"any"' else ""
    local arguments = `\{"query":{searched},"response_format":"compact","limit":{engram.LIMIT}{mode}}`
    local envelope, failure = call(Process, directory, "mem_search", arguments)
    if envelope == nil then
        return { failure = failure }
    end
    local items: { Item } = {}
    -- No `results` at all means no match.
    if type(envelope.results) == "table" then
        for _, raw in ipairs(envelope.results :: { any }) do
            local parsed = item(raw)
            if parsed ~= nil then
                table.insert(items, parsed)
            end
        end
    end
    local project = text(envelope.project)
    return { project = if project ~= "" then project else nil, items = items }
end

-- `mem_get_observation` answers `#id [type] title`, the content, then a metadata block that
-- starts at its last `Session:` line.
local function record(result: string): Record?
    local headerEnd = string.find(result, "\n", 1, true)
    if headerEnd == nil or string.match(result, "^#%d+ %[") == nil then
        return nil
    end
    local metaAt: number? = nil
    local from = headerEnd
    while true do
        local found = string.find(result, "\nSession: ", from, true)
        if found == nil then
            break
        end
        metaAt = found
        from = found + 1
    end
    if metaAt == nil then
        return nil
    end
    local meta = string.sub(result, metaAt)
    return {
        content = string.sub(result, headerEnd + 1, metaAt - 1),
        created = string.match(meta, "\nCreated: ([^\n]+)"),
        revisions = string.match(meta, "\nRevisions: (%d+)"),
    }
end

-- One memory in full. Yields.
function engram.getAsync(Process: ProcessService, directory: string, id: number): DetailReply
    local envelope, failure = call(Process, directory, "mem_get_observation", `\{"id":{string.format("%d", id)}}`)
    if envelope == nil then
        return { failure = failure }
    end
    local parsed = record(text(envelope.result))
    if parsed == nil then
        return { failure = { code = "protocol" } }
    end
    return { record = parsed }
end

return engram
