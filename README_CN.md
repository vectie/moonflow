# MoonFlow

[English](README.md)

> **平台服务 · 本地 Alpha 编排引擎。** 关于非智能体边界、适配器要求、恢复模型及发布门禁，请参阅 [产品契约](docs/PRODUCT_CONTRACT.md)。

MoonFlow 是 MoonSuite 的通用持久化编排能力与执行引擎。它以库和命令行工具的形态运行，在收到 MoonClaw 或运维/开发者的显式调用后，按声明好的工作图推进任务流转。

在 MoonSuite 的分工中，MoonClaw 是唯一的智能体运行时，掌管模型循环、角色设定及推理周期。MoonBook 保存源意图与已验收知识。MoonFlow 导入带版本的工作图，保留来源关联，计算依赖关系，记录每次执行尝试与证据，并生成可恢复的编排状态。

MoonFlow 自身并非智能体，不包含模型循环、角色设定、自主推理或自我调度逻辑。

## 职责边界

- MoonFlow 仅在外部调用时推进已声明工作的持久化编排，不主动创建 MoonBook 目标，也不自行决定启动任务。
- 运行事件流、尝试记录、策略判定与恢复状态均归 MoonFlow 管辖。
- 各产品适配器负责执行各自领域的具体操作，并返回带类型的回执。
- MoonTown 可以提出工作建议，但无权将 MoonFlow 中的条目置为完成。
- 涉及物理世界影响的操作必须持有单独授予的物理权限。

关于可执行职责边界与纯测试接缝的详细说明，见 [`docs/RESPONSIBILITY_AND_TESTABILITY.md`](docs/RESPONSIBILITY_AND_TESTABILITY.md)。

## 核心能力

### 1. 事件流 v3 与不可变来源校验

`moonflow.event-stream.v3` 在不削弱全新执行契约的前提下，引入了受治理的检查点复用机制。导入的工作图必须满足以下条件：

- 包含 `book_id`、`declaration_revision`、`source_digest` 字段
- 每个工作项拥有唯一的 `declaration_id`
- 使用规范的 `requested_authority` 权限等级
- 附带非空的 `acceptance_criteria` 验收标准
- 所有依赖均可解析且不存在环路

遇到未知依赖或循环依赖时，导入器会直接拒绝，避免产生永久挂起的工作项。每条事件都绑定不可变的来源上下文，重放时会拦截来源修订版或摘要不一致的事件。

规范权限等级涵盖六类：`observe`、`cognitive-maintenance`、`sandbox-execution`、`workspace-mutation`、`external-effect`、`physical-effect`。

### 2. 适配器契约与编译期能力目录

适配器边界完整记录能力声明、请求、尝试编号、幂等键、输入摘要、申请权限、外部作业标识、终态结果、输出摘要、产物列表、错误分类以及可补偿性。生产级适配器必须支持状态对账。导入结果时，只要请求、尝试编号、幂等键或产品标识任意一项不符，系统立即拦截。

跨产品执行依赖编译生成的 `moonflow.capability-source-bundle.v1`，而非手工维护清单。它将各产品自带的 `pack.json`、版本绑定适配器声明连同带有效期的健康证明一并编译为 `moonflow.capability-catalog.v1`，生成形如 `moonmold/spatial.operation.execute@0.2.0` 的规范操作标识。图编译阶段会拦截虚构产品、未定版操作、契约漂移、异常适配器及超限声明。调度与无值守运行也会按记录时间重新核验健康有效期。详情见 [`docs/CAPABILITY_TRUTH.md`](docs/CAPABILITY_TRUTH.md)。

对于需要产品侧操作员界面介入的就绪项，MoonFlow 通过摘要绑定的通用接收回路衔接配置入口，仅接受关联一致的持久化回执以推进事件流。详情见 [`docs/OPERATOR_RECEIVER_LOOP.md`](docs/OPERATOR_RECEIVER_LOOP.md)。

`prepare-next` 依据 MoonBook 执行绑定自动挑选健康的兼容适配器，校验并计算输入产物摘要，随后落盘决策与请求回执。`complete-artifacts` 负责本地适配器的对称返回路径，核验工作区内相对路径产物、汇总摘要并写入审阅状态。

### 3. 原生修订与证据谱系

`revise-run` 会创建子运行实例，绝不改写父运行的历史记录。只有当声明标识、归属方、权限、验收标准、证据标识以及全部上游依赖均重新校验通过时，已验收的检查点才会被复用，并记录为独立的 `checkpoint-reused` 事件。失效检查点则显式记入 `moonflow.run-migration.v1` 回执。

