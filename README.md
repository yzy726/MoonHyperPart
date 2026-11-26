# MoonHyperPart

MoonBit 加权超图划分库，支持 k=2..8、多层收缩与投影，以及分别优化 cut-net 和 connectivity 的有界 FM。提供 hMETIS、Matrix Market 结构适配、native CLI 和读取原始数据的独立验证器。

核心库支持 native、JS、wasm-gc，文件 CLI 使用 native。模块名为 `Ag108/MoonHyperPart`，终验版本为 **0.2.0**，保留 0.1 二路 API。版本号使用 0.2.0 是因为 [当前 Mooncakes 规则](https://docs.moonbitlang.com/en/latest/toolchain/moon/module.html) 暂不接受 1.0.0 及以上版本；功能范围对应多层、多路与真实数据终验。项目仓库：[yzy726/MoonHyperPart](https://github.com/yzy726/MoonHyperPart)。

## 环境与运行

本地验证使用 moon 0.1.20261104 / moonc v0.10.20，Linux CI 使用 moon 0.1.20261119 / moonc v0.10.22；另需 Node.js 和 Python 3。项目仅依赖随工具链提供的 MoonBit core。native CLI 使用 core 的实验性 async 文件接口。

`README.md` 随 GitHub 源码提交，`README.mbt.md` 用于 Mooncakes 打包。首次检出后先运行准备脚本，它仅在后者缺失时从 `README.md` 创建副本。

```sh
python scripts/prepare_package.py
moon version --all
moon test --target native --deny-warn
moon run cmd/main --target native -- --help
moon run cmd/main --target native -- inspect testdata/tiny_optimum.hgr
moon run cmd/main --target native -- partition testdata/tiny_optimum.hgr --output tiny.part --report tiny.json --capacities 3,3 --starts 1
moon run cmd/main --target native -- verify testdata/tiny_optimum.hgr tiny.part --capacities 3,3
```

`tiny.part`、`tiny.json` 须使用尚不存在的路径。此例的初始 cut-net 为 21，FM 后为 1，两个分区权重均为 3。报告中的权重、容量、目标值均为十进制字符串，以完整保留 Int64 精度。

## 库调用

其他项目在 `moon.pkg` 中导入 `"Ag108/MoonHyperPart"`。独立项目见 `examples/cli_consumer`。以下示例随 `moon test` 编译运行。

```sh
moon add Ag108/MoonHyperPart@0.2.0
python scripts/consumer.py --registry
python scripts/consumer.py --registry --final
```

```mbt check
///|
test "usage/public weighted bipartition" {
  let graph = @MoonHyperPart.build(
    [1L, 1L, 1L, 1L, 1L, 1L],
    [[0, 1, 2], [3, 4, 5], [2, 3]],
    [10L, 10L, 1L],
  ).unwrap()
  let options : @MoonHyperPart.Options = {
    ..@MoonHyperPart.Options::default(),
    starts: 1,
  }
  let result = @MoonHyperPart.partition(graph, [3L, 3L], options~).unwrap()
  assert_eq(result.metrics.cut_net, 1L)
  let checked = @MoonHyperPart.verify(graph, result.assignment, [3L, 3L]).unwrap()
  assert_eq(checked.part_weights, (3L, 3L))
}
```

`build` 拥有输入的防御性副本。图的内部数组保持隐藏。访问某个顶点、超边或针脚的索引方法要求调用者提供有效编号。求解返回 `Result`，成功时覆盖所有顶点，两个分区均非空且满足显式容量。

多路入口使用容量数组确定 k，每块均须非空。所选目标保存在结果中，两个指标都从原始图重算。下面的同一赋值有 cut-net=1、connectivity=3。

```mbt check
///|
test "usage/public multilevel connectivity" {
  let graph = @MoonHyperPart.parse(
    "5 12 1\n10 1 2 3\n10 4 5 6\n10 7 8 9\n10 10 11 12\n1 3 4 7 10\n",
  ).unwrap()
  let result = @MoonHyperPart.partition_k(
    graph,
    [3L, 3L, 3L, 3L],
    objective=@MoonHyperPart.Objective::Connectivity,
  ).unwrap()
  assert_eq(result.metrics.cut_net, 1L)
  assert_eq(result.metrics.connectivity, 3L)
  let checked = @MoonHyperPart.verify_k(graph, result.assignment, [
    3L, 3L, 3L, 3L,
  ]).unwrap()
  assert_eq(checked.part_weights, [3L, 3L, 3L, 3L])
}
```

`KOptions` 控制每层构造与 FM，`MultilevelOptions` 控制层数和匹配访问。`partition_k` 返回 `MultiResult`，`k_result_json` 输出 schema 2；原来的 `partition` / `Metrics` / schema 1 保持兼容。迁移与接口约定见 [API](docs/API.md)。

```sh
moon run cmd/main --target native -- partition testdata/four_way.hgr --parts 4 --objective connectivity --capacities 3,3,3,3 --output four.part --report four.json
moon run cmd/main --target native -- verify testdata/four_way.hgr four.part --parts 4 --objective connectivity --capacities 3,3,3,3
moon run cmd/main --target native -- inspect testdata/real/ash219.mtx --format matrix-market
moon run cmd/main --target native -- partition testdata/real/ash219.mtx --format matrix-market --parts 4 --output matrix.part
```

`--parts`、`--objective`、`--format` 或任一多层选项启用新求解路径与 schema 2。未使用这些选项时，CLI 保持 0.1 二路行为。Matrix Market 支持 coordinate 的 pattern/integer/real **general** 格式，列对应顶点，非空行对应超边；重复坐标去重，孤立列保留，数值字段（含显式零）只校验语法而不参与权重。对称压缩和 complex/array 格式明确拒绝。

## 格式、容量与预算

支持 hMETIS 的无权、超边权、顶点权、双权四种模式。文件针脚从 1 开始，内存编号从 0 开始。允许孤立顶点、单点超边和零条超边。格式错误带物理行号。

CLI 默认 `--imbalance 0.030`，按 `ceil(total * (1000 + 30) / 2000)` 计算统一整数容量。容差接受 0 到 1、最多三位小数。也可使用 `--capacities C0,C1`。报告展示实际分区权重和最大分区权重与平均权重之比。

默认构造参数为 seed 726、8 个起点、100000 个修复搜索节点。默认 FM 预算为 8 轮、10000 次顶点移动、10000 次成对候选和 200000 次单点候选扫描。CLI 支持 `--seed`、`--starts`、`--search-nodes`、`--passes`、`--moves`、`--swap-trials`、`--candidates`。

默认资源上限为 100000 个顶点、100000 条超边、1000000 个针脚、16 MiB UTF-8 文本。CLI 的四个 `--max-*` 选项可收紧这些上限。输入累计权重必须能用正 Int64 表示。多路容量为 `ceil(total * (1000 + q) / (1000 * k))`，也可给 k 个非均匀容量；多层默认 12 层、最小 8 个粗顶点、总匹配访问 1000000 次。FM 预算按每层计算。为保证两个报告指标和搜索中间值可表示，求解器会保守检查潜在 connectivity 上界，超界返回 `overflow`。

| 退出码 | 含义 |
|---|---|
| 0 | 成功，partition/verify 已独立验证 |
| 2 | 参数、格式、权重、UTF-8 或输入资源错误 |
| 3 | 可证明的必要条件失败，或预算内未找到可行划分，具体看 code |
| 4 | 外部分区验证失败 |
| 5 | 文件 I/O 或输出路径错误 |
| 6 | 内部一致性检查失败 |

`impossible` 用于重顶点、总容量不足和顶点不足等可证明情形。`search_exhausted` 表示本次有界构造未找到解。FM 预算耗尽时可以返回已验证的完整解，并在报告中标出 `budget_limited`。

## 十个示例与本地安装验证

```sh
python scripts/examples.py tiny_optimum
python scripts/examples.py weighted_balance
python scripts/examples.py hmetis_roundtrip
python scripts/examples.py bad_input_and_budget
python scripts/examples.py cli_consumer
python scripts/examples.py multilevel_two_way
python scripts/examples.py four_way_cut
python scripts/examples.py four_way_connectivity
python scripts/examples.py matrix_to_hypergraph
python scripts/examples.py external_partition_verify
python scripts/examples.py all
```

`cli_consumer` 会打包当前模块，在干净临时工作区分别验证旧二路 API 和新多路 API，并在 native、JS、wasm-gc 上核对分区和报告，同时与 CLI 比对。矩阵示例使用 CC-BY 4.0 的真实 SuiteSparse 数据；外部验证示例会导入独立写出的分区并拒绝错误文件。

## 基准与限制

固定清单、seed、容量、预算及 SHA-256 在 `benchmarks/manifest.json`。Windows 的实际运行记录位于 `benchmarks/results-windows.json`，包含工具链、CPU、进程耗时及采样到的峰值工作集。计时覆盖进程启动和文件 I/O。

```sh
moon run cmd/main --target native --build-only
python scripts/benchmark.py --exe _build/native/debug/build/cmd/main/main.exe --output _build/benchmark.json
```

六份自创可再分发样本、两个 seed 共 12 次运行均满足容量且不劣于相同容量下的确定性初始解。其中四次严格改善，12 顶点样本由 43 降到 1。单起点基线的排序固定，因此这里两个 seed 的结果相同。8 顶点断连样本保持 2，说明该启发式仍可能停在较差解。

终验清单为 `benchmarks/final-manifest.json`：十份实例含三份 SuiteSparse 真实矩阵，两个目标、三个 seed。Windows release 实测 60 次质量运行全部可行；10/10 实例不劣于相同容量下的确定性构造基线，7/10 至少一次严格改善，基线失败项为零。另有 100、1000、10000 顶点的 18 次真实时间和峰值工作集测量，保存在 `benchmarks/final-windows.json`。这是固定小语料的结果；不是对任意输入的质量或吞吐保证。

```sh
moon build cmd/main --target native --release --deny-warn
python scripts/benchmark_final.py --exe _build/native/release/build/cmd/main/main.exe --output _build/final.json
```

算法使用有界候选扫描，仍会停在局部最优。粗图装箱失败时保留单层合法解；原图构造搜索耗尽时返回明确失败。真实矩阵为同一调查家族，范围有限；固定顶点、分布式和实时更新未实现。Mt-KaHyPar 对照与测量口径见 [BENCHMARKS](docs/BENCHMARKS.md)。

## 开发检查与文档

```sh
moon fmt --check
moon check --target native --deny-warn
moon test --target native --deny-warn
moon check --target js --deny-warn
moon test --target js --deny-warn
moon check --target wasm-gc --deny-warn
moon test --target wasm-gc --deny-warn
moon info
moon fmt
```

接口基线随 `pkg.generated.mbti` 提交，0.2 保留 0.1 入口并通过消费端回归。后续变更策略见 [API](docs/API.md)。算法与复杂度见 [ALGORITHM](docs/ALGORITHM.md)，输入与输出见 [FORMAT](docs/FORMAT.md)，容量与指标见 [METRICS](docs/METRICS.md)，来源见 [PROVENANCE](docs/PROVENANCE.md)。输入边界见 [SECURITY](SECURITY.md)，AI 辅助范围见 [AI_USAGE](AI_USAGE.md)。代码与自创数据为 Apache-2.0，三份真实矩阵为 CC-BY 4.0，详见其 [NOTICE](testdata/real/NOTICE.md)。
