--!strict
-- The memory dialog: a search over a list of memories, and one memory in full. Every state the
-- read can be in (loading, empty, failed, no project) has its own block with a way forward.

local ui = require("@opencode/ui")
local engram = require("./engram")

local view = {}

export type ListState = {
    status: string, -- "loading" | "ready" | "failed" | "no-directory"
    query: string,
    project: string?,
    items: { engram.Item },
    failure: string?,
}

export type DetailState = {
    item: engram.Item,
    status: string, -- "loading" | "ready" | "failed"
    record: engram.Record?,
    failure: string?,
}

export type Model = {
    list: ListState,
    detail: DetailState?,
    lastOpened: number?,
    copied: boolean,
}

export type Callbacks = {
    onSearch: UiHandler,
    onRecent: UiHandler,
    onRefresh: UiHandler,
    onRetry: UiHandler,
    onBack: UiHandler,
    onCopy: UiHandler,
    onRetryDetail: UiHandler,
    open: (id: number) -> UiHandler,
}

local TITLE = table.freeze({ size = 13, weight = "medium" :: FontWeight, lineHeight = 18, color = "text-strong" :: Color } :: UiTextProps)
local BODY = table.freeze({ size = 13, lineHeight = 20, color = "text-weak" :: Color } :: UiTextProps)
local SMALL = table.freeze({ size = 12, lineHeight = 16, color = "text-weak" :: Color } :: UiTextProps)
local RULE = table.freeze({ w = "full", h = 1, fill = "border-weak" :: Color } :: UiBoxProps)
local CENTERED = table.freeze({ w = "full", grow = 1, minH = 0, center = true, pad = 24 } :: UiBoxProps)

-- A preview on one line, without the Markdown marks that only mean something rendered.
local function oneLine(value: string): string
    local plain = string.gsub(value, "%*%*", "")
    plain = string.gsub(plain, "%s+", " ")
    return (string.match(plain, "^%s*#*%s*(.-)%s*$")) or plain
end

local function badges(I18n: I18nService, item: engram.Item): { UiNode }
    local nodes: { UiNode } = {}
    if item.kind ~= "" then
        table.insert(nodes, ui.badge({ key = "kind", text = item.kind }))
    end
    if item.pinned then
        table.insert(nodes, ui.badge({ key = "pinned", text = I18n:T("badge.pinned") }))
    end
    if item.needsReview then
        table.insert(nodes, ui.badge({ key = "review", text = I18n:T("badge.review") }))
    end
    return nodes
end

-- A centered block: what happened, why, and the one thing to do next.
local function message(key: string, title: string, body: string, action: UiNode?, icon: string?): UiNode
    local children: { UiNode } = {}
    if icon ~= nil then
        table.insert(children, ui.icon(icon, { color = "status-danger" }))
    end
    table.insert(children, ui.text(title, TITLE, { textAlign = "center", wrap = true, w = "full" }))
    table.insert(children, ui.text(body, BODY, { textAlign = "center", wrap = true, w = "full" }))
    if action ~= nil then
        table.insert(children, ui.row({ pt = 4 }, { action }))
    end
    return ui.col(CENTERED, { key = key, role = "status" }, {
        ui.col({ w = "full", maxW = 420, gap = 8, align = "center" }, children),
    })
end

local function loading(I18n: I18nService): UiNode
    return ui.col(CENTERED, { key = "memory-loading", role = "status" }, {
        ui.col({ w = "full", maxW = 420, gap = 10, align = "center" }, {
            ui.loader({}),
            ui.text(I18n:T("loading.title"), TITLE, { textAlign = "center" }),
            ui.text(I18n:T("loading.hint"), SMALL, { textAlign = "center", wrap = true, w = "full" }),
        }),
    })
end

local function summary(I18n: I18nService, list: ListState): string
    if list.status == "loading" then
        return if list.query == "" then I18n:T("summary.loadingRecent") else I18n:T("summary.searching", { query = list.query })
    end
    -- With nothing to count, the body's empty block says it.
    if list.status ~= "ready" or #list.items == 0 then
        return ""
    end
    local count = #list.items
    local capped = count >= engram.LIMIT
    if list.query == "" then
        return I18n:T(if capped then "summary.recentCapped" else "summary.recent", { count = count })
    end
    return I18n:T(if capped then "summary.resultsCapped" else "summary.results", { count = count, query = list.query })
end

