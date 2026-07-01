# 融合认知智能体的物联网教育实验平台

## 项目简介

面向高校物联网专业实验教学，基于 ESP32 + MQTT + 双引擎智能体 + SpringBoot/Flask + Flutter Web，实现"免代码实验 + 自动校验 + AI 对话"的一体化物联网教学平台。

## 系统架构

```
感知层(ESP32+7类传感器) → 网络层(MQTT/WiFi)
       → IoT执行引擎层(Flask :5000) + 认知智能体层(AI Agent :5001)
              → 应用层(SpringBoot :8080 + Flutter Web + Nginx :4000)
```

## 技术栈

| 层级 | 技术 |
|------|------|
| 硬件 | ESP32 DevKit V1, DHT11, 光敏, HC-SR501, HC-SR04, 倾斜开关, LED, 继电器 |
| 通信 | MQTT (Mosquitto), WiFi |
| IoT执行引擎 | Python Flask + paho-mqtt |
| 认知智能体 | Python Flask + OpenAI Function Calling + DeepSeek |
| 后端 | SpringBoot 2.7, MyBatis-Plus, Spring Security + JWT |
| 前端 | Flutter 3.x Web (Nginx 托管) |
| 数据库 | MySQL 8.0 (Windows, 端口 3307) |
| 部署 | 全 Windows 本地运行，一键启动 |

## 5大智慧城市主题实验

1. **城市环境监测** — 温湿度/光照实时采集
2. **智慧路灯自动控制** — 光敏传感 + LED 自动调光
3. **公共设施状态监测** — 超声波 + 倾斜开关
4. **区域人流统计** — 人体红外计数
5. **MQTT多设备联动** — 多传感器协同场景

## 快速启动

### 1. 配置环境变量

复制模板并填入实际值：

```
cp .env.example .env
# 编辑 .env 填入你的数据库密码、JWT密钥等
```

Windows 用户也可以直接在「系统属性→环境变量」中设置。

### 2. 启动服务

```
双击 E:\\AIoT_platform\\START.bat    ← 一键启动所有服务
双击 E:\\AIoT_platform\\STOP.bat     ← 一键停止

浏览器打开: http://127.0.0.1:4000
登录: admin / 123456
```

> 详细说明见 [启动清单-cheatsheet.md](./启动清单-cheatsheet.md)

## 项目结构

```
E:\AIoT_platform\
├── START.bat / STOP.bat       ← 一键启停
├── application.yml            ← SpringBoot 配置
├── nginx-1.26.2/              ← Nginx 静态服务 (:4000)
├── agent_engine/              ← Flask IoT 执行引擎 (:5000)
│   └── app.py                 ← v2.0 双引擎架构
├── ai-agent/                  ← 认知智能体 (:5001)
│   ├── ai_agent.py            ← Function Calling + 6 Tools
│   └── tools/                 ← 工具封装
├── backend/iot-platform/      ← SpringBoot (:8080)
│   └── src/.../controller/    ← REST API
├── frontend/                  ← Flutter Web
│   ├── flutter_web/           ← 编译产物 (Nginx serve)
│   └── iot_client/            ← Flutter 源码
├── hardware/                  ← ESP32 固件
├── tests/                     ← 测试脚本
├── tools/                     ← 运维脚本
├── backup/                    ← 数据库备份
└── logs/                      ← 运行日志
```

## 核心指标

| 指标 | 实测值 |
|------|--------|
| MQTT 延迟 | ≤200ms |
| API 响应 | 45-62ms |
| 实验校验 | 650-950ms |
| AI 对话 | ~3s |
| 并发设备 | 10 节点 |
| 持续运行 | 72h |

## 论文引用

本平台为毕业设计成果，欢迎在学术工作中引用：

```
万文蔚. 融合认知智能体的物联网教育实验平台的设计与实现[D].
山东理工大学, 2026.
```

BibTeX:

```bibtex
@mastersthesis{wan2026aiot,
  title  = {融合认知智能体的物联网教育实验平台的设计与实现},
  author = {万文蔚},
  school = {山东理工大学},
  year   = {2026}
}
```

## 贡献指南

欢迎提交 Issue 和 Pull Request。

1. Fork 本仓库
2. 创建特性分支 (`git checkout -b feature/amazing-feature`)
3. 提交修改 (`git commit -m 'Add some amazing feature'`)
4. 推送到分支 (`git push origin feature/amazing-feature`)
5. 开启 Pull Request

注意：提交前请确保已清理 `.env` 等敏感文件，并参考 `.env.example` 使用环境变量。

## 许可证

本项目基于 [MIT License](./LICENSE) 开源。