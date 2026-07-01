# ARCHITECTURE.md — 融合认知智能体的物联网教育实验平台

> 最后更新：2026-06-02
> 对应代码版本：esp32 v2.1.0, Flask Agent v2.0, SpringBoot v1.0, AI Agent v1.0
> 文档与代码同仓维护，PR 中同步更新。
---

## 1. 系统概述与目标

### 1.1 解决什么问题

物联网实验教学中，学生在 90 分钟课时内需花费 30-45 分钟接线排错、15-20 分钟代码调试，真正用于理解传感器原理和数据分析的时间不足 30 分钟。

本平台通过**双引擎智能体架构**将准备性工作自动化：IoT 执行引擎负责设备发现、数据拆分、实验编排和结果校验；认知智能体基于大语言模型理解自然语言指令，自主规划实验流程并调用工具。

### 1.2 核心设计目标

| 目标 | 指标 | 实测 |
|------|------|------|
| MQTT 通信低延迟 | ≤200ms | ≤200ms |
| 实验自动校验 | ≤1s | 0.65-0.95s |
| 设备并发 | ≥10 节点 | 10 节点稳定 |
| 自然语言响应 | ≤5s | ~3s |
| 连续运行 | 72h 无崩溃 | 72h 通过 |

---

## 2. 系统上下文与外部接口

### 2.1 系统上下文图

```
                    ┌─────────────────────────────┐
  用户浏览器 ──────→│  Nginx :4000                │
  (Desktop/Mobile)  │  ├─ 静态文件 (Flutter Web)  │
                    │  └─ /api/* → SpringBoot     │
                    └─────────────┬───────────────┘
                                  │
                    ┌─────────────▼───────────────┐
                    │  SpringBoot :8080           │
                    │  ├─ Auth (JWT + API Key)    │
                    │  ├─ Data / Device API       │
                    │  ├─ AgentController         │
                    │  ├─ AIController            │
                    │  └─ ActuatorController      │
                    └──┬──────────┬───────────────┘
                       │          │
          ┌────────────▼──┐  ┌───▼──────────────┐
          │ Flask :5000   │  │ AI Agent :5001   │
          │ IoT 执行引擎  │  │ 认知智能体        │
          │ ├ MQTT 收发   │  │ ├ Function Call   │
          │ ├ 数据拆分    │  │ ├ 6 个 Tools      │
          │ ├ 实验编排    │  │ └ DeepSeek API    │
          │ └ 告警校验    │  └───────────────────┘
          └───────┬───────┘
                  │ MQTT (:1883)
          ┌───────▼───────┐
          │ Mosquitto     │
          │ MQTT Broker   │
          └───────┬───────┘
                  │ WiFi
          ┌───────▼───────┐      ┌────────────────┐
          │ ESP32 网关    │      │ MySQL :3307     │
          │ 7 类传感器    │      │ (Windows)       │
          └───────────────┘      └────────────────┘
```

### 2.2 外部接口

| 接口 | 消费者 | 提供者 | 协议 | 认证 |
|------|--------|--------|------|------|
| `/api/**` | Flutter Web | SpringBoot | HTTP/JSON | JWT Bearer Token |
| `/api/agent/**` | SpringBoot AgentController | Flask IoT 引擎 | HTTP/JSON | 无（内部） |
| `/api/ai/chat` | SpringBoot AIController | AI Agent | HTTP/JSON | 无（内部） |
| `iot/esp32/001/data` | Flask IoT 引擎 | ESP32 | MQTT/JSON | 无（局域网） |
| DeepSeek API | AI Agent | api.deepseek.com | HTTPS/JSON | API Key（每用户） |
| `user.api_key` | SpringBoot AIController | MySQL | JDBC | AES-128 解密 |

---

## 3. 构建块视图（五层架构）

