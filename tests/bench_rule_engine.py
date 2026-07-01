#!/usr/bin/env python3
"""
组C对照实验——简单规则引擎模拟
跳过认知智能体层，直接用预设脚本调用IoT执行引擎API。
不涉及自然语言理解，模拟纯规则驱动的调度模式。

用法: python bench_rule_engine.py [--rounds 5] [--csv output.csv]
"""
import requests
import json
import time
import sys
import csv
import argparse
from datetime import datetime

# ============ 配置 ============
FLASK_AGENT_URL = "http://localhost:5000/api/agent"
SPRINGBOOT_URL = "http://localhost:8080/api"
REQUEST_DELAY = 0.3  # 请求间隔(秒)，模拟连续任务

# ============ 20个典型服务请求 ============
# 4类×5个：传感器查询、标准实验、执行器控制、复合任务
TASKS = [
    # --- 传感器数据查询 ×5 ---
    {"type": "sensor_query", "endpoint": f"{SPRINGBOOT_URL}/data/sensor/dht11-001?limit=60",
     "method": "GET", "desc": "查询dht11-001过去1小时温湿度"},
    {"type": "sensor_query", "endpoint": f"{SPRINGBOOT_URL}/data/sensor/photo-001?limit=60",
     "method": "GET", "desc": "查询photo-001过去1小时光照"},
    {"type": "sensor_query", "endpoint": f"{SPRINGBOOT_URL}/data/sensor/pir-001?limit=60",
     "method": "GET", "desc": "查询pir-001运动检测记录"},
    {"type": "sensor_query", "endpoint": f"{SPRINGBOOT_URL}/data/sensor/ultrasonic-001?limit=30",
     "method": "GET", "desc": "查询ultrasonic-001最近30条距离数据"},
    {"type": "sensor_query", "endpoint": f"{SPRINGBOOT_URL}/data/sensor/tilt-001?limit=30",
     "method": "GET", "desc": "查询tilt-001倾斜状态"},

    # --- 标准实验执行 ×5 ---
    {"type": "experiment", "endpoint": f"{FLASK_AGENT_URL}/auto_execute/EXP-ENV-001",
     "method": "POST", "body": {"user_id": 1}, "desc": "运行城市环境监测实验"},
    {"type": "experiment", "endpoint": f"{FLASK_AGENT_URL}/auto_execute/EXP-LIGHT-001",
     "method": "POST", "body": {"user_id": 1}, "desc": "运行智慧路灯自动控制实验"},
    {"type": "experiment", "endpoint": f"{FLASK_AGENT_URL}/auto_execute/EXP-FACILITY-001",
     "method": "POST", "body": {"user_id": 1}, "desc": "运行公共设施状态监测实验"},
    {"type": "experiment", "endpoint": f"{FLASK_AGENT_URL}/auto_execute/EXP-PEOPLE-001",
     "method": "POST", "body": {"user_id": 1}, "desc": "运行区域人流统计实验"},
    {"type": "experiment", "endpoint": f"{FLASK_AGENT_URL}/auto_execute/EXP-LINKAGE-001",
     "method": "POST", "body": {"user_id": 1}, "desc": "运行MQTT多设备联动实验"},

    # --- 执行器控制 ×5 ---
    {"type": "actuator", "endpoint": f"{FLASK_AGENT_URL}/devices/led-001/command",
     "method": "POST", "body": {"cmd": "on", "params": {"brightness": 200}}, "desc": "打开LED亮度200"},
    {"type": "actuator", "endpoint": f"{FLASK_AGENT_URL}/devices/led-001/command",
     "method": "POST", "body": {"cmd": "on", "params": {"brightness": 50}}, "desc": "LED亮度设为50"},
    {"type": "actuator", "endpoint": f"{FLASK_AGENT_URL}/devices/led-001/command",
     "method": "POST", "body": {"cmd": "off"}, "desc": "关闭LED"},
    {"type": "actuator", "endpoint": f"{FLASK_AGENT_URL}/devices/relay-001/command",
     "method": "POST", "body": {"cmd": "on"}, "desc": "吸合继电器"},
    {"type": "actuator", "endpoint": f"{FLASK_AGENT_URL}/devices/relay-001/command",
     "method": "POST", "body": {"cmd": "off"}, "desc": "断开继电器"},

    # --- 复合任务（≥2步） ×5 ---
    {"type": "compound", "steps": [
        ("GET", f"{SPRINGBOOT_URL}/data/sensor/dht11-001?limit=1"),
        ("POST", f"{FLASK_AGENT_URL}/auto_execute/EXP-ENV-001", {"user_id": 1}),
    ], "desc": "先查温度再跑环境监测实验"},
    {"type": "compound", "steps": [
        ("GET", f"{SPRINGBOOT_URL}/data/sensor/photo-001?limit=1"),
        ("POST", f"{FLASK_AGENT_URL}/devices/led-001/command", {"cmd": "on", "params": {"brightness": 128}}),
    ], "desc": "查光照后开LED半亮"},
    {"type": "compound", "steps": [
        ("GET", f"{SPRINGBOOT_URL}/data/sensor/dht11-001?limit=1"),
        ("POST", f"{FLASK_AGENT_URL}/auto_execute/EXP-LIGHT-001", {"user_id": 1}),
        ("POST", f"{FLASK_AGENT_URL}/devices/led-001/command", {"cmd": "off"}),
    ], "desc": "查温湿度→跑路灯实验→关LED"},
    {"type": "compound", "steps": [
        ("GET", f"{SPRINGBOOT_URL}/data/sensor/pir-001?limit=5"),
        ("POST", f"{FLASK_AGENT_URL}/auto_execute/EXP-PEOPLE-001", {"user_id": 1}),
    ], "desc": "查PIR记录后跑人流统计"},
    {"type": "compound", "steps": [
        ("GET", f"{SPRINGBOOT_URL}/data/sensor/ultrasonic-001?limit=1"),
        ("POST", f"{FLASK_AGENT_URL}/auto_execute/EXP-FACILITY-001", {"user_id": 1}),
        ("POST", f"{FLASK_AGENT_URL}/devices/relay-001/command", {"cmd": "toggle"}),
    ], "desc": "查距离→设施监测→切换继电器"},
]


