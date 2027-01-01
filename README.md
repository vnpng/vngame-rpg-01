# 锈躯荒原

**Rustbody: Wasteland** · Godot 4.6 · GDScript · 2D 俯视角 RPG

> 失去手臂，不等于失去明天。

七部位独立生命值、全身可替换的荒原小队生存 RPG。在 4 个区域组成的开放地图中招募同伴、肢解敌人、拾取断肢、装配义体，攻入装配医院击败监工，夺回中枢芯核。

---

## 平台与启动

| 平台 | 文件 | 启动方式 |
|------|------|----------|
| **Linux** | 源工程 + `启动游戏-Linux.sh` | `./启动游戏-Linux.sh` 或 `godot --path .` |
| **Windows** | 源工程 + `启动游戏-Windows.bat` | 双击 `.bat`，需安装 Godot 4.6 或放入 `godot.exe` |
| **macOS** | 源工程 + `启动游戏-macOS.command` | 双击 `.command`（首次需 右键→打开），需安装 Godot 4.6 |

**推荐方式**：在 [godotengine.org/download](https://godotengine.org/download) 下载 Godot 4.6 标准版（非 .NET），打开后将本文件夹拖入项目管理器，点击“运行”即可。

---

## 操作速查

- **鼠标**：点地移动，点敌人追击，点远处物品/NPC 自动走过去互动
- **WASD**：直接操控当前角色
- **1 / 2 / 3**：切换外出队员
- **Space**：战术暂停 · **- / =**：速度 0 / 1 / 2 / 3
- **E** 互动 · **B** 装配台 · **M** 地图 · **Q** 脉冲 · **H** 急救 · **F** 搬运
- **R** 换弹 · **Z** 潜行 · **V** 驻守 · **C** 自由镜头 · **Esc** 暂停菜单
- **F5 / F9**：快速存 / 读档

完整操作与机制手册可在游戏内标题画面点击“操作与机制手册”查看。

---

## 目录结构

```
锈躯荒原/
├── project.godot              # Godot 项目配置
├── export_presets.cfg         # Win/Mac/Linux 导出预设
├── scenes/                    # 主场景与角色场景
├── scripts/
│   ├── core/                  # 纯逻辑：身体、背包、属性、战斗、医疗、存档、任务
│   ├── actors/                # UnitActor、AIBrain、UnitVisual
│   ├── world/                 # GameWorld、WorldNavigator、WorldCanvas
│   ├── ui/                    # 主题、HUD、弹窗、小地图、身体图
│   ├── autoload/              # GameState、AudioManager
│   └── main.gd                # 主控制器
├── data/*.json                # 平衡数值与数据表（由 tools/生成游戏数据.py 生成）
├── assets/
│   ├── audio/                 # Kenney CC0 + 自制 OGG
│   ├── textures/              # Kenney CC0 贴图
│   ├── fonts/                 # Noto Sans CJK (OFL)
│   └── licenses/              # 所有第三方许可
├── tests/                     # 63 个 GUT 测试
├── tools/                     # 数据生成、素材整理、音乐合成
└── docs/                      # 策划案、技术规范、数据格式、实施计划、测试清单
```

---

## 开发与测试

```bash
# 重新生成数据表
python3 tools/生成游戏数据.py

# 整理 Kenney CC0 素材到 assets/
python3 tools/整理开源素材.py

# 合成音乐与音效
python3 tools/合成音乐与提示音.py

# 运行全部测试（Godot 4.6 + GUT 9.6.1）
godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir=res://tests -ginclude_subdirs -gexit
```

**当前测试状态**：63 个测试，2262+ 个断言，零脚本错误，lint 通过。

---

## 许可

- 本项目原创代码：**MIT**
- 本项目原创美术与音频：**CC0 1.0**（公共领域）
- 第三方资源：见 `assets/licenses/` 下各文件（Kenney CC0、Godot MIT、GUT MIT、Noto OFL）

完整清单见 `docs/开源与素材来源.md`。
