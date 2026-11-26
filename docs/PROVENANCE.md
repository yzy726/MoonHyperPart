# 来源与许可

2026-11-26 终验前重查 GitHub（`hypergraph language:MoonBit`）和 Mooncakes 的 hypergraph、partition、hyperedge 检索。GitHub 返回本仓库；Mooncakes 的最近邻为 [moonbitstack/moongraph](https://mooncakes.io/docs/moonbitstack/moongraph)，其说明明确不建模超图。本次有限检索没有发现另一个同范围的 MoonBit 加权多层超图划分 API，不作为全球无重复保证。项目定位仍是原生超边、显式容量与原图独立验证。

终验固定语料见 `benchmarks/final-manifest.json`：七份自创 hMETIS 实例与三份未修改的 SuiteSparse HB 调查矩阵。真实数据的 CC-BY 4.0 许可、作者、引用与转换规则详见 `testdata/real/NOTICE.md`。原始文件及元数据完整保留；模型转换在运行时完成。另有三个自创规模夹具，均按 Apache-2.0 分发。

Mt-KaHyPar 终验黑盒对照使用官方 `mtkahypar==1.7.post1` wheel，许可证为 MIT；未引入其实现代码或测试夹具。实际对照结果和限制保存在单独记录中。

MoonHyperPart 的模型、解析器、验证器、构造器、FM 移动/交换、报告和 CLI 由本项目独立实现，许可证为仓库根目录的 Apache-2.0。

`testdata/*.hgr` 全部为本项目自创夹具，同样按 Apache-2.0 分发。它们覆盖多端带权边、严格平衡、装箱修复、断连、孤立顶点和单点边。文件 SHA-256、容量、种子及预算在 `benchmarks/manifest.json`。现有基准记录来自这些自创数据。

接口与格式语义参考 [Mt-KaHyPar 官方格式说明](https://github.com/kahypar/mt-kahypar/blob/master/mt-kahypar/io/docs/FileFormats.md) 及其 [目标函数说明](https://github.com/kahypar/mt-kahypar#supported-objective-functions)。FM 使用公开的针脚计数增益、顶点锁定和最佳前缀思想，并加入有预算的可行成对交换。

本模块仅依赖工具链内的 MoonBit core。core 的代码保留在工具链中，其版权和许可证由上游管理。Python 脚本使用标准库组织本地编译、文件测试、打包消费和进程测量。

注册表发布时应核实包名所有者、仓库 URL、版本状态、公开源码和实际发布结果，并保存与该版本对应的安装证据。当前仓库沿用模块名 Ag108/MoonHyperPart，Git 作者身份为 yzy726。
