#!/usr/bin/env python3
"""
统一对照实验 Benchmark
一键运行三组架构（A/B/C），每组5轮×20任务，输出对比CSV。
各组定义：
  组A — 认知-执行双引擎（正常 /api/ai/chat）
  组B — 集中式阻塞架构（/api/ai/chat/blocking）
  组C — 规则引擎（直接调 Flask Agent，跳过 AI）

用法: python benchmark.py [--rounds 5] [--csv results.csv]
依赖: 所有服务已启动（Mosquitto/MySQL/FlaskAgent/AIAgent/SpringBoot）
"""
import requests
import json
import time
import sys
import csv
import argparse
from datetime import datetime
from collections import defaultdict

# ============ 配置 ============
SPRINGBOOT_URL = "http://172.28.160.1:8080/api"
AI_CHAT_URL = f"{SPRINGBOOT_URL}/ai/chat"
AI_BLOCKING_URL = f"{SPRINGBOOT_URL}/ai/chat/blocking"
FLASK_AGENT_URL = "http://172.28.160.1:5000/api/agent"

# ============ 20个任务定义 ============
TASKS = [
    # 传感器数据查询 ×5
    {"type": "sensor_query", "message": "查询dht11-001过去1小时的温湿度数据", "desc": "查询dht11-001"},
    {"type": "sensor_query", "message": "photo-001最近的光照强度是多少", "desc": "查询photo-001"},
    {"type": "sensor_query", "message": "pir-001检测到多少次运动", "desc": "查询pir-001"},
    {"type": "sensor_query", "message": "ultrasonic-001现在的距离是多少", "desc": "查询ultrasonic-001"},
    {"type": "sensor_query", "message": "tilt-001是否有倾斜", "desc": "查询tilt-001"},

    # 标准实验执行 ×5
    {"type": "experiment", "message": "运行城市环境监测实验", "desc": "城市环境监测"},
    {"type": "experiment", "message": "运行智慧路灯自动控制实验", "desc": "智慧路灯"},
    {"type": "experiment", "message": "运行公共设施状态监测实验", "desc": "公共设施"},
    {"type": "experiment", "message": "运行区域人流统计实验", "desc": "区域人流"},
    {"type": "experiment", "message": "运行MQTT多设备联动实验", "desc": "多设备联动"},

    # 执行器控制 ×5
    {"type": "actuator", "message": "打开LED，亮度设为200", "desc": "LED亮度200"},
    {"type": "actuator", "message": "把LED亮度调到50", "desc": "LED亮度50"},
    {"type": "actuator", "message": "关闭LED", "desc": "关闭LED"},
    {"type": "actuator", "message": "打开继电器", "desc": "吸合继电器"},
    {"type": "actuator", "message": "断开继电器", "desc": "断开继电器"},

    # 复合任务 ×5
    {"type": "compound", "message": "先查一下dht11-001的温度，如果超过30度就打开继电器", "desc": "查温控继电器"},
    {"type": "compound", "message": "检查光照强度，如果低于100lux就把LED亮度调到最大", "desc": "光照控LED"},
    {"type": "compound", "message": "先运行城市环境监测实验，然后给我报告", "desc": "环境实验+报告"},
    {"type": "compound", "message": "查询pir-001数据然后运行区域人流统计实验", "desc": "PIR+人流"},
    {"type": "compound", "message": "把所有设备的状态查一遍", "desc": "全设备状态"},
]

REQUEST_DELAY = 0.5  # 任务间隔(秒)


class AuthSession:
    def __init__(self, username="admin", password="123456"):
        r = requests.post(f"{SPRINGBOOT_URL}/auth/login",
                          json={"username": username, "password": password}, timeout=10)
        data = r.json()
        self.token = data.get("data", {}).get("token", "")
        if not self.token:
            raise RuntimeError(f"登录失败: {data}")
        self.headers = {"Authorization": f"Bearer {self.token}", "Content-Type": "application/json"}


def run_group_a(auth, task, task_idx):
    """组A: 正常双引擎"""
    t0 = time.time()
    success = True
    error = None
    inference_ms = None

    try:
        r = requests.post(AI_CHAT_URL,
                          json={"message": task["message"], "userId": 1, "sessionId": f"bench-a-{task_idx}"},
                          headers=auth.headers, timeout=60)
        data = r.json()
        if not data.get("success"):
            success = False
            error = data.get("message", "unknown")
    except Exception as e:
        success = False
        error = str(e)[:100]

    elapsed = time.time() - t0
    return {"elapsed_s": round(elapsed, 3), "success": success, "error": error}


def run_group_b(auth, task, task_idx):
    """组B: 阻塞集中式"""
    t0 = time.time()
    success = True
    error = None
    blocked_ms = None

    try:
        r = requests.post(AI_BLOCKING_URL,
                          json={"message": task["message"], "userId": 1, "sessionId": f"bench-b-{task_idx}"},
                          headers=auth.headers, timeout=60)
        data = r.json()
        if data.get("success"):
            inner = data.get("data", {})
            blocked_ms = inner.get("blockedMs") if isinstance(inner, dict) else None
        else:
            success = False
            error = data.get("message", "unknown")
    except Exception as e:
        success = False
        error = str(e)[:100]

    elapsed = time.time() - t0
    return {"elapsed_s": round(elapsed, 3), "success": success, "error": error, "blocked_ms": blocked_ms}


