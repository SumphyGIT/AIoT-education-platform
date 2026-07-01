"""
告警调度模块 (M1 拆分)
职责: check_alerts() 阈值对比 + alert_log 生成 + 告警冷却去重
约束: 保留现有 resolved 状态更新逻辑，扫描窗口与锁机制不改动
"""
import logging
import time

logger = logging.getLogger(__name__)


def check_alerts(db, cursor, device_id, data, alert_cooldown):
    """自动校验与告警生成 —— 增强版（从 app.py 原样提取）

    Args:
        db:        pymysql 数据库连接
        cursor:    pymysql cursor (已打开的)
        device_id: 设备 ID (网关级, 如 esp32-001)
        data:      传感器数据 dict
        alert_cooldown: 告警冷却 dict (key="device_id:message" → last_timestamp)
    """
    alerts = []

    # 温度阈值检查
    if 'temperature' in data:
        temp = data['temperature']
        if temp > 35.0:
            alerts.append(('threshold', 'critical', f'温度过高告警: {temp}°C > 35°C 阈值'))
        elif temp > 30.0:
            alerts.append(('threshold', 'warning', f'温度偏高提醒: {temp}°C'))
        elif temp < 10.0:
            alerts.append(('threshold', 'warning', f'温度过低告警: {temp}°C < 10°C 阈值'))

    # 湿度阈值检查
    if 'humidity' in data:
        hum = data['humidity']
        if hum > 90.0:
            alerts.append(('threshold', 'warning', f'湿度过高告警: {hum}% > 90%'))
        elif hum < 20.0:
            alerts.append(('threshold', 'warning', f'湿度过低告警: {hum}% < 20%'))

    # 光照检查
    if 'light' in data:
        light = data['light']
        if light < 100:
            alerts.append(('threshold', 'info', f'环境光照极低: {light} lux'))
        elif light > 3900:
            alerts.append(('threshold', 'info', f'环境光照极强: {light} lux'))

    # 距离检查 (满溢检测)
    if 'distance' in data:
        dist = data['distance']
        if 0 < dist < 10.0:
            alerts.append(('data_anomaly', 'warning', f'距离过近(可能满溢): {dist}cm < 10cm'))
        elif dist < 5.0:
            alerts.append(('data_anomaly', 'critical', f'紧急满溢告警: {dist}cm < 5cm'))

    # 倾斜告警
    if data.get('tilt'):
        alerts.append(('data_anomaly', 'critical', '井盖/设施倾斜告警！请立即检查'))

    # 人体检测计数异常
    if 'motion_count' in data and data['motion_count'] > 200:
        alerts.append(('data_anomaly', 'info', f'人流量累计较高: {data["motion_count"]} 次'))

    # 写入告警（60秒冷却 + UPSERT去重）
    now = time.time()
    for alert_type, severity, message in alerts:
        cooldown_key = f"{device_id}:{message}"
        last_time = alert_cooldown.get(cooldown_key, 0)
        if now - last_time < 60:
            continue  # 冷却中，跳过
        alert_cooldown[cooldown_key] = now
        # UPSERT: 同设备同消息的未解决告警只保留一条，更新时间戳
        cursor.execute(
            "SELECT id FROM alert_log WHERE device_id=%s AND message=%s AND resolved=0 LIMIT 1",
            (device_id, message)
        )
        existing = cursor.fetchone()
        if existing:
            cursor.execute("UPDATE alert_log SET created_at=NOW() WHERE id=%s", (existing[0],))
        else:
            cursor.execute(
                """INSERT INTO alert_log (device_id, alert_type, severity, message)
                VALUES (%s, %s, %s, %s)""",
                (device_id, alert_type, severity, message)
            )
        logger.warning(f"[ALERT] [{severity.upper()}] {device_id}: {message}")
