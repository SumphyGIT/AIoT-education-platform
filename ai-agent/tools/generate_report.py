# Tools - 生成实验报告（返回 Markdown + 图表 URL）
import requests
from config import SPRINGBOOT_URL, AI_AGENT_API_KEY

HEADERS = {"Authorization": f"Bearer {AI_AGENT_API_KEY}"}
from datetime import datetime

# 可生成图表的数据类型
_CHARTABLE_TYPES = {'temperature', 'humidity', 'light', 'distance', 'motion_count'}


def generate_report(device_id: str = None, hours: int = 24) -> dict:
    """根据设备历史数据生成 Markdown 格式的报告，自动附图表链接"""
    try:
        if not device_id:
            return {"success": False, "error": "请指定设备ID"}

        # 获取传感器数据摘要
        url = f"{SPRINGBOOT_URL}/api/data/sensor/{device_id}?limit={hours * 1800}"
        resp = requests.get(url, headers=HEADERS, timeout=10)
        resp.raise_for_status()
        data = resp.json()

        if not data.get("success"):
            return {"success": False, "error": "数据获取失败"}

        records = data.get("data", [])
        if not records:
            return {"success": False, "error": f"设备 {device_id} 在近{hours}小时内无数据"}

        # 按类型分组统计
        types = {}
        for r in records:
            t = r.get("dataType", "unknown")
            if t not in types:
                types[t] = {"values": [], "unit": r.get("unit", "")}
            types[t]["values"].append(r.get("value", 0))

        # 生成 Markdown
        now = datetime.now().strftime("%Y-%m-%d %H:%M")
        md = f"## {device_id} 数据报告\n\n"
        md += f"**生成时间**: {now}\n"
        md += f"**数据范围**: 近 {hours} 小时\n"
        md += f"**数据总量**: {len(records)} 条\n\n"

        chart_urls = {}

        for t, info in types.items():
            vals = info["values"]
            avg_v = sum(vals) / len(vals)
            md += f"### {t}\n"
            md += f"- 记录数: {len(vals)}\n"
            md += f"- 平均值: {avg_v:.1f} {info['unit']}\n"
            md += f"- 最小值: {min(vals):.1f} {info['unit']}\n"
            md += f"- 最大值: {max(vals):.1f} {info['unit']}\n\n"

            # 为可绘图的数据类型生成图表链接
            if t in _CHARTABLE_TYPES and len(vals) > 5:
                try:
                    from .generate_chart import generate_chart
                    chart_result = generate_chart(
                        device_id=device_id, data_type=t,
                        hours=hours,
                        interval_sec=max(60, hours * 60 // 20)  # ~20个聚合点
                    )
                    if chart_result.get("success"):
                        chart_urls[t] = chart_result["data"]["chart_url"]
                except Exception:
                    pass  # 图表生成失败不影响报告

        # 附加图表链接
        if chart_urls:
            md += "### 趋势图表\n\n"
            for t, url in chart_urls.items():
                md += f"- **{t}**: ![]({url})\n"

        return {
            "success": True,
            "data": {
                "report": md,
                "device": device_id,
                "chart_urls": chart_urls
            }
        }
    except Exception as e:
        return {"success": False, "error": str(e)}
