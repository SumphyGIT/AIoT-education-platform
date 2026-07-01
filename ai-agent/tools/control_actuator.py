# Tools - 控制执行器（LED/继电器）
import requests
from config import SPRINGBOOT_URL, AI_AGENT_API_KEY

HEADERS = {"Authorization": f"Bearer {AI_AGENT_API_KEY}", "Content-Type": "application/json"}

ACTUATOR_MAP = {
    "led": "led-001",
    "LED": "led-001",
    "led-001": "led-001",
    "继电器": "relay-001",
    "relay": "relay-001",
    "relay-001": "relay-001",
}

def control_actuator(device_name: str, action: str) -> dict:
    """控制LED或继电器。action: on/off/toggle"""
    try:
        device_id = ACTUATOR_MAP.get(device_name, device_name)
        url = f"{SPRINGBOOT_URL}/api/actuator/control"
        body = {"deviceId": device_id, "action": action.lower()}
        resp = requests.post(url, headers=HEADERS, json=body, timeout=10)
        resp.raise_for_status()
        data = resp.json()
        return {
            "success": data.get("success", False),
            "data": {"device": device_id, "action": action, "result": data.get("message", "")}
        }
    except Exception as e:
        return {"success": False, "error": str(e)}
