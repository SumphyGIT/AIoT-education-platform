# Tools - 查询设备在线状态
import requests
from config import SPRINGBOOT_URL, AI_AGENT_API_KEY

HEADERS = {"Authorization": f"Bearer {AI_AGENT_API_KEY}"}

def query_device_status(device_id: str = None) -> dict:
    """查询所有设备或指定设备的在线状态"""
    try:
        if device_id:
            url = f"{SPRINGBOOT_URL}/api/devices/{device_id}"
        else:
            url = f"{SPRINGBOOT_URL}/api/devices"
        resp = requests.get(url, headers=HEADERS, timeout=10)
        resp.raise_for_status()
        data = resp.json()
        if not data.get("success"):
            return {"success": False, "error": data.get("message", "查询失败")}
        devices = data.get("data", [])
        if not isinstance(devices, list):
            devices = [devices]
        result = []
        for d in devices:
            result.append({
                "deviceId": d.get("deviceId", "?"),
                "name": d.get("deviceName", "?"),
                "status": d.get("status", "?"),
                "type": d.get("deviceType", "?"),
                "category": d.get("deviceCategory", "?")
            })
        return {"success": True, "data": result}
    except Exception as e:
        return {"success": False, "error": str(e)}
