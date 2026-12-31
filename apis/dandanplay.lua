local msg = require('mp.msg')
local utils = require("mp.utils")
local unpack = unpack or table.unpack

-- 自动匹配的按需调试日志：只有把 uosc_danmaku 的 msg-level 调到 debug/verbose
-- 时才会输出，用来排查“为什么选了这个条目/来源/集数”。不记录任何 URL/凭据。
local function match_debug(fmt, ...)
    if select("#", ...) > 0 then
        msg.debug("[match] " .. string.format(fmt, ...))
    else
        msg.debug("[match] " .. tostring(fmt))
    end
end

-- 当前播放的媒体本身就是该 URL（如直接播放 bilibili/优酷网络视频）时，
-- 对应的站点弹幕来源属于自动获取，即使它此前以 user_custom 存在过。
local function is_current_media_url(url)
    local current = mp.get_property("path")
    return current ~= nil and url == current
end

local function mark_auto_source_if_current_media(url, source)
    if source and source.from == "user_custom" and is_current_media_url(url) then
        source.auto_matched = true
    end
end

-- 提前声明，供 match_episode 在函数定义之前引用。
local classify_search_result_type

-- 光盘/镜像媒体不适合先做哈希探测：镜像体积大、哈希通常不在弹弹库中，
-- 且标题搜索本来就能稳定匹配。
local function is_disc_media_path(path)
    if type(path) ~= "string" or path == "" then return false end
    local lower = path:lower()
    return lower:match("%.iso$") ~= nil
        or lower:find("bd://", 1, true) ~= nil
        or lower:find("dvd://", 1, true) ~= nil
        or lower:find("bluray://", 1, true) ~= nil
        or lower:find("dvdread://", 1, true) ~= nil
        or lower:find("[/\\]bdmv[/\\]", 1, true) ~= nil
        or lower:find("[/\\]video_ts[/\\]", 1, true) ~= nil
end

local function extract_url(url)
    local path = url:match("^https?://[^/]+(/[^%?]*)")
    return path
end

local function generateXSignature(url, time, appid, app_accept)
    local url_path = extract_url(url)
    if not url_path then
        return nil
    end

    local dataToHash = string.format("%s%d%s%s", AES.ECB.decrypt(KEY, Base64.decode(appid)),
    time, url_path, AES.ECB.decrypt(KEY, Base64.decode(app_accept)))
    local hash = Sha256(dataToHash)
    local base64Hash = Base64.encode(hex_to_bin(hash))
    return base64Hash
end

-- 写入history.json
-- 读取episodeId获取danmaku
function set_episode_id(input, from_menu, api_server)
    from_menu = from_menu or false
    DANMAKU.source = "dandanplay"
    local selected_server = api_server
    if not from_menu then
        for url, source in pairs(DANMAKU.sources) do
            if source.from == "api_server" then
                if not source.from_history then
                    DANMAKU.sources[url] = nil
                else
                    DANMAKU.sources[url]["data"] = nil
                end
            end
        end
    end

    if not api_server then
        if DANMAKU.api_server ~= nil then
            selected_server = DANMAKU.api_server
        else
            local servers = get_api_server_list(options.api_server)
            if servers and #servers > 0 then
                selected_server = servers[1]
            end
        end
    end

    DANMAKU.api_server = selected_server

    local episodeId = tonumber(input)
    write_history(episodeId, selected_server)
    set_danmaku_button()
    fetch_danmaku(episodeId, from_menu, selected_server)
end

-- 回退使用额外的弹幕获取方式
function get_danmaku_fallback(query)
    if AUTO_MATCHING then
        AUTO_MATCHING_STAGE = "loading"
    end
    local function report_auto_failure()
        if AUTO_MATCHING then
            mp.commandv("script-message", "auto_load_fallback")
        end
    end

    local function do_fallback()
        if options.fallback_server == "" then
            report_auto_failure()
            return
        end
        local url = options.fallback_server .. "/?ac=dm&url=" .. query
        msg.verbose("尝试获取弹幕：" .. url)

        local args = make_danmaku_request_args("GET", url)
        if not args then
            report_auto_failure()
            return
        end

        show_message("弹幕加载中...", 30)

        fetch_danmaku_data(args, function(data)
            if data ~= nil and data["xml"] ~= nil then
                if DANMAKU.sources[query] ~= nil then
                    DANMAKU.sources[query]["data"] = data["xml"]
                    mark_auto_source_if_current_media(query, DANMAKU.sources[query])
                else
                    DANMAKU.sources[query] = {
                        from = "user_custom",
                        auto_matched = AUTO_MATCHING == true or is_current_media_url(query),
                        data = data["xml"],
                    }
                end
                load_danmaku(true)
                return
            end

            if not data or not data["comments"] or data["count"] <= 1 then
                msg.info("备用服务器无数据或返回格式不正确")
                show_message("备用服务器无数据或返回格式不正确", 3)
                report_auto_failure()
                return
            end

            save_danmaku_data(data["comments"], query, "user_custom")
            load_danmaku(true)
        end)
    end

    if query:find('bilibili.com') or query:find('bilivideo.c[nom]+') then
        load_danmaku_for_bilibili(query, function(success)
            if not success then do_fallback() end
        end)
        return
    end

    if query:find('bahamut.akamaized.net') then
        load_danmaku_for_bahamut(query, function(success)
            if not success then do_fallback() end
        end)
        return
    end

    if query:find('mgtv.com') then
        load_danmaku_for_mgtv(query, function(success)
            if not success then do_fallback() end
        end)
        return
    end

    if query:find('iqiyi.com') then
        load_danmaku_for_iqiyi(query, function(success)
            if not success then do_fallback() end
        end)
        return
    end

    if query:find('v.qq.com') then
        load_danmaku_for_tencent(query, function(success)
            if not success then do_fallback() end
        end)
        return
    end

    if query:find('v.youku.com') then
        load_danmaku_for_youku(query, function(success)
            if not success then do_fallback() end
        end)
        return
    end

    do_fallback()
end

-- 返回弹幕请求参数
function make_danmaku_request_args(method, url, headers, body)
    local args = {
        "curl",
        "--ssl-no-revoke",
        "-L",
        "-X",
        method,
        "-H",
        "Accept: application/json",
        "-H",
        "User-Agent: " .. options.user_agent,
    }

    if headers then
        for k, v in pairs(headers) do
            table.insert(args, '-H')
            table.insert(args, string.format('%s: %s', k, v))
        end
    end

    if body then
        table.insert(args, '-d')
        table.insert(args, utils.format_json(body))
        table.insert(args, '-H')
        table.insert(args, 'Content-Type: application/json')
    end

    table.insert(args, '--compressed')

    if url:find("api%.dandanplay%.") then
        local time = os.time()
        local appid = "UgjRIH45lE1BBLNmir1WKw=="
        local app_accept = "SzuWlFZAPRMqeWf9qmfp8dcvYr3hvxuSrIRZuAeEfko="
        table.insert(args, '-H')
        table.insert(args, string.format('X-AppId: %s', AES.ECB.decrypt(KEY, Base64.decode(appid))))
        table.insert(args, '-H')
        table.insert(args, string.format('X-Signature: %s', generateXSignature(url, time, appid, app_accept)))
        table.insert(args, '-H')
        table.insert(args, string.format('X-Timestamp: %s', time))
    end

    if options.proxy ~= "" then
        table.insert(args, '-x')
        table.insert(args, options.proxy)
    end

    table.insert(args, url)

    return args
end

