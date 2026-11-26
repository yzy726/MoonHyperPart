# 可复现基准与已知差距

终验清单 `benchmarks/final-manifest.json` 在测量前提交（`53ebbdd`），固定十份质量实例、两个目标、seeds 1/726/2026、精确整数容量和预算。七份实例为自创 Apache-2.0 数据，三份为原始 CC-BY 4.0 SuiteSparse HB 调查矩阵。原始哈希、来源与许可见清单及 `testdata/real/NOTICE.md`。

## 构造基线与规模测量

基线按权重降序、ID 升序做一个确定性平衡构造起点；保留相同修复预算，关闭 FM 和多层。求解使用八起点、每层八轮 FM、10000 移动、10000 交换候选、200000 单点候选，最多十二层、全层 1000000 匹配访问。失败的基线单列，不计胜出。

`final-windows.json` 为 Windows native release 实测，`final-linux.json` 为 Linux native release 独立复跑。每次成功结果同时经过 CLI 原图验证和 Python 独立结构/目标扫描。两平台十份实例均不劣于基线，七份至少一个相同条件运行严格改善，基线失败为零。这里按实例汇总，非 60 个独立数据集。

Windows 三档规模包含两目标、三 seed，每档六次全部可行。耗时为进程启动、解码、求解、报告输出总墙钟时间；独立验证不计入。表中是六次运行的范围，内存为观测到的最大峰值工作集。

| 顶点 | 超边 | 针脚 | 墙钟毫秒范围 | 最大工作集 MiB |
|---:|---:|---:|---:|---:|
| 100 | 39 | 138 | 50.010–68.596 | 7.629 |
| 1000 | 399 | 1398 | 51.980–69.958 | 7.734 |
| 10000 | 3999 | 13998 | 116.367–180.336 | 8.945 |

100 和 1000 顶点夹具的粗图装箱失败，返回单层合法兜底解，目标质量因此较弱；10000 顶点夹具粗图求解成功。规模增加时质量或时间不必单调，这些记录不构成工业输入上的性能保证。Windows 使用 `GetProcessMemoryInfo.PeakWorkingSetSize` 观测，Linux 使用 GNU time 的最大 RSS；二者口径分别记录，不跨平台直接排名。机器、工具链、预算、输入及可执行文件哈希均在原始 JSON 中。

## Mt-KaHyPar 黑盒对照

正式结果来自 [Linux 工作流](https://github.com/yzy726/MoonHyperPart/actions/runs/45769056024)，源码提交 `77972d6`。`reference-linux.json` 记录 60 个成功、可比运行；MoonHyperPart 与官方 `mtkahypar==1.7.post1` wheel 使用同一台机器、一个算法线程、相同输入结构/权重、同一目标和同一整数容量。外部 Context 的 individual maximum block weights 查询值逐项断言等于清单，分区由 Python 和 MoonHyperPart 独立复核。wheel 元数据为 1.7.post1，模块自身版本字符串为 `dev`，两者如实保留。

三个 seed 的目标范围如下。它们不是最优解证明，也没有“必须超越成熟工具”的结论。

| 实例 | Moon cut-net | Mt cut-net | Moon connectivity | Mt connectivity |
|---|---:|---:|---:|---:|
| tiny_optimum | 1 | 1 | 1 | 1 |
| weighted_balance | 0 | 0 | 0 | 0 |
| repair_budget | 0 | 0 | 0 | 0 |
| clustered12 | 1 | 1 | 1 | 1 |
| disconnected8 | 0–2 | 0 | 0–2 | 0 |
| isolated6 | 0 | 0 | 0 | 0 |
| four_way | 1 | 1 | 3 | 3 |
| ash219 | 31–41 | 32–33 | 31–41 | 32–33 |
| ash331 | 39 | 39 | 39 | 39 |
| ash608 | 92–113 | 61 | 92–113 | 61 |

逐运行比较：44 次目标相等，14 次 MoonHyperPart 较高，2 次较低。ash608 的差距仍明显，说明当前有界扫描和收缩策略存在质量限制。三份真实矩阵来自同一小型调查家族，行通常是二针脚，所以在这些实际样本上两种目标相等；高阶多端目标差异由四路合成样本和独立穷举测试覆盖。

以下选取真实矩阵 cut-net 的三个 seed，列出墙钟时间中位数和最大 RSS。完整每次时间、内存与外部纯求解计时见 JSON。外部墙钟和 RSS 包含 Python 解释器、wheel 初始化与模型构造，而 MoonHyperPart 为原生 CLI；这些数字体现当前使用入口的成本，不能据此声称算法本身的速度倍数或内存优势。

| 实例 | Moon 墙钟中位数 ms | Mt Python 墙钟中位数 ms | Moon 最大 RSS MiB | Mt 最大 RSS MiB |
|---|---:|---:|---:|---:|
| ash219 | 7.844 | 132.795 | 2.781 | 59.895 |
| ash331 | 18.607 | 139.305 | 3.020 | 59.867 |
| ash608 | 11.948 | 143.964 | 2.996 | 60.125 |

Windows 官方 wheel 在本机 Python 3.12/3.13 上能够算出分区，但进程结束阶段返回异常退出码；那些试跑未纳入成功对照。正式比较使用 Linux 的正常退出运行。Mt 使用 DEFAULT 预设，未针对本项目调参；工具配置不同于“相同运行预算”，只对齐问题定义、容量及线程，分别完整记录各自预算/预设。

## 重跑

```sh
python scripts/fetch_real.py
moon build cmd/main --target native --release --deny-warn
python scripts/benchmark_final.py --exe _build/native/release/build/cmd/main/main.exe --output _build/final.json
python -m pip install mtkahypar==1.7.post1
python scripts/reference.py --exe _build/native/release/build/cmd/main/main.exe --moon-results _build/final.json --output _build/reference.json
```

外部对照建议 Linux/Python 3.12。可通过 GitHub 的 `External benchmark` 手动工作流复跑并下载原始产物。普通 CI 跑完整十实例的单 seed、双目标快速子集，不强制每次安装外部工具。

初验六实例、两个 seed 的历史结果保留在 `benchmarks/manifest.json` 与 `results-windows.json`，不与终验混为同一实验。所有记录报告实际结果；未运行的硬件、后端或数据范围不作验证通过声明。
