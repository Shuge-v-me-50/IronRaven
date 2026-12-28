# 铁鸦战记　Iron Raven

一款中文单机战棋游戏，使用 **Godot 4.8 和 GDScript**。三份佣兵委托依次演示歼敌、占点和击败首领。配套关卡工坊可以画图、部署角色、自动推演和回溯试战。角色、职业、技能、装备与战役顺序均可在 Godot 检查器里调整。

**[下载 Windows x64 安装版](https://github.com/Shuge-v-me-50/IronRaven/releases/download/v0.2.1/IronRaven-0.2.1-Windows-x64-Setup.exe)**　·　[免安装 ZIP](https://github.com/Shuge-v-me-50/IronRaven/releases/download/v0.2.1/IronRaven-0.2.1-Windows-x64.zip)　·　[版本说明与校验文件](https://github.com/Shuge-v-me-50/IronRaven/releases/tag/v0.2.1)

![战斗中预览重斩对下一次出手顺序的影响](preview/combo.png)

## 从这里开始

| 想做的事 | 入口 |
| --- | --- |
| 安装游戏 | 运行 `IronRaven-0.2.1-Windows-x64-Setup.exe`，完成后从开始菜单打开「铁鸦战记」。 |
| 免安装试玩 | 将 Windows x64 压缩包完整解压，双击 `IronRaven.exe`。两种版本均可离线运行，无需安装 Godot。 |
| 打开源码 | 用 Godot 4.8 导入 [project.godot](project.godot)，等资源导入完成，按 **F5**。 |
| 学会第一次连招 | 主菜单按 **E** 进入关卡工坊，点 **打开 → 练习模板 → 两步破阵**，按 **F5** 试战。 |
| 改地图、角色或战役 | 打开 [scenes/main.tscn](scenes/main.tscn)，切到 2D，选中根节点 `IronRaven`，展开检查器的 **开发工具**。 |
| 从原图开始 | 在工坊点 **打开 → 从原图取样**。也可以在关卡调校台指定原图中的矩形。 |
| 验证配置 | 在主场景根节点点 **刷新并检查配置**，或按下文的命令跑自动化测试。 |

在 Godot 编辑器中，**F6** 运行当前场景。下表中的工坊按键指游戏运行后、焦点在游戏窗口时的按键。若编辑器拦截功能键，可直接使用工坊顶部的检查按钮和「开始试战」。

## 三个可直接修改的练习

| 模板 | 限制 | 尝试这样操作 |
| --- | --- | --- |
| 两步破阵 | 2 次行动 | 猎手按 **2** 点射首领。盾卫移到金边格，按 **3** 重斩。两招恰好打掉 20 点生命。 |
| 退敌一格 | 2 次行动 | 盾卫用盾击把斧兵推出桥面并使其破甲，随后用猎手的贯穿箭收尾。 |
| 霜河夺旗 | 1 次行动 | 萨恩走到金旗后按空格待机。把风羽坠从 +2 改为 +0，再按 F6 对比先手和胜负。 |

这三张图在 [data/drills](data/drills) 里独立存放。载入时会建立编辑副本，工坊推演和试战都不读取队伍的正式成长数据，也不发放经验或战利品。

## 打一场正式战斗

- **看行动序。** 速度高的角色更快再次出手。头像下显示等待刻数，瞄准时顶部切换为「出招后」，后面的行动按普通攻击估计。可以先看预测再下令。
- **移动和出招。** 左键点蓝格移动，按 **1–4** 选择战技，再点目标。也可按 **Tab** 轮换目标、回车施放。金边格能接上连招。出招前按 **Z** 撤回移动，空格待机并获得守备。
- **看清站位。** 点击敌军查看能力与威胁。按 **V** 切换等距与俯视，按住 Shift 点击可穿透角色立绘。滚轮缩放，中键拖动，**R** 复位，**G** 切换网格。
- **切换节奏。** 按 **A** 开关自动战斗，**F** 切换动作速度，**L** 查看战报，**F1** 打开手册，**F11** 切换全屏。右键取消，Esc 逐层返回或暂停。
- **战后成长。** 参战佣兵每击倒一名敌军各得 10 点经验，胜利再得 70 点，100 点升级。首通得装备和 2 枚铁徽，重玩胜利得 1 枚。去营地选择装备，可试穿、锻造或转交。首关后萨恩入队。

游戏结算、换装、锻造后会保存进度。当前版本不保存战斗中途的局面。试战用的回溯记录只保留在本局内存中。

## 关卡与角色工作流

![工坊中预览移动范围和装备品阶](preview/workshop.png)

1. 在工坊用画笔拖绘，切到 **布兵** 部署角色，按 **L** 查看名册。选中单位后可改阵营、等级、额外属性、首领标志、装备及品阶。地图可设为 4×4 至 18×18，最多部署 32 人。
2. 在 **关卡** 页指定目标。点击顶部 **检查通过** 查看开局顺序。按 **F6** 让双方 AI 快速推演。按 **F5** 亲自试战。
3. 在试战中按 **Ctrl+Z** 回到最近的我方行动。打开战报，可从最近 32 次我方行动中挑选任一起点。返回工坊后继续修改原稿。工坊自己的 Ctrl+Z 与 Ctrl+Y 用于撤销、重做编辑。
4. 在工坊按 **Ctrl+S** 保存 JSON。回到 [关卡调校台](scenes/authoring/field_lab.tscn)，点 **预览最新草稿**，填一个新编号，再点 **另建项目地图**。这会在 `data/maps/` 生成一张新地图，同名文件会保留。
5. 若要加入战役，打开 [data/campaign.tres](data/campaign.tres)，在 `maps` 末尾加一项，拖入新资源并保存。招募规则、初始成员、战术提示和结尾文字都在这里配置。追加关卡会自动扩展选关页。
6. 如果想调整职业和装备，打开 [角色调校台](scenes/authoring/unit_lab.tscn)，拖入角色与装备，在检查器或 F6 运行窗口核对属性。试穿只影响预览。正式数值来自 `data/` 中的资源。

完整步骤与扩展示例见 [关卡与战役制作](docs/制作关卡与战役.md)、[工坊说明](docs/关卡工坊.md)、[角色调校台](docs/角色调校台.md) 和 [角色与养成](docs/角色与养成.md)。

## 工程导航

| 路径 | 用途 |
| --- | --- |
| [data](data) | 3 个战役关卡、3 张练习图、8 个角色模板、8 种职业、24 个战技、7 件装备与 1 份战役目录 |
| [scripts/content](scripts/content) | 资源扫描、属性合成、队伍成长和进度读写 |
| [scripts/maps](scripts/maps) | 地图格式、JSON 读写、编辑历史和原图适配 |
| [scripts/combat](scripts/combat) | 不依赖场景树的寻路、行动序、预演、状态、AI、结算和试战回溯 |
| [scripts/view](scripts/view) | 棋盘投影、角色、指令栏、战斗动画与结果展示 |
| [scripts/ui](scripts/ui) | 菜单、营地、委托、工坊、战场操作和全局对话框 |
| [scripts/authoring](scripts/authoring) | 编辑器预览、检查器按钮与草稿导入工具 |
| [asset/grove](asset/grove) 和 [asset/iron](asset/iron) | 像素地形、角色、肖像、技能图标、特效与音频 |
| [scenes/battle/battle.tscn](scenes/battle/battle.tscn) | 工程原有的 77×66 手绘地图，作为只读地形来源 |
| [tests](tests) 和 [tools](tools) | 自动化验证、录制、素材制作和打包工具 |

**开发说明**　[战斗规则](docs/战斗规则.md) · [接口说明](docs/接口约定.md) · [原地图适配](docs/旧地图导入.md) · [编辑模型](docs/编辑模型.md) · [界面开发](docs/界面接口.md) · [声音制作](tools/audio/README.md)

## 存档和验证

在 Windows 中，默认目录为 `%APPDATA%\IronRavenTactics\`。战役进度是 `iron_raven.json`，备份为 `iron_raven.json.bak`，设置是 `options.cfg`，工坊地图在 `maps\`。Godot 中运行主项目和 Windows 版共用此目录。开发时建议用调校台或工坊试战。

PowerShell 在工程目录执行以下命令。仅运行游戏无需 Python。要重新导出 Windows 版，需要 Godot 4.8 对应的 Windows 导出模板。

```powershell
$Godot = 'D:\steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe'
& .\tools\check.ps1 -Godot $Godot -Render -Stress -Export
```

测试结果保存在 `.godot/checks/`，截图保存在 `.godot/showcase/`。详见 [验收和打包](docs/验证与发布.md)。
