# Tools - 获取传感器历史数据
import requests
from datetime import datetime, timedelta
from config import SPRINGBOOT_URL, AI_AGENT_API_KEY

HEADERS = {"Authorization": f"Bearer {AI_AGENT_API_KEY}"}

def get_sensor_data(device_id: str, hours: int = 1) -> dict:
    """获取指定设备最近N小时的传感器数据，含在线状态检查"""
    try:
        limit = hours * 1800  # 约2秒一条

        # 先查设备状态
        status_url = f"{SPRINGBOOT_URL}/api/devices/{device_id}"
        status_resp = requests.get(status_url, headers=HEADERS, timeout=5)
        device_online = True
        last_online = None
        if status_resp.status_code == 200:
            dev = status_resp.json().get("data", {})
            device_online = dev.get("status") == "online"
            last_online = dev.get("lastOnlineAt")

        # 查询数据
        url = f"{SPRINGBOOT_URL}/api/data/sensor/{device_id}?limit={limit}"
        resp = requests.get(url, headers=HEADERS, timeout=10)
        if resp.status_code == 404:
            return {"success": False, "error": f"设备 {device_id} 不存在"}
        resp.raise_for_status()
        data = resp.json()
        if not data.get("success"):
            return {"success": False, "error": data.get("message", "查询失败")}

        records = data.get("data", [])
        types = {}
        for r in records:
            t = r.get("dataType", "unknown")
            if t not in types:
                types[t] = {"values": [], "unit": r.get("unit", "")}
            types[t]["values"].append(r.get("value", 0))

        summary = {}
        for t, info in types.items():
            vals = info["values"]
            summary[t] = {
                "count": len(vals),
                "avg": round(sum(vals) / len(vals), 2) if vals else 0,
                "min": min(vals) if vals else 0,
                "max": max(vals) if vals else 0,
                "unit": info["unit"]
            }

        return {
            "success": True,
            "data": summary,
            "device_id": device_id,
            "device_online": device_online,
            "last_online": last_online,
            "data_freshness_warning": (
                f"注意：设备 {device_id} 当前离线（最后在线: {last_online}），"
                f"以下数据来自历史记录，并非实时数据。"
                if not device_online and records else None
            )
        }
    except Exception as e:
        return {"success": False, "error": str(e)}
