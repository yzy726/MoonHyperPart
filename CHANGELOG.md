# Changelog

## 0.2.0 — 2026-11-26

- 完成终验功能范围：k=2..8、非均匀整数容量、非空分区、分别优化 cut-net/connectivity 的 FM 与交换。
- 加入受预算限制的共享超边匹配收缩、超边去重、完整投影、逐层复核和单层合法解兜底。
- 支持 Matrix Market coordinate pattern/integer/real general，保留原始行列映射与结构转换元数据。
- 提供兼容的 `partition_k`、`verify_k`、schema 2 报告与多路 native CLI；保留 0.1 API、默认 CLI 行为和 schema 1。
- 累计十个可运行示例，新旧 API 三后端打包消费端，至少 166 个确定性测试与输入边界回归。
- 预登记十份实例（含三份 CC-BY 4.0 真实矩阵）、双目标和三 seed；记录 60 次质量、18 次规模实测及可复现外部工具对照。
- 经用户确认，因注册表尚不支持 1.0.0，以 0.2.0 分发终验版本。

## 0.1.0 — 2026-11-18

- 加入不可变带权超图、双向 CSR 索引和受检资源/整数边界。
- 支持 hMETIS 0、1、10、11 四种权重模式及带行号诊断。
- 加入精确整数容量、独立二分验证、cut-net 与 connectivity 复算。
- 加入确定性多起点构造、受限装箱修复、FM 单点移动、可行交换和最佳前缀回滚。
- 提供公共库 API、native inspect/partition/verify、事务文件输出和精确 JSON。
- 提供五个运行示例、干净打包消费端、三后端检查和固定语料实测记录。
- 模块名为 Ag108/MoonHyperPart，包版本为 0.1.0，仓库为 yzy726/MoonHyperPart。
