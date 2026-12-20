# 简约战术 HUD（Minimal Tactical HUD）

《绝地潜兵 2》（Helldivers 2）MDL3 + Data Hub 极简战术 HUD 模组工程仓库。

## 目录结构

| 目录 / 文件 | 用途 | 是否纳入 Git |
|---|---|---|
| `src/` | 唯一最新 Lua 源码（19 个模块，`main.lua` 为入口） | ✅ |
| `assets/` | 模组图标 (`img/`) 与爆炸范围贴花 (`decal/`) 源图 | ✅ |
| `manifest.json` | 模组名称、版本号与打包清单 | ✅ |
| `scripts/build_mod.py` | 打包 `patch_0` 与发行版 `.zip` | ✅ |
| `scripts/audit.py` | Lua 5.1 语法、局部变量预算、贴图哈希与安装包完整性审计 | ✅ |
| `tests/` | Lua 5.1 / LuaJIT 2.1 全量回归测试套件与类型夹具 | ✅ |
| `docs/` | 交接文档与历史版本复测记录 | ✅ |
| `AGENTS.md` | 多 Agent（反重力 / Codex / DSH）协同开发规范 | ✅ |
| `build/` | 构建生成的 `data/9ba626afa44a3aa3.patch_0*` | ❌（自动生成） |
| `outputs/` | 发行版 `.zip` 与宣传图 | ❌（构建产物） |
| `tools/lua-runtime/` | 本地自包含 `lupa`（Lua 5.1 + LuaJIT 2.1）测试运行时 | ❌（本地工具） |
| `archive/` | 历史 `work/` 与旧版输出归档（无损保留） | ❌（历史归档） |

## 常用命令（仓库根目录执行）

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