class AuthSession:
    """SpringBoot JWT 认证"""
    def __init__(self, base_url, username="admin", password="123456"):
        self.base_url = base_url
        self.token = None
        r = requests.post(f"{base_url}/auth/login",
                          json={"username": username, "password": password}, timeout=10)
        data = r.json()
        if data.get("success"):
            self.token = data.get("data", {}).get("token", "")
        if not self.token:
            raise RuntimeError(f"登录失败: {data}")

    def get(self, url):
        return requests.get(url, headers={"Authorization": f"Bearer {self.token}"}, timeout=30)

    def post(self, url, json_data=None):
        return requests.post(url, json=json_data or {},
                             headers={"Authorization": f"Bearer {self.token}"}, timeout=30)


def run_single_task(task, auth, task_idx):
    """执行单个任务并返回耗时和状态"""
    t0 = time.time()
    success = True
    error_msg = None

    try:
        if task["type"] == "compound":
            for step_method, step_url, *step_body in task["steps"]:
                body = step_body[0] if step_body else None
                if step_method == "GET":
                    auth.get(step_url)
                else:
                    auth.post(step_url, body)
        elif task["method"] == "GET":
            auth.get(task["endpoint"])
        else:
            auth.post(task["endpoint"], task.get("body"))
    except Exception as e:
        success = False
        error_msg = str(e)[:100]

    elapsed = time.time() - t0
    return {
        "task_idx": task_idx,
        "type": task["type"],
        "desc": task["desc"],
        "elapsed_s": round(elapsed, 3),
        "success": success,
        "error": error_msg,
    }


