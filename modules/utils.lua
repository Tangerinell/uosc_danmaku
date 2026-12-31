local msg = require('mp.msg')
local utils = require("mp.utils")
local unpack = unpack or table.unpack

-- from http://lua-users.org/wiki/LuaUnicode
local UTF8_PATTERN = '[%z\1-\127\194-\244][\128-\191]*'

function positive_integer(value, fallback)
    value = math.floor(tonumber(value) or fallback)
    return math.max(1, value)
end

-- return a substring based on utf8 characters
-- like string.sub, but negative index is not supported
function utf8_sub(s, i, j)
    if i > j then
        return s
    end
    local t, idx = {}, 1
    for char in s:gmatch(UTF8_PATTERN) do
        if idx >= i and idx <= j then
            t[#t + 1] = char
        end
        idx = idx + 1
    end
    return table.concat(t)
end

function utf8_len(s)
    local count = 0
    for _ in s:gmatch(UTF8_PATTERN) do
        count = count + 1
    end
    return count
end

function utf8_iter(s)
    local iter = s:gmatch(UTF8_PATTERN)
    return function()
        return iter()
    end
end

function utf8_to_table(s)
    local t = {}
    for ch in utf8_iter(s) do
        t[#t + 1] = ch
    end
    return t
end

-- abbreviate string if it's too long
function abbr_str(str, length)
    if not str or str == '' then return '' end
    local str_clip = utf8_sub(str, 1, length)
    if str ~= str_clip then
        return str_clip .. '...'
    end
    return str
end

function get_str_width(text, font_size)
    local width = 0
    for i = 1, #text do
        local byte = string.byte(text, i)
        if byte > 127 then
            width = width + 2
        else
            width = width + 1
        end
    end

    local unicode_width = 0
    local i = 1
    while i <= #text do
        local byte = string.byte(text, i)
        local char_len
        if byte < 128 then char_len = 1; unicode_width = unicode_width + 1
        elseif byte >= 192 and byte < 224 then char_len = 2; unicode_width = unicode_width + 2
        elseif byte >= 224 and byte < 240 then char_len = 3; unicode_width = unicode_width + 2
        elseif byte >= 240 and byte < 248 then char_len = 4; unicode_width = unicode_width + 2
        else char_len = 1; unicode_width = unicode_width + 1
        end
        i = i + char_len
    end
    return unicode_width * (font_size / 2)
end

function unicode_to_utf8(unicode)
    if unicode < 0x80 then
        return string.char(unicode)
    else
        local byte_count
        if unicode < 0x800 then
            byte_count = 2
        elseif unicode < 0x10000 then
            byte_count = 3
        elseif unicode < 0x110000 then
            byte_count = 4
        else
            return
        end

        local res = {}
        local shift = 2 ^ 6
        local after_shift = unicode
        for _ = byte_count, 2, -1 do
            local before_shift = after_shift
            after_shift = math.floor(before_shift / shift)
            table.insert(res, 1, before_shift - after_shift * shift + 0x80)
        end
        shift = 2 ^ (8 - byte_count)
        table.insert(res, 1, after_shift + math.floor(0xFF / shift) * shift)
        ---@diagnostic disable-next-line: deprecated
        return string.char(unpack(res))
    end
end

function jaro(s1, s2)
    local len1, len2 = #s1, #s2
    if len1 == 0 or len2 == 0 then return 0.0 end

    local match_window = math.max(0, math.floor(math.max(len1, len2) / 2.0) - 1)
    local matches1 = {}
    local matches2 = {}

    local m = 0;
    local t = 0;

    for i = 1, len1 do
        local start = math.max(1, i - match_window)
        local final = math.min(i + match_window, len2)

        for k = start, final do
            if not (matches2[k] or s1[i] ~= s2[k]) then
                matches1[i] = true
                matches2[k] = true
                m = m + 1
                break
            end
        end
    end

    if m == 0 then
        return 0.0
    end

    local k = 1
    for i = 1, len1 do
        if matches1[i] then
            while not matches2[k] do
                k = k + 1
            end

            if s1[i] ~= s2[k] then
                t = t + 1
            end

            k = k + 1
        end
    end

    t = t / 2.0

    return (m / len1 + m / len2 + (m - t) / m) / 3.0
end

function jaro_winkler(s1, s2)
    if #s1 + #s2 == 0 then
        return 0.0
    end

    if s1 == s2 then
        return 1.0
    end

    s1 = utf8_to_table(s1)
    s2 = utf8_to_table(s2)

    local d = jaro(s1, s2)
    local p = 0.1
    local l = 0
    while (l < 4 and s1[l + 1] == s2[l + 1]) do
        l = l + 1
    end

    return d + l * p * (1 - d)
end

-- 从时间字符串转换为秒数
function time_to_seconds(time_str)
    local h, m, s = time_str:match("(%d+):(%d+):([%d%.]+)")
    return tonumber(h) * 3600 + tonumber(m) * 60 + tonumber(s)
end

-- 从秒数转换为时间字符串
function seconds_to_time(seconds)
    local hours = math.floor(seconds / 3600)
    local minutes = math.floor((seconds % 3600) / 60)
    local secs = math.floor(seconds % 60)
    local centiseconds = math.floor((seconds - math.floor(seconds)) * 100)
    return string.format("%d:%02d:%02d.%02d", hours, minutes, secs, centiseconds)
end

function is_chinese(str)
    return string.match(str, "[\228-\233][\128-\191]") ~= nil
end

function is_protocol(path)
    return type(path) == 'string' and (path:find('^%a[%w.+-]-://') ~= nil or path:find('^%a[%w.+-]-:%?') ~= nil)
end

-- 清理用户输入的弹幕源地址/路径：去掉首尾空白及成对包裹的引号
-- （Windows 资源管理器“复制文件地址”会带英文双引号）。
function clean_source_input(text)
    if type(text) ~= "string" then return text end
    local s = text:gsub("^%s+", ""):gsub("%s+$", "")
    local quote_pairs = {
        { '"', '"' },
        { "'", "'" },
        { "“", "”" },
        { "‘", "’" },
    }
    for _, pair in ipairs(quote_pairs) do
        local open_q, close_q = pair[1], pair[2]
        if #s > #open_q + #close_q
            and s:sub(1, #open_q) == open_q
            and s:sub(-#close_q) == close_q then
            s = s:sub(#open_q + 1, -#close_q - 1)
            s = s:gsub("^%s+", ""):gsub("%s+$", "")
            break
        end
    end
    return s
end

function sanitize_filename(name)
    if not name or name == "" then
        return "danmaku"
    end
    name = name:gsub('[/\\:*?"<>|]', "_")
               :gsub('^%s*(.-)%s*$', '%1')
    if name == "" then
        return "danmaku"
    end
    return name
end

function hex_to_bin(hexstr)
    return (hexstr:gsub('..', function (cc)
        return string.char(tonumber(cc, 16))
    end))
end

function hex_to_char(x)
    return string.char(tonumber(x, 16))
end

function hex_to_int_color(hex_color)
    -- 移除颜色代码中的'#'字符
    hex_color = hex_color:sub(2)  -- 只保留颜色代码部分
    if not hex_color:match("^%x%x%x%x%x%x$") then
        return 16777215
    end

    -- 提取R, G, B的十六进制值并转为整数
    local r = tonumber(hex_color:sub(1, 2), 16)
    local g = tonumber(hex_color:sub(3, 4), 16)
    local b = tonumber(hex_color:sub(5, 6), 16)

    -- 计算32位整数值
    local color_int = (r * 256 * 256) + (g * 256) + b

    return color_int
end

function color_dist(c1, c2)
    local r1 = math.floor(c1 / 65536) % 256
    local g1 = math.floor(c1 / 256) % 256
    local b1 = c1 % 256
    local r2 = math.floor(c2 / 65536) % 256
    local g2 = math.floor(c2 / 256) % 256
    local b2 = c2 % 256
    return math.sqrt((r1-r2)^2 + (g1-g2)^2 + (b1-b2)^2)
end

-- url编码转换
function url_encode(str)
    -- 将非安全字符转换为百分号编码
    if str then
        str = str:gsub("([^%w%-%.%_%~])", function(c)
            return string.format("%%%02X", string.byte(c))
        end)
    end
    return str
end

-- url解码转换
function url_decode(str)
    if str ~= nil then
        str = str:gsub('^%a[%a%d-_]+://', '')
              :gsub('^%a[%a%d-_]+:\\?', '')
              :gsub('%%(%x%x)', hex_to_char)
        if str:find('://localhost:?') then
            str = str:gsub('^.*/', '')
        end
        str = str:gsub('%?.+', '')
              :gsub('%+', ' ')
        return str
    end
end

-- Utility function to split a string by a delimiter
function split(str, delim)
    local result = {}
    for match in (str .. delim):gmatch("(.-)" .. delim) do
        table.insert(result, match)
    end
    return result
end

-- 按行拆分文本：保留空行与“末行无换行符”结构，兼容 \n 与 \r\n
function split_lines(content)
    content = tostring(content or "")
    local lines, pos = {}, 1
    while pos <= #content do
        local nl = content:find("[\r\n]", pos)
        if not nl then
            lines[#lines + 1] = content:sub(pos)
            break
        end
        lines[#lines + 1] = content:sub(pos, nl - 1)
        local next_pos = nl + 1
        if content:sub(nl, nl) == "\r" and content:sub(next_pos, next_pos) == "\n" then
            next_pos = next_pos + 1
        end
        pos = next_pos
    end
    return lines
end

function table_to_zero_indexed(tbl)
    for i = #tbl, 1, -1 do
        tbl[i - 1] = tbl[i]
    end
    tbl[#tbl] = nil
    return tbl
end

function itable_index_of(itable, value)
    for index = 1, #itable do
        if itable[index] == value then
            return index
        end
    end
end

function is_nested_table(t)
    if type(t) ~= "table" then
        return false
    end
    for _, v in pairs(t) do
        if type(v) == "table" then
            return true
        end
    end
    return false
end

function shallow_copy(original)
    if type(original) ~= "table" then
        return original
    end
    local copy = {}
    for k, v in pairs(original) do
        copy[k] = v
    end
    return copy
end

function deep_copy(obj, seen)
    if type(obj) ~= "table" then
        return obj
    end
    if seen and seen[obj] then
        return seen[obj]
    end
    local s = seen or {}
    local copy = {}
    s[obj] = copy
    for k, v in pairs(obj) do
        copy[deep_copy(k, s)] = deep_copy(v, s)
    end
    setmetatable(copy, getmetatable(obj))
    return copy
end

function remove_query(url)
    local qpos = string.find(url, "?", 1, true)
    if qpos then
        return string.sub(url, 1, qpos - 1)
    else
        return url
    end
end

function file_exists(path)
    if path then
        local meta = utils.file_info(path)
        return meta and meta.is_file
    end
    return false
end

function binary_search(tbl, target, key)
    if not tbl or #tbl == 0 then return 1 end
    key = key or function(x) return x end
    local lo, hi = 1, #tbl
    local res = #tbl + 1
    while lo <= hi do
        local mid = math.floor((lo + hi) / 2)
        local v = tbl[mid]
        local val = key(v)
        if val >= target then
            res = mid
            hi = mid - 1
        else
            lo = mid + 1
        end
    end
    return res
end

function new_min_heap()
    local h = {}
    local function swap(i, j)
        h[i], h[j] = h[j], h[i]
    end
    local function up(i)
        while i > 1 do
            local p = math.floor(i/2)
            if h[p].time <= h[i].time then break end
            swap(p, i)
            i = p
        end
    end
    local function down(i)
        local n = #h
        while true do
            local l = i * 2
            local r = l + 1
            local smallest = i
            if l <= n and h[l].time < h[smallest].time then smallest = l end
            if r <= n and h[r].time < h[smallest].time then smallest = r end
            if smallest == i then break end
            swap(i, smallest)
            i = smallest
        end
    end
    local function push(node)
        h[#h + 1] = node
        up(#h)
    end
    local function pop()
        if #h == 0 then return nil end
        local root = h[1]
        if #h == 1 then h[1] = nil; return root end
        h[1] = h[#h]
        h[#h] = nil
        down(1)
        return root
    end
    return { push = push, pop = pop, size = function() return #h end }
end

function is_writable(path)
    local file = io.open(path, "w")
    if file then
        file:close()
        os.remove(path)
        return true
    end
    return false
end

function contains_any(tab, val)
    for _, element in pairs(tab) do
        if string.find(val, element) then
            return true
        end
    end
    return false
end

-- 将一个逗号分隔的 api_server 字符串解析为有序列表
function get_api_server_list(api_server_str, meta)
    local want_meta = meta or false
    local metas = {}
    if not api_server_str or api_server_str == "" then
        if want_meta then return metas end
        return {}
    end

    for part in string.gmatch(api_server_str, "[^,]+") do
        local s = part:gsub('^%s*(.-)%s*$', '%1')
        if s ~= '' then
            local u, n = s:match('^(.-)[|#](.*)$')
            local url = nil
            local note = nil
            if u then
                url = u:gsub('^%s*(.-)%s*$', '%1')
                note = n and n:gsub('^%s*(.-)%s*$', '%1') or nil
            else
                url = s:gsub('^%s*(.-)%s*$', '%1')
                note = nil
            end
            table.insert(metas, { url = url, note = note })
        end
    end

    if #metas == 0 and api_server_str ~= '' then
        table.insert(metas, { url = api_server_str, note = nil })
    end

    if want_meta then return metas end
    local urls = {}
    for _, m in ipairs(metas) do table.insert(urls, m.url) end
    return urls
end

--读history 和 写history
function read_file(file_path)
    local file = io.open(file_path, "r") -- 打开文件，"r"表示只读模式
    if not file then
        return nil
    end
    local content = file:read("*all") -- 读取文件所有内容
    file:close()                      -- 关闭文件
    return content
end

-- 应用额外的自定义标题替换规则
function title_replace(title)
    if not title then return title end
    local content = options.title_replace
    if content == nil or content == "" then
        return title
    end
    content = content:gsub("^%s*(.-)%s*$", "%1")

    if content:sub(1, 1) ~= "[" and content:sub(1, 1) ~= "{" then
        -- JSON 规则文件路径：每次解析标题时现场读取，修改规则文件后无需重启 mpv
        local path = mp.command_native({ "expand-path", content })
        local file_content = read_file(path)
        if not file_content then
            msg.warn(("title_replace 规则文件不存在：%s"):format(path))
            return title
        end
        content = file_content
    end

    local title_replace_rules = utils.parse_json(content)
    if not title_replace_rules then
        msg.warn("title_replace JSON 解析失败，已忽略标题替换规则")
        return title
    end
    local parsed = title_replace_rules
    -- 兼容顶层为 { "rules": [...] } 的简化写法
    if type(parsed) == "table" and parsed.rules ~= nil and #parsed == 0 then
        parsed = { parsed }
    end
    if type(parsed) ~= "table" or #parsed == 0 then
        return title
    end
    for _, v in pairs(parsed) do
        -- 容错：规则项不是表或缺 rules 键时跳过，避免 pairs(nil) 抛错
        if type(v) == "table" and type(v["rules"]) == "table" then
            for _, indexrules in pairs(v['rules']) do
                for rule, override in pairs(indexrules) do
                    title = title:gsub(rule, override)
                            :gsub("[_%.]", " ")
                            :gsub("^%s*(.-)%s*$", "%1")
                            :gsub("[@#%.%+%-%%&*_=,/~`]+$", "")
                end
            end
        end
    end
    return title
end

-- 写history
function write_json_file(file_path, data)
    return write_file(file_path, utils.format_json(data)) -- 将 Lua 表转换为 JSON 并写入
end

-- 跨平台创建目录（含多级），已确认存在的目录会缓存，避免重复 stat/ 子进程
local ensured_directories = {}
function ensure_directory(directory)
    if type(directory) ~= "string" or directory == "" then return false end
    local key = directory:gsub("\\", "/"):gsub("/+$", "")
    if key == "" or key:match("^%a:$") then return false end
    if ensured_directories[key] then return true end

    local info = utils.file_info(directory)
    if info and info.is_dir then
        ensured_directories[key] = true
        return true
    end

    local args
    if PLATFORM == "windows" then
        local escaped = tostring(directory):gsub("'", "''")
        local command = "[System.IO.Directory]::CreateDirectory('" .. escaped .. "') | Out-Null"
        args = { "powershell", "-NoProfile", "-NonInteractive", "-Command", command }
    else
        args = { "mkdir", "-p", directory }
    end

    mp.command_native({
        name = "subprocess",
        args = args,
        capture_stdout = true,
        capture_stderr = true,
        playback_only = false,
    })

    info = utils.file_info(directory)
    if info and info.is_dir then
        ensured_directories[key] = true
        return true
    end
    return false
end

-- 取文件所在目录（不做路径规范化，仅用于建目录前判断）
local function parent_of(file_path)
    local dir = tostring(file_path):match("^(.*)[/\\][^/\\]*$")
    return dir
end

-- 通用写文件原语（历史记录、搜索历史、黑名单等共用）
-- 目录不存在时自动创建，避免写入静默失败
function write_file(file_path, content)
    if type(file_path) ~= "string" or file_path == "" or content == nil then
        return false
    end
    local dir = parent_of(file_path)
    if dir and dir ~= "" and not dir:match("^%a:$") then
        ensure_directory(dir)
    end
    local file = io.open(file_path, "wb")
    if not file then return false end
    file:write(content)
    file:close()
    return true
end

-- 拆分字符串中的字符和数字
local function split_by_numbers(filename)
    local parts = {}
    local pattern = "([^%d]*)(%d+)([^%d]*)"
    for pre, num, post in string.gmatch(filename, pattern) do
        table.insert(parts, {pre = pre, num = tonumber(num), post = post})
    end
    return parts
end

-- 识别匹配前后剧集并提取集数
local function get_series_episodes(fname1, fname2)
    local parts1 = split_by_numbers(fname1)
    local parts2 = split_by_numbers(fname2)
    local title1 = format_filename(fname1)
    local title2 = format_filename(fname2)
    if title1 and title2 then
        local media_title1, season1, episode1 = title1:match("^(.-)%s*[sS](%d+)[eE](%d+)")
        local media_title2, season2, episode2 = title2:match("^(.-)%s*[sS](%d+)[eE](%d+)")
        if season1 and season2 and season1 ~= season2 then
            return nil, nil
        end
    end

    local min_len = math.min(#parts1, #parts2)

    -- 逐个部分进行比较
    for i = 1, min_len do
        local part1 = parts1[i]
        local part2 = parts2[i]

        -- 比较数字前的字符是否相同
        if part1.pre ~= part2.pre then
            return nil, nil
        end

        -- 比较数字部分
        if part1.num ~= part2.num then
            return part1.num, part2.num
        end

        -- 比较数字后的字符是否相同
        if part1.post ~= part2.post then
            return nil, nil
        end
    end

    return nil, nil
end

-- 获取当前文件名所包含的集数
function get_episode_number(filename, fname)
    -- 尝试对比记录文件名来获取当前集数
    if fname then
        return get_series_episodes(fname, filename)
    end

    local thin_space = string.char(0xE2, 0x80, 0x89)
    filename = filename:gsub(thin_space, " ")

    local title = format_filename(filename)
    if title then
        local media_title, season, episode = title:match("^(.-)%s*[sS](%d+)[eE](%d+)")
        if season then
            return tonumber(episode)
        else
            local media_title, episode = title:match("^(.-)%s*[eE](%d+)")
            if episode then
                return tonumber(episode)
            end
        end
    end
    return nil
end

-- 规范化路径
function normalize(path)
    if normalize_path ~= nil then
        if normalize_path then
            path = mp.command_native({"normalize-path", path})
        else
            local directory = mp.get_property("working-directory", "")
            path = utils.join_path(directory, path:gsub('^%.[\\/]',''))
            if PLATFORM == "windows" then path = path:gsub("\\", "/") end
        end
        return path
    end

    normalize_path = false

    local commands = mp.get_property_native("command-list", {})
    for _, command in ipairs(commands) do
        if command.name == "normalize-path" then
            normalize_path = true
            break
        end
    end
    return normalize(path)
end

-- 获取父目录路径
function get_parent_directory(path)
    local dir = nil
    if path and not is_protocol(path) then
        path = normalize(path)
        dir = utils.split_path(path)
    end
    return dir
end

-- 规范化网络媒体标题中的常见全角分隔符。
local function normalize_media_title(title)
    return title:gsub("（", "(")
        :gsub("）", ")")
        :gsub("【", "[")
        :gsub("】", "]")
        :gsub("［", "[")
        :gsub("］", "]")
end

-- 将标题中的 Unicode 特殊空白统一为普通空格。
-- 重点处理全角空格（U+3000），否则“标题　附加信息”不会被正确分词。
function normalize_title_whitespace(value)
    local replacements = {
        { string.char(0xE1, 0x9A, 0x80), " " }, -- MONGOLIAN VOWEL SEPARATOR
        { string.char(0xE2, 0x80, 0x80), " " }, -- EN QUAD
        { string.char(0xE2, 0x80, 0x81), " " }, -- EM QUAD
        { string.char(0xE2, 0x80, 0x82), " " }, -- EN SPACE
        { string.char(0xE2, 0x80, 0x83), " " }, -- EM SPACE
        { string.char(0xE2, 0x80, 0x84), " " }, -- THREE-PER-EM SPACE
        { string.char(0xE2, 0x80, 0x85), " " }, -- FOUR-PER-EM SPACE
        { string.char(0xE2, 0x80, 0x86), " " }, -- SIX-PER-EM SPACE
        { string.char(0xE2, 0x80, 0x87), " " }, -- FIGURE SPACE
        { string.char(0xE2, 0x80, 0x88), " " }, -- PUNCTUATION SPACE
        { string.char(0xE2, 0x80, 0x8A), " " }, -- HAIR SPACE
        { string.char(0xE3, 0x80, 0x80), " " }, -- IDEOGRAPHIC SPACE
        { string.char(0xC2, 0xA0), " " },       -- NO-BREAK SPACE
        { string.char(0xE2, 0x80, 0x89), " " }, -- THIN SPACE
        { string.char(0xE2, 0x80, 0xAF), " " }, -- NARROW NO-BREAK SPACE
        { string.char(0xE2, 0x81, 0x9F), " " }, -- MEDIUM MATHEMATICAL SPACE
        { string.char(0xE2, 0x80, 0xA8), " " }, -- LINE SEPARATOR
        { string.char(0xE2, 0x80, 0xA9), " " }, -- PARAGRAPH SEPARATOR
        { string.char(0xE2, 0x80, 0x8B), "" },  -- ZERO WIDTH SPACE
        { string.char(0xEF, 0xBB, 0xBF), "" },  -- ZERO WIDTH NO-BREAK SPACE
    }
    value = tostring(value or "")
    for _, replacement in ipairs(replacements) do
        value = value:gsub(replacement[1], replacement[2])
    end
    return value
end

local function trim_title(value)
    return tostring(value or ""):gsub("^%s*(.-)%s*$", "%1")
end

local function brackets_balanced(value)
    local round, square, curly = 0, 0, 0
    for char in value:gmatch("[()]") do
        round = round + (char == "(" and 1 or -1)
        if round < 0 then return false end
    end
    for char in value:gmatch("[%[%]]") do
        square = square + (char == "[" and 1 or -1)
        if square < 0 then return false end
    end
    for char in value:gmatch("[{}]") do
        curly = curly + (char == "{" and 1 or -1)
        if curly < 0 then return false end
    end
    return round == 0 and square == 0 and curly == 0
end

-- 在非 ASCII 字符与 ASCII 字母/数字之间补上结构分隔。
-- 例如“君の名は。ULTRA”会产生“君の名は。 ULTRA”，但不依赖具体标签。
local function split_script_boundaries(value)
    local chars = {}
    for char in value:gmatch(UTF8_PATTERN) do
        table.insert(chars, char)
    end

    local function is_ascii_word(char)
        return char and char:match("^[A-Za-z0-9]$") ~= nil
    end

    local result = {}
    for index, char in ipairs(chars) do
        local previous = chars[index - 1]
        if previous and is_ascii_word(previous) ~= is_ascii_word(char)
            and (is_ascii_word(previous) or is_ascii_word(char)) then
            table.insert(result, " ")
        end
        table.insert(result, char)
    end
    return table.concat(result)
end

-- 按标题本身的结构生成搜索候选，不识别年份、片源或编码等具体词汇。
-- 原始标题永远排在首位；后续候选只在前一个搜索没有结果时使用。
function get_title_search_candidates(title)
    local candidates, seen = {}, {}
    local function add(value)
        value = normalize_title_whitespace(normalize_media_title(value))
        value = trim_title(value):gsub("%s+", " ")
        if value ~= "" and not seen[value] then
            seen[value] = true
            table.insert(candidates, value)
        end
    end

    local function add_token_prefixes(value)
        local tokens = {}
        for token in value:gmatch("%S+") do
            table.insert(tokens, token)
        end
        -- 最多回退十六个词，覆盖较长的发行文件名；首词始终保留。
        for index = #tokens - 1, 1, -1 do
            if index == 1 or #tokens - index <= 16 then
                local prefix = table.concat(tokens, " ", 1, index)
                if brackets_balanced(prefix) then add(prefix) end
            end
        end
    end

    local original = normalize_title_whitespace(normalize_media_title(trim_title(title)))
    add(original)

    -- 将括号和常见分隔符单独分词，处理“标题(附加信息)1080p”等无空格形式。
    local separated = split_script_boundaries(original)
        :gsub("([%(%)%[%]{}])", " %1 ")
        :gsub("[_%.%+%-]+", " ")
        :gsub("%s+", " ")
    add(separated)

    -- 删除末尾的任意成对结构；它不是日期规则，普通副标题只有在完整标题无结果时才会回退到这里。
    for _, pattern in ipairs({ "%s*%b()%s*$", "%s*%b[]%s*$", "%s*%b{}%s*$" }) do
        local shortened = separated:gsub(pattern, "")
        if shortened ~= separated then add(shortened) end
    end

    -- 如果括号后还有其他内容，使用括号前的结构性前缀。
    local bracket_prefix = separated:match("^(.-)%s*[%(%[%{]")
    if bracket_prefix then add(bracket_prefix) end

    -- 去掉常见的配音/版本标签后重试完整标题：例如
    -- “蜡笔小新 台配 第一季 (1992)” → “蜡笔小新 第一季 (1992)”。
    -- 这些标签不是作品名的一部分，部分搜索源带着它们会检索不到正确条目；
    -- 只在完整标题本身没有可用结果时才会走到这里。
    local edition_tags = {
        "台配", "中配", "国配", "国语", "粤语", "日语", "原声", "国粤双语", "双语",
        "中字", "繁体", "简体", "高清", "超清", "蓝光", "修复版", "完整版", "未删减",
    }
    local function strip_edition_tags(value)
        local result = value
        for _, tag in ipairs(edition_tags) do
            result = result:gsub("%s*" .. tag .. "%s*", " ")
        end
        result = result:gsub("%s+", " ")
        return trim_title(result)
    end
    local stripped = strip_edition_tags(original)
    if stripped ~= original then
        add(stripped)
        local without_tail = stripped:gsub("%s*%b()%s*$", ""):gsub("%s*%b[]%s*$", ""):gsub("%s*%b{}%s*$", "")
        if without_tail ~= stripped then add(without_tail) end
    end
    add_token_prefixes(separated)

    return candidates
end

-- 清理文件名或媒体标题：去掉常见扩展名、标签和分隔符。
local function clean_media_title(value)
    local title = normalize_title_whitespace(tostring(value or ""))
    if title == "" then return "" end
    title = title:gsub("%.(%w+)$", function(ext)
        local lower = ext:lower()
        local media_extensions = {
            mp4 = true, mkv = true, avi = true, iso = true, m2ts = true, mts = true,
            vob = true, webm = true, mov = true, flv = true, wmv = true, ts = true,
            m4v = true, rmvb = true, mpg = true, mpeg = true, ifo = true, bdmv = true,
        }
        if media_extensions[lower] then return "" end
        return "." .. ext
    end)
    return title
        :gsub("%[.-%]", "")
        :gsub("[%._]", " ")
        :gsub("%s+", " ")
        :gsub("^%s*(.-)%s*$", "%1")
end

local function has_meaningful_title(value)
    local meaningful = tostring(value or ""):gsub("[%d%p%s]", "")
    return #meaningful >= 2
end

-- BDMV、VIDEO_TS、STREAM 等目录结构里的通用文件名不能当作标题。
local function is_generic_media_name(value)
    local title = tostring(value or ""):lower()
    local compact = title:gsub("[%s_%-%.]+", "")
    local generic = {
        index = true, bdmv = true, videots = true, video = true,
        movie = true, movies = true, stream = true, streams = true,
        main = true, title = true, playlist = true, playall = true,
        sample = true, trailer = true, vts = true, vob = true,
        m2ts = true, mts = true, ifo = true,
    }
    if generic[compact] then return true end
    if title:match("^vts[%s_%-]?%d+[%s_%-]?%d+$") then return true end
    if title:match("^b%d+[%s_%-]?t%d+$") then return true end
    if compact:match("^%d+$") then return true end
    return false
end

-- 只有真正的光盘结构目录或常见媒体库目录才需要继续向上查找标题。
local function is_generic_disc_directory(value)
    local compact = tostring(value or ""):lower():gsub("[%s_%-%.]+", "")
    local generic = {
        bdmv = true, videots = true, stream = true, streams = true,
        video = true, videos = true, movie = true, movies = true,
        media = true, downloads = true, download = true, iso = true,
        bluray = true, bd = true, dvd = true,
        ["视频"] = true, ["电影"] = true, ["影片"] = true,
        ["下载"] = true, ["原盘"] = true, ["蓝光"] = true,
    }
    return generic[compact] == true
end

local function first_bracketed_title(value)
    local text = tostring(value or "")
    return text:match("^%s*%[([^%]]+)%]")
        or text:match("^%s*【([^】]+)】")
        or text:match("^%s*%(%s*([^%)]+)%)%s*$")
end

-- 从父目录开始向上查找，跳过光盘结构和常见媒体库目录。
function get_parent_directory_title(path)
    local directory = get_parent_directory(path)
    if not directory then return "" end
    local dir, title = utils.split_path(directory:sub(1, -2))
    local guard = 0
    while title and guard < 6 do
        local lower = title:lower()
        local skip = is_generic_disc_directory(title)
            or lower:match("^%s*seasons?%s*%d+%s*$")
            or lower:match("^%s*specials?%s*$")
            or title:match("^%s*SPs?%s*$")
            or title:match("^%s*O[VAD]+s?%s*$")
            or title:match("^%s*第.-[季部]+%s*$")
        if not skip then break end
        if not dir or #dir < 2 then break end
        local next_dir, next_title = utils.split_path(dir:sub(1, -2))
        -- 不把盘符根目录当作标题；找不到真正的标题目录时保留上一层结果。
        if not next_title or next_title == "" or next_title:match("^%a:[/\\]?$") then break end
        directory, title = next_dir, next_title
        dir = directory
        guard = guard + 1
    end
    return clean_media_title(title)
end

-- 获取播放文件标题信息
function parse_title()
    local path = mp.get_property("path")
    local filename = mp.get_property("filename/no-ext")
    local protocol_path = path and is_protocol(path)

    -- 网络播放可能没有 filename/no-ext，但通常仍会提供 media-title。
    if not filename and not protocol_path then
        return
    end
    if filename then
        filename = normalize_title_whitespace(filename)
    end

    if path and not protocol_path then
        local lower_path = path:lower()
        local is_disc_image = lower_path:match("%.iso$") ~= nil
        local is_disc_structure = lower_path:find("[/\\]bdmv[/\\]", 1, true) ~= nil
            or lower_path:find("[/\\]video_ts[/\\]", 1, true) ~= nil
        local is_disc_media = is_disc_image or is_disc_structure
        local disc_title = clean_media_title(mp.get_property("media-title"))
        local folder_title = get_parent_directory_title(path)
        local formatted = format_filename(filename)

        local function formatted_with_episode()
            if not formatted then return nil end
            local parsed_title, season, episode = formatted:match("^(.-)%s*[sS](%d+)[eE](%d+)")
            if not season then
                parsed_title, episode = formatted:match("^(.-)%s*[eE](%d+)")
            end
            if episode then
                return title_replace(parsed_title), season, episode
            end
            return nil
        end

        -- BD/DVD/ISO 优先使用光盘标题；文件名带明确集数时仍保留文件名。
        -- 原盘文件名常常是一长串方括号标签，此时依次尝试光盘标题、所处目录、
        -- 文件名开头的方括号标题，避免把整串发布标签当成作品名。
        if is_disc_media then
            local episode_title, episode_season, episode_number = formatted_with_episode()
            if episode_title then
                return episode_title, episode_season, episode_number
            end
            if has_meaningful_title(disc_title) and not is_generic_media_name(disc_title) then
                return title_replace(disc_title)
            end
            if has_meaningful_title(folder_title) and not is_generic_media_name(folder_title) then
                return title_replace(folder_title)
            end
            local bracket_title = clean_media_title(first_bracketed_title(filename))
            if has_meaningful_title(bracket_title) and not is_generic_media_name(bracket_title) then
                return title_replace(bracket_title)
            end
        end

        if formatted then
            local media_title, season, episode = formatted:match("^(.-)%s*[sS](%d+)[eE](%d+)")
            if season then
                return title_replace(media_title), season, episode
            else
                media_title, episode = formatted:match("^(.-)%s*[eE](%d+)")
                if episode then
                    return title_replace(media_title), season, episode
                end
            end
            return title_replace(formatted)
        end

        -- format_filename 没有识别出结构时，优先使用有意义的文件名；
        -- BDMV/VIDEO_TS 结构里的 index.bdmv、VTS_01_1.VOB、00001.m2ts 等
        -- 通用名称不能当标题，此时改用媒体标题或真正的父目录名。
        local filename_title = clean_media_title(filename)
        if has_meaningful_title(filename_title) and not is_generic_media_name(filename_title) then
            return title_replace(filename_title)
        end

        if has_meaningful_title(disc_title) and not is_generic_media_name(disc_title) then
            return title_replace(disc_title)
        end

        return title_replace(folder_title)
    end

    local media_title = mp.get_property("media-title")
    if not media_title or media_title == "" then media_title = filename end
    if (not media_title or media_title == "") and path then
        local decoded_path = url_decode(path)
        if decoded_path and decoded_path:find("[/\\]") then
            media_title = decoded_path
        end
    end
    if not media_title or media_title == "" then return end
    media_title = normalize_title_whitespace(media_title)
    local ftitle = url_decode(media_title)
    if ftitle and ftitle:find("[/\\]") then
        ftitle = ftitle:gsub("[/\\]+$", "")
        ftitle = ftitle:match("([^/\\]+)$") or ftitle
        ftitle = ftitle:gsub("%.[^%.]+$", "")
    end
    local name, class = ftitle:match("^(.-)%s*|%s*(.-)%s*$")
    if name then ftitle = name end
    local title, season, episode = ftitle, nil, nil
    local format_title = format_filename(ftitle)
    if format_title then
        local parsed_title, parsed_season, parsed_episode = format_title:match("^(.-)%s*[sS](%d+)[eE](%d+)")
        if parsed_season then
            title, season, episode = parsed_title, parsed_season, parsed_episode
        else
            parsed_title, parsed_episode = format_title:match("^(.-)%s*[eE](%d+)")
            if parsed_episode then
                season = 1
                title, episode = parsed_title, parsed_episode
            else
                title = format_title
            end
        end
    end

    return title_replace(title), season, episode
end

local CHINESE_NUM_MAP = {
    ["零"] = 0, ["一"] = 1, ["二"] = 2, ["三"] = 3, ["四"] = 4,
    ["五"] = 5, ["六"] = 6, ["七"] = 7, ["八"] = 8, ["九"] = 9,
    ["十"] = 10, ["百"] = 100, ["千"] = 1000, ["万"] = 10000,
}

function chinese_to_number(cn)
    local total = 0
    local num = 0
    local unit = 1

    local chars = {}
    for uchar in cn:gmatch(UTF8_PATTERN) do
        table.insert(chars, 1, uchar)
    end

    for _, char in ipairs(chars) do
        local val = CHINESE_NUM_MAP[char]
        if val then
            if val >= 10 then
                if num == 0 then
                    num = 1
                end
                unit = val
            else
                total = total + val * unit
                unit = 1
                num = 0
            end
        end
    end

    if unit > 1 then
        total = total + num * unit
    end

    if total > 0 then
        return total
    else
        return num
    end
end

local CHINESE_NUM = {"零", "一", "二", "三", "四", "五", "六", "七", "八", "九"}
local CHINESE_UNIT = {"", "十", "百", "千"}
local CHINESE_BIG_UNIT = {"", "万", "亿"}

function number_to_chinese(num)
    if num == 0 then return "零" end

    local str = tostring(num)
    local len = #str
    local result = ""
    local zero_flag = false

    for i = 1, len do
        local digit = tonumber(str:sub(i, i))
        local pos = len - i + 1
        local small_unit_index = (pos - 1) % 4 + 1
        local small_unit = CHINESE_UNIT[small_unit_index]

        if digit == 0 then
            zero_flag = true
        else
            if zero_flag then
                result = result .. "零"
                zero_flag = false
            end
            if digit == 1 and small_unit_index == 2 and i == 1 then
                result = result .. small_unit
            else
                result = result .. CHINESE_NUM[digit + 1] .. small_unit
            end
        end

        if pos % 4 == 1 and pos > 1 then
            local big_unit_index = math.floor((pos - 1) / 4)
            result = result .. CHINESE_BIG_UNIT[big_unit_index + 1]
        end
    end

    result = result:gsub("零+$", "")

    return result
end

-- 内部的异步运行计数
local async_running_count = 0
local auto_matching_cancellers = {}

-- 自动匹配请求的统一取消注册表。手动搜索不注册，因此关闭自动匹配
-- 不会中断用户主动打开的搜索或弹幕源请求。
function register_auto_matching_request(cancel_fn)
    if type(cancel_fn) ~= "function" then
        return function() end
    end

    local entry = { cancel = cancel_fn }
    table.insert(auto_matching_cancellers, entry)
    return function()
        for index, current in ipairs(auto_matching_cancellers) do
            if current == entry then
                table.remove(auto_matching_cancellers, index)
                break
            end
        end
    end
end

function cancel_auto_matching_requests()
    local pending = auto_matching_cancellers
    auto_matching_cancellers = {}
    for _, entry in ipairs(pending) do
        if entry.cancel then pcall(entry.cancel) end
    end
end

function mark_async_start()
    async_running_count = async_running_count + 1
end

function mark_async_end()
    if async_running_count > 0 then
        async_running_count = async_running_count - 1
    end
end

function is_async_running()
    return async_running_count > 0
end

-- 异步执行命令
-- 同时返回 abort 函数，用于取消异步命令
function call_cmd_async(args, callback)
    -- 标记异步开始
    mark_async_start()

    local finished = false
    local cancelled = false
    local unregister = nil

    local abort_signal = mp.command_native_async({
        name = 'subprocess',
        capture_stderr = true,
        capture_stdout = true,
        playback_only = true,
        args = args,
    }, function(success, result, error)
        -- 标记异步结束
        mark_async_end()

        if finished then return end
        finished = true
        if unregister then
            unregister()
            unregister = nil
        end
        if cancelled then return end

        if not success or not result or result.status ~= 0 then
            local exit_code = (result and result.status or 'unknown')
            local message = error or (
                result and ((result.stdout or '') .. (result.stderr or ''))
            ) or ''
            callback('Calling failed. Exit code: ' .. exit_code .. ' Error: ' .. message, {})
            return
        end

        local json = result and type(result.stdout) == 'string' and result.stdout or ''
        return callback(nil, json)
    end)

    local abort_fn = function()
        if finished or cancelled then return end
        cancelled = true
        if unregister then
            unregister()
            unregister = nil
        end
        mp.abort_async_command(abort_signal)
    end

    if AUTO_MATCHING and type(register_auto_matching_request) == "function" then
        unregister = register_auto_matching_request(abort_fn)
    end

    return abort_fn
end

local function yield_once()
    local co = coroutine.running()
    mp.add_timeout(0, function()
        coroutine.resume(co)
    end)
    coroutine.yield()
end

local function make_safe_resume(co, timer_ref)
    local resumed = false

    return function(...)
        if resumed then return end
        resumed = true

        if timer_ref.timer then
            timer_ref.timer:kill()
            timer_ref.timer = nil
        end

        local ok, err = coroutine.resume(co, ...)
        if not ok then
            mp.msg.warn("resume failed: " .. tostring(err))
        end
    end
end

function await_call_cmd(args, timeout, on_start)
    local co = coroutine.running()

    local timer_ref = { timer = nil }
    local safe_resume = make_safe_resume(co, timer_ref)

    local abort_fn = call_cmd_async(args, function(err, out)
        safe_resume(err, out)
    end)

    if on_start and type(on_start) == 'function' then
        pcall(on_start, abort_fn)
    end

    if timeout and type(timeout) == 'number' and timeout > 0 then
        timer_ref.timer = mp.add_timeout(timeout, function()
            if abort_fn then pcall(abort_fn) end
            safe_resume("timeout", nil)
        end)
    end

    return coroutine.yield()
end

-- 并行请求调度器
-- servers: { "url1", "url2", ... }
-- build_args_fn(server) -> args
-- per_response_cb(server, err, stdout)
-- final_cb() 可选
-- opts: { concurrency=3, per_request_timeout=10 }
function parallel_requests(servers, build_args_fn, per_response_cb, final_cb, opts)
    if type(final_cb) == 'table' and opts == nil then
        opts = final_cb
        final_cb = nil
    end

    opts = opts or {}
    local concurrency = opts.concurrency or 3
    local timeout = opts.per_request_timeout or 10

    local in_flight_abort = {}
    local in_flight_count = 0
    local aborted = false
    local idx = 1
    local monitor = nil
    local unregister = nil

    -- worker 协程
    local function worker()
        while true do
            if aborted then return end

            local i = idx
            if i > #servers then return end
            idx = idx + 1

            local server = servers[i]
            local args = build_args_fn(server)

            if not args then
                if not aborted then
                    pcall(per_response_cb, server, "no_args", nil)
                end

                yield_once()
            else
                local ok, err, out = pcall(function()
                    return await_call_cmd(args, timeout, function(ab)
                        in_flight_abort[i] = ab
                        in_flight_count = in_flight_count + 1
                    end)
                end)

                -- 请求结束
                if in_flight_abort[i] then
                    in_flight_abort[i] = nil
                    in_flight_count = in_flight_count - 1
                end

                if aborted then return end

                if not ok then
                    pcall(per_response_cb, server, tostring(err), nil)
                else
                    pcall(per_response_cb, server, err, out)
                end
            end
        end
    end

    -- 启动 worker
    local workers = {}
    for i = 1, math.min(concurrency, #servers) do
        local co = coroutine.create(worker)
        local ok, res = coroutine.resume(co)
        if not ok then
            mp.msg.warn("worker start failed: " .. tostring(res))
        end
        workers[#workers + 1] = co
    end

    -- monitor（完成检测）
    monitor = mp.add_periodic_timer(0.05, function()
        if aborted then
            if monitor then
                monitor:kill()
                monitor = nil
            end
            return
        end

        local all_assigned = (idx > #servers)
        local any_inflight = (in_flight_count > 0)

        if all_assigned and not any_inflight then
            monitor:kill()
            monitor = nil
            if unregister then
                unregister()
                unregister = nil
            end
            if final_cb then pcall(final_cb) end
        end
    end)

    -- 返回取消函数
    local function cancel_fn()
        if aborted then return end
        aborted = true

        for i, abort_fn in pairs(in_flight_abort) do
            if abort_fn then pcall(abort_fn) end
            in_flight_abort[i] = nil
        end

        in_flight_count = 0

        if monitor then
            monitor:kill()
            monitor = nil
        end
    end

    if AUTO_MATCHING and type(register_auto_matching_request) == "function" then
        unregister = register_auto_matching_request(cancel_fn)
    end

    return function()
        if unregister then
            unregister()
            unregister = nil
        end
        cancel_fn()
    end
end


-- ============== 弹幕搜索历史（合入上游 #417/#418） ==============

local search_history_records = nil

function get_search_history_path()
    local path = options.search_history_path
    if path == nil or path == "" then return nil end
    return mp.command_native({"expand-path", path})
end

function load_search_history()
    if search_history_records ~= nil then
        return search_history_records
    end

    search_history_records = {}
    local path = get_search_history_path()
    if path == nil then return search_history_records end

    local content = read_file(path)
    if content == nil then return search_history_records end

    local data = utils.parse_json(content)
    if type(data) ~= "table" then
        msg.warn("搜索历史文件解析失败，已忽略: " .. path)
        return search_history_records
    end

    for _, item in ipairs(data) do
        if type(item) == "table" and type(item.keyword) == "string" and item.keyword ~= "" then
            table.insert(search_history_records, {
                keyword = item.keyword,
                time = tonumber(item.time) or 0,
            })
        end
    end

    return search_history_records
end

function save_search_history()
    local path = get_search_history_path()
    if path then
        write_json_file(path, search_history_records)
    end
end

function record_search_history(query)
    local path = get_search_history_path()
    if path == nil or type(query) ~= "string" then return end

    query = query:gsub("^%s*(.-)%s*$", "%1")
    if query == "" then return end

    local records = load_search_history()

    -- 去重：已存在的记录先移除，新记录插入头部置顶
    for i, item in ipairs(records) do
        if item.keyword == query then
            table.remove(records, i)
            break
        end
    end
    table.insert(records, 1, { keyword = query, time = os.time() })

    -- 超过上限时从尾部丢弃，小于 1 表示不限制
    local size = tonumber(options.search_history_size) or 15
    if size >= 1 then
        while #records > size do
            table.remove(records)
        end
    end

    save_search_history()
end

-- 删除单条搜索历史（按关键词精确匹配），供 uosc 搜索菜单的条目操作调用
function remove_search_history(keyword)
    if type(keyword) ~= "string" or keyword == "" then return false end

    local records = load_search_history()
    for i, item in ipairs(records) do
        if item.keyword == keyword then
            table.remove(records, i)
            save_search_history()
            return true
        end
    end

    return false
end

function get_search_history()
    return load_search_history()
end

function clear_search_history()
    search_history_records = {}
    save_search_history()
end
