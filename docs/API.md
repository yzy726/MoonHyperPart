# 0.2 公共接口与兼容策略

0.2.0 对应多层、多路、双目标和真实数据验证的终验范围。当前注册表暂不支持 1.0.0，因此使用 0.2.0；该版本号选择不省略终验功能。

| 场景 | 入口 | 约定 |
|---|---|---|
| 内存超图 | `build` | 正整数权重；自有防御性副本 |
| hMETIS | `parse` | 四种权重模式；外部一基针脚 |
| Matrix Market | `parse_matrix` | 列为顶点、非空行为超边；保留映射 |
| 原二路算法 | `partition` / `Options` | 0.1 签名、Metrics 元组和行为保留 |
| 多路多层 | `partition_k` / `KOptions` / `MultilevelOptions` | 容量数组决定 k；目标显式选择 |
| 独立复核 | `verify_k` / `KMetrics` | 从原图重算，非空且满足容量 |
| 分区文件 | `parse_partition_k` / `partition_text_k` | 每顶点一行零基 ID；导出前复核 |
| 精确报告 | `k_result_json` / `k_metrics_json` | schema 2，所有整数权重/目标用字符串 |

`Objective::CutNet` 与 `Objective::Connectivity` 为两个独立优化目标。`KMetrics.value(objective)` 读取对应数值。`MultiResult` 保存所选目标、实际选项、原图最终指标、单层兜底目标、多层与改进工作量。

错误继续使用 `Result`：输入错误为 `InputError(code,line,message)`；求解错误为 `SolveError(kind,message)`。`options` 表示非法参数，`impossible` 只表示已失败的必要条件，`search_exhausted` 只表示有界构造未找到解，`overflow` 表示无法安全表示搜索期间全部报告指标，`validation` 表示给定分区无效，`internal` 表示缓存/投影与独立验证不一致。成功结果始终完整可行；局部改进触及预算时可返回已验证的完整解并标记 `budget_limited`。

所有原二路入口继续可用。CLI 只有显式使用多路、目标、格式或多层参数时才启用新路径与 schema 2，默认旧命令仍输出 schema 1。不存在以新数组替代旧 Metrics 元组的隐式破坏。

接口快照保存在各包 `pkg.generated.mbti`。CI 生成并比较接口文件；干净包消费端同时运行 0.1 和 0.2 用法。维护时新增能力优先使用可选参数/新增入口，避免修改已有字段和错误含义；需要不兼容变更时在 CHANGELOG 和迁移文档中明确版本与替代写法，不静默改变输出 schema。

核心支持 native、JS、wasm-gc；文件 CLI 为 native。图索引方法要求有效编号。结果赋值和元数据数组可由调用者修改，修改后应重新验证。最小可运行消费端见 `examples/cli_consumer` 和 `examples/final_consumer`。