local function row(I18n: I18nService, item: engram.Item, selected: boolean, onPress: UiHandler): UiNode
    local head: { UiNode } = badges(I18n, item)
    table.insert(head, ui.text(item.title, TITLE, { key = "title", truncate = true, grow = 1, shrink = true, minW = 0 }))
    table.insert(head, ui.text(`#{string.format("%d", item.id)}`, SMALL, { key = "id", tabular = true, color = "text-weaker" }))
    return ui.option({
        key = `memory-row-{string.format("%d", item.id)}`,
        direction = "col",
        w = "full",
        gap = 4,
        px = 8,
        py = 8,
        radius = 6,
        hover = "surface-hover",
        press = "surface-press",
        selected = selected,
        focusable = true,
        label = `{item.title}, {item.kind}`,
        onPress = onPress,
    }, {
        ui.row({ w = "full", gap = 8, align = "center" }, head),
        ui.text(oneLine(item.preview), SMALL, { truncate = true, w = "full", minW = 0 }),
    })
end

local function listBody(I18n: I18nService, model: Model, callbacks: Callbacks): UiNode
    local list = model.list
    if list.status == "loading" then
        return loading(I18n)
    end
    if list.status == "no-directory" then
        return message("memory-no-directory", I18n:T("noDirectory.title"), I18n:T("noDirectory.body"))
    end
    if list.status == "failed" then
        return message(
            "memory-failed",
            I18n:T("error.title"),
            I18n:T(`error.{list.failure or "engram"}`),
            ui.button({ key = "memory-retry", text = I18n:T("retry"), variant = "neutral", onPress = callbacks.onRetry }),
            "warning"
        )
    end
    if #list.items == 0 then
        if list.query == "" then
            return message("memory-empty", I18n:T("empty.project.title"), I18n:T("empty.project.body"))
        end
        return message(
            "memory-no-results",
            I18n:T("empty.search.title"),
            I18n:T("empty.search.body", { query = list.query }),
            ui.button({ key = "memory-empty-recent", text = I18n:T("recent"), variant = "neutral", onPress = callbacks.onRecent })
        )
    end
    local rows: { UiNode } = {}
    for _, item in list.items do
        table.insert(rows, row(I18n, item, model.lastOpened == item.id, callbacks.open(item.id)))
    end
    return ui.listbox({
        key = "memory-list",
        label = I18n:T("list.label"),
        w = "full",
        grow = 1,
        minH = 0,
        scrollY = true,
        px = 8,
        py = 8,
        gap = 2,
        focusGroup = true,
        focusReturn = "memory-back",
    }, rows)
end

local function listScreen(I18n: I18nService, editor: Editor, model: Model, callbacks: Callbacks): { UiNode }
    local list = model.list
    local usable = list.status ~= "no-directory"
    local busy = list.status == "loading"
    -- Down leaves the search field for the first memory.
    local first = list.items[1]
    local aside: UiNode = if list.query ~= ""
        then ui.button({ key = "memory-recent", text = I18n:T("recent"), variant = "ghost", size = "small", disabled = not usable, onPress = callbacks.onRecent })
        else ui.button({ key = "memory-refresh", text = I18n:T("refresh"), variant = "ghost", size = "small", disabled = busy or not usable, onPress = callbacks.onRefresh })
    return {
        ui.row({ key = "memory-toolbar", w = "full", px = 16, pb = 8, gap = 8, align = "center" }, {
            ui.field({
                key = "memory-search",
                editor = editor,
                label = I18n:T("search.label"),
                placeholder = I18n:T("search.placeholder"),
                icon = "magnifying-glass",
                clearable = editor:Text() ~= "",
                disabled = not usable,
                focusDown = if first ~= nil then `memory-row-{string.format("%d", first.id)}` else nil,
                grow = 1,
                shrink = true,
                minW = 0,
            }),
            ui.button({ key = "memory-submit", text = I18n:T("search.action"), variant = "neutral", disabled = busy or not usable, onPress = callbacks.onSearch }),
        }),
        ui.row({ key = "memory-summary", w = "full", px = 16, pb = 8, gap = 8, align = "center" }, {
            ui.text(summary(I18n, list), SMALL, { key = "memory-count", role = "status", truncate = true, grow = 1, shrink = true, minW = 0 }),
            aside,
        }),
        ui.box(RULE),
        listBody(I18n, model, callbacks),
    }
end

-- Memories are written one field per line (`**What**: …`, `**Why**: …`), which Markdown would
-- run into one paragraph: end those lines with a hard break, leaving fences and tables alone.
local function keepLines(source: string): string
    local lines: { string } = {}
    local fenced = false
    for raw in string.gmatch(source .. "\n", "([^\n]*)\n") do
        local line = (string.gsub(raw, "\r$", ""))
        if string.match(line, "^%s*```") ~= nil or string.match(line, "^%s*~~~") ~= nil then
            fenced = not fenced
        elseif not fenced and line ~= "" and string.match(line, "^%s*|") == nil and string.match(line, "^    ") == nil then
            line ..= "  "
        end
        table.insert(lines, line)
    end
    return table.concat(lines, "\n")
end