def run_group_c(auth, task, task_idx):
    """组C: 规则引擎——直接调 Flask Agent / SpringBoot 数据接口，跳过 AI"""
    t0 = time.time()
    success = True
    error = None

    try:
        msg = task["message"]
        # 简单规则映射：根据消息关键词决定调哪个接口
        if "dht11" in msg or "温湿度" in msg or "温度" in msg:
            auth_sb = auth
            requests.get(f"{SPRINGBOOT_URL}/data/sensor/dht11-001?limit=60",
                         headers=auth_sb.headers, timeout=30)
        elif "photo" in msg or "光照" in msg:
            requests.get(f"{SPRINGBOOT_URL}/data/sensor/photo-001?limit=60",
                         headers=auth.headers, timeout=30)
        elif "pir" in msg or "运动" in msg or "人流" in msg:
            requests.get(f"{SPRINGBOOT_URL}/data/sensor/pir-001?limit=60",
                         headers=auth.headers, timeout=30)
        elif "ultrasonic" in msg or "距离" in msg:
            requests.get(f"{SPRINGBOOT_URL}/data/sensor/ultrasonic-001?limit=30",
                         headers=auth.headers, timeout=30)
        elif "tilt" in msg or "倾斜" in msg:
            requests.get(f"{SPRINGBOOT_URL}/data/sensor/tilt-001?limit=30",
                         headers=auth.headers, timeout=30)
        elif "城市环境监测" in msg or "环境监测" in msg:
            requests.post(f"{FLASK_AGENT_URL}/auto_execute/EXP-ENV-001",
                          json={"user_id": 1}, headers=auth.headers, timeout=30)
        elif "智慧路灯" in msg or "路灯" in msg:
            requests.post(f"{FLASK_AGENT_URL}/auto_execute/EXP-LIGHT-001",
                          json={"user_id": 1}, headers=auth.headers, timeout=30)
        elif "公共设施" in msg or "设施" in msg:
            requests.post(f"{FLASK_AGENT_URL}/auto_execute/EXP-FACILITY-001",
                          json={"user_id": 1}, headers=auth.headers, timeout=30)
        elif "人流统计" in msg or "人流" in msg:
            requests.post(f"{FLASK_AGENT_URL}/auto_execute/EXP-PEOPLE-001",
                          json={"user_id": 1}, headers=auth.headers, timeout=30)
        elif "多设备联动" in msg or "联动" in msg:
            requests.post(f"{FLASK_AGENT_URL}/auto_execute/EXP-LINKAGE-001",
                          json={"user_id": 1}, headers=auth.headers, timeout=30)
        elif "LED" in msg or "led" in msg or "亮度" in msg:
            brightness = 200 if "200" in msg else (50 if "50" in msg else 0)
            cmd = "off" if "关闭" in msg or "关" in msg else "on"
            requests.post(f"{FLASK_AGENT_URL}/devices/led-001/command",
                          json={"cmd": cmd, "params": {"brightness": brightness}},
                          headers=auth.headers, timeout=30)
        elif "继电器" in msg:
            cmd = "off" if "断开" in msg else "on"
            requests.post(f"{FLASK_AGENT_URL}/devices/relay-001/command",
                          json={"cmd": cmd}, headers=auth.headers, timeout=30)
        elif "设备的状态" in msg or "所有设备" in msg:
            requests.get(f"{SPRINGBOOT_URL}/devices",
                         headers=auth.headers, timeout=30)
        elif "报告" in msg:
            # 复合类：先跑实验再查数据
            requests.post(f"{FLASK_AGENT_URL}/auto_execute/EXP-ENV-001",
                          json={"user_id": 1}, headers=auth.headers, timeout=30)
            requests.get(f"{SPRINGBOOT_URL}/data/sensor/dht11-001?limit=10",
                         headers=auth.headers, timeout=30)
        elif "光照" in msg and "LED" in msg:
            requests.get(f"{SPRINGBOOT_URL}/data/sensor/photo-001?limit=1",
                         headers=auth.headers, timeout=30)
            requests.post(f"{FLASK_AGENT_URL}/devices/led-001/command",
                          json={"cmd": "on", "params": {"brightness": 255}},
                          headers=auth.headers, timeout=30)
        elif "温度" in msg and "继电器" in msg:
            requests.get(f"{SPRINGBOOT_URL}/data/sensor/dht11-001?limit=1",
                         headers=auth.headers, timeout=30)
            requests.post(f"{FLASK_AGENT_URL}/devices/relay-001/command",
                          json={"cmd": "on"}, headers=auth.headers, timeout=30)
        else:
            # fallback: 调设备状态
            requests.get(f"{SPRINGBOOT_URL}/devices",
                         headers=auth.headers, timeout=30)
    except Exception as e:
        success = False
        error = str(e)[:100]

    elapsed = time.time() - t0
    return {"elapsed_s": round(elapsed, 3), "success": success, "error": error}


