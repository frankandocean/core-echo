# Core Echo · 熔核回响（Godot 4.7.2 原型）

俯视角肉鸽动作原型（Godot 4.7.2）。本文档记录当前可玩范围、操作、数值与已知限制；这是原型，不是完整游戏。

- **打起来爽**：伤害数字分档、溢出链、分级顿帧与震屏、15 连击清屏冲击环
- **一直变强**：局内升级三选一（12 张卡）、局外碎片祭坛（3 项永久升级 + `save.json`）
- **有目标感**：敌人随等级变强，每 4 波刷出一只精英，精英是每局的节奏高点

零外部音频资产；美术是 3 个生成模型（GLB）+ 3 张概念图 + 8 张黑底特效贴图，其余（地面网格、范围环、占位体）仍是引擎原语。
特效贴图全部加法混合、缺失自动回退，所以只拿代码也能跑。

---

## 怎么跑

需要 Godot 4.7.x 标准版（无需 .NET 版），本仓库不随附引擎。项目可以放在任意路径。

1. 让 `run.cmd` / `edit.cmd` 能找到引擎：设置环境变量 `GODOT_EXE` 指向本机的 Godot 4.7.x 可执行文件，或把 `godot4.exe` 加入 `PATH`。
2. 双击 `run.cmd` 运行，`edit.cmd` 打开编辑器（F5 运行）；也可以直接执行 `godot --path .` 或 `godot --editor --path .`。
3. 首次在新 clone 上不要直接跑 `--selftest`：先执行一次 `godot --headless --path . --import` 生成脚本类缓存（`verify.ps1` 会自动完成这一步）。

## 操作

| 按键 | 行为 |
|---|---|
| W A S D | 移动 |
| Shift | 冲刺（3.2× 速度 0.16s，冲刺全程 + 0.12s 无敌帧，冷却 1.2s） |
| 空格 / 鼠标左键 | 横扫（半径 `attack_range`，冷却 `attack_cd`） |
| 1 / 2 / 3 | 升级时选卡（也可点击卡牌） |
| TAB | 熔核祭坛：碎片购买永久升级 |
| 数字键（面板内） | 购买对应升级 |
| ESC | 关闭祭坛面板 |
| 1（死亡结算） | 重开一局 |

菜单打开时整棵树暂停：玩家、敌人、血条全部冻结（`Player` / `Enemy` 是 `PROCESS_MODE_PAUSABLE`，`main.gd` 才是 `ALWAYS`）。

## 玩法循环

**局内**

1. 击杀 → +1 经验（精英 +5），升级门槛 `6 + (等级-1)*4`
2. 升级 → 暂停并弹三选一；同名卡叠加，HUD 实时显示构筑层数
3. 敌人血量随等级上涨 `40 * (1 + 0.15*(Lv-1))`，保证成长有对手
4. 每 4 波生成一只**精英**：3.2 倍血量、接触伤害 9、5 点经验；击杀回满能量并回 12 HP，屏幕中央提示
5. 连击 ≥ 15 且冷却结束 → 清屏冲击环（`180 * power * clean_mult`，9 米内全体，强制顿帧 90ms）

**局外**

- 死亡结算：`碎片 = 击杀*2 + 最高连击*3 + 最大一击/250`，写 `save.json`
- 祭坛三项永久升级：熔核基座（起始伤害 +6%/级）、能量回路（能量上限 +8/级）、校准仪（暴击率 +3%/级）
- 价格 `基础价 × (1 + 当前等级)`：30 → 60 → 90 …（能量回路 25 起）

## 卡池（12 张）

