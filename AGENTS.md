# AGENTS.md — 项目规则（可变，跨会话保持）

## 项目背景
万文蔚的毕设：融合认知智能体的物联网教育实验平台。五层双引擎架构（感知层→网络层→IoT自动化执行层→认知智能体层→应用层）。项目路径 E:\AIoT_platform (/mnt/e/AIoT_platform)。

## 命名
- 项目智能体命名：DataConveyer / 数据搬运工
- 全代码库已替换 OpenClaw → DataConveyer，不可回退

## 工作原则
- 遇到问题先分析根因再动手。问「为什么」时给完整分析链路，不跳步骤。
- 论文修改：优先改 Obsidian MD 稿，由用户手动同步到 DOCX。必须改 DOCX 时先备份 `_bak`。
- 会话结束后告知记录了什么、在哪。不存临时进度到 memory。
- 不重复提醒用户已经会做的操作（清缓存、硬刷新等）。
- 需要写文件的输出，写到 D:\HermesData\AA_NewEditReplace\（不写桌面）。

## 环境
- 运行在 WSL，Windows 盘挂载在 /mnt/（C:→/mnt/c/，D:→/mnt/d/，E:→/mnt/e/，F:→/mnt/f/）
- 项目全 Windows 化，零 WSL 依赖：MySQL 3307、Mosquitto、Nginx:4000、Flask:5000、SpringBoot:8080、AI:5001
- 一键启停：START.bat / STOP.bat
- 登录：admin / 123456
- WSL→NTFS 文件操作极慢，多文件操作时给用户 PowerShell 命令自己跑

## 数据目录
- 我（WSL Hermes）：/home/lenovo/.hermes/
- Windows Hermes（qwen2.5:7b）：D:\HermesData\（HERMES_HOME，仅数据；源码在 AppData）
- 旧数据裱框：D:\HermesData_first_migration_snapshot\（只读，不修改）
- Obsidian：F:\Obsidian vault\
- 论文：C:\Users\lenovo\Desktop\毕业设计手册-资料-模板\我的\

## 工具偏好
- 读取文件用 read_file，不用 cat；搜索用 search_files，不用 grep/find；编辑用 patch，不用 sed
- 复杂多步骤 Python 逻辑用 execute_code，不用逐个调 terminal