def run_group(auth, group_name, runner_fn, rounds):
    """运行指定组的N轮"""
    all_rows = []
    print(f"\n{'='*60}")
    print(f"  {group_name}")
    print(f"{'='*60}")

    for r in range(1, rounds + 1):
        round_times = []
        round_errors = 0
        print(f"\n  --- 第{r}轮 ---")
        for i, task in enumerate(TASKS):
            result = runner_fn(auth, task, i + 1 + (r - 1) * len(TASKS))
            round_times.append(result["elapsed_s"])
            if not result["success"]:
                round_errors += 1

            status = "✓" if result["success"] else "✗"
            blocked = f" blocked={result.get('blocked_ms','-')}" if "blocked_ms" in result else ""
            print(f"    [{status}] {i+1:02d} {task['desc'][:38]:38s} {result['elapsed_s']:.3f}s{blocked}")

            all_rows.append({
                "group": group_name.split(" ")[0],  # 组A/组B/组C
                "round": r,
                "task_idx": i + 1,
                "type": task["type"],
                "desc": task["desc"],
                "elapsed_s": result["elapsed_s"],
                "success": result["success"],
                "error": result.get("error", ""),
                "blocked_ms": result.get("blocked_ms", ""),
            })

            time.sleep(REQUEST_DELAY)

        avg = sum(round_times) / len(round_times) if round_times else 0
        print(f"    --- 第{r}轮: 平均{avg:.3f}s, 出错{round_errors}/{len(TASKS)} ---")

    # 汇总
    times = [r["elapsed_s"] for r in all_rows if r["success"]]
    errors = sum(1 for r in all_rows if not r["success"])
    if times:
        print(f"\n  {group_name} 汇总: 均值{sum(times)/len(times):.3f}s ± {std_dev(times):.3f}s, 出错率{errors/len(all_rows)*100:.1f}%")

    return all_rows


def std_dev(values):
    if len(values) < 2:
        return 0.0
    mean = sum(values) / len(values)
    return (sum((x - mean) ** 2 for x in values) / (len(values) - 1)) ** 0.5


def main():
    parser = argparse.ArgumentParser(description="三组对照实验统一 Benchmark")
    parser.add_argument("--rounds", type=int, default=5, help="每组运行轮数")
    parser.add_argument("--csv", type=str, default=None, help="输出CSV路径")
    parser.add_argument("--groups", type=str, default="A,B,C", help="要跑的组，逗号分隔")
    args = parser.parse_args()
    groups_to_run = [g.strip() for g in args.groups.split(",")]

    print("=" * 65)
    print("  物联网教育实验平台 — 三组对照实验 Benchmark")
    print(f"  时间: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}")
    print(f"  组别: {args.groups} | 每组{args.rounds}轮×{len(TASKS)}任务")
    print(f"  总计: {len(groups_to_run) * args.rounds * len(TASKS)} 次请求")
    print("=" * 65)

    # 认证
    try:
        auth = AuthSession()
        print(f"\n✓ JWT 认证成功")
    except RuntimeError as e:
        print(f"\n✗ 登录失败: {e}")
        sys.exit(1)

    all_rows = []

    if "A" in groups_to_run:
        all_rows += run_group(auth, "组A 双引擎架构", run_group_a, args.rounds)
    if "B" in groups_to_run:
        all_rows += run_group(auth, "组B 阻塞集中式", run_group_b, args.rounds)
    if "C" in groups_to_run:
        all_rows += run_group(auth, "组C 规则引擎", run_group_c, args.rounds)

    # 跨组汇总对比
    print(f"\n{'='*65}")
    print(f"  三组对比汇总")
    print(f"{'='*65}")
    print(f"  {'组别':10s} {'任务数':>6s} {'均值(s)':>8s} {'标准差':>8s} {'出错率':>8s}")
    print(f"  {'-'*45}")

    for group in ["组A", "组B", "组C"]:
        group_rows = [r for r in all_rows if r["group"] == group]
        if not group_rows:
            continue
        times = [r["elapsed_s"] for r in group_rows if r["success"]]
        errors = sum(1 for r in group_rows if not r["success"])
        if times:
            mean = sum(times) / len(times)
            sd = std_dev(times)
            er = errors / len(group_rows) * 100
            print(f"  {group:10s} {len(group_rows):>6d} {mean:>8.3f} {sd:>8.3f} {er:>7.1f}%")

    # CSV
    if args.csv:
        csv_path = args.csv
    else:
        csv_path = f"benchmark_{datetime.now().strftime('%Y%m%d_%H%M%S')}.csv"

    with open(csv_path, "w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=[
            "group", "round", "task_idx", "type", "desc",
            "elapsed_s", "success", "error", "blocked_ms"
        ])
        writer.writeheader()
        writer.writerows(all_rows)

    print(f"\n结果已保存: {csv_path}")
    return csv_path


if __name__ == "__main__":
    main()