| 名称 | 效果 | 稀有度 |
|---|---|---|
| 熔核加压 | 所有伤害 +30% | 普通 |
| 迅捷棱镜 | 攻击间隔 -18% | 普通 |
| 广域棱镜 | 横扫半径 +0.7 m | 普通 |
| 熔核外壳 | 生命上限 +25 并回复 25 | 普通 |
| 暴击校准 | 暴击率 +8% | 稀有 |
| 过载弹头 | 暴击倍率 +0.6 | 稀有 |
| 溢出共振 | 溢出跳数 +1 | 稀有 |
| 相位引擎 | 冲刺冷却 -30%，冲刺回能 +8 | 稀有 |
| 链式共振 | 溢出传导比例 +15% | 稀有 |
| 能量虹吸 | 回能 +30%，击杀回能 +2 | 传说 |
| 处决协议 | 对 30% 血以下敌人伤害 +60% | 传说 |
| 清场协议 | 清屏伤害 +50%，冷却 -2s | 传说 |

抽卡：普通 55% / 稀有 27% / 传说 18%；**每 5 级保底一张传说**（`Upgrades.draw(rng, 3, level % 5 == 0)`）。

## 核心数值

| 常量 | 值 | 含义 |
|---|---|---|
| `BASE_DAMAGE` | 24.0 | 基础单次伤害 |
| `BASE_HP` | 100.0 | 玩家生命 |
| `BASE_ENERGY` | 60.0 | 能量上限（祭坛可加） |
| `HIT_RADIUS` | 3.6 | 横扫初始半径 |
| `OVERFLOW_RADIUS` | 8.0 | 溢出链传导半径 |
| `OVERFLOW_TARGETS` | 9 | 每次溢出最多命中目标数 |
| `OVERFLOW_COST` | 10.0 | 每次溢出传导消耗能量 |
| `CLEAN_COMBO` | 15 | 触发清屏的连击阈值 |
| `COMBO_WINDOW` | 1.6 s | 连击保持窗口 |
| `SPAWN_INTERVAL` | 3.0 s | 刷怪间隔（每 4 波出精英） |
| `MAX_ENEMIES` | 48 | 场上敌人上限 |

伤害：`BASE_DAMAGE × power × damage_mult × 祭坛倍率 × (暴击 ? crit_mult : 1) × (残血处决 1.6)`，
`power = min(6.0, 1 + 击杀数 × 0.05)`。
溢出：`jump = 溢出伤害 × overflow_ratio(0.5) × 0.7^(hop-1)`，最多 3 跳（卡牌可加）。
玩家受击：0.3s 无敌帧；冲刺期间额外无敌。敌人接触伤害 4（精英 9）/ 1.2s。

## 代码结构

```
core-echo/
├─ project.godot          # Forward+ / 1280x720 / MSAA 2x
├─ scenes/main.tscn       # 唯一场景，根节点挂 main.gd
├─ scripts/
│  ├─ main.gd             # 世界、战斗、溢出、清屏、刷怪与精英、成长、结算、相机、HUD、自测/截图模式
│  ├─ player.gd           # 移动、冲刺与无敌帧、横扫、挥棒 Tween、棱镜武器挂点
│  ├─ enemy.gd            # 追击、接触伤害、击退、受击闪白、精英化、死亡拉伸、模型/占位体切换
│  ├─ models.gd           # 加载 GLB 资产：定向、归一尺寸、落地、材质暖化（缺资产返回 null）
│  ├─ fx.gd               # 伤害数字 / 火花 / 冲击环 / 溢出连线
│  ├─ upgrades.gd         # 卡池与抽卡（含 5 级保底传说）
│  ├─ progress.gd         # 存档（原子写）、碎片、永久升级
│  ├─ choice_ui.gd        # 升级三选一面板（可挂概念图背景）
│  └─ menu_ui.gd          # 通用弹窗（结算 / 祭坛，可挂概念图背景）
├─ assets/
│  ├─ models/             # blade.glb / grunt.glb / elite.glb（减面 + 1024 贴图）
│  ├─ art/                # bg_market / bg_corridor / bg_overload（概念图，做弹窗背景）
│  └─ fx/                 # 8 张黑底特效贴图（火花/环/连线/碎裂/裂纹/残影/噪点/熔池）
├─ verify.ps1             # 一键验证（导入 + 自测 + 存档 + 窗口启动 + 存档未污染）
├─ run.cmd / edit.cmd     # 从 GODOT_EXE 或 PATH 解析 Godot 后启动项目
└─ save.json              # 首次死亡结算后生成
```