```
┌─────────────────────────────────────────────────────────┐
│ 5. 应用层                                               │
│    Flutter Web (Nginx serve) + SpringBoot REST API      │
│    页面: 数据面板 | 实验中心 | 设备管理 | 告警中心 | AI实验室 │
├─────────────────────────────────────────────────────────┤
│ 4. 认知智能体层                                         │
│    AI Agent (:5001) — OpenAI SDK + Function Calling     │
│    6 个 Tools: 查数据|跑实验|设阈值|控设备|生成报告|查状态  │
│    模型: DeepSeek Chat (api.deepseek.com)               │
├─────────────────────────────────────────────────────────┤
│ 3. IoT 自动化执行层                                     │
│    Flask Agent (:5000) — 规则驱动                       │
│    职责: MQTT消息处理|数据拆分(data_mapping)|实验编排     │
│          |结果校验(auto_verify)|告警生成(check_alerts)    │
├─────────────────────────────────────────────────────────┤
│ 2. 网络层                                               │
│    Mosquitto MQTT Broker (:1883, Windows)               │
│    发布/订阅 | QoS 0/1/2 | 通配符订阅 (iot/esp32/+/data) │
├─────────────────────────────────────────────────────────┤
│ 1. 感知层                                               │
│    ESP32 DevKit V1 + 7 类传感器                         │
│    DHT11|光敏|PIR|超声波|倾斜|LED|继电器                  │
│    2s 周期采集 → JSON → MQTT → iot/esp32/001/data       │
└─────────────────────────────────────────────────────────┘
                         │
                    ┌────▼────┐
                    │ MySQL 8  │
                    │ (Windows)│
                    │ 7 张表  │
                    └─────────┘
```

### 3.1 关键代码文件

| 文件 | 行数 | 职责 |
|------|------|------|
| `hardware/esp32_firmware/esp32_multi_sensor/esp32_multi_sensor.ino` | ~730 | ESP32 固件 v2.1.0，7 类传感器采集 + MQTT 上报 |
| `agent_engine/app.py` | ~1420 | IoT 执行引擎：MQTT 消息处理、数据拆分、实验编排、告警 |
| `ai-agent/ai_agent.py` | ~240 | 认知智能体：Function Calling、6 个 Tools |
| `ai-agent/tools/*.py` | 6 文件 | 工具封装：传感器查询、实验执行、阈值、控制、报告、状态 |
| `backend/iot-platform/src/.../AIController.java` | ~155 | AI 对话路由 + DeepSeek API Key 管理 |
| `backend/iot-platform/src/.../ActuatorController.java` | ~70 | 执行器控制 → Flask MQTT 发布 |
| `backend/iot-platform/src/.../ApiKeyAuthFilter.java` | ~55 | AI Agent 内部认证 |
| `frontend/iot_client/lib/screens/ai_lab_screen.dart` | ~300 | AI 实验室聊天 UI + Key 绑定 |

---

## 4. 运行时交互（关键流程）

### 4.1 数据上报流程

```
ESP32 (2s周期)
  → readAllSensors() → JSON {device_id, data: {temp,hum,light,...}}
  → MQTT publish → iot/esp32/001/data
  → Mosquitto → Flask Agent on_mqtt_message()
    → process_sensor_data()
      → data_mapping 拆分: temperature→dht11-001, light→photo-001, ...
      → INSERT sensor_data (子设备 + 网关双写)
      → check_alerts() → UPSERT alert_log (60s冷却去重)
      → UPDATE device.status='online'
  → SpringBoot GET /api/data/sensor/{id} → Flutter 展示
```

### 4.2 一键实验流程

```
用户点击"一键实验" → Flutter POST /api/agent/experiment/auto/EXP-ENV-001
  → SpringBoot AgentController → Flask Agent autoExecuteExperiment()
    → 加载实验步骤与校验规则 (experiment 表)
    → 逐步执行: 读传感器实时数据 → 比对阈值
    → auto_verify() → {steps: [{pass/fail}], overall: pass/fail}
  → 返回 Flutter 展示校验结果
```

### 4.3 自然语言对话流程

