# 蓝色星原 · 特殊奇波距离提示 | Azur Promilia — Special Kibo HUD Range

> [!WARNING]
> **重要免责声明 / Important Disclaimer**
>
> **本项目仅用于学习、研究与技术交流，为非官方项目。使用风险由使用者自行承担。**
>
> 使用模组可能导致**账号受限或封禁、游戏卡顿或崩溃、存档或配置损坏**。游戏更新和其他模组也可能影响兼容性。作者无法保证模组持续可用，在法律允许的范围内对使用造成的损失免责。
>
> **使用前请自行了解并遵守适用法律、游戏用户协议及平台规则，备份重要数据。**
>
> Unofficial community mod. Use at your own risk. [完整免责声明 / Full disclaimer](DISCLAIMER.md)

**[直接下载模组 ZIP · v0.1.3](https://github.com/AhKiu69/azurpromilia-kibo-hud-range/releases/download/v0.1.3/kibo.hudrange-0.1.3.zip)**

AzurLua mod for Azur Promilia (蓝色星原) · kibo.hudrange · v0.1.3

把《蓝色星原》里特殊奇波（异色 / 闪光 / 星彩）的主屏提示距离从游戏的 35 米扩大到可配置范围。

## 游戏内示例

![特殊奇波距离提示游戏内示例一](images/range-example.png)

![特殊奇波距离提示游戏内示例二](images/range-example2.png)

## 原理

游戏的 `Lens.Gameplay.Modules.Azur.WorldHud.SpecialMonsterHudManager` 用两个平方距离字段决定提示状态：

| 字段 | 游戏默认 | 状态 |
|---|---|---|
| `m_MainScreenHudDistanceSqr` | 100（10m） | 10m 内 = HeadHud（头顶图标） |
| `m_MainScreenOuterDistanceSqr` | 1225（35m） | 10~35m = ScreenUI（屏幕边缘提示），更远 = Outside（不显示） |

本模组把 `m_MainScreenOuterDistanceSqr` 设为 `range_m²` 并读回校验。对地图缓存中同场景、未过期而且有坐标的特殊奇波，模组会在原生 HUD 没有显示该目标时，补充方向和距离提示。

## 配置

管理器里打开本模组配置，可调「提示范围（米）」（50~50000，默认 5000）。保存后下个 tick 生效。

## 限制

- 提示依赖客户端现有的特殊奇波记录。地图中的记录必须带坐标才可用于补充提示。
- 日志中的 `kibo_hud_data` 记录原生 HUD 目标数，`kibo_cache` 记录地图缓存、缺坐标和补充显示的数量。

## 恢复

停用时会清理补充提示并尝试恢复原始距离。若游戏中途重进大世界导致管理器重建，模组会自动重新应用。

## 安装

1. 从 [horizon8964 的 AzurLua Releases](https://github.com/horizon8964/AzurLua/releases) 安装加载器。
2. [下载 kibo.hudrange-0.1.3.zip](https://github.com/AhKiu69/azurpromilia-kibo-hud-range/releases/download/v0.1.3/kibo.hudrange-0.1.3.zip)。
3. 在 AzurLua 管理器选择「导入 Lua 模组」，导入 ZIP 后启用模组。

## 相关模组

- [奇波图鉴捕获进度](https://github.com/AhKiu69/azurpromilia-kibo-capture-book) — 标出附近捕获未满 5 次的可捕捉奇波，显示各物种的捕获进度和距离。
- [宝箱距离提示](https://github.com/AhKiu69/azurpromilia-treasure-chest-hud) — 在大世界显示已知且尚未完成的宝箱，标出方向和距离。

## 致谢

加载器 AzurLua 由 [horizon8964](https://github.com/horizon8964/AzurLua) 开发。

## 许可

自 v0.1.3 起，本模组采用 [PolyForm Noncommercial 1.0.0](LICENSE)。个人娱乐、学习及其他符合许可的非商业用途可使用、修改和分享。分发时请保留许可条款或其链接，并附上 [版权声明](NOTICE.txt)。商业销售需另行取得授权。此前已按 MIT 发布的副本继续适用其原许可。
