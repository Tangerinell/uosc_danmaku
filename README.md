# uosc_danmaku

> 当前 fork 版本为 `2.2.0.12`，更新于 2027-01-01。
>
> 本 fork 仓库：https://github.com/Tangerinell/uosc_danmaku
>
> 发行版下载：https://github.com/Tangerinell/uosc_danmaku/releases/latest （压缩包已内置 `uosc_danmaku/` 顶层目录，解压到 `scripts` 即可）
>
> 已移除内置的脚本自动更新/检查更新功能（`check-update`），避免被上游发行版覆盖本 fork 的修改。更新方式请手动拉取本仓库。

本项目 Fork 自 [Tony15246/uosc_danmaku](https://github.com/Tony15246/uosc_danmaku)，并经由 AI 修改。

在MPV播放器中加载弹弹play弹幕，基于 uosc UI框架和弹弹play API的mpv弹幕扩展插件

> [!WARNING]
> Release1.2.0及Release1.2.0之前的发行版，都由于弹弹play接口使用政策改版，部分功能无法使用。如果发现插件功能异常，比如搜索弹幕总是显示无结果，请拉取本仓库主分支的最新源代码

> [!NOTE]
> 插件默认通过项目维护的 API 代理 `https://danmaku-api.152468.xyz` 访问弹弹play开放弹幕网络。普通用户无需注册账号，也无需配置或持有弹弹play的 AppId/AppSecret。代理包含缓存和访问频率限制，请勿用于批量抓取。

> [!NOTE]
> 已添加对mpv内部 `mp.input`的支持，在uosc不可用时通过键绑定调用此方式渲染菜单
> 
> 欲启用此支持mpv最低版本要求：0.39.0

## 项目简介

插件具体效果见演示视频：

<video width="902" src="https://github.com/user-attachments/assets/86717e75-9176-4f1a-88cd-71fa94da0c0e">
</video>

在未安装uosc框架时，调用mpv内部的 `mp.input`进行菜单渲染

### 主要功能

<details open>

1. 从弹弹play或自定义服务的API获取剧集及弹幕数据，并根据用户选择的集数加载弹幕

2. 通过点击uosc control bar中的弹幕搜索按钮可以显示搜索菜单供用户选择需要的弹幕

3. 通过点击加入uosc control bar中的弹幕开关控件可以控制弹幕的开关

4. 通过点击加入uosc control bar中的[弹幕源设置](#弹幕源设置可选)按钮可以查看、添加、删除或屏蔽当前弹幕源（支持网络 URL 和本地文件）

5. 通过点击加入uosc control bar中的[弹幕样式](#实时修改弹幕样式可选)按钮可以打开uosc弹幕样式菜单供用户在视频播放时实时修改弹幕样式（注意⚠️：未安装uosc框架时该功能不可用）

6. 通过点击加入uosc control bar中的[弹幕设置](#弹幕设置总菜单可选)按钮可以打开多级功能复合菜单，包含了插件目前所有的图形化功能。

7. 通过点击加入uosc control bar中的[弹幕源延迟设置](#弹幕源延迟设置可选)按钮可以打开弹幕源延迟控制菜单，可以独立控制每个弹幕源的延迟（注意⚠️：未安装uosc框架时该功能不可用）

8. 记忆型全自动弹幕填装，在为某个文件夹下的某一集番剧加载过一次弹幕后，加载过的弹幕会自动关联到该集；之后每次重新播放该文件就会自动加载弹幕，同时该文件对应的文件夹下的所有其他集数的文件都会在播放时自动加载弹幕，无需再重复手动输入番剧名进行搜索（注意⚠️：全自动弹幕填装默认关闭，如需开启请阅读[auto_load配置项说明](#auto_load)）

9. 在没有手动加载过弹幕，没有填装自动弹幕记忆之前，自动匹配优先级为：外部 360 源 → 自定义 API 标题匹配 → 本地文件最后使用前 16MB 内容的精确哈希（`hashOnly`）兜底。只有与弹弹库中文件逐字节一致的原件才会命中，未命中不会让服务端按文件名猜测；网络视频/协议流不做哈希匹配。哈希命中的文件会直接加载对应集数并写入记忆。
   
   > 哈希匹配功能需要 mpv 基于 LuaJIT 或 Lua 5.2 构建，不支持 Lua 5.1

10. 自动记忆弹幕显示及自动匹配开关情况，播放视频时保持上次使用的两个开关状态

11. 自定义默认播放弹幕样式（具体设置方法详见[自定义弹幕样式](#自定义弹幕样式相关配置)）

12. 在使用如[Play-With-MPV](https://github.com/LuckyPuppy514/Play-With-MPV)或[ff2mpv](https://github.com/woodruffw/ff2mpv)等网络播放手段时，自动加载弹幕（注意⚠️：目前内置哔哩哔哩、巴哈姆特、爱奇艺、芒果TV、腾讯视频、优酷的弹幕抓取模块，按 URL 直接抓取视频自身弹幕；其中能否播放取决于 mpv/yt-dlp 对该站点的支持，具体说明查看[autoload_for_url配置项说明](#autoload_for_url)）

13. 手动保存当前弹幕到本地（详细功能说明见[手动保存与本地弹幕加载](#手动保存与本地弹幕加载)）

14. 可以合并一定时间段内同时出现的大量重复弹幕（具体设置方法详见[merge_tolerance配置项说明](#merge_tolerance)）

15. 弹幕简体字繁体字转换，解决弹幕简繁混杂问题（具体设置方法详见[chConvert配置项说明](#chConvert)）

16. 自定义插件相关提示的显示位置与对齐方式，可以自由调节距离画面左上角的两个维度的距离（具体设置方法详见[message_x配置项说明](#message_x)、[message_y配置项说明](#message_y)和[message_alignment配置项说明](#message_alignment)）

17. 弹幕搜索历史：自动记录搜索关键词，在搜索菜单中直接点选重新搜索，支持删除单条记录（具体设置方法详见[search_history_path配置项说明](#search_history_path)）

18. 屏蔽词可视化管理：在“弹幕设置”总菜单中选择“弹幕屏蔽”，即可在界面内添加、删除屏蔽规则（`.txt` 格式只支持删除；`.xml` / `.json` 格式还支持启用/停用与修改），支持 `.txt` / `.xml`（弹弹play）/ `.json`（bilibili）三种格式，修改后立即生效

19. 自动匹配到多集剧集但标题没有明确集数、且目录没有匹配历史时，不再默认选择第一集：默认仅提示并等待用户手动选择，也可通过 [auto_match_ambiguous_action](#auto_match_ambiguous_action) 改为保持旧的第一集行为；自动匹配过程中不会弹出任何菜单

无需亲自下载整合弹幕文件资源，无需亲自处理文件格式转换，在mpv播放器中一键加载包含了哔哩哔哩、巴哈姆特等弹幕网站弹幕的弹弹play的动画弹幕。

插件本身支持Linux和Windows平台。项目依赖于[uosc UI框架](https://github.com/tomasklaen/uosc)。欲使用本插件强烈建议为mpv播放器中安装uosc。uosc的安装步骤可以参考其[官方安装教程](https://github.com/tomasklaen/uosc?tab=readme-ov-file#install)。当然，如果使用[MPV_lazy](https://github.com/hooke007/MPV_lazy)等内置了uosc的懒人包则只需安装本插件即可。

</details>

## 目录

- [项目简介](#项目简介)
  - [主要功能](#主要功能)
- [安装](#安装)
  - [下载](#下载)
- [基本配置](#基本配置)
  - [uosc控件配置](#uosc控件配置)
  - [绑定快捷键（可选）](#绑定快捷键可选)
- [拓展功能（可选）](#拓展功能可选)
  - [弹幕源设置（从网络url或本地添加、管理弹幕源）](#弹幕源设置可选)
  - [弹幕源延迟设置](#弹幕源延迟设置可选)
  - [实时修改弹幕样式](#实时修改弹幕样式可选)
  - [弹幕设置总菜单](#弹幕设置总菜单可选)
  - [设置弹幕延迟（可选）](#设置弹幕延迟可选)
  - [保存当前视频弹幕（可选）](#保存当前视频弹幕可选)
  - [清空当前视频关联的弹幕源（可选）](#清空当前视频关联的弹幕源可选)
- [可配置选项（可选）](#可配置选项可选)
  - [弹幕加载相关](#弹幕加载相关)
  - [弹幕显示相关](#弹幕显示相关)
  - [弹幕解析服务相关](#弹幕解析服务相关)
  - [插件配置相关](#插件配置相关)
  - [自定义弹幕样式相关配置](#自定义弹幕样式相关配置)
- [插件自定义属性](#插件自定义属性)
- [常见问题](#常见问题)
- [特别感谢](#特别感谢)
- [相关项目](#相关项目)

## 安装

### 下载

一般的mpv配置目录结构大致如下

> [!NOTE]
> Windows 系统上等价全局配置路径`%APPDATA%/mpv/`，也可使用 mpv.exe 所在目录的 portable_config 文件夹（便携配置路径）

```
~/.config/mpv
├── fonts
├── input.conf
├── mplayer-input.conf
├── mpv.conf
├── script-opts
└── scripts
```

想要使用本插件，请将本插件完整地[下载](https://github.com/Tangerinell/uosc_danmaku/releases/latest)或者克隆到 `scripts`目录下即可使用，文件结构参阅下方

> 推荐从 [Releases](https://github.com/Tangerinell/uosc_danmaku/releases/latest) 下载最新版本压缩包，解压后得到 `uosc_danmaku` 文件夹，直接放入 `scripts` 目录即可；
> 也可以克隆仓库跟随 `main` 分支（版本信息见 [CHANGELOG.md](CHANGELOG.md)）：
>
> ```
> git clone https://github.com/Tangerinell/uosc_danmaku.git
> ```

> [!IMPORTANT]
> 
> scripts目录下放置本插件的文件夹名称必须为uosc_danmaku，否则必须参照uosc控件配置部分[修改uosc控件](#修改uosc控件可选)。当前版本已无 `bin` 目录，无需再设置文件可执行权限。

<details>
<summary>文件结构</summary>

```
~/.config/mpv/scripts
└── uosc_danmaku
    ├── apis
    │   ├── dandanplay.lua
    │   └── extra.lua
    ├── dicts
    ├── LICENSE
    ├── main.lua
    ├── modules
    │   ├── aes.lua
    │   ├── base64.lua
    │   ├── blacklist.lua
    │   ├── guess.lua
    │   ├── hash.lua
    │   ├── inflate.lua
    │   ├── md5.lua
    │   ├── menu.lua
    │   ├── options.lua
    │   ├── parse.lua
    │   ├── render.lua
    │   └── utils.lua
    ├── sites
    ├── uosc_danmaku.conf
    ├── title_replace.example.json
    ├── CHANGELOG.md
    └── README.md
```

</details>

## 基本配置

#### uosc控件配置

这一步非常重要，不添加控件，弹幕搜索按钮和弹幕开关就不会显示在进度条上方的控件条中。若没有控件，则只能通过[绑定快捷键](#绑定快捷键可选)调用弹幕搜索和弹幕开关功能

想要添加uosc控件，需要修改mpv配置文件夹下的 `script-opts`中的 `uosc.conf`文件。如果已经安装了uosc，但是 `script-opts`文件夹下没有 `uosc.conf`文件，可以去[uosc项目地址](https://github.com/tomasklaen/uosc)下载官方的 `uosc.conf`文件，并按照后面的配置步骤进行配置。

由于uosc最近才更新了部分接口和控件代码，导致老旧版本的uosc和新版的uosc配置有所不同。如果是下载的最新git版uosc或者一直保持更新的用户按照 `最新版uosc的控件配置步骤` 配置即可。如果不确定自己的uosc版本，或者在使用诸如[MPV_lazy](https://github.com/hooke007/MPV_lazy)等由第三方管理uosc版本的用户，可以按照兼容新版和旧版uosc的 `旧版uosc控件配置步骤` 配置。

<details>
<summary>最新版uosc的控件配置步骤</summary>

找到 `uosc.conf`文件中的 `controls`配置项，uosc官方默认的配置可能如下：

```
controls=menu,gap,subtitles,<has_many_audio>audio,<has_many_video>video,<has_many_edition>editions,<stream>stream-quality,gap,space,speed,space,shuffle,loop-playlist,loop-file,gap,prev,items,next,gap,fullscreen
```

在 `controls`控件配置项中添加 `button:danmaku`的弹幕搜索按钮、`button:danmaku_auto`的自动匹配开关，以及弹幕显示开关。弹幕显示开关推荐直接使用 `button:danmaku_display`（图标固定、悬停提示随开关状态变化）；仍可使用 `cycle:toggle_on:show_danmaku@uosc_danmaku:on=toggle_on/off=toggle_off?弹幕开关`，两种写法均可。放置的位置就是实际会在在进度条上方的控件条中显示的位置，可以放在自己喜欢的位置。添加完控件的配置大概如下：

自动匹配开关和弹幕显示开关相互独立。自动匹配开关只控制联网的标题/源搜索；关闭后不会发起新的自动匹配，但不影响同目录或 `save_danmaku_path` 中已保存 XML 的自动加载，也不影响 `history_path` 中已有弹幕关联（目录匹配记忆与单视频源）的加载、手动搜索，以及直接播放受支持平台 URL 时对视频自身弹幕的抓取（受 `autoload_for_url` 控制，不需要按标题搜索）。通过 uosc 控件或快捷键切换自动匹配后，状态会写入 `history_path` 指定的历史文件，在切换视频及重启 mpv 后继续沿用；`auto_matching` 仅作为没有历史状态时的初始默认值。

```
controls=menu,gap,subtitles,<has_many_audio>audio,<has_many_video>video,<has_many_edition>editions,<stream>stream-quality,button:danmaku,button:danmaku_auto,button:danmaku_display,gap,space,speed,space,shuffle,loop-playlist,loop-file,gap,prev,items,next,gap,fullscreen
```

> 若使用 `button:danmaku_display`，则无需再添加 `cycle:toggle_on:show_danmaku@uosc_danmaku` 控件（两者共存也可以，只是功能重复）。

</details>

<details>
<summary>旧版uosc控件配置步骤</summary>

找到 `uosc.conf`文件中的 `controls`配置项，uosc官方默认的配置可能如下：

```
controls=menu,gap,subtitles,<has_many_audio>audio,<has_many_video>video,<has_many_edition>editions,<stream>stream-quality,gap,space,speed,space,shuffle,loop-playlist,loop-file,gap,prev,items,next,gap,fullscreen
```

在 `controls`控件配置项中添加 `command:search:script-message open_search_danmaku_menu?搜索弹幕`的弹幕搜索按钮、`command:find_in_page:script-message toggle-auto-matching?弹幕自动匹配`的自动匹配开关，以及 `cycle:toggle_on:show_danmaku@uosc_danmaku:on=toggle_on/off=toggle_off?弹幕开关`的弹幕显示开关。放置的位置就是实际会在在进度条上方的控件条中显示的位置，可以放在自己喜欢的位置。添加完控件的配置大概如下：

```
controls=menu,gap,subtitles,<has_many_audio>audio,<has_many_video>video,<has_many_edition>editions,<stream>stream-quality,command:search:script-message open_search_danmaku_menu?搜索弹幕,command:find_in_page:script-message toggle-auto-matching?弹幕自动匹配,cycle:toggle_on:show_danmaku@uosc_danmaku:on=toggle_on/off=toggle_off?弹幕开关,gap,space,speed,space,shuffle,loop-playlist,loop-file,gap,prev,items,next,gap,fullscreen
```

</details>

<details>
<summary>修改uosc控件（可选）</summary>

如果出于重名等各种原因，无法将本插件所放置的文件夹命名为 `uosc_danmaku`的话，需要修改 `cycle:toggle_on:show_danmaku@uosc_danmaku:on=toggle_on/off=toggle_off?弹幕开关`的弹幕开关配置中的 `uosc_danmaku`为放置本插件的文件夹的名称。假如将本插件放置在 `my_folder`文件夹下，那么弹幕开关配置就要修改为 `cycle:toggle_on:show_danmaku@my_folder:on=toggle_on/off=toggle_off?弹幕开关`

</details>

#### 绑定快捷键（可选）

对于坚定的键盘爱好者和不使用鼠标主义者，可以选择通过快捷键调用弹幕搜索、弹幕显示开关和自动匹配开关。

快捷键已经进行了默认绑定。默认情况下弹幕搜索功能绑定“Ctrl+d”；弹幕开关功能绑定“j”

弹幕搜索功能绑定的脚本消息为 `open_search_danmaku_menu`，弹幕显示开关功能绑定的脚本消息为 `show_danmaku_keyboard`，自动匹配开关功能绑定的脚本消息为 `toggle-auto-matching`。

如需配置快捷键，只需在 `input.conf`中添加如下行即可，快捷键可以改为自己喜欢的按键组合。

```
Ctrl+d script-message open_search_danmaku_menu
j script-message show_danmaku_keyboard
Ctrl+Shift+d script-message toggle-auto-matching
```

> 根据社区需求，添加了通过uosc_danmaku.conf绑定快捷键的功能。（请注意，最高优先级仍然是input.conf中设置的快捷键）
> 想要在uosc_danmaku.conf中自定义快捷键，可以像下面这样更改默认快捷键。

```
open_search_danmaku_menu_key=Ctrl+i
show_danmaku_keyboard_key=i
auto_matching_keyboard_key=Ctrl+Shift+i
```

## 拓展功能（可选）

本插件针对弹幕有全方面的拓展功能

---

**带控件的功能**

<details>
<summary>弹幕源设置（从网络url或本地添加、管理弹幕源）</summary>

> #### 弹幕源设置（可选）

在“弹幕源设置”中可以从网络 URL 或本地文件路径添加弹幕源（输入框提示为“输入 URL 或路径添加弹幕”）、查看当前弹幕源列表，并进行屏蔽、解除屏蔽、删除等管理操作。在已经在播放弹幕的情况下会将添加的弹幕追加到现有弹幕中。

可添加的弹幕源如哔哩哔哩上任意视频通过video路径加BV号，或者巴哈姆特上的视频地址等。比如说以下地址均可作为有效弹幕源被添加：

```
https://www.bilibili.com/video/BV1kx411o7Yo
https://ani.gamer.com.tw/animeVideo.php?sn=36843
```

此功能通过调用弹弹Play的extcomment接口实现获取第三方弹幕站（如A/B/C站）上指定网址对应的弹幕。想要启用此功能，需要参照[uosc控件配置](#uosc控件配置)，根据uosc版本添加 `button:danmaku_source`或 `command:add_box:script-message open_add_source_menu?弹幕源设置`到 `uosc.conf`的controls配置项中。

想要通过快捷键使用此功能，请添加类似下面的配置到 `input.conf`中。弹幕源设置功能对应的脚本消息为 `open_add_source_menu`。

```
key script-message open_add_source_menu
```

现已添加了对加载本地弹幕文件的支持，输入本地弹幕文件的绝对路径即可使用本插件加载弹幕（路径首尾带引号也可以识别）。加载出来的弹幕样式同在本插件中设置的弹幕样式。支持 `.xml`（弹弹play）和 `.json`（bilibili）格式。

```
#Linux下示例
/home/tony/Downloads/example.xml
#Windows下示例
C:\Users\Tony\Downloads\example.xml
```

现已更新增强了此菜单。现在在该菜单内可以可视化地控制所有弹幕源，删除或者屏蔽任何不想要的弹幕源。对于自己手动添加的弹幕源，可以进行移除。所有来源（包括来自弹弹play的弹幕服务器来源）现在都提供“屏蔽 / 解除屏蔽”和“删除”：屏蔽只是暂时不显示、保留源且可解除；删除会移除当前条目并取消关联，对于自动匹配得到的来源（包括弹弹play API 来源，以及 bilibili、优酷等外部站点匹配来源），删除会清除当前视频所在目录的自动匹配记录（同目录其他集的自动记忆也会一并失效），之后不会再不经过匹配直接复用该来源；重新自动匹配时仍可以再次匹配到同一剧集。手动添加的在线源和本地文件源只影响当前视频。本地弹幕文件（`.xml` / `.json`）源还会额外提供“删除条目并删除原文件”：在移除条目的同时删除对应的本地弹幕文件，删除后不可恢复，请谨慎使用；“删除”只移除条目和历史记录，不会删除文件。菜单条目会标出来源（自动匹配、用户添加或本地文件），由自动流程获取的来源（弹弹play API、bilibili/优酷等外部站点匹配、网络视频直接抓取、备用服务器回退）显示为“自动匹配”，通过弹幕搜索手动选择的外部站点/API 来源以及手动输入的在线源显示为“用户添加”；uosc 菜单中鼠标悬停条目时，下方提示会显示来源与弹幕条数，不再显示“未屏蔽/已屏蔽”状态：uosc 菜单的操作按钮直接标明“屏蔽 / 解除屏蔽 / 删除”，文本菜单的编号行直接标明要执行的动作。菜单操作后脚本会立即刷新当前弹幕源列表并重新加载当前弹幕。

</details>

<details>
<summary>弹幕源延迟设置</summary>

> #### 弹幕源延迟设置（可选）

可以独立控制每个弹幕源的延迟，延迟支持两种输入模式。第一种模式为输入数字（最高可精确到小数点后两位），单位为秒；第二种输入模式为输入形如 `14m15s`格式的字符串，代表延迟的分钟数和秒数。

想要启用此功能，需要参照[uosc控件配置](#uosc控件配置)，根据uosc版本添加 `button:danmaku_delay`或 `command:more_time:script-message open_source_delay_menu?弹幕源延迟设置`到 `uosc.conf`的controls配置项中。

想要通过快捷键使用此功能，请添加类似下面的配置到 `input.conf`中。弹幕源延迟设置功能对应的脚本消息为 `open_source_delay_menu`。

```
key script-message open_source_delay_menu
```

</details>

<details>
<summary> 实时修改弹幕样式</summary>

> #### 实时修改弹幕样式（可选）

依赖于[uosc UI框架](https://github.com/tomasklaen/uosc)实现**弹幕样式实时修改**，将打开弹幕样式修改图形化菜单供用户手动修改（默认使用[自定义弹幕样式](#自定义弹幕样式相关配置)里的样式配置）。想要启用此功能，需要参照[uosc控件配置](#uosc控件配置)，根据uosc版本添加 `button:danmaku_styles`或 `command:palette:script-message open_danmaku_style_menu?弹幕样式`到 `uosc.conf`的controls配置项中。

想要通过快捷键使用此功能，请添加类似下面的配置到 `input.conf`中。实时修改弹幕样式功能对应的脚本消息为 `open_danmaku_style_menu`。

```
key script-message open_danmaku_style_menu
```

</details>

<details>
<summary> 弹幕设置总菜单</summary>

> #### 弹幕设置总菜单（可选）

打开多级功能复合菜单，包含了插件目前所有的图形化功能（弹幕搜索、弹幕源设置、弹幕源延迟设置、弹幕样式、弹幕屏蔽、弹幕内容、保存弹幕）。其中“保存弹幕”会手动保存当前弹幕为 XML 快照（已存在同名文件时覆盖），与 `immediately_save_danmaku` 脚本消息等价。想要启用此功能，需要参照[uosc控件配置](#uosc控件配置)，根据uosc版本添加 `button:danmaku_menu`或 `command:grid_view:script-message open_add_total_menu?弹幕设置`到 `uosc.conf`的controls配置项中。

想要通过快捷键使用此功能，请添加类似下面的配置到 `input.conf`中。弹幕设置总菜单功能对应的脚本消息为 `open_add_total_menu`。

```
key script-message open_add_total_menu
```

</details>

---

**仅快捷键的功能**

<details>
<summary>设置弹幕延迟</summary>

> #### 设置弹幕延迟（可选）

可以通过快捷键绑定以下命令来调整弹幕延迟，单位：秒。秒数的含义为在当前弹幕延迟的基础上叠加新设置的延迟秒数进行调整，可以设置为负数。另外，设置为0时为特殊情况，会将弹幕延迟重置为0，回到初始状态。

```
# 设置整体弹幕延迟
key script-message danmaku-delay <seconds>
# 设置当前播放时间点的弹幕延迟
key script-message danmaku-delay <seconds> ${=time-pos}
```

> 当前弹幕延迟的值可以从 `user-data/uosc_danmaku/danmaku-delay`属性中获取到

</details>

<details>
<summary>保存当前视频弹幕</summary>

> #### 保存当前视频弹幕（可选）

在视频播放时手动保存弹幕，保存格式为 `xml`（注：此功能将保存为视频同名弹幕，若目标文件夹下已存在同名文件将会覆盖）。默认保存至视频所在文件夹，也可以通过 `save_danmaku_path` 和 `save_danmaku_local_mode` 保存到指定文件夹。关闭视频时不会自动保存：没有手动保存过时，插件只保留视频与弹幕源的关联，下次播放会重新从关联源拉取弹幕；手动保存后，若开启 `autoload_local_danmaku`，下次播放会优先加载这份本地弹幕快照。

想要通过快捷键使用此功能，请添加类似下面的配置到 `input.conf`中。保存当前视频弹幕功能对应的脚本消息为 `immediately_save_danmaku`。

```
key script-message immediately_save_danmaku
```

</details>

<details>
<summary>清空当前视频关联的弹幕源</summary>

> #### 清空当前视频关联的弹幕源（可选）

可以清空当前视频中，用户通过[弹幕源设置](#弹幕源设置可选)菜单手动添加的所有弹幕源（注意该功能不会移除弹幕服务器来源或自动匹配站点来源；如需取消这些来源，可在“弹幕源设置”菜单中屏蔽或删除）。清空过弹幕源之后，下次播放该视频，就不会再加载之前手动添加过的弹幕源，可以重新添加弹幕源。

想要通过快捷键使用此功能，请添加类似下面的配置到 `input.conf`中。清空当前视频关联弹幕源功能对应的脚本消息为 `clear-source`。

```
key script-message clear-source
```

</details>

---

## 可配置选项（可选）

本插件可以在mpv配置文件夹下的 `script-opts`中创建 `uosc_danmaku.conf`文件自定义下例配置开启额外功能或自定义功能细节

### 弹幕加载相关

<!--  下列是弹幕加载相关  -->

<details>
<summary>
auto_load

> 开关全自动弹幕填装

</summary>

### auto_load

#### 功能说明

该选项控制是否开启全自动弹幕填装功能。该功能会在为某个文件夹下的某一集番剧加载过一次弹幕后，把加载过的弹幕会自动关联到该集。之后每次重新播放该文件就会自动加载对应的弹幕，同时该文件对应的文件夹下的所有其他集数的文件都会在播放时自动加载弹幕。

举个例子，比如说有一个文件夹结构如下

```
败犬女主太多了
├── KitaujiSub_Make_Heroine_ga_Oosugiru!_01WebRipHEVC_AACCHS_JP.mp4
├── KitaujiSub_Make_Heroine_ga_Oosugiru!_02WebRipHEVC_AACCHS_JP.mp4
├── KitaujiSub_Make_Heroine_ga_Oosugiru!_03WebRipHEVC_AACCHS_JP.mp4
├── KitaujiSub_Make_Heroine_ga_Oosugiru!_04WebRipHEVC_AACCHS_JP.mp4
├── KitaujiSub_Make_Heroine_ga_Oosugiru!_05WebRipHEVC_AACCHS_JP.mp4
├── KitaujiSub_Make_Heroine_ga_Oosugiru!_06WebRipHEVC_AACCHS_JP.mp4
├── KitaujiSub_Make_Heroine_ga_Oosugiru!_07v2WebRipHEVC_AACCHS_JP.mp4
└── KitaujiSub_Make_Heroine_ga_Oosugiru!_08WebRipHEVC_AACCHS_JP.mp4
```

只要在播放第一集 `KitaujiSub_Make_Heroine_ga_Oosugiru!_01WebRipHEVC_AACCHS_JP.mp4`的时候手动搜索并且加载过一次弹幕，那么打开第二集时就会直接自动加载第二集的弹幕，打开第三集时就会直接加载第三集的弹幕，以此类推，不用再手动搜索

#### 使用方法

想要开启此选项，请在mpv配置文件夹下的 `script-opts`中创建 `uosc_danmaku.conf`文件并添加如下内容：

```
auto_load=yes
```

注意⚠️： 一个文件夹下有且仅有一同部番剧的若干视频文件才会生效。下面这种情况下，如果手动搜索并且加载过一次《少女歌剧》第一集的弹幕，《哭泣少女乐队》第二集必须重新手动识别，但这样会破坏《少女歌剧》的弹幕记录

```
少女歌剧
├── 少女歌剧1.mp4
├── 少女歌剧2.mp4
├── 少女歌剧3.mp4
├── 少女歌剧4.mp4
└── 哭泣少女乐队2.mp4
```

</details>

---

<details>
<summary>
auto_matching

> 自动匹配总开关

</summary>

### auto_matching

#### 功能说明

该选项控制是否进行联网自动搜索；关闭后只停止按标题/哈希发起的新的自动匹配，不影响同目录或 `save_danmaku_path` 中已保存 XML 的自动加载、`history_path` 中已有弹幕关联的加载、手动搜索，也不控制弹幕显示。直接播放哔哩哔哩等受支持平台的 URL 时，视频自身弹幕按 URL 直接抓取，不受此开关影响（由 `autoload_for_url` 控制）。通过 uosc 控件、快捷键或 `toggle-auto-matching` 切换后的状态会写入 `history_path` 指定的历史文件，因此切换视频和重启 mpv 后会保持上次状态；配置项只作为没有历史状态时的初始默认值。

自动匹配过程中，即使弹幕显示处于关闭状态，也会提示“自动搜索匹配弹幕中...”“弹幕加载中”“弹幕已准备好”“无法确定集数，请手动选择剧集”或“自动匹配未找到弹幕，可手动搜索”。匹配成功不会自动打开弹幕显示。
搜索提示会一直保留到匹配真正结束，不会在中途自行消失；匹配失败或无法确定集数时提示显示 3 秒。自动匹配已经失败后，再点弹幕显示开关只会重新显示失败提示，不会重新发起一轮相同的搜索；需要重试时请把自动匹配开关关掉再打开，或重新播放当前文件。在自动匹配进行中关闭再打开自动匹配，会取消旧请求并立即对当前视频重新发起匹配；ISO/光盘镜像同样会重新进入自动匹配入口。

后台搜索会按标题结构逐步缩短候选（去掉括号附加信息、尾部词等），并会去掉常见的配音/版本标签（如 `台配`、`国语`、`粤语`、`双语`、`高清` 等）后再试。只有当前候选能真正选出一个可加载的最佳条目时才会停止缩短；某一候选低置信、不同作品冲突或来源已验证集数不足时会继续尝试更短的候选标题，直到所有候选都试完才进入后续回退并报告未找到。匹配仍受标题相似度 0.75 阈值和不同作品 0.03 冲突间隔约束；但候选标题的身份核心与目标核心完全一致（忽略空格差异）时视为同一作品，不受这两项拦截。中英混排标题（如 `罗小黑战记2 The Legend of Hei 2 (2025)`）还会把开头连续的中文主标题（`罗小黑战记2`）作为另一个身份核心变体参与该判断。

目标标题明确带季数（如 `S9E4`、`第九季`、`Season 9`）时，所有匹配路径（后台搜索、标题匹配、外部源兜底）都按以下规则过滤：

- 第一季：允许未标季的候选（很多片源的第一季不带季标），但明确标为第一季的候选优先；如果只有未标季条目可用则采用它。
- 第二季及以后：只接受季数完全相同的条目，未标季的条目和明确属于其他季的条目都排除；若没有明确标为当前季的条目，自动匹配直接失败，不会加载未标季条目的弹幕。

同一作品同时被外部源和自建/配置 API 命中时，优先使用外部源（`bilibili1 → imgo → qq → qiyi → youku`）；外部源没有可用条目时才使用 API（按 `api_server` 配置顺序）。API 条目标题尾部的 `(年份)【分类】from xxx` 元数据会在身份归并前去掉，因此同一作品的 API 条目与外部源条目会被合并到同一组，按上述来源优先级选代表。

对于普通本地视频和 ISO/BD/DVD 光盘镜像，仍需同时开启 `auto_load` 才会触发自动匹配；网络流媒体由 `autoload_for_url` 控制。

匹配 ISO、BDMV、VIDEO_TS 等光盘/镜像媒体时，脚本会优先使用光盘标题（`media-title`）作为搜索标题并先尝试外部 360 源；如果原盘标题只是盘内编码或与片源标题差异较大（例如 `G2PB074`、日文盘标题）导致外部源搜不到，会依次回退到镜像所在父目录名（例如 `超脱`）和 `format_filename` 从文件名方括号中提取的片名（例如 `铃芽之旅 Suzume no Tojimari (2022)`）再试外部源；外部源与 API 标题匹配均失败后才用精确哈希最后兜底，避免把原盘文件名中的发布组标签当成作品名。`format_filename` 也不会再把 `[SGNB-311 V2]` 这类方括号发布组标签中的 `-数字` 误判成集数。

普通本地视频在标题无法确定集数、且当前目录没有匹配历史时，先尝试外部 360 源（按候选缩短与季数/冲突规则）；外部源无可加载结果时再用自定义 API 做标题匹配；以上都没有可用结果时才用精确哈希（`hashOnly`）最后兜底，哈希未命中或无法计算时直接报告自动匹配失败。不再使用文件名匹配，也不会让服务端在哈希未命中时按文件名猜测。`auto_match_ambiguous_action=first` 时保持先后台标题搜索的旧顺序。

网络视频与协议流（Emby/Jellyfin 直链、转码流、HLS 等）不做哈希匹配：流内容可能是转码或分片，前 16MB 不能代表原始文件，下载片段既耗时又容易误判。此前根据哈希结果自动改用文件名匹配的行为已移除。

#### 使用方法

```
auto_matching=yes
```

</details>

---

<details>
<summary>
show_danmaku_default

> 弹幕显示开关默认状态

</summary>

### show_danmaku_default

#### 功能说明

设置弹幕显示开关在没有历史记录时的初始状态。`yes` 表示打开，`no` 表示关闭。用户通过弹幕开关进行过切换后，状态会保存到 `history_path`，并优先于此配置项；删除或更换历史文件后才会重新使用默认值。

#### 使用方法

```
show_danmaku_default=yes
```

</details>

---

<details>
<summary>
autoload_for_url

> 开关url播放场景自动加载弹幕与关联继承

</summary>

### autoload_for_url

#### 功能说明

开启此选项后，会为可能支持的 url 视频文件实现弹幕关联记忆和继承，配合播放列表食用效果最佳。目前兼容在使用[embyToLocalPlayer](https://github.com/kjtsune/embyToLocalPlayer)、[mpv-torrserver](https://github.com/dyphire/mpv-config/blob/master/scripts/mpv-torrserver.lua)、[tsukimi](https://github.com/tsukinaha/tsukimi)等场景时进行弹幕关联记忆和继承。

目前的具体支持情况和实现效果见上方说明

另外，开启此选项后，在网络播放受支持平台的视频时会按 URL 直接抓取并自动加载该视频自身的弹幕，不依赖自动匹配开关，可配合[Play-With-MPV](https://github.com/LuckyPuppy514/Play-With-MPV)或[ff2mpv](https://github.com/woodruffw/ff2mpv)等网络播放手段使用。目前内置抓取模块的站点：哔哩哔哩（BV/av、番剧 ep、课程 ep）、巴哈姆特、爱奇艺、芒果TV、腾讯视频、优酷；其他网站或这些站点接口变动时可能无法抓取。（播放巴哈姆特的视频时弹幕自动加载如果失败，请检查[proxy](#proxy)选项配置是否正确）

#### 使用方法

想要开启此选项，请在mpv配置文件夹下的 `script-opts`中创建 `uosc_danmaku.conf`文件并添加如下内容：

```
autoload_for_url=yes
```

</details>

---

<details>
<summary>
auto_match_ambiguous_action

> 自动匹配到剧集但无法确定集数时的处理方式

</summary>

### auto_match_ambiguous_action

#### 功能说明

当自动匹配到含多集的剧集，但文件名标题没有明确集数、且当前视频所在目录还没有匹配历史时，脚本无法判断当前播放的是第几集。此选项决定这种情况下如何处理，默认 `skip`。

- `skip`：不加载弹幕，提示“无法确定集数，请手动选择剧集”
- `first`：保持旧行为，直接选择第一集
- `menu`：仅手动搜索流程可用；自动匹配期间按 `skip` 处理，不会打开剧集列表

自动匹配全流程都不会主动弹出菜单；手动搜索菜单由用户主动打开，不受此限制。

以下情况不受此选项影响，仍会自动加载：电影、单集剧集、标题中包含明确集数的文件、当前目录已有匹配历史。精确哈希匹配到具体集数时也会直接加载，不会被拦截。

ISO、BD/DVD 等光盘媒体匹配到多集剧集且无法确定集数时，同样遵循此选项；上面针对光盘标题和目录名的优化只影响搜索关键词，不改变这里的集数判断。

#### 使用方法

想要修改此选项，请在mpv配置文件夹下的 `script-opts`中创建 `uosc_danmaku.conf`文件并添加如下内容：

```
auto_match_ambiguous_action=skip
```

</details>

---

<details>
<summary>
autoload_local_danmaku

> 开关自动加载同目录或指定目录下的xml格式弹幕文件

</summary>

### autoload_local_danmaku

#### 功能说明

自动加载播放文件同目录下，或 `save_danmaku_path` 指定目录下与当前完整文件名对应的 xml 格式弹幕文件（手动保存产生的本地快照）。文件名按保存时生成的完整名称精确查找，不使用标题候选或逐步缩短匹配。找不到该 XML 时，仍按 `history_path` 中的源关联重新从源拉取弹幕；关闭此选项后即使存在同名 XML 也会忽略它并从源拉取。

#### 使用方法

想要开启此选项，请在mpv配置文件夹下的 `script-opts`中创建 `uosc_danmaku.conf`文件并添加如下内容：

```
autoload_local_danmaku=yes
```

</details>

---

<details>
<summary>
手动保存与本地弹幕加载

> 关闭视频时不再自动保存弹幕；手动保存为 XML 快照，未手动保存时按关联源重新拉取

</summary>

### 手动保存与本地弹幕加载

#### 功能说明

弹幕默认**不会**在关闭视频时自动保存。播放过程中可以通过 `immediately_save_danmaku` 脚本消息手动保存当前弹幕为 XML 快照，保存的弹幕文件名与对应的视频文件名相同；目标位置已存在同名文件时会覆盖。默认保存至视频同目录，也可以通过 `save_danmaku_path` 和 `save_danmaku_local_mode` 保存到指定文件夹。

- **没有手动保存的本地 XML 时**：插件只在 `history_path` 中保留视频与弹幕源的关联，下次播放会重新从关联源（弹幕服务器、用户添加的在线源或本地弹幕文件源）拉取弹幕，源上的新弹幕可以正常获取。
- **手动保存过 XML 后**：若开启 [autoload_local_danmaku](#autoload_local_danmaku)，下次播放会优先加载这份本地 XML 快照，不再从源拉取；删除该 XML 或关闭 `autoload_local_danmaku` 即可恢复从源拉取。

> **⚠️NOTE！**
>
> 旧版本在关闭视频时自动保存的同名 XML 无法与手动保存区分，升级后如果希望重新从源拉取，请删除对应的 XML 文件。

#### 保存位置

`save_danmaku_path` 和 `save_danmaku_local_mode` 决定手动保存的位置（与是否开启 `autoload_local_danmaku` 无关）：

- 普通本地视频和本地 ISO 镜像（DVD/BD 原盘）默认保存到媒体同目录；如需保存到指定文件夹，配置 `save_danmaku_path` 并设置 `save_danmaku_local_mode=specified_dir`。指定目录为空时回退到媒体同目录。
- `dvd://`、`bd://` 等光盘协议和网络媒体没有可写的本地文件位置，配置 `save_danmaku_path` 即可保存到该目录。
- 目标目录（包括不存在的多级目录）会在首次手动保存时自动创建。
- 普通本地视频和 ISO 镜像保存到指定文件夹时，文件名会包含所在父目录名，用于减少不同目录下同名文件的弹幕文件冲突。网络媒体保存到指定文件夹时使用媒体标题作为文件名。

`save_danmaku_local_mode` 取值：

- `same_dir`：保存到媒体同目录（默认值）
- `specified_dir`：保存到 `save_danmaku_path`；如果没有填写指定目录，则回退到媒体同目录

`dvd://`、`bd://` 等光盘协议和网络媒体不受 `save_danmaku_local_mode` 影响，统一使用 `save_danmaku_path`。

例如，将本地媒体以及光盘协议和网络媒体的弹幕都保存（手动保存时）到 `~~/danmaku`：

```
save_danmaku_path=~~/danmaku
save_danmaku_local_mode=specified_dir
```

</details>

---

### 弹幕显示相关

(如果需要更细节的弹幕样式修改请看[自定义弹幕样式](#自定义弹幕样式相关配置))

<!--  下列是弹幕显示相关  -->

<details>
<summary>
opacity

> 自定义弹幕的透明度

</summary>

### opacity

#### 功能说明

自定义弹幕的透明度，0（完全透明）到1（不透明）。默认值：0.7

#### 使用方法

想要使用此选项，请在mpv配置文件夹下的 `script-opts`中创建 `uosc_danmaku.conf`文件并自定义如下内容：

```
opacity=0.7
```

</details>

---

<details>
<summary>
chConvert

> 开关中文简繁转换

</summary>

### chConvert

#### 功能说明

中文简繁转换。0-不转换，1-转换为简体，2-转换为繁体。默认值: 0，不转换简繁字体，按照弹幕源原本字体显示

#### 使用方法

想要使用此选项，请在mpv配置文件夹下的 `script-opts`中创建 `uosc_danmaku.conf`文件并自定义如下内容：

```
chConvert=0
```

</details>

---

<details>
<summary>
merge_tolerance

> 开关合并重复弹幕并设置容差值

</summary>

### merge_tolerance

#### 功能说明

将短时间内重复出现的弹幕合成一条, 默认关闭 (`-1`). 设为非负数时, 以第一条弹幕出现时间作为起点, 合并时间窗口内的重复弹幕, 单位为秒.

默认要求弹幕正文和类型相同, 颜色相近. 比较正文时, 忽略全半角, 空格数量的差异. 设 `merge_without_style=yes` 则忽略弹幕类型颜色等差异.

开启 [同屏上限](#max_screen_danmaku) 后, 先合并重复弹幕, 再限制条数. 若 `merge_tolerance` ≤ 0, 就按滚动弹幕的显示时长 (`scrolltime`) 作为合并窗口.

#### 使用方法

想要使用此选项，请在mpv配置文件夹下的 `script-opts`中创建 `uosc_danmaku.conf`文件并自定义如下内容：

```
merge_tolerance=1
```

以第一条「测试弹幕」为起点, 合并1秒内重复出现的「测试弹幕」. 以下配置按需添加:

- **刷屏弹幕合并窗口**  `merge_reaction_tolerance=3`, 可将 3 秒内的「666」和「66666」等同类刷屏弹幕合并. 默认值 `-1` 沿用普通弹幕的合并规则.
- **计数显示阈值** `merge_count_threshold` 默认为 `3` (N ≥ 2). 低于阈值显示原文, 大于等于显示「测试弹幕 × N」.

</details>

---

<details>
<summary>
crowd_shrink

> 滚动弹幕拥挤时缩小新弹幕字号

</summary>

### crowd_shrink

#### 功能说明

根据滚动弹幕拥挤程度缩小新弹幕的字号. 默认关闭. 分两档:

- 达到弹幕显示区域高度的 60% 时, 新弹幕缩到原字号的 90%.
- 达到 80% 时, 新弹幕缩到原字号的 80%.

#### 使用方法

在 mpv 配置目录的 `script-opts/uosc_danmaku.conf` 中加入以下配置:

```
crowd_shrink=yes
```

可自定义各档的触发阈值和字号比例

```
crowd_shrink_threshold_medium=0.60
crowd_shrink_threshold_high=0.80
crowd_shrink_scale_medium=0.90
crowd_shrink_scale_high=0.80
```

所有值均需 0 < N ≤1 . 且 threshold_high > threshold_medium, scale_high ≤ scale_medium.

</details>

---

<details>
<summary>
merge_without_style

> 决定在合并重复弹幕时是否忽略类型和颜色差异

</summary>

### merge_without_style

#### 功能说明

配合 `merge_tolerance` 使用。默认值: `no`（关闭）

当开启此选项时，即使属于不同位置类型（如顶部、底部、滚动）或不同颜色（无论色差多大），只要弹幕文本内容相同并且在 `merge_tolerance` 指定的时间容差范围内，就会被强制合并成一条弹幕。
关闭时，仅当弹幕内容相同、位置类型相同、且颜色肉眼不可区分（色差极小）时，才会进行弹幕合并。

#### 使用方法

想要使用此选项，请在mpv配置文件夹下的 `script-opts`中创建 `uosc_danmaku.conf`文件并自定义如下内容：

```
merge_without_style=yes
```

</details>

---

<details>
<summary>
merge_fontsize_growth

> 设置合并弹幕字号随合并数量增长的速度

</summary>

### merge_fontsize_growth

#### 功能说明

配合 `merge_tolerance` 使用，默认值为 `8`，必须为正整数。设基础字号为 `fontsize`、合并数量为 `n`，实际字号为：

```
min(merge_fontsize_max, fontsize + round(merge_fontsize_growth * ln(n)))
```

取整前的对数函数严格递增且严格凹，因此合并数量较小时放大明显，随后每多合并一条弹幕带来的字号增量逐渐减小。取整后的整数字号单调不减，并受 `merge_fontsize_max` 限制。字号较大的弹幕会按实际高度占用连续的 y 轴区间；屏幕可显示区域内找不到无碰撞位置时，该条弹幕会被丢弃。

#### 使用方法

```
merge_fontsize_growth=8
```

</details>

---

<details>
<summary>
merge_fontsize_max

> 限制合并弹幕的最大字号

</summary>

### merge_fontsize_max

#### 功能说明

配合 `merge_fontsize_growth` 使用，默认值为 `100`。无论合并数量多大，最终字号都不会超过该值；如果该值小于基础字号 `fontsize`，则使用基础字号。

#### 使用方法

```
merge_fontsize_max=100
```

</details>

---

<details>
<summary>
max_screen_danmaku

> 限制屏幕中同时显示的弹幕数量

</summary>

### max_screen_danmaku

#### 功能说明

当该值大于0时，脚本会在解析弹幕时丢弃部分弹幕，确保任意时刻屏幕中显示的弹幕不超过设定值。

#### 使用方法

在 `script-opts` 目录下创建 `uosc_danmaku.conf` 并添加如下内容：

```
max_screen_danmaku=60
```

</details>

---

<details>
<summary>
vf_fps

> 开关使用fps视频滤镜提升弹幕平滑度（帧数）

</summary>

### vf_fps

#### 功能说明

指定是否使用 fps 视频滤镜 `@danmaku:fps=fps=60/1.001`，可大幅提升弹幕平滑度。默认禁用

注意该视频滤镜的性能开销较大，需在确保设备性能足够的前提下开启

启用选项后仅在视频帧率小于 60 及显示器刷新率大于等于 60 时生效

#### 使用方法

想要使用此选项，请在mpv配置文件夹下的 `script-opts`中创建 `uosc_danmaku.conf`文件并指定如下内容：

```
vf_fps=yes
```

</details>

---

<details>
<summary>
vf_fps_keep

> 播放期间是否一直保留 fps 滤镜

</summary>

### vf_fps_keep

#### 功能说明

配合 `vf_fps=yes` 使用。开启后，插件在影片启动阶段配置滤镜，即使弹幕尚未加载或处于关闭状态。这样可避免首次显示弹幕或重新打开弹幕时重建视频滤镜链造成的短暂停顿。隐藏弹幕期间，滤镜仍有性能开销。

关闭此选项后，插件在显示弹幕时加入滤镜，在隐藏弹幕时移除滤镜。Dolby Vision 片源是否启用滤镜由下方的选项控制。

#### 使用方法

```
vf_fps_keep=yes
```

</details>

---

<details>
<summary>
vf_fps_dolby_vision

> Dolby Vision 片源是否允许使用弹幕 fps 滤镜

</summary>

### vf_fps_dolby_vision

默认 `no`。检测到 Dolby Vision 时，插件跳过自己的 `fps` 滤镜，弹幕按原片帧率刷新。

设为 `yes` 时，Dolby Vision 片源按 `vf_fps` 和 `vf_fps_keep` 配置使用滤镜。部分片源启用后可能出现偏色、闪烁或短暂停顿。

```ini
vf_fps_dolby_vision=no
```

</details>

---

<details>
<summary>
fps

> 自定义fps滤镜参数适配不同显示器刷新率

</summary>

### fps

#### 功能说明

指定要使用的 fps 滤镜参数，例如如果设置fps为 `60/1.001`，则实际生效的视频滤镜参数为 `@danmaku:fps=fps=60/1.001`

使用这个选项，可以根据自己显示器的刷新率调整要使用的视频滤镜参数

#### 使用方法

想要使用此选项，请在mpv配置文件夹下的 `script-opts`中创建 `uosc_danmaku.conf`文件并指定如下内容：

```
fps=60/1.001
```

</details>

---

### 弹幕解析服务相关

<!--  下列是弹幕解析服务相关  -->

<details>
<summary>
api_server

> 自定义弹幕API

</summary>

### api_server

#### 功能说明

允许自定义弹幕 API 的服务地址。默认使用项目维护的 `https://danmaku-api.152468.xyz`，由代理完成弹弹play API 鉴权，插件用户无需配置密钥。

可指定多个用逗号分隔的有序 api_server 列表（`有序`是指搜索结果将依据相同剧集 ID，在 api_server 中的顺序向前合并成一项）。

支持每项使用 '|' 或 '#' 分隔备注，例如: "https://a.example.com|备用A" 或 "https://b.example.com#备用B"

多 api_server 时搜索剧集，可以使用 ”剧集名称@server备注“ 的形式指定备注匹配 api_server 单一检索

> **⚠️NOTE！**
> 
> 请确保自定义服务的 API 与弹弹play 的兼容，已知兼容：[misaka_danmu_server](https://github.com/l429609201/misaka_danmu_server)，[danmu_api](https://github.com/huangxd-/danmu_api)
>
> 通过默认 API 代理访问弹弹play时，无需配置弹弹play的 AppId/AppSecret；如需使用个人申请的弹弹play AppId/AppSecret 凭据，可以自行部署服务端代理，并将 `api_server` 指向该代理。

#### 使用方法

想要使用此选项，请在mpv配置文件夹下的 `script-opts`中创建 `uosc_danmaku.conf`文件并自定义如下内容：

```
api_server=https://danmaku-api.152468.xyz
```

</details>

---

<details>
<summary>
fallback_server

> 自定义b站和爱腾优的弹幕获取的兜底服务器地址

</summary>

### fallback_server

#### 功能说明

自定义 b 站和爱腾优的弹幕获取的兜底服务器地址，主要用于获取非动画弹幕，只有在配置的所有 **`api_server`** 以及插件内置的 `站点专用解析器` 都无法解析视频源对应弹幕的情况下，才会使用此处设置的服务器进行解析。可用：https://dmku.hls.one

> **⚠️NOTE！**
>
> 插件已在 `sites` 目录下内置了各大常规视频网站的弹幕站点专用解析器，仅当专用解析器都无法解析获取站点弹幕时才会使用兜底服务器
>
> 不设置此选项的情况下默认使用 ` https://dmku.hls.one`作为兜底服务器

#### 使用方法

想要使用此选项，请在mpv配置文件夹下的 `script-opts`中创建 `uosc_danmaku.conf`文件并自定义如下内容：

```
fallback_server=https://dmku.hls.one
```

</details>

---

<details>
<summary>
tmdb_api_key

> 自定义 tmdb 的 API Key获取非动画条目的中文信息

</summary>

### tmdb_api_key

#### 功能说明

设置 tmdb 的 API Key，用于获取非动画条目的中文信息(当搜索内容非中文时)。可以在 https://www.themoviedb.org 注册后去个人账号设置界面获取个人的tmdb 的 API Key。

> **⚠️NOTE！**
> 
> 不设置此选项的情况下默认使用专为本项目申请的API Key。另外，自定义此选项时还需要对获取到的 API Key 进行 base64 编码。

#### 使用方法

想要使用此选项，请在mpv配置文件夹下的 `script-opts`中创建 `uosc_danmaku.conf`文件并自定义如下内容：

```
tmdb_api_key=NmJmYjIxOTZkNzIyN2UyMTIzMGM3Y2YzZjQ4MDNkZGM=
```

</details>

---

### 插件配置相关

<details>
<summary>
user_agent

> 自定义请求时的User Agent

</summary>

### user_agent

#### 功能说明

自定义 `curl`发送网络请求时使用的 User Agent，默认值是 `mpv_danmaku/1.0`

#### 使用方法

想要使用此选项，请在mpv配置文件夹下的 `script-opts`中创建 `uosc_danmaku.conf`文件并自定义如下内容（不可为空）：

> **⚠️NOTE！**
> 
> 使用默认 API 代理时无需为弹弹play鉴权而修改 User-Agent。直接接入弹弹play官方 API 或其他自定义服务时，请遵循对应服务的 User-Agent 要求。
> 
> 网络视频不再下载片段做哈希匹配，此项仅作为弹幕接口与搜索请求的 User-Agent

```
user_agent=mpv_danmaku/1.0
```

</details>

---

<details>
<summary>
proxy

> 自定义请求时的代理

</summary>

### proxy

#### 功能说明

自定义 `curl`发送网络请求时使用的代理，默认禁用

#### 使用方法

想要使用此选项，请在mpv配置文件夹下的 `script-opts`中创建 `uosc_danmaku.conf`文件并自定义如下内容：

```
proxy=127.0.0.1:7890
```

</details>

---

<details>
<summary>
cookie_file

> 指定请求时使用的 cookie 文件

</summary>

### cookie_file

#### 功能说明

可选。指定一个 Netscape 格式的 cookie 文件（`curl --cookie` 用法），发送网络请求时带上，用于需要登录态或限制地区的接口。留空则不使用。

#### 使用方法

```
cookie_file=/path/to/your/cookies.txt
```

</details>

---

<details>
<summary>
message_alignment

> 自定义插件相关提示的对齐方式

</summary>

### message_alignment

#### 功能说明

指定脚本相关提示消息的 ASS 对齐方式（`\an` 值，1-9），需配合 `message_x` 与 `message_y` 使用。例如 7 表示左上角对齐，5 表示居中。

#### 使用方法

```
message_alignment=7
message_x=30
message_y=30
```

</details>

---

<details>
<summary>
message_x

> 自定义插件相关提示的显示位置（x轴）

</summary>

### message_x

#### 功能说明

自定义插件相关提示的显示位置，距离屏幕左上角的x轴的距离

#### 使用方法

想要使用此选项，请在mpv配置文件夹下的 `script-opts`中创建 `uosc_danmaku.conf`文件并自定义如下内容：

```
message_x=30
```

</details>

---

<details>
<summary>
message_y

> 自定义插件相关提示的显示位置（y轴）

</summary>

### message_y

#### 功能说明

自定义插件相关提示的显示位置，距离屏幕左上角的y轴的距离

#### 使用方法

想要使用此选项，请在mpv配置文件夹下的 `script-opts`中创建 `uosc_danmaku.conf`文件并自定义如下内容：

```
message_y=30
```

</details>

---

<details>
<summary>
title_replace

> 自定义文件标题解析中的额外替换规则

</summary>

### title_replace

自定义标题解析中的额外替换规则，内容格式为 JSON 字符串，替换模式为 lua 的 string.gsub 函数

也支持填写 JSON 规则文件的路径（如 `~~/script-opts/title_replace.json`），文件内容格式与下方示例字符串规则相同。使用文件时，规则会在每次解析标题时现场读取，因此修改规则文件后无需重启 mpv 即可生效；文件不存在或解析失败时标题原样通过并在控制台给出提示。规则与内置的标题候选逐步剥离功能互不影响：这里写空或留空配置时，仍会使用内置剥离逻辑。

注意⚠️：由于 mpv 的 lua 版本限制，自定义规则只支持形如 %n 的捕获组写法，即示例用法，不支持直接替换字符的写法

用法示例：

```
# 内联 JSON 字符串
title_replace=[[[{"rules":[{ "^〔(.-)〕": "%1"},{ "^.*《(.-)》": "%1" }]}]]

# 或指向规则文件
title_replace=~~/script-opts/title_replace.json
```

`title_replace.json` 内容示例（也可参考项目根目录的 `title_replace.example.json` 模板）：

```json
[
  {
    "rules": [
      { "^〔(.-)〕": "%1" },
      { "^.*《(.-)》": "%1" },
      { "GBCN": "" }
    ]
  }
]
```

</details>

---

<details>
<summary>
excluded_path

> 指定本地文件精确哈希兜底中需忽略的共享盘（挂载盘）的路径/目录

</summary>

### excluded_path

指定本地文件精确哈希兜底中需忽略的共享盘（挂载盘）的路径/目录。支持绝对路径和相对路径，多个路径用逗号分隔。网络视频/协议流本身已不做哈希匹配

用法示例：

```
excluded_path=["X:", "Z:", "F:/Download/", "Download"]
```

</details>

---

<details>
<summary>
history_path

> 指定弹幕关联历史记录文件路径

</summary>

### history_path

#### 功能说明

指定弹幕关联历史记录文件的路径，支持绝对路径和相对路径。默认值是 `~~/danmaku-history.json`也就是mpv配置文件夹的根目录下

#### 使用示例

想要配置此选项，请在mpv配置文件夹下的 `script-opts`中创建 `uosc_danmaku.conf`文件并添加类似如下内容：

> **⚠️IMPORTANT**
> 不要直接复制这里的配置，这只是一个示例，路径要写成真实存在的路径。此选项可以不配置，脚本会默认放在mpv配置文件夹的根目录下。

```
history_path=/path/to/your/danmaku-history.json
```

</details>

---

<details>
<summary>
search_history_path

> 指定弹幕搜索历史记录文件路径

</summary>

### search_history_path

#### 功能说明

指定弹幕搜索历史记录文件的路径，支持绝对路径和相对路径。默认值是 `~~/danmaku-search-history.json`，即 mpv 配置文件夹的根目录下。留空则不记录搜索历史。

开启后，搜索菜单会在预填的识别标题之后追加历史条目：点击条目可直接重新搜索，条目右侧的删除按钮可移除单条记录。使用 `mp.input`（未安装 uosc）时，历史会显示在输入框下方日志区，输入序号即可快速重搜对应关键词。

#### 使用示例

```
search_history_path=/path/to/your/danmaku-search-history.json
# 最多保留的条数，小于 1 表示不限制
search_history_size=15
```

> 文件所在目录不存在时会自动创建（含多级目录）；`blacklist_path`、`history_path`、`save_danmaku_path` 同理。

</details>

---

### 自定义弹幕样式相关配置

默认配置如下，可根据需求更改并自定义弹幕样式

想要配置此选项，请在mpv配置文件夹下的 `script-opts`中创建 `uosc_danmaku.conf`文件并添加类似如下内容：

```
#滚动弹幕的显示时间
scrolltime=15
#固定弹幕的显示时间
fixtime=5
#字体(名称两边不需要使用引号""括住)
fontname=sans-serif
#大小
fontsize=50
#阴影
shadow=0
#粗体
bold=yes
#全部弹幕的显示范围(0.0-1.0)
displayarea=0.85
#描边 0-4
outline=1
#指定弹幕屏蔽词文件路径，支持 .txt / .xml / .json 三种格式，支持绝对路径和相对路径
#推荐 .xml（弹弹play 格式）或 .json（bilibili 格式），这两种支持“修改 / 启停 / 删除”
#.txt 每行一条、每行始终生效，仅支持删除
blacklist_path=~~/cache/danmaku-blacklist.xml
```

> `blacklist_path` 支持 `.txt` / `.xml`（弹弹play 格式）/ `.json`（bilibili 格式）三种文件。配置后在播放中打开“弹幕设置”总菜单，进入“弹幕屏蔽”项即可直接在界面里添加规则；`.xml` / `.json` 格式还支持启用/停用与修改，`.txt` 格式每行始终生效、只支持删除。文件或目录不存在时，可在菜单里点“新建”或直接输入屏蔽词回车自动创建。保存后立即生效，无需重启 mpv。

## 插件自定义属性

- `user-data/uosc_danmaku/danmaku-delay`

    从 `user-data/uosc_danmaku/danmaku-delay`属性中可以获取到当前弹幕延迟的值

- `user-data/uosc_danmaku/has-danmaku`

    从`user-data/uosc_danmaku/has-danmaku`属性中可以获取到表示当前是否有弹幕在显示的布尔值

- `user-data/uosc_danmaku/danmaku-switch-on`

    从`user-data/uosc_danmaku/danmaku-switch-on`属性中可以获取到表示当前弹幕开关状态的布尔值

- `user-data/uosc_danmaku/danmaku-count`

    从`user-data/uosc_danmaku/danmaku-count`属性中可以获取到当前弹幕池里的弹幕总数

## 常见问题

### 来自弹弹play的弹幕源问题如何从根源进行调整解决

本插件动画弹幕均来自[弹弹play api](https://github.com/kaedei/dandanplay-libraryindex/blob/master/api/OpenPlatform.md)，所以你可能会遇到 `部分动画没有弹幕`和 `弹幕时间轴对不上`这类问题，虽然你可以使用本插件的 [弹幕源设置](#弹幕源设置可选) 和 [弹幕源延迟设置](#弹幕源延迟设置可选) 这两个功能解决，但你如果想为弹幕源做贡献从根源解决帮所有用户解决这类问题，可以参考下列教程:

1.下载[弹弹play pc端](https://www.dandanplay.com)

2.使用弹弹play `播放任意视频文件`并 `绑定你想要调整的动画弹幕库`

3.然后就可以参考下方详细教程对弹幕源进行操作并使所有用户同步操作内容了

**为动画添加弹幕源**

如果你想为一部动画添加弹幕可以使用 `视频设置菜单`-→`弹幕列表`-→`添加更多弹幕` 这项功能添加对应的弹幕

> [!NOTE]
> 如果想使API（本插件）弹幕同步操作内容请将链接重复添加三次（弹弹play投票抉择机制）

**为动画弹幕源调整延迟**

如果你想为动画弹幕源修改延迟，请在 `视频设置菜单`-→`编辑弹幕来源`中复制下你要编辑的弹幕源的具体网址，然后点击删除，然后使用 `视频设置菜单`-→`弹幕列表`-→`添加更多弹幕` 这项功能进行重新添加，添加时在下方 `已选弹幕`中更改 `弹幕偏移`（单位为秒）调整延迟，然后依旧是重复添加三次就能使API弹幕同步了

另外，弹弹play的弹幕源一直是人工维护人工绑定制，感谢所有用此方式做贡献的人

## 特别感谢

感谢以下项目为本项目提供了实现参考或者外部依赖

- 弹幕api：[弹弹play](https://github.com/kaedei/dandanplay-libraryindex/blob/master/api/OpenPlatform.md)
- 菜单api：[uosc](https://github.com/tomasklaen/uosc)
- 弹幕格式解析转换：[DanmakuConvert](https://github.com/timerring/DanmakuConvert)
- 简繁转换：[OpenCC](https://github.com/BYVoid/OpenCC)
- lua原生md5计算实现：https://github.com/rkscv/danmaku
- lua原生zip解压缩实现：[lua-inflate](https://github.com/TohruMKDM/lua-inflate)
- 爱优腾及芒果TV的弹幕解析参考：https://github.com/lyz05/danmaku
- b站在线播放弹幕获取实现参考：[MPV-Play-BiliBili-Comments](https://github.com/itKelis/MPV-Play-BiliBili-Comments)
- 巴哈姆特在线播放弹幕获取实现参考：[MPV-Play-BAHA-Comments](https://github.com/s594569321/MPV-Play-BAHA-Comments)

## 相关项目

- [slqy123/uosc_danmaku](https://github.com/slqy123/uosc_danmaku) 本项目的fork版本，实现了通过dandanplay api发送弹幕的功能（相关功能未合并）
- ~~[Loukyuu1120/uosc_danmaku](https://github.com/Loukyuu1120/uosc_danmaku) 本项目的fork版本，实现了自定义多个 api_servers 与 弹幕来源选择菜单 功能~~ 相关功能已在本 fork 实现