local function normalize_danmaku_response(d)
    if not d then return d end
    -- 已经是 comments/count 格式则直接返回
    if d.comments or d.count then return d end

    if d.danmuku and type(d.danmuku) == "table" then
        local out = {}
        for _, item in ipairs(d.danmuku) do
            -- item 预期为数组，索引: 1=time, 2=pos(right/top/bottom), 3=color(hex), 5=content
            local time = tonumber(item[1]) or 0
            local pos = item[2] or "right"
            local color = item[3] or ""
            local content = item[5] or item[4] or ""

            local mode = 1
            if pos == "right" then
                mode = 1
            elseif pos == "top" then
                mode = 4
            elseif pos == "bottom" then
                mode = 5
            end

            local colorDec = 16777215
            if type(color) == "number" then
                colorDec = color
            elseif type(color) == "string" then
                colorDec = hex_to_int_color(color)
            end

            local p = string.format("%.2f,%d,%d", time, mode, colorDec)
            table.insert(out, { p = p, m = content })
        end
        return { comments = out, count = tonumber(d.danum) or #out }
    end

    return d
end

-- 尝试通过解析文件名匹配剧集
local function match_episode(animeTitle, bangumiId, episode_num, api_server, result_type)
    local url = api_server .. "/api/v2/bangumi/" .. bangumiId
    local args = make_danmaku_request_args("GET", url)

    if args == nil then
        if AUTO_MATCHING then
            mp.commandv("script-message", "auto_load_fallback")
        end
        return
    end

    call_cmd_async(args, function(error, json)
        if error then
            show_message("HTTP 请求失败，打开控制台查看详情", 5)
            msg.error(error)
            if AUTO_MATCHING then
                mp.commandv("script-message", "auto_load_fallback")
            end
            return
        end

        local data = utils.parse_json(json)
        if not data or not data.bangumi or not data.bangumi.episodes then
            msg.info("无结果")
            if AUTO_MATCHING then
                mp.commandv("script-message", "auto_load_fallback")
            end
            return
        end

        if result_type ~= "series" and result_type ~= "movie" then
            result_type = classify_search_result_type(nil, nil, result_type)
        end

        local numeric_count = 0
        for _, episode in ipairs(data.bangumi.episodes) do
            if tonumber(episode.episodeNumber) then
                numeric_count = numeric_count + 1
            end
        end
        -- 类型未知时，用“是否有多条带数字的剧集记录”推断是否为连续剧。
        if not result_type and numeric_count > 1 then
            result_type = "series"
        end

        -- 标题没有集数、目录没有历史、且确认是多集剧集时，不再默认选择第一集。
        if not episode_num and result_type == "series" and numeric_count > 1
            and auto_match_episode_unknown() then
            local action = get_auto_match_ambiguous_action()
            if action == "menu" then
                enter_auto_match_episode_menu()
                mp.commandv("script-message", "search-episodes-event",
                    animeTitle, tostring(bangumiId), api_server)
                return
            elseif action == "skip" then
                finish_auto_match_ambiguous()
                return
            end
        end

        local matched_episode = nil
        local first_episode = data.bangumi.episodes[1]
        for _, episode in ipairs(data.bangumi.episodes) do
            local ep_num = tonumber(episode.episodeNumber)
            if episode_num and ep_num and ep_num == tonumber(episode_num) then
                matched_episode = episode
                break
            elseif not episode_num and ep_num and not matched_episode then
                -- 电影没有单集歧义，优先选择第一条带数字集数的记录。
                matched_episode = episode
            end
        end
        if not episode_num and not matched_episode then
            matched_episode = first_episode
        end
        if matched_episode then
            DANMAKU.anime = animeTitle
            DANMAKU.episode = matched_episode.episodeTitle
            set_episode_id(matched_episode.episodeId, nil, api_server)
        elseif AUTO_MATCHING then
            -- 标题存在但没有可用集数时也要结束自动流程并提示，避免隐藏
            -- 弹幕状态下看起来像一直没有响应。
            mp.commandv("script-message", "auto_load_fallback")
        end
    end)
end

local SCORE_ACCEPT = 0.75
local SCORE_TIE_GAP = 0.03
local SOURCE_PRIORITY = {
    bilibili1 = 1,
    imgo = 2,
    qq = 3,
    qiyi = 4,
    youku = 5,
}
local CHINESE_NUMERAL_SET = {
    ["零"] = true, ["一"] = true, ["二"] = true, ["三"] = true, ["四"] = true,
    ["五"] = true, ["六"] = true, ["七"] = true, ["八"] = true, ["九"] = true,
    ["十"] = true, ["百"] = true, ["千"] = true, ["万"] = true, ["两"] = true,
}

local function trim_text(value)
    return (tostring(value or ""):gsub("^%s*(.-)%s*$", "%1"))
end

local function ascii_lower(value)
    return (tostring(value or ""):gsub("[A-Z]", function(char)
        return string.char(char:byte() + 32)
    end))
end

local function is_chinese_numeral_char(char)
    return CHINESE_NUMERAL_SET[char] == true or char:match("^%d$") ~= nil
end

local function is_ascii_alnum_byte(byte)
    return byte and ((byte >= 48 and byte <= 57)
        or (byte >= 65 and byte <= 90)
        or (byte >= 97 and byte <= 122))
end

-- 去掉标题末尾的“第N季/部”后缀。逐字符处理，避免多字节字符类误判。
local function strip_trailing_season_suffix(title)
    local chars = utf8_to_table(title)
    local last = chars[#chars]
    if last ~= "季" and last ~= "部" then return title end
    local index = #chars - 1
    local numeral_start = nil
    while index >= 1 and is_chinese_numeral_char(chars[index]) do
        numeral_start = index
        index = index - 1
    end
    if numeral_start and index >= 1 and chars[index] == "第" then
        local prefix = {}
        for i = 1, index - 1 do prefix[#prefix + 1] = chars[i] end
        return trim_text(table.concat(prefix))
    end
    return title
end

-- 规范化自动匹配用的标题，兼容年份、季数和尾部附加标签。
local function normalize_auto_match_title(value)
    local title = tostring(value or "")
    title = title:gsub("（", "("):gsub("）", ")")
    title = trim_text(title)
    local changed = true
    while changed do
        changed = false
        local before = title
        title = title:gsub("%s*%(%d%d%d%d%)%s*$", "")
        title = title:gsub("%s*%([^%)]*%)%s*$", "")
        title = title:gsub("%s*%[.-%]%s*$", "")
        -- API 条目标题可能带来源元数据，如 “...(1992)【动漫】from 360”。
        -- 身份归并前去掉这段尾部，使同一作品的 API 条目与外部源条目能合并到同一组。
        title = title:gsub("%s*【.-】%s*[Ff][Rr][Oo][Mm]%s*%S+%s*$", "")
        title = title:gsub("%s*【.-】%s*$", "")
        title = title:gsub("%s*[Ss][Ee][Aa][Ss][Oo][Nn]%s*%d+%s*$", "")
        title = title:gsub("%s*[Ss]%s*%d+%s*$", "")
        title = strip_trailing_season_suffix(trim_text(title))
        if title ~= before then changed = true end
    end
    return title
end

-- 用于 Jaro-Winkler 比较的规范化标题：统一大小写和空白。
local function normalize_compare_title(value)
    local title = ascii_lower(normalize_auto_match_title(value))
    return (title:gsub("%s+", " "))
end

-- 用于 Jaro-Winkler 打分的规范化标题。与身份归并不同，这里保留季数标记：
-- 季数过滤已经单独完成，打分阶段保留“第五季/第五部/Season 5”等信息才能
-- 区分同一作品的不同季/部，避免“第五部”因被截成基础名而排在“第五季”前面。
local function normalize_score_title(value)
    local title = tostring(value or "")
    title = title:gsub("（", "("):gsub("）", ")")
    title = trim_text(title)
    local changed = true
    while changed do
        changed = false
        local before = title
        -- 年份括号可能出现在标题中间，例如“蜡笔小新 台配 (2009) 第五季”
        title = title:gsub("%s*%(%d%d%d%d%)%s*", " ")
        title = title:gsub("%s*%([^%)]*%)%s*$", "")
        title = title:gsub("%s*%[.-%]%s*$", "")
        title = title:gsub("%s*【.-】%s*$", "")
        title = trim_text(title)
        if title ~= before then changed = true end
    end
    title = ascii_lower(title)
    return (title:gsub("%s+", " "))
end

-- 从候选标题中提取季数。只识别明确的季数写法，并在原始标题上解析：
--   Season N / S01 / S01E02 / Show.S01、第N季 / 第N部、标题2(年份)
-- 续集编号只接受 1-2 位数字，避免把“Mob Psycho 100 (2016)”误判为第 100 季。
local function extract_season_number(title)
    title = tostring(title or "")
    title = title:gsub("（", "("):gsub("）", ")")

    -- 1) Season N
    local init = 1
    while true do
        local start_pos, end_pos, digits = title:find("[Ss][Ee][Aa][Ss][Oo][Nn]%s*(%d+)", init)
        if not start_pos then break end
        local prev = start_pos > 1 and title:byte(start_pos - 1) or nil
        local prev_ok = not (is_ascii_alnum_byte(prev) or prev == 95)
        local number = tonumber(digits)
        if prev_ok and number and number >= 1 and number <= 999 then return number end
        init = end_pos + 1
    end

    -- 2) S01 / S01E02 / Show.S01；S 前必须是词边界，后接 E 或非字母
    init = 1
    while true do
        local start_pos, end_pos, digits = title:find("[Ss]%s*(%d+)", init)
        if not start_pos then break end
        local prev = start_pos > 1 and title:byte(start_pos - 1) or nil
        local next_byte = end_pos < #title and title:byte(end_pos + 1) or nil
        local prev_ok = not (is_ascii_alnum_byte(prev) or prev == 95)
        local next_ok = true
        if next_byte and ((next_byte >= 65 and next_byte <= 90) or (next_byte >= 97 and next_byte <= 122))
            and next_byte ~= 69 and next_byte ~= 101 then
            next_ok = false
        end
        local number = tonumber(digits)
        if prev_ok and next_ok and number and number >= 1 and number <= 999 then return number end
        init = start_pos + 1
    end

    -- 3) 中文“第N季 / 第N部”
    local chars = utf8_to_table(title)
    for i, char in ipairs(chars) do
        if char == "第" then
            local j = i + 1
            local buffer = {}
            while j <= #chars and #buffer < 12 do
                local current = chars[j]
                if current == "季" or current == "部" then
                    if #buffer > 0 then
                        local segment = table.concat(buffer)
                        local number = tonumber(segment)
                        if not number then
                            local all_numeral = true
                            for _, c in ipairs(buffer) do
                                if not is_chinese_numeral_char(c) then
                                    all_numeral = false
                                    break
                                end
                            end
                            if all_numeral then number = chinese_to_number(segment) end
                        end
                        if number and number >= 1 and number <= 999 then return number end
                    end
                    break
                end
                if not is_chinese_numeral_char(current) then break end
                buffer[#buffer + 1] = current
                j = j + 1
            end
        end
    end

    -- 4) “标题2(2019)”续集写法
    local trimmed = title:gsub("%s+$", "")
    init = 1
    while true do
        local start_pos, _, digits = trimmed:find("(%d%d?)%s*%(%d%d%d%d%)$", init)
        if not start_pos then break end
        local prev_byte = start_pos > 1 and trimmed:byte(start_pos - 1) or nil
        local prev_char = start_pos > 1 and trimmed:sub(start_pos - 1, start_pos - 1) or ""
        local prev_ok = not (prev_byte and prev_byte >= 48 and prev_byte <= 57)
            and prev_char ~= "-" and prev_char ~= "."
        local number = tonumber(digits)
        if prev_ok and number and number >= 1 and number <= 99 then return number end
        init = start_pos + 1
    end
end