`bundle-evidence` 读取工作区相对路径描述符，在写入前核验所有源文件，按内容寻址哈希存入不可变对象，生成清单并在变更后再次校验工作区边界，免去手工复制与抄录哈希的步骤。

所有持久化编排状态统一存于 `<workspace>/.moonsuite/products/moonflow/runs/<run-id>`。产物状态流转仅接受工作区内已存在的相对路径，拒绝任何路径逃逸。

### 4. 计划编排、对比与离线分析

MoonFlow 内置多类声明式计划准备与只读分析工具，均不触发实际适配器执行：

- **声明式草稿与恢复编辑**：支持草稿编写与子图准备（[`docs/DECLARED_PLAN_AUTHORING.md`](docs/DECLARED_PLAN_AUTHORING.md)），以及恢复离线编辑会话（[`docs/RESUME_PLAN_EDITOR.md`](docs/RESUME_PLAN_EDITOR.md)）。
- **批量与表驱动计划**：支持 CSV 批量展开（[`docs/CSV_BATCH_PLANS.md`](docs/CSV_BATCH_PLANS.md)）、多步表格工作流（[`docs/TABLE_WORKFLOW_PLANS.md`](docs/TABLE_WORKFLOW_PLANS.md)）、带类型载荷模板（[`docs/WORKFLOW_PAYLOAD_PLANS.md`](docs/WORKFLOW_PAYLOAD_PLANS.md)、[`docs/PAYLOAD_TEMPLATE_PLANS.md`](docs/PAYLOAD_TEMPLATE_PLANS.md)）、共享前置与汇总步（[`docs/SHARED_TABLE_PLANS.md`](docs/SHARED_TABLE_PLANS.md)）、双表关联计划（[`docs/JOINED_WORKFLOW_PLANS.md`](docs/JOINED_WORKFLOW_PLANS.md)）以及目录扫描入队（[`docs/DIRECTORY_PLANS.md`](docs/DIRECTORY_PLANS.md)）。
- **图剪裁、拼接与路由**：按目标交付物提取前驱闭包（[`docs/SUBGRAPH_PLANS.md`](docs/SUBGRAPH_PLANS.md)）、单步展开为多步子图（[`docs/GRAPH_SPLICE.md`](docs/GRAPH_SPLICE.md)）、查询两点间依赖路径（[`docs/GRAPH_ROUTES.md`](docs/GRAPH_ROUTES.md)）以及模拟共享资源容量排队（[`docs/GRAPH_CAPACITY.md`](docs/GRAPH_CAPACITY.md)）。
- **运行历史与差异对比**：导出逐事件状态时间线（[`docs/RUN_HISTORY.md`](docs/RUN_HISTORY.md)）、对比两版图定义及下游影响（[`docs/GRAPH_COMPARISON.md`](docs/GRAPH_COMPARISON.md)）、对照两次运行的输入产物与审阅记录（[`docs/RUN_COMPARISON.md`](docs/RUN_COMPARISON.md)），以及提取结果字段生成跨运行数据表（[`docs/RESULT_DATA.md`](docs/RESULT_DATA.md)）。
- **离线工具与运维辅助**：生成单页 HTML 依赖浏览器（[`docs/GRAPH_EXPLORER.md`](docs/GRAPH_EXPLORER.md)）、导出离线审阅数据包（[`docs/REVIEW_PACKETS.md`](docs/REVIEW_PACKETS.md)）、异常时批量暂停运行（[`docs/BATCH_PAUSE.md`](docs/BATCH_PAUSE.md)），以及批量重绑共享工作表输入路径（[`docs/INPUT_REBINDINGS.md`](docs/INPUT_REBINDINGS.md)）。

### 5. 无值守运行与有序 HTTP JSON 传输

`run-unattended` 要求 v3 清单。每次执行前须经 MoonGate 授权，产物须通过摘要核验，独立的产品证明方将隔离草稿转为正式终稿，再由独立审阅方按不可变标准作出裁决。请求、草稿结果、证明与审阅回执均为恢复检查点，在任意边界崩溃重启后都不会重复执行已完成工作。

命令行还包含一个领域无关的有序 HTTP JSON 传输工具 `ordered-http-json`（契约 `moonflow.ordered_http_json.v2`）。它发起一次 GET 请求并校验原始响应摘要，随后按数组顺序依次序列化并 POST 指定顶层字段，严格限制响应体积与重试次数，为每步派生确定性 `Idempotency-Key`，全部成功后以 `0600` 权限落盘不可覆盖的规范回执。

