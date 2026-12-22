# 简约战术 HUD（Minimal Tactical HUD）

《绝地潜兵 2》（Helldivers 2）基于 **MDL3 + HD2 Data Hub 0.7.x** 的极简战术 HUD 模组。  
主打低遮挡、零重建高帧率绘制、客机安全保护与模块化按需开关。

<p align="center">
  <img src="docs/images/hud_overview.jpg" alt="Minimal Tactical HUD 总览" width="760">
</p>

---

## 核心功能一览

- **平滑抗锯齿中心弧条（v2.9.7）**：准星下方弧形弹药 / 换弹 / 热量 / 过热警示条，内置亚像素双缘柔化抗锯齿（AA）与 40 段细腻细分；支持**分段换弹节点刻度**与打断续装进度保留。
- **双轨多激光后台散热条（v2.9.6）**：收起激光/热量武器时自动在主弧外侧显示冷却进度与完成白闪；携带 **2 把及以上激光武器**时自动启用双轨并按槽位分色——**主武器青蓝 / 副武器翠绿 / 支援武器紫罗兰**，固定内外轨不乱跳。
- **极简右侧战术状态簇**：实时余弹与备弹、发射模式图标、生命/体力/背包三联状态条、针剂/手雷余量、战略配备冷却倒计时。
- **三档原生一键预设**：MDL3 设置内置「**精简实用版 / 标准版 / 全功能版**」，一键按性能与需求切换。
- **顶部导航方位栏**：主线（金）、支线（青）、撤离点、敌方据点（红）与本机地图标点联动，按时间节流适配 120Hz+ 高刷屏。
- **敌方目标血条与部位耐久**：支持轻/中/重/巨兽四级过滤、Q 标记联动、护甲/肢体部位血量条与仅武器命中触发防抢占。
- **3D 弹道与爆炸范围预览**：抛物线落点与地面爆炸圈贴花（含夜战柔和自发光、C4 与发射井支持），非瞄准自动 12 Hz 空闲降频。
- **3D 补给标记 / 战场部署物 / 载具机甲 / 第三人称狙击准心**：全部支持独立开关与客机安全隔离。

---

## 核心界面与模块设置

### 模块总览开关
<p align="center">
  <img src="docs/images/hud_modules.png" alt="模块独立开关总览" width="760">
</p>

### 细项设置示例
| 主界面设置 | 顶部导航方位栏 |
| :---: | :---: |
| <img src="docs/images/settings_main.png" alt="主界面设置" width="420"> | <img src="docs/images/settings_compass.png" alt="导航方位设置" width="420"> |

| 弹道与爆炸范围 | 敌方血条与分级过滤 |
| :---: | :---: |
| <img src="docs/images/settings_blast.png" alt="弹道爆炸设置" width="420"> | <img src="docs/images/settings_target.png" alt="敌方血条设置" width="420"> |

---

## 安装方式

1. 前往 [Releases](https://github.com/awang9527/Minimal-HUD/releases) 下载最新 `Minimal_Tactical_HUD_v*.zip`。
2. 在 Arsenal / 模组管理器中导入并部署，确保同时启用 **MDL3** 与 **HD2 Data Hub 0.7.x**。
3. 进游戏按 `ESC` → `MDL3 设置` → `简约战术 HUD`，可直接选择「精简实用版 / 标准版 / 全功能版」或逐项微调。

---

## 目录结构

| 目录 / 文件 | 用途 | 是否纳入 Git |
|---|---|---|
| `src/` | 唯一最新 Lua 源码（21 个模块，`main.lua` 为入口） | ✅ |
| `assets/` | 模组图标 (`img/`) 与爆炸范围贴花 (`decal/`) 源图 | ✅ |
| `manifest.json` | 模组名称、版本号与打包清单 | ✅ |
| `scripts/build_mod.py` | 打包 `patch_0` 与发行版 `.zip` | ✅ |
| `scripts/audit.py` | Lua 5.1 语法、局部变量预算、贴图哈希与安装包完整性审计 | ✅ |
| `tests/` | Lua 5.1 / LuaJIT 2.1 全量回归测试套件与类型夹具 | ✅ |
| `docs/` | 展示图 (`docs/images/`)、交接文档与版本复测记录 | ✅ |
| `AGENTS.md` | 多 Agent（反重力 / Codex / DSH）协同开发规范 | ✅ |
| `build/` | 构建生成的 `data/9ba626afa44a3aa3.patch_0*` | ❌（自动生成） |
| `outputs/` | 发行版 `.zip` 与宣传图 | ❌（构建产物） |
| `tools/lua-runtime/` | 本地自包含 `lupa`（Lua 5.1 + LuaJIT 2.1）测试运行时 | ❌（本地工具） |
| `archive/` | 历史 `work/` 与旧版输出归档（无损保留） | ❌（历史归档） |

## 常用开发命令（仓库根目录执行）

```powershell
# 1. 打包 patch 与发行版 ZIP（输出到 build/data/ 与 outputs/）
python scripts/build_mod.py --pack-only --zip

# 2. 静态审计（语法、200 局部变量预算、贴图与切片像素、ZIP 校验）
python scripts/audit.py

# 3. 运行全量 Lua 5.1 + LuaJIT 2.1 回归测试
python tests/run_tests.py

# 仅改代码快速跑单测（跳过 ZIP 校验）
python tests/run_tests.py --skip-zip
```