```
用户输入 "查看设备状态" → Flutter POST /api/ai/chat  (JWT)
  → SpringBoot AIController
    → 从 user.api_key 解密 DeepSeek Key
    → POST AI Agent :5001 {message, deepseekApiKey}
      → OpenAI SDK → DeepSeek API (Function Calling)
      → 模型决定调用 query_device_status()
      → AI Agent 执行工具 → 返回数据 → 模型生成自然语言回复
  → Flutter 展示 AI 回复
```

---

## 5. 数据存储

### 5.1 数据库（MySQL 8.0，Windows）

| 表 | 用途 | 关键字段 |
|----|------|---------|
| `device` | 设备信息（1网关+7逻辑设备） | device_id, status, mqtt_topic |
| `sensor_data` | 传感器时序数据（~20万条） | device_id, data_type, value, timestamp |
| `experiment` | 实验模板（5个智慧城市实验） | experiment_code, steps, rules |
| `experiment_record` | 实验执行记录 | user_id, experiment_code, result |
| `alert_log` | 告警日志（UPSERT去重） | device_id, severity, message, resolved |
| `ai_conversation_log` | AI 对话记录 | user_id, user_message, ai_reply, tool_calls |
| `threshold_config` | 自定义阈值（阶段1只存DB） | device_id, data_type, min/max |
| `user` | 用户（含 DeepSeek API Key） | username, role, api_key (AES) |

### 5.2 数据拆分映射（data_mapping）

ESP32 上报一个聚合 JSON → Flask Agent 按以下规则拆分为独立逻辑设备：

| JSON Key | data_type | device_id |
|----------|-----------|-----------|
| temperature, humidity | temperature, humidity | dht11-001 |
| light | light | photo-001 |
| motion, motion_count | motion, motion_count | pir-001 |
| distance | distance | ultrasonic-001 |
| tilt | tilt | tilt-001 |
| led_state, led_brightness | led_state, led_brightness | led-001 |
| relay_state | relay_state | relay-001 |

同时每条数据双写至网关 `esp32-001`，确保网关详情页展示全部传感器聚合数据。

---

## 6. 部署视图

### 6.1 当前部署（全 Windows 运行）

```
Windows 10/11:
  MySQL 8.0            E:\A_application\mysql-8.0     :3307
  Nginx                E:\AIoT_platform\nginx-1.26.2   :4000
  SpringBoot           java -jar                       :8080
  Flask IoT 引擎       python app.py                   :5000
  AI Agent             python ai_agent.py              :5001
  Mosquitto            Windows 服务                    :1883
```

### 6.2 一键启动

`E:\AIoT_platform\START.bat`：依次启动 MySQL→Mosquitto→Nginx→Flask→SpringBoot→AI Agent，约 30 秒全部就绪。

### 6.3 全 Windows 本地部署

所有服务均在 Windows 本地运行，各组件通过 `127.0.0.1` (localhost) 通信，无需跨系统网络配置。

---

## 7. 重要设计决策

### ADR-1: MQTT 而非 HTTP 作为设备通信协议

- **背景：** ESP32 需上报 7 类传感器数据，平台需实时接收
- **决策：** 采用 MQTT 发布/订阅模型
- **后果：** 
  - ✅ 解耦生产者与消费者，ESP32 无需知道谁在消费
  - ✅ 断连自动恢复，QoS 保证送达
  - ✅ 通配符订阅简化多设备管理
  - ⚠️ 需要额外部署 Broker（Mosquitto）

### ADR-2: 五层双引擎架构而非单一智能体

- **背景：** 原方案将全部智能逻辑放在 Flask Agent，但规则驱动与认知规划混在一起
- **决策：** 拆分为 IoT 执行引擎（规则驱动）+ 认知智能体（LLM 驱动）
- **后果：**
  - ✅ 执行层零侵入升级（认知层独立开发部署）
  - ✅ 认知层可更换模型/框架而不影响核心自动化
  - ⚠️ 增加一个服务（:5001）和通信路径

