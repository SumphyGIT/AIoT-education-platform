# Tools - 设置告警阈值（阶段1: 只存 DB）
import requests
from config import SPRINGBOOT_URL, AI_AGENT_API_KEY

HEADERS = {"Authorization": f"Bearer {AI_AGENT_API_KEY}", "Content-Type": "application/json"}

def set_threshold(device_id: str, data_type: str, min_value: float = None, max_value: float = None) -> dict:
    """设置传感器告警阈值。阶段1仅存储，不改变实际告警行为。"""
    try:
        url = f"{SPRINGBOOT_URL}/api/threshold"
        body = {
            "deviceId": device_id,
            "dataType": data_type,
            "minValue": min_value,
            "maxValue": max_value
        }
        resp = requests.post(url, headers=HEADERS, json=body, timeout=10)
        resp.raise_for_status()
        data = resp.json()
        return {
            "success": data.get("success", False),
            "data": {
                "message": f"阈值已保存: {device_id} {data_type} [{min_value}, {max_value}]",
                "note": "当前版本阈值保存后需重启 Agent 或下次实验加载生效"
            }
        }
    except Exception as e:
        return {"success": False, "error": str(e)}