## 仓库结构

```text
.
├── cmd/                # 原生 CLI 入口
├── closed_loop/        # 闭环执行与受治理能力激活
├── collaboration/      # 协作与交接契约
├── conformance/        # 协议一致性测试套件
├── docs/               # 产品契约、功能指南与资格验证文档
├── evidence/           # 证据打包与校验逻辑
├── examples/           # 可运行的合成示例（CSV、表格、子图、目录等）
├── fixtures/           # 契约样例与 JSON Schema
├── integration/        # 跨模块集成测试
├── ordered_http_json/  # 有序 HTTP JSON 传输模块
├── scripts/            # 运行时安装、恢复冒烟测试与离线辅助脚本
├── verification/       # 验证与恢复门禁用例
├── *.mbt               # 根目录核心编排引擎、适配器、图计划与事件流源码
└── moon.mod            # MoonBit 模块清单（vectie/moonflow）
```

## 快速开始与常用命令

### 核心 CLI 操作

适配器执行成功仅将工作项推进至待审阅状态，验收必须通过 `review-outcome` 提交匹配的带类型审阅回执。常用子命令如下：

```text
moonflow import-graph <workspace> <graph.json>
moonflow status <workspace> <run-id>
moonflow advance <workspace> <run-id> <recorded-at>
moonflow prepare-next <workspace> <run-id> <capabilities-artifact> <recorded-at>
moonflow complete-artifacts <workspace> <run-id> <work-item-id> <recorded-at> <artifact>...
moonflow review-outcome <workspace> <run-id> <workspace-relative-review-receipt>
moonflow revise-run <workspace> <parent-run-id> <child-graph-artifact> <proposal-artifact> <migration-id> <recorded-at>
moonflow bundle-evidence <workspace> <bundle-spec-artifact> <recorded-at>
moonflow run-history <workspace> <run-id> <--json|--text> [work-item-id]
moonflow compare-runs <workspace> <before-run-id> <after-run-id> <--json|--text>
moonflow compile-capability-catalog <source-bundle.json>
moonflow import-conformant-graph <workspace> <graph.json> <catalog.json> <evaluated-at>
moonflow run-unattended <workspace> <graph-artifact> <capabilities-artifact> <manifest-artifact> <envelope-artifact> <usage-artifact> <recorded-at>
```

完整的计划编排、接收回路及校验子命令列表，见 [English README](README.md)。

### 安装跨产品无值守运行时

```sh
scripts/install_moonsuite_runtime.sh ~/moonsuite
```

该脚本会编译所属产品，仅将可执行文件安装至 `~/moonsuite/bin`，并在 `~/moonsuite/.moonsuite/runtime/installed-runtime.json` 写入内容寻址清单。源码仓库不在 `~/Workspace` 同级目录时，可通过环境变量 `MOON_SUITE_SOURCE_ROOT` 指定根路径。

### 重启恢复冒烟测试

```sh
python3 scripts/unattended_recovery_smoke.py harness \
  _build/native/debug/build/cmd/main/main.exe
```

该脚本会在结果落盘、产品证明、审阅持久化三个边界依次注入进程终止故障，验证第四次启动能够恢复至已验收终态，第五次重复投递为空操作且始终保持单一尝试标识。

### 构建与验证

```sh
moon check --target native --deny-warn
moon test --target native --deny-warn
moon info
moon fmt
```

## 延伸阅读

- [产品契约（PRODUCT_CONTRACT.md）](docs/PRODUCT_CONTRACT.md)
- [完整文档索引（docs/README.md）](docs/README.md)
- [可执行能力真值（CAPABILITY_TRUTH.md）](docs/CAPABILITY_TRUTH.md)
- [职责边界与可测试性（RESPONSIBILITY_AND_TESTABILITY.md）](docs/RESPONSIBILITY_AND_TESTABILITY.md)
- [强化与能力激活回路（REINFORCEMENT_CAPABILITY_LOOP.md）](docs/REINFORCEMENT_CAPABILITY_LOOP.md)
- [操作员接收回路（OPERATOR_RECEIVER_LOOP.md）](docs/OPERATOR_RECEIVER_LOOP.md)
- [跨产品编排资格验证（CROSS_PRODUCT_ORCHESTRATION.md）](docs/qualification/CROSS_PRODUCT_ORCHESTRATION.md)
- [本地输入产物编辑器指南（input-artifact-editor.md）](docs/input-artifact-editor.md)