-- 标题明确带季数时，把季数加入搜索关键词，避免同名多季条目依赖接口顺序。
-- 英文原名保留原始关键词作为回退。
local function add_season_to_search_title(title, season_num)
    if not season_num then return title end
    local season = tonumber(season_num)
    if not season then return title end
    if extract_season_number(title) then return title end
    local normalized_title = title:gsub("（", "("):gsub("）", ")")
    local base, year_suffix = normalized_title:match("^(.-)%s*(%(%d%d%d%d%)%s*)$")
    if not base or base == "" then
        base = normalized_title
        year_suffix = ""
    end
    local season_suffix
    if not is_chinese(normalized_title) then
        season_suffix = " Season " .. tostring(season)
    else
        season_suffix = " 第" .. number_to_chinese(season) .. "季"
    end
    -- 季数插在尾部年份之前，这样标题候选缩短时能自然得到“标题 第一季”，
    -- 而不是“标题 (年份) 第一季”这种接口不认识的组合。
    if year_suffix ~= "" then
        return base .. season_suffix .. " " .. year_suffix
    end
    return base .. season_suffix
end

local function build_title_norms(aliases)
    local norms, seen = {}, {}
    for _, alias in ipairs(aliases or {}) do
        local norm = normalize_score_title(alias)
        if norm ~= "" and not seen[norm] then
            seen[norm] = true
            norms[#norms + 1] = norm
        end
    end
    return norms
end

-- 用所有目标别名（原名、TMDB 译名等）给候选标题打分，取最高分。
-- 中英文原本互不重合，跨文字体系的比较直接跳过，返回 nil 表示“无法判断”，
-- 不应被当作低置信度拦截。
local function score_title_norms(target_norms, candidate_titles)
    local best = nil
    for _, candidate_title in ipairs(candidate_titles or {}) do
        local candidate = normalize_score_title(candidate_title)
        if candidate ~= "" then
            for _, target in ipairs(target_norms or {}) do
                if is_chinese(target) == is_chinese(candidate) then
                    local score = jaro_winkler(target, candidate)
                    if not best or score > best then best = score end
                end
            end
        end
    end
    return best
end

-- 只从搜索结果自身提供的分类/类型描述判断是否为剧集，避免把标题文字
-- 当成类型。返回 nil 表示类型未知，未知类型仍按原有候选顺序处理。
function classify_search_result_type(category, description, type_value)
    local category_text = tostring(category or "")
    local description_text = tostring(description or "")
    local type_text = tostring(type_value or "")
    local text = (category_text .. " " .. description_text .. " " .. type_text):lower()

    -- 电影优先判定，避免“动画电影”等描述被识别为剧集。
    if category_text == "电影" or text:find("电影", 1, true)
        or text:find("movie", 1, true) or text:find("film", 1, true)
        or text:find("theatrical", 1, true) or text:find("剧场版", 1, true) then
        return "movie"
    end

    if category_text == "电视剧" or category_text == "动漫" or category_text == "综艺"
        or text:find("电视剧", 1, true) or text:find("连续剧", 1, true)
        or text:find("番剧", 1, true) or text:find("tv", 1, true)
        or text:find("series", 1, true) or text:find("anime", 1, true)
        or text:find("动画", 1, true) or text:find("动漫", 1, true)
        or text:find("ova", 1, true) or text:find("ona", 1, true) then
        return "series"
    end

    return nil
end

-- 弹弹 Play 没有结果时，自动尝试统一外部搜索源。
local function match_extra_anime(title, season_num, episode_num, callback)
    if type(get_extra_search_items_async) ~= "function" then
        callback(false)
        return
    end

    if trim_text(title) == "" then
        callback(false)
        return
    end

    local wanted_season = season_num and tonumber(season_num) or nil
    local wanted_episode = episode_num and tonumber(episode_num) or nil
    match_debug("extra start title=%s season=%s episode=%s", tostring(title), tostring(wanted_season), tostring(wanted_episode))

    get_extra_search_items_async(title, nil, function(items, search_queries)
        local aliases = { title }
        for _, query in ipairs(search_queries or {}) do aliases[#aliases + 1] = query end
        local target_norms = build_title_norms(aliases)

        local candidates = {}
        local series_candidates = {}
        for index, item in ipairs(items or {}) do
            local value = item and item.value
            if type(value) == "table" and value[1] == "script-message-to" and
                value[3] == "get-extra-event" then
                local raw_title = tostring(value[8] or item.title or "")
                if trim_text(raw_title) ~= "" then
                    -- 季数必须从原始标题解析：normalize 会去掉尾部季数标记。
                    local season = extract_season_number(raw_title)
                    local score = score_title_norms(target_norms, { raw_title })
                    if score and score >= SCORE_ACCEPT then
                        local capacity_ok = nil
                        if wanted_episode and item.series_site == tostring(value[7] or "") then
                            local count = tonumber(item.series_episode_count or 0)
                            if count > 0 then capacity_ok = count >= wanted_episode end
                        end
                        local candidate = {
                            value = value,
                            raw_title = raw_title,
                            score = score,
                            priority = SOURCE_PRIORITY[tostring(value[7] or "")] or 99,
                            season = season,
                            capacity_ok = capacity_ok,
                            seq = index,
                        }
                        table.insert(candidates, candidate)
                        if classify_search_result_type(value[4], item.hint) == "series" then
                            table.insert(series_candidates, candidate)
                        end
                    end
                end
            end
        end

        local function filter_season(list, log_drops)
            if not wanted_season then return list end
            local filtered = {}
            for _, candidate in ipairs(list) do
                -- 第一季在多数片源里没有季标，允许未标季的候选作为第一季；
                -- 第二季及以后仍要求季数完全一致。
                if candidate.season == wanted_season
                    or (candidate.season == nil and wanted_season == 1) then
                    filtered[#filtered + 1] = candidate
                elseif log_drops then
                    match_debug("extra drop season mismatch: raw=%s season=%s wanted=%s",
                        tostring(candidate.raw_title), tostring(candidate.season), tostring(wanted_season))
                end
            end
            return filtered
        end

        local pool = filter_season(candidates, true)
        if episode_num and #series_candidates > 0 then
            local series_pool = filter_season(series_candidates)
            if #series_pool > 0 then pool = series_pool end
        end
        if #pool == 0 then
            callback(false)
            return
        end

        -- 同一作品的不同播放源（bilibili/腾讯/…）先合并，避免被误判为同分冲突。
        local function capacity_rank(value)
            if value == true then return 2 end
            if value == nil then return 1 end
            return 0
        end
        local function extra_better(a, b)
            if a.score ~= b.score then return a.score > b.score end
            local a_rank, b_rank = capacity_rank(a.capacity_ok), capacity_rank(b.capacity_ok)
            if a_rank ~= b_rank then return a_rank > b_rank end
            if a.priority ~= b.priority then return a.priority < b.priority end
            return a.seq < b.seq
        end
        local group_map, group_order = {}, {}
        for _, candidate in ipairs(pool) do
            local key = normalize_compare_title(candidate.raw_title) .. "\0" .. tostring(candidate.season or "?")
            local existing = group_map[key]
            if not existing then
                group_map[key] = candidate
                group_order[#group_order + 1] = key
            elseif extra_better(candidate, existing) then
                group_map[key] = candidate
            end
        end
        local groups = {}
        for _, key in ipairs(group_order) do groups[#groups + 1] = group_map[key] end

        local function season_rank(candidate)
            if not wanted_season then return 1 end
            if candidate.season == wanted_season then return 2 end
            if candidate.season == nil and wanted_season == 1 then return 1 end
            return 0
        end
        table.sort(groups, function(a, b)
            local a_rank, b_rank = season_rank(a), season_rank(b)
            if a_rank ~= b_rank then return a_rank > b_rank end
            if a.score ~= b.score then return a.score > b.score end
            local a_cap, b_cap = capacity_rank(a.capacity_ok), capacity_rank(b.capacity_ok)
            if a_cap ~= b_cap then return a_cap > b_cap end
            if a.priority ~= b.priority then return a.priority < b.priority end
            return a.seq < b.seq
        end)
        for index, group in ipairs(groups) do
            if index > 8 then break end
            match_debug("extra group #%d raw=%s season=%s score=%s priority=%s capacity=%s",
                index, tostring(group.raw_title), tostring(group.season),
                group.score and string.format("%.3f", group.score) or "nil",
                tostring(group.priority), tostring(group.capacity_ok))
        end

        local best = groups[1]
        if not best then
            match_debug("extra stop: no candidate")
            callback(false)
            return
        end
        -- 只有不同作品（不同标题）之间分数过近才算冲突
        if groups[2] and season_rank(best) == season_rank(groups[2])
            and groups[2].score >= SCORE_ACCEPT
            and math.abs(best.score - groups[2].score) < SCORE_TIE_GAP then
            match_debug("extra stop: conflict best=%s(%.3f) second=%s(%.3f)",
                tostring(best.raw_title), best.score, tostring(groups[2].raw_title), groups[2].score)
            callback(false)
            return
        end

        local value = best.value
        local category, id, source_id = value[4], value[5], value[7]
        local result_title, year = value[8], value[9]
        msg.info(("外部源自动匹配：%s（相似度 %.2f）"):format(tostring(result_title), best.score))
        match_debug("extra selected: raw=%s source=%s category=%s episode=%s score=%.3f",
            tostring(result_title), tostring(source_id), tostring(category), tostring(episode_num), best.score)

        if category == "电影" then
            -- 复用已有的外部电影处理逻辑，直接加载播放页弹幕。
            -- 必须显式标记为自动操作，否则会弹出“弹幕源添加成功”的手动菜单。
            local auto_value = {}
            for i, arg in ipairs(value) do auto_value[i] = arg end
            auto_value[#auto_value + 1] = "true"
            auto_value[#auto_value + 1] = ""
            auto_value[#auto_value + 1] = ""
            mp.commandv(unpack(auto_value))
        else
            -- 外部剧集按当前媒体集数加载；无集数时由 get_details 根据歧义策略处理。
            local ambiguous_action = nil
            if not episode_num and auto_match_episode_unknown() then
                ambiguous_action = get_auto_match_ambiguous_action()
                if ambiguous_action == "menu" then
                    enter_auto_match_episode_menu()
                end
            end
            get_details(category, id, source_id, result_title, year, nil, episode_num, true, ambiguous_action)
        end
        callback(true)
    end)
end

-- 直接查询弹弹 Play 的标题匹配，作为后台统一搜索失败时的兜底。
local function match_anime_by_title(on_failed)
    local title, season_num, episode_num = parse_title()
    if not title then
        if on_failed then
            on_failed()
        else
            mp.commandv("script-message", "auto_load_fallback")
            msg.error("无法解析媒体标题")
        end
        return
    end
    match_debug("title-match start title=%s season=%s episode=%s",
        tostring(title), tostring(season_num), tostring(episode_num))

    local function search_with_title(search_title, fallback_title)
        -- 并发搜索多个 api_server，汇总候选后统一选择最佳匹配
        local query_title = add_season_to_search_title(search_title, season_num)
        match_debug("title-match query=%s fallback=%s", tostring(query_title), tostring(fallback_title))
        local encoded_query = url_encode(query_title)
        local servers = get_api_server_list(options.api_server)

        local matched = false
        local cancel_fn = nil
        local candidates = {}
        local candidate_seen = {}
        local server_responses = {}

        local function build_args(server)
            local url = server .. "/api/v2/search/anime"
            local full_url = url .. "?keyword=" .. encoded_query
            return make_danmaku_request_args("GET", full_url)
        end

        local function per_response(server, err, out)
            if matched then return end
            if err then
                msg.debug(("search anime failed for %s: %s"):format(server, tostring(err)))
                return
            end
            local data = utils.parse_json(out)
            if not data or not data.animes then
                return
            end
            server_responses[server] = data.animes
        end

        local function final_cb()
            if matched then return end

            local wanted_season = season_num and tonumber(season_num) or nil
            local server_rank = {}
            for index, server in ipairs(servers) do server_rank[server] = index end
            -- 按服务器配置顺序汇总去重，避免响应先后决定同一条目的归属。
            for _, server in ipairs(servers) do
                for _, anime in ipairs(server_responses[server] or {}) do
                    local key = anime.bangumiId or anime.animeTitle
                    if key and not candidate_seen[tostring(key)] then
                        candidate_seen[tostring(key)] = true
                        candidates[#candidates + 1] = {
                            anime = anime,
                            server = server,
                            result_type = classify_search_result_type(nil, anime.typeDescription, anime.type),
                        }
                    end
                end
            end
            -- 打分目标包含查询词本身以及可用的译名，避免单一语言文字相似度误判。
            local target_norms = build_title_norms({ query_title, search_title })

            local entries = {}
            for index, candidate in ipairs(candidates) do
                local anime = candidate.anime
                local raw_title = tostring(anime.animeTitle or "")
                -- 季数必须从原始标题解析；打分使用规范化后的标题。
                local score = score_title_norms(target_norms, { raw_title })
                entries[#entries + 1] = {
                    anime = anime,
                    server = candidate.server,
                    server_index = server_rank[candidate.server] or 99,
                    result_type = candidate.result_type,
                    raw_title = raw_title,
                    season = extract_season_number(raw_title),
                    score = score,
                    seq = index,
                }
            end

            local function filter_season(list)
                if not wanted_season then return list end
                local filtered = {}
                for _, entry in ipairs(list) do
                    -- 第一季允许未标季候选；第二季及以后要求季数完全一致。
                    if entry.season == wanted_season
                        or (entry.season == nil and wanted_season == 1) then
                        filtered[#filtered + 1] = entry
                    else
                        match_debug("title-match drop season mismatch: raw=%s season=%s wanted=%s",
                            tostring(entry.raw_title), tostring(entry.season), tostring(wanted_season))
                    end
                end
                return filtered
            end

            local pool = filter_season(entries)
            if episode_num then
                local series_pool = {}
                for _, entry in ipairs(pool) do
                    if entry.result_type == "series" then series_pool[#series_pool + 1] = entry end
                end
                if #series_pool > 0 then pool = series_pool end
            end

            local group_map, group_order = {}, {}
            for _, entry in ipairs(pool) do
                local key = normalize_compare_title(entry.raw_title) .. "\0" .. tostring(entry.season or "?")
                local existing = group_map[key]
                if not existing then
                    group_map[key] = entry
                    group_order[#group_order + 1] = key
                else
                    local entry_score = entry.score or -1
                    local existing_score = existing.score or -1
                    if entry_score > existing_score
                        or (entry_score == existing_score and entry.server_index < existing.server_index)
                        or (entry_score == existing_score and entry.server_index == existing.server_index
                            and entry.seq < existing.seq) then
                        group_map[key] = entry
                    end
                end
            end

            local groups = {}
            for _, key in ipairs(group_order) do
                local entry = group_map[key]
                entry.season_rank = 1
                if wanted_season and entry.season == wanted_season then entry.season_rank = 2 end
                groups[#groups + 1] = entry
            end
            table.sort(groups, function(a, b)
                if a.season_rank ~= b.season_rank then return a.season_rank > b.season_rank end
                if a.score ~= nil and b.score == nil then return true end
                if a.score == nil and b.score ~= nil then return false end
                if a.score ~= b.score then return a.score > b.score end
                if a.server_index ~= b.server_index then return a.server_index < b.server_index end
                return a.seq < b.seq
            end)
            for index, group in ipairs(groups) do
                if index > 8 then break end
                match_debug("title-match group #%d raw=%s season=%s rank=%s score=%s server=%s",
                    index, tostring(group.raw_title), tostring(group.season), tostring(group.season_rank),
                    group.score and string.format("%.3f", group.score) or "nil", tostring(group.server))
            end

            local best = groups[1]
            local blocked = false
            local no_usable = false
            if not best then
                no_usable = true
            else
                -- 不同作品之间分数过近才算冲突；同作品的多个来源已经合并。
                local second = groups[2]
                if second and best.score ~= nil and second.score ~= nil
                    and best.season_rank == second.season_rank
                    and second.score >= SCORE_ACCEPT
                    and math.abs(best.score - second.score) < SCORE_TIE_GAP then
                    match_debug("title-match stop: conflict best=%s(%.3f) second=%s(%.3f)",
                        tostring(best.raw_title), best.score, tostring(second.raw_title), second.score)
                    blocked = true
                end
                -- 只有可比较的分数才参与低置信度判断。
                if not blocked and best.score ~= nil and best.score < SCORE_ACCEPT then
                    -- 仅首次“译名查询”且非中文原名、唯一候选时保留语义搜索特例；
                    -- 用英文原名重试时不放宽。
                    local allow_unique = fallback_title ~= nil and fallback_title ~= search_title
                        and not is_chinese(title) and #groups == 1
                    if not allow_unique then
                        match_debug("title-match stop: low_confidence best=%s(%.3f) allow_unique=%s",
                            tostring(best.raw_title), best.score, tostring(allow_unique))
                        blocked = true
                    end
                end
                if not blocked and best.score == nil then
                    -- 没有任何可比较的标题别名，无法确认相似度，不作为可用结果。
                    match_debug("title-match no comparable score: best=%s", tostring(best.raw_title))
                    no_usable = true
                end
            end

            if best and not blocked and not no_usable then
                matched = true
                msg.info(("模糊匹配选中: %s (score=%.2f)"):format(best.anime.animeTitle, best.score))
                match_debug("title-match selected raw=%s score=%.3f server=%s episode=%s",
                    tostring(best.raw_title), best.score, tostring(best.server), tostring(episode_num))
                match_episode(best.anime.animeTitle, best.anime.bangumiId, episode_num, best.server,
                    classify_search_result_type(nil, best.anime.typeDescription, best.anime.type))
                if cancel_fn then pcall(cancel_fn) end
                return
            end

            if blocked then
                -- 译名查询被低置信或冲突拦截时，允许用英文原名重试一次。
                if fallback_title and fallback_title ~= search_title then
                    msg.debug(("标题搜索存在冲突，回退原始关键词重试：%s"):format(fallback_title))
                    match_debug("title-match retry original after blocked: %s", tostring(fallback_title))
                    search_with_title(fallback_title)
                else
                    if on_failed then
                        match_debug("title-match final stop: blocked -> final fallback")
                        on_failed()
                    else
                        mp.commandv("script-message", "auto_load_fallback")
                        match_debug("title-match final stop: blocked")
                        msg.info("候选结果存在季数或相似度冲突，已静默结束自动匹配")
                    end
                end
                return
            end

            if fallback_title and fallback_title ~= search_title then
                msg.debug(("标题搜索无可用结果，回退原始关键词：%s"):format(fallback_title))
                match_debug("title-match retry original after no usable result: %s", tostring(fallback_title))
                search_with_title(fallback_title)
                return
            end

            match_debug("title-match fallthrough to extra fallback")
            match_extra_anime(title, season_num, episode_num, function(extra_matched)
                if not extra_matched then
                    if on_failed then
                        match_debug("title-match fallthrough exhausted -> final fallback")
                        on_failed()
                    else
                        mp.commandv("script-message", "auto_load_fallback")
                        match_debug("all paths failed: auto_load_fallback")
                        msg.info("没有找到合适的匹配结果")
                    end
                end
            end)
        end

        cancel_fn = parallel_requests(servers, build_args, per_response, final_cb, { concurrency = 5, per_request_timeout = 60 })
    end

    -- 手动搜索对英文标题会先用 TMDB 转成中文，再查询弹弹 Play；自动匹配
    -- 复用同一转换，避免英文名和中文条目之间的相似度误判。
    if not is_chinese(title) and type(get_tmdb_title_async) == "function" then
        get_tmdb_title_async(title, episode_num and "tv" or "movie", function(translated_title)
            search_with_title(translated_title or title, translated_title and title or nil)
        end)
    else
        search_with_title(title)
    end
end

local function is_background_search_item_actionable(item)
    local value = item and item.value
    if type(value) ~= "table" or value[1] ~= "script-message-to" then
        return false
    end

    return value[3] == "get-extra-event" or value[3] == "search-episodes-event"
end

local function is_background_search_item_series(item)
    local value = item and item.value
    if type(value) ~= "table" then return false end
    if value[3] == "get-extra-event" then
        return classify_search_result_type(value[4], item.hint) == "series"
    end
    return classify_search_result_type(nil, item.hint, item.auto_type) == "series"
end

local function background_item_title(item)
    local value = item and item.value
    if type(value) == "table" and value[3] == "get-extra-event" then
        return tostring(value[8] or item.title or "")
    elseif type(value) == "table" and value[3] == "search-episodes-event" then
        return tostring(value[4] or item.title or "")
    end
    return tostring(item and item.title or "")
end

-- 以手动选集方式打开后台搜索到的剧集列表。
local function open_ambiguous_episode_menu(item)
    local value = item.value
    if value[3] == "search-episodes-event" then
        -- 弹弹 Play：直接进入剧集列表。
        mp.commandv("script-message", "search-episodes-event", value[4], value[5], value[6])
    elseif value[3] == "get-extra-event" then
        -- 外部源：以手动选集方式打开详情菜单。
        enter_auto_match_episode_menu()
        get_details(value[4], value[5], value[7], value[8], value[9], nil, nil, true, "menu")
    end
end

-- 纯选择逻辑：把手动搜索得到的原始条目整理成排好序的候选组。
-- 返回 groups, best, blocked；blocked=true 表示低置信或不同作品冲突，应静默结束。
local function evaluate_background_candidates(items, episode_num, season_num, target_title, target_aliases)
    local wanted_season = season_num and tonumber(season_num) or nil
    local wanted_episode = episode_num and tonumber(episode_num) or nil
    match_debug("background start title=%s season=%s episode=%s items=%d",
        tostring(target_title), tostring(wanted_season), tostring(wanted_episode), #(items or {}))
    local server_rank = {}
    for index, server in ipairs(get_api_server_list(options.api_server)) do
        server_rank[server] = index
    end

    local aliases = {}
    if target_title and target_title ~= "" then aliases[#aliases + 1] = target_title end
    for _, alias in ipairs(target_aliases or {}) do aliases[#aliases + 1] = alias end
    local target_norms = build_title_norms(aliases)
    -- 目标标题的身份核心（忽略空格差异），用于识别“就是目标作品本身”的候选。
    -- 中英混排标题（如 "罗小黑战记2 The Legend of Hei 2 (2025)"）还会把开头
    -- 连续的非 ASCII 主标题（"罗小黑战记2"）作为另一个核心，英文副标题不影响
    -- 对中文主标题的精确识别。
    local target_cores, target_core_seen = {}, {}
    local function add_target_core(value)
        local core = normalize_compare_title(value or ""):gsub("%s+", "")
        if core ~= "" and not target_core_seen[core] then
            target_core_seen[core] = true
            target_cores[#target_cores + 1] = core
        end
    end
    add_target_core(target_title)
    local leading_cjk = tostring(target_title or ""):match("^([^A-Za-z]+)")
    if leading_cjk then
        leading_cjk = leading_cjk:gsub("[%s：:%-—·]+$", "")
        if leading_cjk ~= "" then add_target_core(leading_cjk) end
    end

    local all_candidates = {}
    for index, item in ipairs(items or {}) do
        if is_background_search_item_actionable(item) then
            local value = item.value
            local raw_title = background_item_title(item)
            local is_extra = type(value) == "table" and value[3] == "get-extra-event"
            local capacity_ok = nil
            if is_extra and wanted_episode and item.series_site == tostring(value[7] or "") then
                local count = tonumber(item.series_episode_count or 0)
                if count > 0 then capacity_ok = count >= wanted_episode end
            end
            local candidate = {
                item = item,
                raw_title = raw_title,
                core = normalize_compare_title(raw_title),
                season = extract_season_number(raw_title),
                is_extra = is_extra,
                is_series = is_background_search_item_series(item),
                kind_rank = is_extra and 1 or 0,
                capacity_ok = capacity_ok,
                priority = is_extra and (SOURCE_PRIORITY[tostring(value[7] or "")] or 99) or 0,
                server_rank = (not is_extra) and (server_rank[value[6]] or 99) or 0,
                query_order = tonumber(item.query_order) or 0,
                seq = index,
            }
            candidate.score = score_title_norms(target_norms, { raw_title })
            all_candidates[#all_candidates + 1] = candidate
        end
    end

    local function filter_season(list)
        if not wanted_season then return list end
        local filtered = {}
        for _, candidate in ipairs(list) do
            -- 第一季允许未标季候选（很多片源的第一季不带季标）；
            -- 第二季及以后只接受季数完全相同的候选，未标季或其他季都排除。
            if candidate.season == wanted_season
                or (candidate.season == nil and wanted_season == 1) then
                filtered[#filtered + 1] = candidate
            else
                match_debug("background drop season mismatch: raw=%s season=%s wanted=%s",
                    tostring(candidate.raw_title), tostring(candidate.season), tostring(wanted_season))
            end
        end
        return filtered
    end

    local pool = filter_season(all_candidates)
    if #pool == 0 then
        -- 没有季数匹配的候选：本路径没有可自动加载的结果，继续后续回退
        return {}, nil, false
    end

    if episode_num then
        local series_pool = {}
        for _, candidate in ipairs(pool) do
            if candidate.is_series then series_pool[#series_pool + 1] = candidate end
        end
        if #series_pool > 0 then pool = series_pool end
    end

    -- 来源优先级：外部源优先（bilibili1→imgo→qq→qiyi→youku），
    -- 其后自建/配置 API（按服务器配置顺序）。仅作同分/同作品时的次序。
    local function source_less(a, b)
        if a.kind_rank ~= b.kind_rank then return a.kind_rank > b.kind_rank end
        if a.kind_rank == 0 then
            if a.server_rank ~= b.server_rank then return a.server_rank < b.server_rank end
            if a.query_order ~= b.query_order then return a.query_order < b.query_order end
        else
            if a.priority ~= b.priority then return a.priority < b.priority end
        end
        return a.seq < b.seq
    end

    local function capacity_rank(value)
        if value == true then return 2 end
        if value == nil then return 1 end
        return 0
    end

    -- 同作品多来源代表选择：外部源优先；同为外部源时先比标题匹配度，
    -- 同分时优先有“已验证集数足够”的来源，再按外部源优先级；同为 API
    -- 时按服务器配置顺序。
    local function representative_better(a, b)
        if a.kind_rank ~= b.kind_rank then return a.kind_rank > b.kind_rank end
        if a.kind_rank == 1 then
            if a.score ~= nil and b.score == nil then return true end
            if a.score == nil and b.score ~= nil then return false end
            if a.score ~= b.score then return a.score > b.score end
            local a_rank, b_rank = capacity_rank(a.capacity_ok), capacity_rank(b.capacity_ok)
            if a_rank ~= b_rank then return a_rank > b_rank end
        end
        return source_less(a, b)
    end

    -- 同一作品的不同来源先合并为一个组：不算冲突，按固定优先级选代表。
    local group_map, group_order = {}, {}
    for _, candidate in ipairs(pool) do
        local key = (candidate.core ~= "" and candidate.core or ascii_lower(candidate.raw_title))
            .. "\0" .. tostring(candidate.season or "?")
        local existing = group_map[key]
        if not existing then
            group_map[key] = candidate
            group_order[#group_order + 1] = key
        elseif representative_better(candidate, existing) then
            group_map[key] = candidate
        end
    end

    local groups = {}
    for _, key in ipairs(group_order) do
        local candidate = group_map[key]
        candidate.season_rank = 1
        if wanted_season and candidate.season == wanted_season then candidate.season_rank = 2 end
        candidate.core_nospace = (candidate.core or ""):gsub("%s+", "")
        groups[#groups + 1] = candidate
    end

    local function rank_less(a, b)
        if a.score ~= nil and b.score == nil then return true end
        if a.score == nil and b.score ~= nil then return false end
        if a.score ~= b.score then return a.score > b.score end
        return source_less(a, b)
    end
    table.sort(groups, function(a, b)
        if a.season_rank ~= b.season_rank then return a.season_rank > b.season_rank end
        if rank_less(a, b) then return true end
        if rank_less(b, a) then return false end
        return a.seq < b.seq
    end)
    for index, group in ipairs(groups) do
        if index > 8 then break end
        local source_id = group.item and group.item.value and (group.is_extra and group.item.value[7] or group.item.value[6])
        match_debug("background group #%d raw=%s season=%s rank=%s score=%s kind=%s source=%s capacity=%s",
            index, tostring(group.raw_title), tostring(group.season), tostring(group.season_rank),
            group.score and string.format("%.3f", group.score) or "nil",
            group.is_extra and "extra" or "api", tostring(source_id), tostring(group.capacity_ok))
    end

    local best = groups[1]
    if not best then return groups, nil, false end
    -- 候选身份核心与目标核心完全一致（忽略空格差异）时，它就是目标作品本身，
    -- 不应被“分数接近的其他作品”按冲突拦截。典型例子：目标
    -- “罗小黑战记 2 (2025)”的最优外部候选“罗小黑战记2”，与第一部“罗小黑战记”
    -- 的分数差只有 0.028，但后者明显是不同的作品（续集编号不同）。
    local best_exact = false
    for _, core in ipairs(target_cores) do
        if best.core_nospace ~= "" and best.core_nospace == core then
            best_exact = true
            break
        end
    end

    -- 低置信度只对“可比较的分数”生效；跨语言不可比时 score 为 nil，不参与门槛。
    local low_confidence = best.score ~= nil and best.score < SCORE_ACCEPT
    local unique_non_chinese = not is_chinese(target_title or "") and #groups == 1
    if low_confidence and not unique_non_chinese and not best_exact then
        match_debug("background stop: low_confidence best=%s(%.3f) unique_non_chinese=%s",
            tostring(best.raw_title), best.score, tostring(unique_non_chinese))
        return groups, nil, true
    end

    -- 不同作品之间分数过近才算冲突；同一作品的多个来源已经合并。
    local second = groups[2]
    if not best_exact and second and best.score ~= nil and second.score ~= nil
        and best.season_rank == second.season_rank
        and second.score >= SCORE_ACCEPT
        and math.abs(best.score - second.score) < SCORE_TIE_GAP then
        match_debug("background stop: conflict best=%s(%.3f) second=%s(%.3f)",
            tostring(best.raw_title), best.score, tostring(second.raw_title), second.score)
        return groups, nil, true
    end

    match_debug("background selected raw=%s score=%s source=%s capacity=%s exact=%s",
        tostring(best.raw_title), best.score and string.format("%.3f", best.score) or "nil",
        tostring(best.is_extra and best.item.value[7] or best.item.value[6]), tostring(best.capacity_ok),
        tostring(best_exact))
    return groups, best, false
end

local function select_background_search_item(items, episode_num, episode_unknown, season_num, target_title, target_aliases)
    local groups, best, blocked = evaluate_background_candidates(items, episode_num, season_num, target_title, target_aliases)
    if blocked then return false, true end
    if not best then return false, false end

    local function select_item(item)
        if not is_background_search_item_actionable(item) then return false end

        local value = item.value
        local ambiguous = episode_unknown and is_background_search_item_series(item)
        local ambiguous_action = ambiguous and get_auto_match_ambiguous_action() or nil

        -- menu 直接打开剧集列表；skip/first 交给下层根据实际集数判断，
        -- 单集剧集仍然可以正常自动加载。自动匹配时 get_auto_match_ambiguous_action
        -- 已把 menu 降级为 skip，因此这里不会弹出菜单。
        if ambiguous_action == "menu" then
            open_ambiguous_episode_menu(item)
            return true
        end

        if value[3] == "get-extra-event" then
            -- 通过事件入口加载外部源，并显式标记为自动操作，避免事件
            -- 把 AUTO_MATCHING 错误地切换成手动模式；剧集使用当前集数。
            local auto_value = {}
            for i, arg in ipairs(value) do auto_value[i] = arg end
            auto_value[#auto_value + 1] = "true"
            auto_value[#auto_value + 1] = episode_num and tostring(episode_num) or ""
            auto_value[#auto_value + 1] = ambiguous_action or ""
            mp.commandv(unpack(auto_value))
        else
            match_episode(value[4], value[5], episode_num, value[6],
                classify_search_result_type(nil, item.hint, item.auto_type))
        end
        return true
    end

    for _, candidate in ipairs(groups) do
        if select_item(candidate.item) then return true, false end
    end
    return false, false
end

-- 外部 360 源优先于哈希：仅用外部源候选尝试当前标题（含候选缩短）。
-- 只有能确定加载的条目（电影，或已明确集数的剧集且容量足够）才直接加载并返回 true；
-- 否则返回 false，由调用方继续 API 标题匹配与 hashOnly 最后兜底。
-- 集数未知的多集剧集不在这里猜测，避免抢在精确哈希前触发“无法确定集数”。
local function try_extra_before_hash(title, season_num, episode_num, callback)
    if type(get_extra_search_items_async) ~= "function" then
        callback(false)
        return
    end
    local search_title = add_season_to_search_title(title, season_num)
    local candidates
    if type(get_title_search_candidates) == "function" then
        candidates = get_title_search_candidates(search_title)
    end
    if not candidates or #candidates == 0 then candidates = { search_title } end
    match_debug("extra-before-hash start title=%s season=%s episode=%s candidates=%d",
        tostring(title), tostring(season_num), tostring(episode_num), #candidates)

    local index = 1
    local function try_next()
        local candidate = candidates[index]
        if not candidate then
            match_debug("extra-before-hash no usable external candidate -> title/API fallback")
            callback(false)
            return
        end
        index = index + 1
        -- 只查外部 360 源，不查询自定义 API；外部源结果仍按既有季数/相似度/
        -- 冲突/来源优先级规则评估。
        get_extra_search_items_async(candidate, nil, function(items, search_queries)
            local extra_items = {}
            for _, item in ipairs(items or {}) do
                local value = item and item.value
                if type(value) == "table" and value[3] == "get-extra-event" then
                    extra_items[#extra_items + 1] = item
                end
            end
            local accepted = false
            if #extra_items > 0 then
                local _, best = evaluate_background_candidates(extra_items, episode_num, season_num, title, search_queries)
                if best and best.item then
                    local wanted_episode = tonumber(episode_num)
                    local series_ambiguous = not wanted_episode and is_background_search_item_series(best.item)
                    local capacity_insufficient = false
                    if wanted_episode and best.is_extra and best.item.series_site == tostring(best.item.value[7]) then
                        local count = tonumber(best.item.series_episode_count or 0)
                        if count > 0 and count < wanted_episode then capacity_insufficient = true end
                    end
                    if series_ambiguous then
                        match_debug("extra-before-hash candidate rejected: series episode unknown raw=%s",
                            tostring(best.raw_title))
                    elseif capacity_insufficient then
                        match_debug("extra-before-hash candidate rejected: capacity insufficient raw=%s",
                            tostring(best.raw_title))
                    else
                        match_debug("extra-before-hash selected raw=%s score=%s source=%s",
                            tostring(best.raw_title), best.score and string.format("%.3f", best.score) or "nil",
                            tostring(best.is_extra and best.item.value[7] or best.item.value[6]))
                        accepted = select_background_search_item(extra_items, episode_num, false,
                            season_num, title, search_queries)
                    end
                end
            end
            if accepted then
                callback(true)
            else
                try_next()
            end
        end)
    end
    try_next()
end

-- 自动匹配统一复用手动搜索的结果；整个过程不打开搜索菜单。
local function match_anime(on_failed, skip_background)
    if AUTO_MATCHING then
        AUTO_MATCHING_STAGE = "matching"
        AUTO_MATCH_FAILURE_TEXT = nil
    end
    local title, season_num, episode_num = parse_title()
    if not title then
        if on_failed then
            on_failed()
        else
            mp.commandv("script-message", "auto_load_fallback")
            msg.error("无法解析媒体标题")
        end
        return
    end
    match_debug("start title=%s season=%s episode=%s skip_background=%s auto=%s",
        tostring(title), tostring(season_num), tostring(episode_num),
        tostring(skip_background), tostring(AUTO_MATCHING))

    -- 自动匹配开始查询时给出状态提示；手动搜索入口不调用此函数。
    -- 通过统一提示函数检查当前自动匹配开关，避免用户关闭开关后，
    -- 旧异步请求回调又把“搜索中”提示显示回来。
    show_auto_match_status("自动搜索匹配弹幕中...", 30)

    local episode_unknown = auto_match_episode_unknown()

    if not skip_background and type(search_anime_background) == "function" then
        local search_title = add_season_to_search_title(title, season_num)
        match_debug("background search_title=%s", tostring(search_title))
        local function accept_background_results(items, _, search_queries)
            local wanted_season = tonumber(season_num)
            local wanted_episode = tonumber(episode_num)
            local has_compatible = false
            local has_usable = false
            for _, item in ipairs(items or {}) do
                if is_background_search_item_actionable(item) then
                    local item_season = extract_season_number(background_item_title(item))
                    local season_ok = not wanted_season or item_season == wanted_season
                        or (item_season == nil and wanted_season == 1)
                    if season_ok then
                        has_compatible = true
                        -- 外部候选已明确给出该条目总集数且少于请求集数时，这个候选
                        -- 标题不可能提供当前集，不能让它截断候选搜索；继续尝试更短
                        -- 的候选标题（例如去掉配音/版本标签）。集数未知的条目不受此限。
                        local value = item.value
                        local is_extra = type(value) == "table" and value[3] == "get-extra-event"
                        local capacity_insufficient = false
                        if is_extra and wanted_episode then
                            local count = tonumber(item.series_episode_count or 0)
                            if count > 0 and count < wanted_episode then
                                capacity_insufficient = true
                            end
                        end
                        if not capacity_insufficient then
                            has_usable = true
                            break
                        end
                    end
                end
            end
            if not has_usable then
                if has_compatible then
                    match_debug("background candidate rejected: all compatible external items lack episode=%s",
                        tostring(wanted_episode))
                else
                    match_debug("background candidate rejected: no season=%s compatible item", tostring(season_num))
                end
                return false
            end
            -- 结果里虽有季数/集数上可用的条目，但低置信或存在冲突时仍不能在此
            -- 截断候选缩短：只有真正能选出一个可加载的最佳条目才接受当前候选，
            -- 否则继续尝试更短的候选标题，全部试完才交给后续回退报告未找到。
            local _, best = evaluate_background_candidates(items, episode_num, season_num, title, search_queries)
            if not best then
                match_debug("background candidate rejected: no selectable best, continue shortening")
                return false
            end
            return true
        end
        search_anime_background(search_title, function(items, candidate_title, search_queries)
            match_debug("background callback candidate=%s queries=%s items=%d",
                tostring(candidate_title), table.concat(search_queries or {}, " | "), #(items or {}))
            if type(cache_anime_search_results) == "function" then
                cache_anime_search_results(title, items)
            end
            local selected, blocked = select_background_search_item(items, episode_num, episode_unknown,
                season_num, title, search_queries)
            if selected then
                msg.info("后台手动搜索已自动关联弹幕")
                return
            end

            if blocked then
                if on_failed then
                    match_debug("background blocked -> final fallback")
                    on_failed()
                else
                    mp.commandv("script-message", "auto_load_fallback")
                    match_debug("background path stopped: low confidence/conflict")
                    msg.info("后台候选结果低置信或存在冲突，已静默结束自动匹配")
                end
                return
            end

            if on_failed then
                match_debug("background no usable candidate -> title/hash fallback")
                on_failed()
            else
                -- 没有可直接加载的外部条目时，保留原有弹弹 Play 标题匹配兜底。
                match_debug("background no usable candidate -> title match fallback")
                match_anime_by_title()
            end
        end, nil, nil, accept_background_results)
        return
    end

    if on_failed then
        on_failed()
    else
        match_anime_by_title()
    end
end

-- 执行哈希匹配获取弹幕
local function match_file(file_path, file_name, callback)
    -- 计算文件哈希
    local hash = nil
    local file_info = utils.file_info(file_path)
    if file_info and file_info.size >= 16 * 1024 * 1024 then
        local file, error = io.open(normalize(file_path), 'rb')
        if file and not error then
            local m = MD5.new()
            for _ = 1, 16 * 1024 do
                local content = file:read(1024)
                if not content then
                    break
                end
                m:update(content)
            end
            file:close()
            hash = m:finish()
        end
    end

    if not hash then
        if callback then pcall(callback, "无法计算文件哈希") end
        return
    end
    msg.info('hash:', hash)

    local servers = get_api_server_list(options.api_server)

    local matched = false
    local cancel_fn = nil

    local function apply_match(match, server)
        DANMAKU.anime = match.animeTitle
        DANMAKU.episode = match.episodeTitle
        set_episode_id(match.episodeId, nil, server)
    end

    local function handle_response(server, err, out)
        if matched then return end
        if err then
            msg.debug(("match failed for %s: %s"):format(server, tostring(err)))
            return
        end
        local data = utils.parse_json(out)
        if not data or not data.isMatched or not data.matches or not data.matches[1] then
            return
        end

        local match = data.matches[1]
        matched = true
        if cancel_fn then pcall(cancel_fn) end

        -- 只发送 hashOnly：命中即文件内容精确匹配，不做任何文件名兜底。
        apply_match(match, server)
        if callback then pcall(callback) end
    end

    match_debug("hashOnly request hash=%s", tostring(hash))
    local function build_args(server)
        local url = server .. "/api/v2/match"
        return make_danmaku_request_args("POST", url, { ["Content-Type"] = "application/json" }, {
            fileName = file_name,
            fileHash = hash,
            matchMode = "hashOnly"
        })
    end

    cancel_fn = parallel_requests(servers, build_args, handle_response, function()
        if matched then return end
        match_debug("hashOnly no exact match")
        if callback then pcall(callback, "没有找到hash匹配的剧集") end
    end, { concurrency = 5, per_request_timeout = 60 })
end

-- 异步获取弹幕数据
function fetch_danmaku_data(args, callback)
    call_cmd_async(args, function(error, json)
        if error then
            show_message("获取数据失败", 3)
            msg.error("HTTP 请求失败：" .. error)
            -- 自动匹配的请求失败也必须结束在统一回退路径，避免隐藏弹幕
            -- 时没有任何结果提示；手动搜索仍由调用方自行处理。
            callback(nil)
            return
        end
        local data = utils.parse_json(json)
        if data ~= nil then
            data = normalize_danmaku_response(data)
        else
            local danmaku = parse_xml_danmaku(json)
            if #danmaku > 0 then
                data = {}
                data["xml"] = danmaku
            end
        end
        callback(data)
    end)
end

-- 保存弹幕数据
function save_danmaku_data(comments, query, danmaku_source)
    local danmaku_list = save_danmaku_to_list(comments)

    if DANMAKU.sources[query] ~= nil then
        DANMAKU.sources[query]["data"] = danmaku_list
        mark_auto_source_if_current_media(query, DANMAKU.sources[query])
    else
        DANMAKU.sources[query] = {
            from = danmaku_source,
            auto_matched = danmaku_source == "user_custom"
                and (AUTO_MATCHING == true or is_current_media_url(query)),
            data = danmaku_list,
        }
    end
end

function save_danmaku_xml(url, xml_string)
    local danmaku_list = parse_xml_danmaku(xml_string)

    if DANMAKU.sources[url] ~= nil then
        DANMAKU.sources[url]["data"] = danmaku_list
        mark_auto_source_if_current_media(url, DANMAKU.sources[url])
    else
        DANMAKU.sources[url] = {
            from = "user_custom",
            auto_matched = AUTO_MATCHING == true or is_current_media_url(url),
            data = danmaku_list,
        }
    end
end

function save_danmaku_json(url, json_string)
    local danmaku_list = parse_json_danmaku(json_string)

    if DANMAKU.sources[url] ~= nil then
        DANMAKU.sources[url]["data"] = danmaku_list
        mark_auto_source_if_current_media(url, DANMAKU.sources[url])
    else
        DANMAKU.sources[url] = {
            from = "user_custom",
            auto_matched = AUTO_MATCHING == true or is_current_media_url(url),
            data = danmaku_list,
        }
    end
end

function save_danmaku_downloaded(url, downloaded_file)
    local danmaku_list = parse_danmaku_file(downloaded_file)
    if file_exists(downloaded_file) then
        os.remove(downloaded_file)
    end
    if DANMAKU.sources[url] ~= nil then
        DANMAKU.sources[url]["data"] = danmaku_list
        mark_auto_source_if_current_media(url, DANMAKU.sources[url])
    else
        DANMAKU.sources[url] = {
            from = "user_custom",
            auto_matched = AUTO_MATCHING == true or is_current_media_url(url),
            data = danmaku_list,
        }
    end
end

-- 处理获取到的数据
function handle_fetched_danmaku(data, url, from_menu)
    if data and data["comments"] then
        if data["count"] == 0 then
            if DANMAKU.sources[url] == nil then
                DANMAKU.sources[url] = {from = "api_server"}
            end
            show_message("该集弹幕内容为空，结束加载", 3)
            msg.info("该集弹幕内容为空，结束加载")
            if not from_menu and AUTO_MATCHING then
                mp.commandv("script-message", "auto_load_fallback")
            end
            return
        end
        save_danmaku_data(data["comments"], url, "api_server")
        local source = DANMAKU.sources[url]
        if source and from_menu then
            -- 手动搜索结果：即使用的是弹弹play API，也属于用户手动选择。
            source.manual_added = true
            source.auto_matched = nil
            add_source_to_history(url, source)
        end
        load_danmaku(from_menu)
    else
        show_message("无数据", 3)
        msg.info("无数据")
        if not from_menu and AUTO_MATCHING then
            mp.commandv("script-message", "auto_load_fallback")
        end
    end
end

-- 匹配弹幕库 comment, 仅匹配dandan本身弹幕库
-- 通过danmaku api（url）+id获取弹幕
function fetch_danmaku(episodeId, from_menu, api_server)
    if AUTO_MATCHING then
        AUTO_MATCHING_STAGE = "loading"
    end
    local url = api_server .. "/api/v2/comment/" .. episodeId .. "?withRelated=true&chConvert=0"
    msg.verbose("尝试获取弹幕：" .. url)
    local args = make_danmaku_request_args("GET", url)

    if args == nil then
        if not from_menu and AUTO_MATCHING then
            mp.commandv("script-message", "auto_load_fallback")
        end
        return
    end

    show_message("弹幕加载中...", 30)

    fetch_danmaku_data(args, function(data)
        handle_fetched_danmaku(data, url, from_menu)
    end)
end

-- 从用户添加过的弹幕源添加弹幕
function addon_danmaku(dir, from_menu)
    for url, source in pairs(DANMAKU.sources) do
        if source.from ~= "api_server" and source.from ~= "extra_site" then
            add_danmaku_source(url, from_menu)
        end
    end
end

--通过输入源url获取弹幕库
function add_danmaku_source(query, from_menu)
    query = clean_source_input(query)
    if not query or query == "" then return end
    if DANMAKU.sources[query] == nil then
        DANMAKU.sources[query] = {from = "user_custom"}
    end

    from_menu = from_menu or false
    if from_menu then
        add_source_to_history(query, DANMAKU.sources[query])
    end

    if is_protocol(query) then
        add_danmaku_source_online(query, from_menu)
    else
        add_danmaku_source_local(query, from_menu)
    end
end

function add_danmaku_source_local(query, from_menu)
    query = clean_source_input(query)
    local path = normalize(query)
    if not file_exists(path) then
        msg.warn("无效的文件路径")
        return
    end
    if not (string.match(path, "%.xml$") or string.match(path, "%.json$")) then
        msg.warn("仅支持弹幕文件")
        return
    end

    if DANMAKU.sources[query] ~= nil then
        DANMAKU.sources[query]["from"] = "user_local"
        DANMAKU.sources[query]["data"] = parse_danmaku_file(path)
    else
        DANMAKU.sources[query] = {from = "user_local", data = parse_danmaku_file(path)}
    end

    -- 手动添加时主流程已在识别来源之前写过一次历史记录（from 还是 user_custom），
    -- 这里用识别后的 user_local 覆盖，保证重启后仍能按本地文件源处理。
    if from_menu then
        add_source_to_history(query, DANMAKU.sources[query])
    end

    set_danmaku_button()
    load_danmaku(from_menu)
end

--通过输入源url获取弹幕库
function add_danmaku_source_online(query, from_menu)
    if AUTO_MATCHING then
        AUTO_MATCHING_STAGE = "loading"
    end
    set_danmaku_button()
    show_message("弹幕加载中...", 30)
    msg.verbose("尝试获取弹幕：" .. query)

    local servers = get_api_server_list(options.api_server)

    -- 过滤掉指向 dandanplay.net 的服务器
    local filtered = {}
    for _, s in ipairs(servers) do
        if type(s) == "string" and not s:lower():find("dandanplay%.net") then
            table.insert(filtered, s)
        end
    end
    servers = filtered
    if #servers == 0 then
        get_danmaku_fallback(query)
        return
    end

    local matched = false
    local cancel_fn = nil

    local function build_args(server)
        local url = server .. "/api/v2/extcomment?url=" .. url_encode(query)
        return make_danmaku_request_args("GET", url)
    end

    local function per_response(server, err, out)
        if matched then return end
        if err then
            msg.debug(("extcomment failed for %s: %s"):format(server, tostring(err)))
            return
        end
        local data = utils.parse_json(out)
        data = normalize_danmaku_response(data)
        if not data or not data["comments"] or data["count"] <= 1 then
            return
        end
        matched = true
        -- 保存并加载弹幕
        save_danmaku_data(data["comments"], query, "user_custom")
        load_danmaku(from_menu)
        -- 取消其他未完成请求
        if cancel_fn then pcall(cancel_fn) end
    end

    local function final_cb()
        if not matched then
            -- 所有服务器都未返回有效弹幕，回退到备用服务器
            msg.info("所有服务器均无有效弹幕，尝试备用服务器")
            get_danmaku_fallback(query)
        end
    end

    cancel_fn = parallel_requests(servers, build_args, per_response, final_cb, { concurrency = 3, per_request_timeout = 60 })
end

-- 将弹幕转换为 Lua table
function save_danmaku_to_list(comments)
    local danmaku_list = {}

    for _, comment in ipairs(comments) do
        local p = comment["p"]
        local shift = comment["shift"]
        if p then
            local fields = split(p, ",")
            if shift ~= nil then
                fields[1] = tonumber(fields[1]) + tonumber(shift)
            end
            local time = tonumber(fields[1])
            local type = tonumber(fields[2])
            local color = tonumber(fields[3]) or 0xFFFFFF
            local size = 25
            local m_value = comment["m"]
                            :gsub("[%z\1-\31]", "")
                            :gsub("\\", "")
                            :gsub("\"", "")
            table.insert(danmaku_list, {
                time = time,
                type = type,
                size = size,
                color = color,
                text = m_value
            })
        end
    end

    return danmaku_list
end

-- 自动匹配入口（文件哈希匹配已禁用）：
-- 保留外部 360 源、光盘原盘标题/父目录名/文件名片名回退和 API 标题匹配；
-- 所有标题匹配路径都失败后直接结束本轮，不再读取文件前 16MB、计算 MD5
-- 或请求弹弹play 的 /api/v2/match 哈希匹配接口。
-- 旧的 get_danmaku_with_hash / match_file 仍保留，便于需要时恢复哈希兜底。
function match_danmaku_without_hash(file_name, file_path)
    if AUTO_MATCHING then
        AUTO_MATCHING_STAGE = "matching"
        AUTO_MATCH_FAILURE_TEXT = nil
        show_auto_match_status("自动搜索匹配弹幕中...", 30)
    end
    local title, season_num, episode_num = parse_title()

    local function finish_without_hash()
        mp.commandv("script-message", "auto_load_fallback")
        match_debug("all title/external paths failed: auto_load_fallback (hash matching disabled)")
        msg.info("没有找到合适的匹配结果")
    end

    if not title then
        finish_without_hash()
        return
    end

    local current_path = mp.get_property("path") or file_path
    local disc_media = is_disc_media_path(current_path) or is_disc_media_path(file_path)

    if disc_media then
        -- 光盘/ISO：原盘标题 → 父目录名 → 文件名方括号片名 → API 标题匹配；
        -- 全部失败后直接收尾，不再做哈希兜底。
        local function fallback_after_external()
            match_anime_by_title(finish_without_hash)
        end
        local function try_formatted_title()
            local formatted_title = ""
            if type(format_filename) == "function" then
                formatted_title = format_filename(file_name) or ""
            end
            if formatted_title ~= "" and type(title_replace) == "function" then
                formatted_title = title_replace(formatted_title)
            end
            if formatted_title == "" or formatted_title == title then
                fallback_after_external()
                return
            end
            match_debug("disc external fallback to filename title=%s", tostring(formatted_title))
            try_extra_before_hash(formatted_title, season_num, episode_num, function(formatted_matched)
                if formatted_matched then return end
                fallback_after_external()
            end)
        end
        local function try_folder_title()
            local folder_title = ""
            if type(get_parent_directory_title) == "function" then
                folder_title = get_parent_directory_title(file_path) or ""
            end
            if folder_title ~= "" and type(title_replace) == "function" then
                folder_title = title_replace(folder_title)
            end
            if folder_title == "" or folder_title == title then
                try_formatted_title()
                return
            end
            match_debug("disc external fallback to folder title=%s", tostring(folder_title))
            try_extra_before_hash(folder_title, season_num, episode_num, function(folder_matched)
                if folder_matched then return end
                try_formatted_title()
            end)
        end
        match_debug("disc external first title=%s", tostring(title))
        try_extra_before_hash(title, season_num, episode_num, function(parsed_matched)
            if parsed_matched then return end
            try_folder_title()
        end)
    elseif auto_match_episode_unknown() and get_auto_match_ambiguous_action() ~= "first" then
        -- 标题无法确定集数且目录无历史：外部 360 源 → API 标题匹配。
        try_extra_before_hash(title, season_num, episode_num, function(extra_matched)
            if extra_matched then return end
            match_anime_by_title(finish_without_hash)
        end)
    else
        -- 其余情况：统一后台搜索（外部源 + API）→ API 标题匹配。
        match_anime(function()
            match_anime_by_title(finish_without_hash)
        end)
    end
end

-- 通过文件前 16M 的 hash 值进行弹幕匹配
-- 注意：自动匹配主流程已改用 match_danmaku_without_hash（禁用哈希）；
-- 本函数与 match_file 仅保留用于需要时恢复。
function get_danmaku_with_hash(file_name, file_path)
    if AUTO_MATCHING then
        AUTO_MATCHING_STAGE = "matching"
        AUTO_MATCH_FAILURE_TEXT = nil
        show_auto_match_status("自动搜索匹配弹幕中...", 30)
    end
    local title, season_num, episode_num = parse_title()

    -- 哈希只作为最后兜底：外部 360 源、后台候选搜索、API 标题匹配都失败后
    -- 才会走到这里。hashOnly 请求逻辑保持不变；未命中或无法计算哈希时直接报告失败。
    local function run_hash_matching()
        local function fail_auto_match()
            mp.commandv("script-message", "auto_load_fallback")
            match_debug("all paths failed: auto_load_fallback")
            msg.info("没有找到合适的匹配结果")
        end
        -- 只对本地文件做 hashOnly 精确探测：协议流/转码/分片的前 16MB 不代表
        -- 原始文件，下载临时片段耗时且几乎不可能命中；hashOnly 也不会让服务端
        -- 退回按文件名猜，因此不再使用 hashAndFileName。
        if is_protocol(file_path) or type(MD5) ~= "table" or not MD5.sum then
            fail_auto_match()
            return
        end
        local dir = get_parent_directory(file_path)
        local excluded_path = utils.parse_json(options.excluded_path)
        if PLATFORM == "windows" then
            for i, path in pairs(excluded_path) do
                excluded_path[i] = path:gsub("/", "\\")
            end
        end
        if contains_any(excluded_path, dir) then
            fail_auto_match()
            return
        end
        match_file(file_path, file_name, function(error)
            if error then
                msg.error(error)
                msg.info("尝试通过解析文件名获取弹幕")
                fail_auto_match()
            end
        end)
    end

    if title then
        local current_path = mp.get_property("path") or file_path
        local disc_media = is_disc_media_path(current_path) or is_disc_media_path(file_path)
        local can_hash = not is_protocol(file_path) and type(MD5) == "table" and MD5.sum ~= nil
        if disc_media then
            -- 光盘/ISO：先用原光盘标题（如 G2PB074，可能只是盘内编码）尝试外部
            -- 360 源；无可用候选时回退到镜像所在父目录名（如 超脱）再试外部源；
            -- 仍无结果才进入 API 标题匹配，最后用 hashOnly 兜底。
            local function fallback_after_external()
                match_anime_by_title(run_hash_matching)
            end
            local function try_formatted_title()
                local formatted_title = ""
                if type(format_filename) == "function" then
                    formatted_title = format_filename(file_name) or ""
                end
                if formatted_title ~= "" and type(title_replace) == "function" then
                    formatted_title = title_replace(formatted_title)
                end
                if formatted_title == "" or formatted_title == title then
                    fallback_after_external()
                    return
                end
                match_debug("disc external fallback to filename title=%s", tostring(formatted_title))
                try_extra_before_hash(formatted_title, season_num, episode_num, function(formatted_matched)
                    if formatted_matched then return end
                    fallback_after_external()
                end)
            end
            local function try_folder_title()
                local folder_title = ""
                if type(get_parent_directory_title) == "function" then
                    folder_title = get_parent_directory_title(file_path) or ""
                end
                if folder_title ~= "" and type(title_replace) == "function" then
                    folder_title = title_replace(folder_title)
                end
                if folder_title == "" or folder_title == title then
                    try_formatted_title()
                    return
                end
                match_debug("disc external fallback to folder title=%s", tostring(folder_title))
                try_extra_before_hash(folder_title, season_num, episode_num, function(folder_matched)
                    if folder_matched then return end
                    try_formatted_title()
                end)
            end
            match_debug("disc external first title=%s", tostring(title))
            try_extra_before_hash(title, season_num, episode_num, function(parsed_matched)
                if parsed_matched then return end
                try_folder_title()
            end)
        elseif can_hash and auto_match_episode_unknown()
            and get_auto_match_ambiguous_action() ~= "first" then
            -- 本地文件标题无法确定集数且目录无历史时，优先级为：
            -- 外部 360 源 → 自定义 API 标题匹配 → hashOnly 最后兜底。
            try_extra_before_hash(title, season_num, episode_num, function(extra_matched)
                if extra_matched then return end
                match_anime_by_title(run_hash_matching)
            end)
        else
            -- 其余情况先后台统一搜索（外部源 + API），失败后再 API 标题匹配，
            -- 最后才用 hashOnly 兜底。
            match_anime(function()
                match_anime_by_title(run_hash_matching)
            end)
        end
    else
        run_hash_matching()
    end
end