## 美术资产

来源：腾讯混元 3D 生成 + 概念图生成。处理后的资产已随仓库入库；原始设计与中间文件不在仓库内。
模型原始面数与体积无法直接用：三个 500k 面模型先减面到 30k–55k，贴图统一压到 1024，再复制进工程：

| 资产 | 原始 | 入工程后 | 用途 | 接入点 |
| --- | --- | --- | --- | --- |
| 熔核棱镜（主武器） | 500k 面 / 53MB | 6.3MB，30k 面 | 玩家武器 | `player.gd:97` `Models.build("blade")` |
| 灰烬爬虫（炮灰） | 4.5k 面 / 12.7MB | 2.0MB，4.5k 面 | 普通敌人 | `enemy.gd:60` `Models.build("grunt")` |
| 熔炉壁垒（精英） | 500k 面 / 60.9MB | 7.1MB，55k 面 | 精英敌人 | `enemy.gd:60` + `enemy.gd:150` `make_elite()` 重建为精英模型 |
| 04/05/07 概念图 | 1024×1536 PNG | 原样 2.5MB | 升级 / 祭坛 / 结算弹窗背景 | `main.gd:20-22` → `main.gd:577` / `main.gd:668` / `main.gd:695` |
| 8 张特效贴图 | 1024² PNG（黑底） | 原样 8.5MB | 火花/冲击环/连线/碎裂/残影/裂纹/噪点 | `assets/fx/` → `fx.gd`（见下表） |

特效贴图是黑底 PNG，全部以**加法混合**叠加（黑像素即透明），缺失时 `fx.gd` 自动回退到旧的原语：

| 文件 | 用途 | 接入点 |
| --- | --- | --- |
| `fx_spark.png` | 每次命中的火花 | `fx.gd` `spark()` |
| `fx_ring.png` | 清屏 / 精英死亡的冲击环（双层：内快外慢） | `fx.gd` `ring()`，`main.gd:404` / `main.gd:392` |
| `fx_beam.png` | 溢出伤害的连线（贴地流光条） | `fx.gd` `link()`，`main.gd:372` |
| `fx_shard_4x4.png` | 敌人死亡碎裂（4×4 逐帧） | `fx.gd` `shards()`，`main.gd:386` |
| `decal_crack.png` | 死亡留在地面的裂纹 | `fx.gd` `decal()`，`main.gd:387` |
| `fx_dash_ghost.png` | 冲刺残影 | `fx.gd` `ghost()`，`player.gd:151` |
| `post_grain.png` | 重击/清屏的全屏噪点闪光 | `fx.gd` `grain()`，`main.gd:405` |
| `env_magma_flow.png` | **未接入**：需要熔池地面，当前场景没有 | — |

未接入（原因见文末待确认项）：余温织者（做完减面但游戏还没有远程敌人，接入等于新增一套 AI）、
熔核之母 / 回声碑 / 可燃矿脉 / 回响护腕（生成失败，工程里根本没有文件）、全部音效（无音频资产）。

资产管线（一次性，产物已入库，重跑需要 npm 网络）：

```bash
npx --yes @gltf-transform/cli@4.5.1 simplify in.glb out.glb --ratio 0.06 --error 0.001
npx --yes @gltf-transform/cli@4.5.1 resize   out.glb out2.glb --width 1024 --height 1024
```

运行时处理（`models.gd`）：按目标高度/宽度归一化后居中落地；`warm_up()` 复制材质并
把 metallic 压到 ≤0.12、roughness 提到 ≥0.6——生成资产是全金属 PBR，而本场景没有反射探针，
不压金属度会渲染成近黑的塑料块。资产缺失时 `build()` 返回 `null`，敌人自动回退到占位方块。

概念图另有一套 7 张（角色/场景设定），当前只用了 3 张做弹窗背景，其余留在原始目录。
资产许可需确认：生成图/模型的商用与改编条款以腾讯混元 3D 的当前协议为准，交付前请复核。


