"""AI Tool: 按 TraceID 查询设备消息完整处理链路"""
import requests


def query_trace_by_id(trace_id: str) -> str:
    """根据 TraceID 查询设备消息的完整处理链路日志。
    适用于排障场景，可查看消息从 MQTT 接收到规则引擎触发的全部环节。

    Args:
        trace_id: 例如 "esp32-001-1782107163732-62050" 或 "rule-1782107163732-62050"
    """
    try:
        url = f"http://127.0.0.1:5000/api/trace/{trace_id}"
        resp = requests.get(url, timeout=5)
        if resp.status_code != 200:
            return f"查询失败，HTTP {resp.status_code}"
        data = resp.json()
        total = data.get('total', 0)
        logs = data.get('logs', [])
        if total == 0:
            return f"未找到 TraceID 为 {trace_id} 的日志记录。"

        lines = [f"找到 {total} 条记录："]
        for log in logs[:20]:
            lines.append(f"[{log['timestamp']}] {log['level']}: {log['message']}")
        if total > 20:
            lines.append(f"... 还有 {total - 20} 条记录未显示")
        return "\n".join(lines)
    except Exception as e:
        return f"查询异常: {str(e)}"
