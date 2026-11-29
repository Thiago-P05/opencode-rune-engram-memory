--!strict
-- /memory: search and read the project's Engram memories in a dialog. Read-only; nothing is
-- captured, saved or kept after the dialog closes. `/memory <words>` opens on that search.

local plugin = require("@opencode/plugin")
local engram = require("@self/engram")
local view = require("@self/view")

local COPIED_S = 1.6
local MAX_QUERY = 500

local function trim(value: string): string
    return (string.match(value, "^%s*(.-)%s*$")) or ""
end

return plugin.defineWindow(function(ctx)
    local I18n = ctx:GetService("I18n")
    local Composer = ctx:GetService("Composer")
    local Dialog = ctx:GetService("Dialog")
    local Process = ctx:GetService("Process")
    local System = ctx:GetService("System")

    local changed = ctx:CreateSignal()
    local editor = ctx:CreateEditor("")

    local model: view.Model? = nil
    local directory = ""
    local generation = 0 -- grows on open, close and refresh: older replies are dropped
    local listAttempt = 0
    local recent: view.ListState? = nil
    local records: { [number]: engram.Record } = {}
    local pending: { [number]: boolean } = {}

    local function forget()
        generation += 1
        listAttempt += 1
        recent = nil
        table.clear(records)
        table.clear(pending)
    end

    local function failureCode(code: string): string
        return if code == "ambiguous_project" then "ambiguous" else code
    end

    local function load(query: string)
        local current = model
        if current == nil then
            return
        end
        listAttempt += 1
        local attempt = listAttempt
        current.detail = nil
        current.lastOpened = nil
        local project = current.list.project
        if directory == "" then
            current.list = { status = "no-directory", query = "", project = nil, items = {} }
            changed:Fire()
            return
        end
        current.list = { status = "loading", query = query, project = project, items = {} }
        changed:Fire()
        task.spawn(function()
            local reply = engram.listAsync(Process, directory, query)
            local now = model
            if now == nil or attempt ~= listAttempt then
                return
            end
            local items = reply.items
            local failure = reply.failure
            if items ~= nil then
                now.list = { status = "ready", query = query, project = reply.project or project, items = items }
            elseif failure ~= nil and failure.code == "unknown_project" then
                -- Engram knows no memory under this folder's project yet.
                now.list = { status = "ready", query = query, project = project, items = {} }
            else
                now.list = {
                    status = "failed",
                    query = query,
                    project = project,
                    items = {},
                    failure = failureCode(if failure ~= nil then failure.code else "engram"),
                }
            end
            if query == "" and now.list.status == "ready" then
                recent = now.list
            end
            changed:Fire()
        end)
    end

    local function search()
        local query = trim(string.sub(editor:Text(), 1, MAX_QUERY))
        local current = model
        if current == nil or (current.list.status == "loading" and current.list.query == query) then
            return
        end
        load(query)
    end

    local function showRecent()
        local current = model
        if current == nil then
            return
        end
        editor:SetText("")
        local kept = recent
        if kept ~= nil then
            listAttempt += 1
            current.list = kept
            current.detail = nil
            current.lastOpened = nil
            changed:Fire()
        else
            load("")
        end
    end

    local function refresh()
        local current = model
        if current == nil then
            return
        end
        forget()
        load(current.list.query)
    end

    local function fetch(item: engram.Item)
        if pending[item.id] then
            return
        end
        pending[item.id] = true
        local owner = generation
        task.spawn(function()
            local reply = engram.getAsync(Process, directory, item.id)
            if owner ~= generation then
                return
            end
            pending[item.id] = nil
            local found = reply.record
            if found ~= nil then
                records[item.id] = found
            end
            local current = model
            local detail = if current ~= nil then current.detail else nil
            if current == nil or detail == nil or detail.item.id ~= item.id then
                return
            end
            if found ~= nil then
                current.detail = { item = item, status = "ready", record = found }
            else
                local failure = reply.failure
                current.detail = {
                    item = item,
                    status = "failed",
                    failure = failureCode(if failure ~= nil then failure.code else "engram"),
                }
            end
            changed:Fire()
        end)
    end

    local function show(item: engram.Item)
        local current = model
        if current == nil then
            return
        end
        local kept = records[item.id]
        current.lastOpened = item.id
        current.copied = false
        current.detail = { item = item, status = if kept ~= nil then "ready" else "loading", record = kept }
        changed:Fire()
        if kept == nil then
            fetch(item)
        end
    end

    local function open(id: number)
        local current = model
        if current == nil then
            return
        end
        for _, item in current.list.items do
            if item.id == id then
                show(item)
                return
            end
        end
    end

    local function retryDetail()
        local current = model
        if current ~= nil and current.detail ~= nil then
            show(current.detail.item)
        end
    end

    local function back()
        local current = model
        if current ~= nil and current.detail ~= nil then
            current.detail = nil
            changed:Fire()
        end
    end

    local function copy()
        local current = model
        local detail = if current ~= nil then current.detail else nil
        if current == nil or detail == nil then
            return
        end
        local record = detail.record
        if record == nil and detail.item.truncated then
            return
        end
        System:CopyText(if record ~= nil then record.content else detail.item.preview)
        current.copied = true
        changed:Fire()
        task.delay(COPIED_S, function()
            if model == current and current.copied then
                current.copied = false
                changed:Fire()
            end
        end)
    end

    local function openDialog(input: string?)
        forget()
        directory = if Composer:Active() then Composer:Directory() else ""
        local query = trim(string.sub(input or "", 1, MAX_QUERY))
        editor:SetText(query)
        model = {
            list = { status = "loading", query = query, project = nil, items = {} },
            copied = false,
        }
        Dialog:Open("main")
        load(query)
    end

    local function close()
        forget()
        model = nil
    end

    local commandReg: Contribution? = nil
    local dialogReg: Contribution? = nil

    local function register()
        if commandReg ~= nil then
            commandReg:Withdraw()
        end
        if dialogReg ~= nil then
            dialogReg:Withdraw()
        end

        commandReg = ctx:AddCommand({
            id = "open",
            title = I18n:T("command.title"),
            description = I18n:T("command.description"),
            keywords = "memory memories engram memoria memorias recuerdos",
            slash = { name = "memory", arguments = true },
            run = openDialog,
        })

        dialogReg = ctx:AddDialog({
            id = "main",
            title = I18n:T("title"),
            size = "large",
            layer = "standard",
            radius = 12,
            render = function(v, _props)
                local current = model
                if current == nil then
                    return nil
                end
                return v:Memo("memory-body", `{changed:Version()}:{editor:Version()}:{I18n:Locale().id}`, function()
                    return view.render(I18n, editor, current, {
                        onSearch = v:Handler(search),
                        onRecent = v:Handler(showRecent),
                        onRefresh = v:Handler(refresh),
                        onRetry = v:Handler(function()
                            load(current.list.query)
                        end),
                        onBack = v:Handler(back),
                        onCopy = v:Handler(copy),
                        onRetryDetail = v:Handler(retryDetail),
                        open = function(id: number): UiHandler
                            return v:Handler(function()
                                open(id)
                            end)
                        end,
                    })
                end)
            end,
            onDismiss = close,
        })
    end

    register()
    editor.Submitted:Connect(search)
    I18n.Changed:Connect(register)
    ctx.Disposing:Connect(close)
end)