## 验证

需要 Godot 4.7.x。先设置 `GODOT_EXE`，或把 `godot4.exe` 加入 `PATH`；脚本会从自身位置解析项目根目录，并在测试前备份、测试后恢复已有的 `save.json`。

一键（推荐）：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify.ps1
# 机器没有图形界面时，只跑导入 + 两个 headless 自测 + 错误扫描：
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify.ps1 -SkipWindowed
```

逐步：

```powershell
$G = $env:GODOT_EXE   # 或本机 Godot 4.7.x 可执行文件的完整路径

# 0) 新 clone 首次运行：生成 .godot 脚本类缓存
& $G --headless --path . --import

# 1) 战斗与系统自测（依赖实时物理帧的冒烟测试；kills 等数值每次略有浮动，只看 PASS/FAIL）
& $G --headless --path . -- --selftest
# > SELFTEST kills=27 best_combo=19 best_damage=315 power=2.35 level=4 owned=3
#            overflow=16 sweeps=1 dash=true elite=true deck=true pause=true
# > SELFTEST PASS

# 2) 存档自测（购买→写盘→重载→涨价→买不起）
& $G --headless --path . -- --testmeta
# > METATEST buy=true state=true reload=true cost=true broke=true
# > METATEST PASS

# 3) 窗口模式启动（抓启动崩溃）
& $G --path . --quit-after 180   # 退出码 0

# 4) 截图（需要窗口）
& $G --path . -- --shot    # 战斗（含范围环、精英、提示）
& $G --path . -- --cards   # 升级三选一
& $G --path . -- --meta    # 熔核祭坛
& $G --path . -- --death   # 死亡结算
& $G --path . -- --gallery # 资产陈列（真人视角看模型与武器）
& $G --path . -- --fx      # 特效陈列（环/碎裂/裂纹/火花/连线同屏）
```

自测断言覆盖：有击杀、连击成立、升级与选卡生效、**溢出链真的传导**、**清屏真的触发**、
**冲刺无敌真的挡伤害**、**精英属性正确**、**卡池 12 张且保底给传说**、**暂停时敌人不移动**。
测试全程不写 `save.json`（`_on_death` 与自测路径都跳过存档）。

截图（WSL / Git Bash 下运行 `docs/capture_shots.sh`，通过 `GODOT_EXE` 指向 Godot 4，或让 `godot4` / `godot` 在 `PATH` 中；需有图形显示环境。一次跑完，输出到 `docs/screens/`）：

| 文件 | 内容 |
| --- | --- |
| `docs/screens/gallery.png` | 资产陈列：熔核棱镜 / 灰烬爬虫 / 熔炉壁垒（真人视角，检查朝向与比例） |
| `docs/screens/fx.png` | 特效陈列：冲击环、碎裂帧、地裂、火花、连线、伤害数字三档 |
| `docs/screens/combat.png` | 战斗：爬虫围攻、范围环、溢出连线、精英登场提示 |
| `docs/screens/cards.png` | 升级三选一（概念图背景 + 暗幕） |
| `docs/screens/meta.png` | 熔核祭坛（永久升级） |
| `docs/screens/death.png` | 死亡结算与碎片入账 |

## 已知限制 / 下一步

- 玩家仍是占位体（没有「回响者」模型，目前是深色躯干 + 头部 + 熔核球），武器已换成熔核棱镜模型
- 敌人没有远程单位、没有 Boss（余温织者模型已备好，但要先设计远程 AI 和弹幕）
- 没有动画（模型是静态网格，受击/挥击只有 Tween 缩放与材质闪白）
- 伤害公式尚未拆成设计文档的 `B×W×K×S×C×P` 六个独立乘区
- 没有音效（资产包完全没给音频；是否允许程序化合成待确认）
- 没有地图/房间推进，敌人无限刷；下一步优先做「层推进 + Boss」和「受击/攻击动画反馈」
