# Tools - 生成传感器趋势图表（matplotlib → PNG → URL）
import os
import uuid
import requests
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
import matplotlib.dates as mdates
from datetime import datetime, timedelta
from config import SPRINGBOOT_URL, AI_AGENT_API_KEY

HEADERS = {"Authorization": f"Bearer {AI_AGENT_API_KEY}"}

# 图表输出目录：nginx 静态文件目录下的 charts/
_CHART_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                          "..", "frontend", "flutter_web", "charts")
_CHART_URL_PREFIX = "/charts"

# 中文字体设置
plt.rcParams['font.sans-serif'] = ['SimHei', 'Microsoft YaHei', 'DejaVu Sans']
plt.rcParams['axes.unicode_minus'] = False

# 数据类型的标签和单位
_TYPE_LABELS = {
    'temperature': ('温度', '°C', '#FF5722'),
    'humidity': ('湿度', '%RH', '#2196F3'),
    'light': ('光照', 'lux', '#FFC107'),
    'distance': ('距离', 'cm', '#9C27B0'),
    'motion_count': ('人流量', '次', '#4CAF50'),
}


def generate_chart(device_id: str = None, data_type: str = None,
                   hours: int = 24, interval_sec: int = 300) -> dict:
    """生成传感器趋势 PNG 图表，返回可访问的 URL"""
    try:
        if not device_id:
            return {"success": False, "error": "请指定设备ID"}
        if not data_type:
            return {"success": False, "error": "请指定数据类型（temperature/humidity/light等）"}

        # 查询聚合数据
        url = (f"{SPRINGBOOT_URL}/api/data/sensor/{device_id}/trend"
               f"?dataType={data_type}&hours={hours}&intervalSec={interval_sec}")
        resp = requests.get(url, headers=HEADERS, timeout=15)
        resp.raise_for_status()
        body = resp.json()

        if not body.get("success"):
            return {"success": False, "error": body.get("message", "数据查询失败")}

        records = body.get("data", [])
        if not records:
            return {"success": False, "error": f"设备 {device_id} 在近{hours}小时内无 {data_type} 数据"}

        # 解析数据点
        times = []
        values = []
        for r in records:
            try:
                t = datetime.fromisoformat(str(r.get("time_bucket", "")))
                v = float(r.get("avg_val", 0))
                times.append(t)
                values.append(v)
            except (ValueError, TypeError):
                continue

        if not times:
            return {"success": False, "error": "数据解析失败"}

        # 生成图表
        label, unit, color = _TYPE_LABELS.get(data_type, (data_type, '', '#4CAF50'))
        title = f"{device_id} - {label}趋势（近{hours}小时）"

        fig, ax = plt.subplots(figsize=(8, 3.5))
        ax.plot(times, values, color=color, linewidth=1.8, marker='o', markersize=3,
                markerfacecolor=color, markeredgewidth=0)
        ax.fill_between(times, values, alpha=0.15, color=color)

        # 格式化时间轴
        if hours <= 2:
            ax.xaxis.set_major_formatter(mdates.DateFormatter('%H:%M'))
            ax.xaxis.set_major_locator(mdates.MinuteLocator(interval=max(1, hours * 60 // 8)))
        elif hours <= 24:
            ax.xaxis.set_major_formatter(mdates.DateFormatter('%H:%M'))
            ax.xaxis.set_major_locator(mdates.HourLocator(interval=max(1, hours // 6)))
        else:
            ax.xaxis.set_major_formatter(mdates.DateFormatter('%m/%d %H:%M'))
            ax.xaxis.set_major_locator(mdates.HourLocator(interval=max(1, hours // 8)))

        ax.set_title(title, fontsize=12, fontweight='bold', pad=10)
        ax.set_ylabel(f'{label} ({unit})', fontsize=10)
        ax.set_xlabel('时间', fontsize=10)
        ax.grid(True, alpha=0.3, linestyle='--')
        ax.tick_params(labelsize=9)
        fig.autofmt_xdate(rotation=30)
        plt.tight_layout()

        # 保存
        os.makedirs(_CHART_DIR, exist_ok=True)
        filename = f"{device_id}_{data_type}_{uuid.uuid4().hex[:8]}.png"
        filepath = os.path.join(_CHART_DIR, filename)
        plt.savefig(filepath, dpi=120, bbox_inches='tight', facecolor='white')
        plt.close()

        # 计算统计
        avg = sum(values) / len(values)
        min_v = min(values)
        max_v = max(values)

        chart_url = f"{_CHART_URL_PREFIX}/{filename}"
        return {
            "success": True,
            "data": {
                "chart_url": chart_url,
                "filename": filename,
                "device_id": device_id,
                "data_type": data_type,
                "hours": hours,
                "point_count": len(values),
                "statistics": {
                    "avg": round(avg, 2),
                    "min": round(min_v, 2),
                    "max": round(max_v, 2),
                    "unit": unit
                }
            }
        }

    except Exception as e:
        return {"success": False, "error": f"图表生成失败: {str(e)}"}