def run_round(auth, round_num):
    """执行一轮（20个任务）"""
    results = []
    errors_this_round = 0
    total_time = 0.0

    print(f"\n{'='*50}")
    print(f"  组C 规则引擎 — 第 {round_num} 轮")
    print(f"{'='*50}")

    for i, task in enumerate(TASKS):
        result = run_single_task(task, auth, i + 1)
        results.append(result)
        total_time += result["elapsed_s"]
        if not result["success"]:
            errors_this_round += 1

        status = "✓" if result["success"] else "✗"
        print(f"  [{status}] 任务{i+1:02d} {task['desc'][:40]:40s} {result['elapsed_s']:.3f}s")

        time.sleep(REQUEST_DELAY)

    avg_time = total_time / len(TASKS)
    error_rate = errors_this_round / len(TASKS) * 100
    print(f"  --- 第{round_num}轮汇总: 平均{avg_time:.3f}s, 出错{errors_this_round}/{len(TASKS)} ({error_rate:.1f}%) ---")
    return results, avg_time, error_rate


def main():
    parser = argparse.ArgumentParser(description="组C 规则引擎对照实验")
    parser.add_argument("--rounds", type=int, default=5, help="运行轮数")
    parser.add_argument("--csv", type=str, default=None, help="输出CSV路径")
    args = parser.parse_args()

    print("=" * 60)
    print("  组C 对照实验 — 简单规则引擎架构")
    print(f"  时间: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}")
    print(f"  轮数: {args.rounds} | 每轮任务: {len(TASKS)}")
    print("=" * 60)

    # 登录
    try:
        auth = AuthSession(SPRINGBOOT_URL)
        print(f"\n✓ JWT 认证成功")
    except RuntimeError as e:
        print(f"\n✗ 登录失败: {e}")
        sys.exit(1)

    all_results = []
    round_summaries = []

    for r in range(1, args.rounds + 1):
        results, avg_time, error_rate = run_round(auth, r)
        all_results.extend(results)
        round_summaries.append({
            "round": r,
            "avg_time_s": round(avg_time, 3),
            "error_rate_pct": round(error_rate, 1),
        })

    # 汇总统计
    times = [r["elapsed_s"] for r in all_results if r["success"]]
    errors = sum(1 for r in all_results if not r["success"])
    total = len(all_results)

    print(f"\n{'='*60}")
    print(f"  组C 规则引擎 — 最终汇总")
    print(f"  总任务数: {total} (={args.rounds}轮×{len(TASKS)}任务)")
    print(f"  平均耗时: {sum(times)/len(times):.3f}s ± {std_dev(times):.3f}s" if times else "  无成功数据")
    print(f"  出错率: {errors}/{total} ({errors/total*100:.1f}%)")
    print(f"{'='*60}")

    # CSV 输出
    if args.csv:
        csv_path = args.csv
    else:
        csv_path = f"bench_rule_engine_{datetime.now().strftime('%Y%m%d_%H%M%S')}.csv"

    with open(csv_path, "w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=[
            "round", "task_idx", "type", "desc", "elapsed_s", "success", "error"
        ])
        writer.writeheader()
        for i, r in enumerate(all_results):
            round_num = i // len(TASKS) + 1
            writer.writerow({
                "round": round_num,
                "task_idx": r["task_idx"],
                "type": r["type"],
                "desc": r["desc"],
                "elapsed_s": r["elapsed_s"],
                "success": r["success"],
                "error": r.get("error", ""),
            })

    print(f"\n结果已保存: {csv_path}")
    return csv_path


def std_dev(values):
    """标准差"""
    if len(values) < 2:
        return 0.0
    mean = sum(values) / len(values)
    variance = sum((x - mean) ** 2 for x in values) / (len(values) - 1)
    return variance ** 0.5


if __name__ == "__main__":
    main()