local function words(query: string): { string }
    local found: { string } = {}
    for word in string.gmatch(query, "%S+") do
        table.insert(found, word)
    end
    return found
end

local function detailScreen(I18n: I18nService, model: Model, detail: DetailState, callbacks: Callbacks): UiNode
    local item = detail.item
    local record = detail.record
    local id = string.format("%d", item.id)
    -- A preview that wasn't cut is the whole content, so it reads while the rest arrives.
    local complete = record ~= nil or not item.truncated
    local content = if record ~= nil then record.content else item.preview

    local meta: { string } = { `#{id}` }
    if record ~= nil and record.created ~= nil then
        table.insert(meta, I18n:T("detail.created", { date = record.created }))
    end
    if record ~= nil and record.revisions ~= nil and tonumber(record.revisions) ~= nil and (tonumber(record.revisions) :: number) > 1 then
        table.insert(meta, I18n:T("detail.revisions", { count = tonumber(record.revisions) }))
    end
    if item.scope ~= "" then
        table.insert(meta, item.scope)
    end
    if item.topic ~= nil then
        table.insert(meta, item.topic)
    end

    local tags = badges(I18n, item)
    local body: { UiNode } = {
        ui.text(item.title, TITLE, { key = "memory-title", size = 15, lineHeight = 22, wrap = true, w = "full", selectable = true }),
    }
    if #tags > 0 then
        table.insert(body, ui.row({ key = "memory-tags", w = "full", gap = 6, wrap = true, align = "center" }, tags))
    end
    table.insert(body, ui.text(table.concat(meta, " · "), SMALL, { key = "memory-meta", wrap = true, w = "full", selectable = true }))
    if not complete and detail.status == "loading" then
        table.insert(body, ui.row({ key = "memory-detail-loading", w = "full", gap = 8, align = "center", role = "status" }, {
            ui.loader({}),
            ui.text(I18n:T("detail.loading"), SMALL, { wrap = true, grow = 1, shrink = true, minW = 0 }),
        }))
    elseif detail.status == "failed" then
        table.insert(body, ui.row({ key = "memory-detail-failed", w = "full", gap = 8, pad = 8, radius = 6, fill = "status-warning-bg", align = "center", role = "status" }, {
            ui.text(`{I18n:T(if complete then "detail.metaFailed" else "detail.failed")} {I18n:T(`error.{detail.failure or "engram"}`)}`, SMALL, { color = "text-base", wrap = true, grow = 1, shrink = true, minW = 0 }),
            ui.button({ key = "memory-detail-retry", text = I18n:T("retry"), variant = "neutral", size = "small", onPress = callbacks.onRetryDetail }),
        }))
    end
    table.insert(body, ui.box(RULE))
    table.insert(body, ui.markdown({
        key = `memory-content-{id}`,
        source = keepLines(content),
        size = 13,
        lineHeight = 20,
        w = "full",
        highlights = words(model.list.query),
    }))

    return ui.frame({
        key = "memory-detail",
        direction = "col",
        w = "full",
        grow = 1,
        minH = 0,
        focusReturn = `memory-row-{id}`,
        keys = { "Backspace", "ArrowLeft" },
        onKey = callbacks.onBack,
    }, {
        ui.row({ key = "memory-detail-bar", w = "full", px = 16, pb = 8, gap = 8, align = "center" }, {
            ui.button({ key = "memory-back", text = I18n:T("back"), icon = "outline-arrow-left", variant = "ghost", size = "small", onPress = callbacks.onBack }),
            ui.spacer({ grow = 1 }),
            ui.button({
                key = "memory-copy",
                text = I18n:T(if model.copied then "copied" else "copy"),
                icon = if model.copied then "check" else "copy",
                variant = "neutral",
                size = "small",
                disabled = not complete,
                onPress = callbacks.onCopy,
            }),
        }),
        ui.box(RULE),
        ui.col({ key = "memory-scroll", w = "full", grow = 1, minH = 0, scrollY = true, px = 16, py = 16, gap = 10 }, body),
    })
end

function view.render(I18n: I18nService, editor: Editor, model: Model, callbacks: Callbacks): UiNode
    local project = model.list.project
    local children: { UiNode } = {
        ui.dialogHeader({
            title = I18n:T("title"),
            description = if project ~= nil then I18n:T("subtitle", { project = project }) else I18n:T("subtitle.none"),
            closeLabel = I18n:T("close"),
            wrapTitle = false,
        }),
    }
    local detail = model.detail
    if detail ~= nil then
        table.insert(children, detailScreen(I18n, model, detail, callbacks))
    else
        for _, node in listScreen(I18n, editor, model, callbacks) do
            table.insert(children, node)
        end
    end
    return ui.col({ key = "memory-dialog", w = "full", h = "full", minH = 0 }, children)
end

return view
