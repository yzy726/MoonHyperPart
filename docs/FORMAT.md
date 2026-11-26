# 文件格式

## 0.2 Matrix Market 与多路输出

`parse_matrix` / `--format matrix-market` 支持首行 `%%MatrixMarket matrix coordinate FIELD general`，FIELD 为 pattern、integer、real。首行必须在第一物理行；随后允许空白和整行 `%` 注释。维度行为正的行数、正的列数和非负存储坐标数，之后必须恰好给定数量的坐标记录，编号从 1 开始。pattern 为两字段，数值格式为三字段；实数字段接受符号、小数与 e/E 指数，整数可任意精度，因为数值不参与权重。NaN、Inf、无效数字、complex、array 和对称压缩格式明确拒绝。格式语义参考 [NIST Matrix Market](https://math.nist.gov/MatrixMarket/formats.html)。

列完整保留为单位权重顶点，非空行按原行顺序生成单位权重超边。每行坐标排序并去重；孤立列保留，空行不生成空超边。所有存储坐标（包括数值为零的记录）均参与结构，数值只检查语法而忽略。`MatrixInput` 和 JSON 的 `input` 提供一基原始 `source_rows`、`source_columns`、维度、存储数、去重数、空行数、field 与 `ignored_values`。原始数据文件不会被修改。

`parse_partition_k(text,n,k)` 要求恰好 n 行，ID 为单个规范十进制 `0`..`k-1`，k=2..8；支持 CRLF 和可选最后换行。`partition_text_k` 导出前从原图独立验证完整性、容量与非空性。`verify --parts K` 可导入任何工具按同一原始顶点顺序生成的文件。

新增多路/多层 CLI 参数启用 JSON schema 2；默认旧命令和 `partition` API 保持 schema 1。schema 2 包含 `objective`、精确十进制字符串 `objective_value`、cut-net、connectivity、每块权重与容量、分区顶点数、seed 和资源计数。`run.budget` 明确哪些 FM/构造预算按每层计算，匹配预算为所有层合计。`run.single_level_value` 是原图单层改进后的兜底目标；`initial_value` 是其构造目标。`coarse_failures` 记录粗图装箱尝试失败，不代表原图不可行。

## 0.1 hMETIS 与兼容输出

hMETIS 首行为 `m n [fmt]`。m 可为 0，n 至少为 1。格式编号与权重位置如下。

| fmt | 超边行 | 顶点权重行 |
|---|---|---|
| 省略、0、00 | 针脚列表 | 省略，默认 1 |
| 1、01 | 边权，随后是针脚列表 | 省略，默认 1 |
| 10 | 针脚列表 | 超边后每顶点一行正整数 |
| 11 | 边权，随后是针脚列表 | 超边后每顶点一行正整数 |

针脚编号从 1 开始。空格和制表符可分隔字段，接受 LF、CRLF、文件末尾无换行和整行 `%` 注释。前导空白后的 `%` 也视为整行注释。格式错误报告物理行号，内存构造错误的 line 为 0。

每条超边至少有一个针脚，重复或越界针脚、零/负权重、截断、额外记录、非十进制字段和溢出均报错。空边记录、行内注释和多约束扩展语法会被拒绝。孤立顶点、单点超边和零条超边可被保留。

分区文件为每个顶点一行 `0` 或 `1`，顶点顺序对应输入编号顺序。接受可选末尾换行。verify 复核行数、编号、非空性、容量及目标值。

JSON schema_version 为 1。`cut_net`、`connectivity`、`part_weights`、`capacities`、总顶点/边权及 `run.initial_cut` 使用十进制字符串。规模、分区顶点数、seed 和工作计数使用精确范围内的 JSON 数字。`max_to_average` 为用于展示的浮点比值。

CLI 成功时 stdout 输出一个 JSON 对象。错误对象包含 `status=error`、`code`、`line`、`message`。帮助命令输出文本。partition 的 `run` 对象记录种子、初始目标、预算和实际工作；inspect 与第三方 verify 不包含求解工作数据。

输出要求使用新路径。所有内容先在目标目录中创建 `.moonhyperpart.tmp` 临时文件，全部写完并同步后才发布目标文件名。发生 I/O 错误时清理本次拥有的临时文件和已发布文件。进程中断或掉电可能留下临时文件，也可能只发布了报告文件。重试前应核对已有输出状态。

四模式定义依据 [Mt-KaHyPar 的格式文档](https://github.com/kahypar/mt-kahypar/blob/master/mt-kahypar/io/docs/FileFormats.md)。
