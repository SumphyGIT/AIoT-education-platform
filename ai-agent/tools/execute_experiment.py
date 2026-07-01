# Tools - 执行标准实验
import requests
from config import SPRINGBOOT_URL, AI_AGENT_API_KEY
from datetime import datetime

HEADERS = {"Authorization": f"Bearer {AI_AGENT_API_KEY}", "Content-Type": "application/json"}

EXPERIMENT_MAP = {
    "城市环境监测": "EXP-ENV-001",
    "环境监测": "EXP-ENV-001",
    "智慧路灯": "EXP-LIGHT-001",
    "路灯控制": "EXP-LIGHT-001",
    "公共设施监测": "EXP-FACILITY-001",
    "设施监测": "EXP-FACILITY-001",
    "人流量统计": "EXP-FLOW-001",
    "人流统计": "EXP-FLOW-001",
    "多设备联动": "EXP-COORD-001",
    "设备联动": "EXP-COORD-001",
}

EXPERIMENT_NAMES = {
    "EXP-ENV-001": "城市环境监测",
    "EXP-LIGHT-001": "智慧路灯自动控制",
    "EXP-FACILITY-001": "公共设施状态监测",
    "EXP-FLOW-001": "区域人流统计",
    "EXP-COORD-001": "MQTT多设备联动",
}

def execute_experiment(experiment_name_or_code: str) -> dict:
    """执行标准实验。支持中文名称或实验编码(EXP-xxx)。返回包含逐项校验结果的报告数据。"""
    try:
        code = EXPERIMENT_MAP.get(experiment_name_or_code, experiment_name_or_code)
        exp_name = EXPERIMENT_NAMES.get(code, experiment_name_or_code)
        url = f"{SPRINGBOOT_URL}/api/agent/experiment/auto/{code}"
        resp = requests.post(url, headers=HEADERS, json={"userId": 1}, timeout=30)
        resp.raise_for_status()
        data = resp.json()
        if not data.get("success"):
            return {"success": False, "error": data.get("message", "实验执行失败")}
        result = data.get("data", {})

        # 提取逐项校验结果（Flask Agent auto_verify 返回的 verify_results）
        checks = result.get("verify_results", [])
        items = []
        for c in checks:
            items.append({
                "sensor": c.get("data_type", "?"),
                "avg": c.get("avg", 0),
                "min": c.get("min", 0),
                "max": c.get("max", 0),
                "count": c.get("count", 0),
                "range": c.get("expected_range", "-"),
                "pass": c.get("pass", False),
                "message": c.get("message", "")
            })

        passed_count = sum(1 for i in items if i["pass"])
        total_count = len(items)

        return {
            "success": True,
            "data": {
                "experiment_code": code,
                "experiment_name": exp_name,
                "overall": "pass" if result.get("overall") == "pass" or result.get("success") else "fail",
                "message": result.get("message", ""),
                "items": items,
                "passed_count": passed_count,
                "total_count": total_count,
                "executed_at": datetime.now().strftime("%Y-%m-%d %H:%M:%S")
            }
        }
    except Exception as e:
        return {"success": False, "error": str(e)}