### ADR-3: OpenAI SDK 原生 Function Calling 而非 LangChain Agent

- **背景：** LangChain 1.x API 破坏性变更，`initialize_agent` 被移除
- **决策：** 改用 OpenAI SDK 原生 Function Calling + 手动工具分发循环
- **后果：**
  - ✅ 代码量减少 40%，无框架依赖风险
  - ✅ 更精确控制 tool call 流程
  - ⚠️ 缺少 LangChain 的记忆/链式调用高级功能（阶段2再补）

### ADR-4: DeepSeek API Key 每账号绑定而非全局共享

- **背景：** 多用户场景下需隔离 API 调用额度
- **决策：** `user.api_key` 列存储（AES-128 加密），每次请求动态创建 OpenAI client
- **后果：**
  - ✅ 每用户独立计费
  - ✅ 未绑定用户无法使用 AI 实验室（引导绑定）
  - ⚠️ 每次请求需解密 + 新建 client（~0.5ms 开销可忽略）

### ADR-5: 告警 UPSERT 去重 + 60s 冷却

- **背景：** ESP32 每 2s 上报数据，同一告警条件持续满足会导致 `alert_log` 表爆炸
- **决策：** 写入前 SELECT 同设备同消息的未解决记录 → 存在则 UPDATE 时间戳，不存在则 INSERT；全局内存字典 `alert_cooldown` 60s 冷却
- **后果：**
  - ✅ 每种告警只保留 1 条未解决记录
  - ✅ 前端告警中心每分钟最多新增 1 条同类型告警

---

## 8. 横切概念

| 概念 | 实现 | 说明 |
|------|------|------|
| 认证 | JWT (Spring Security) + API Key (ApiKeyAuthFilter) | JWT 用于用户，API Key 用于 AI Agent 内部调用 |
| DeepSeek Key 安全 | AES-128-ECB 加密存储 | 密钥为 `jwt.secret` 前 16 字节 |
| MQTT 通配符 | Flask 订阅 `iot/esp32/+/data` | `+` 匹配单级，自动发现新设备 |
| 数据双写 | process_sensor_data 中两次 INSERT | 子设备 + 网关，确保两个页面都有数据 |
| paho-mqtt 版本 | v1.6.1 | v2 回调不兼容且 Windows 下 Client 初始化异常 |
| Flutter 字段映射 | Model 同时兼容 camelCase + snake_case | SpringBoot 返回 camelCase，Flask 返回 snake_case |

---

## 9. 质量属性

| 属性 | 指标 | 当前数据 |
|------|------|---------|
| MQTT 延迟 | ≤200ms | ≤200ms (局域网) |
| API 响应 (查询) | ≤100ms | 45-62ms |
| API 响应 (实验) | ≤1s | 650-950ms |
| AI 对话响应 | ≤5s | 2.9-3.5s |
| 并发设备 | ≥10 | 10 节点零丢包 |
| 持续运行 | ≥72h | 72h 无崩溃 |
| 告警去重 | 同类型不重复 | UPSERT 生效，各类型仅 1 条 |
| 浏览器兼容 | Desktop + Mobile | Chrome, Edge, 华为 ELS-AN00 |

---

## 10. 风险与技术债

| 项目 | 影响 | 缓解 |
|------|------|------|
| 端口冲突（历史 WSL MySQL） | WSL 禁用后无影响 | MySQL 改用 3307 端口，彻底隔离 |
| DeepSeek API 不可用 | AI 实验室功能中断 | 错误提示友好，核心自动化功能不受影响 |
| 光敏读数恒为 0 | photo-001 传感器数据无参考价值 | 待排查硬件接线（分压电路） |
| 单 ESP32 网关 | 不支持多网关协同 | 论文标注为局限性 |
| 静态校验规则 | 教师无法自定义实验 | 实验模板表已预留扩展字段 |
| 无教师端 | 缺乏成绩管理 | 用户表已预留 teacher 角色 |
