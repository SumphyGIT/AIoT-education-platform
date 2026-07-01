"""
规则引擎模块 (M2 新增)
职责:
  1. 后台线程每15秒扫描 alert_log 中 rule_processed=0 的告警
  2. 按 device_id + sensor_field 匹配 automation_rules 表
  3. 触发时调用 SpringBoot ActuatorController 下发控制指令
  4. 标记告警已处理（防止重复触发）

关键适配:
  - alert_type 实际值仅3种(threshold/data_anomaly/device_offline)，非传感器级别
  - 改用 message 关键词映射 sensor_field（如含"温度"→temperature）
  - 实际数值从 message 正则提取
"""
import logging
import os
import re
import threading
import time
from datetime import datetime

logger = logging.getLogger(__name__)

# ---------- 全局注入句柄 ----------
_db_getter = None
_springboot_base_url = None
_actuator_endpoint = "/api/actuator/control"
_api_key = os.environ.get('AI_AGENT_API_KEY', 'changeme')  # SpringBoot API Key

# ---------- message 关键词 → sensor_field 映射 ----------
# 注意: 与 alert_type 无关，直接从告警消息文本推断传感器字段
MESSAGE_TO_SENSOR_FIELD = [
    # (关键词, sensor_field) — 按顺序匹配，命中即停
    ('温度', 'temperature'),
    ('temperature', 'temperature'),       # 英文 fallback
    ('湿度', 'humidity'),
    ('humidity', 'humidity'),             # 英文 fallback
    ('光照', 'light'),
    ('light', 'light'),                   # 英文 fallback
    ('距离', 'distance'),
    ('distance', 'distance'),             # 英文 fallback
    ('满溢', 'distance'),
    ('倾斜', 'tilt'),
    ('tilt', 'tilt'),                     # 英文 fallback
    ('人流量', 'motion_count'),
    ('人体', 'motion'),
    ('motion', 'motion'),                 # 英文 fallback
    ('LED', 'led_state'),
    ('继电器', 'relay_state'),
    ('relay', 'relay_state'),             # 英文 fallback
]


# ---------- 初始化 ----------
def init_rule_engine(db_getter_func, springboot_base_url):
    global _db_getter, _springboot_base_url
    _db_getter = db_getter_func
    _springboot_base_url = springboot_base_url.rstrip('/')
    logger.info("Rule engine initialized, SpringBoot target: %s", _springboot_base_url)


# ---------- 后台线程启动 ----------
def start_rule_processor(interval_seconds=15):
    if not _db_getter or not _springboot_base_url:
        logger.error("Rule engine not initialized, call init_rule_engine() first.")
        return
    thread = threading.Thread(target=_rule_worker, args=(interval_seconds,), daemon=True)
    thread.start()
    logger.info("Rule processor thread started, interval=%ds", interval_seconds)


# ---------- 工作循环 ----------
def _rule_worker(interval):
    while True:
        try:
            _process_pending_alerts()
        except Exception as e:
            logger.error("Rule worker cycle error: %s", e, exc_info=True)
        time.sleep(interval)


# ---------- 辅助: message → sensor_field ----------
def _extract_sensor_field(message):
    """从告警消息文本中推断传感器字段"""
    if not message:
        return None
    for keyword, field in MESSAGE_TO_SENSOR_FIELD:
        if keyword in message:
            return field
    return None


# ---------- 辅助: message → actual_value ----------
def _extract_actual_value_from_message(message):
    """从告警 message 中提取实际数值。
    示例: "温度过高告警: 36.5°C > 35°C 阈值" → 36.5
          "湿度过高告警: 82.3% > 80% 阈值" → 82.3
          "人流量累计较高: 250 次" → 250
    """
    if not message:
        return None
    # 尝试匹配 "告警: 数字" 或 "较高: 数字" 模式
    match = re.search(r'[:：]\s*(\d+\.?\d*)', message)
    if match:
        return float(match.group(1))
    # fallback: 匹配第一个数字
    match = re.search(r'(\d+\.?\d*)', message)
    if match:
        return float(match.group(1))
    return None


# ---------- 辅助: 数值比较 ----------
def _compare_values(actual, op, threshold):
    if op == '>':
        return actual > threshold
    elif op == '<':
        return actual < threshold
    elif op == '>=':
        return actual >= threshold
    elif op == '<=':
        return actual <= threshold
    elif op in ('==', '='):
        return actual == threshold
    else:
        logger.warning("Unsupported condition_op: %s", op)
        return False


# ---------- 辅助: 标记已处理 ----------
def _mark_alerts_processed(cursor, alert_ids):
    if not alert_ids:
        return
    placeholders = ','.join(['%s'] * len(alert_ids))
    cursor.execute(
        f"UPDATE alert_log SET rule_processed = 1 WHERE id IN ({placeholders})",
        alert_ids
    )


# ---------- 核心处理逻辑 ----------
def _process_pending_alerts():
    """
    适配实际表结构：
    - alert_log: device_id, alert_type, message, resolved, rule_processed
    - automation_rules: sensor_device, sensor_field, condition_op, condition_value,
                         action_device, action_cmd, cooldown_sec, last_triggered_at
    - ActuatorController: POST /api/actuator/control 接收 {"deviceId": "...", "action": "on/off/toggle"}
    """
    conn = _db_getter()
    try:
        with conn.cursor() as cursor:
            # Step 1: 捞取未处理的活跃告警（5分钟内）
            sql_fetch = """
                SELECT id, device_id, alert_type, message, created_at
                FROM alert_log
                WHERE rule_processed = 0 AND resolved = 0
                  AND created_at > DATE_SUB(NOW(), INTERVAL 5 MINUTE)
                ORDER BY created_at ASC
                LIMIT 50
            """
            cursor.execute(sql_fetch)
            pending_alerts = cursor.fetchall()

            if not pending_alerts:
                return

            # Step 2: 读取所有启用的规则
            cursor.execute("""
                SELECT id, rule_name, sensor_device, sensor_field, condition_op,
                       condition_value, action_device, action_cmd, cooldown_sec,
                       last_triggered_at
                FROM automation_rules
                WHERE enabled = 1
            """)
            rules = cursor.fetchall()

            if not rules:
                _mark_alerts_processed(cursor, [a['id'] for a in pending_alerts])
                conn.commit()
                return

            # Step 3: 匹配逻辑
            for alert in pending_alerts:
                # 3a. 从 message 推断 sensor_field
                sensor_field = _extract_sensor_field(alert['message'])
                if not sensor_field:
                    # 无法推断（如 device_offline 告警），标记已处理
                    continue

                # 3b. 查找匹配规则（按 sensor_device + sensor_field）
                matched_rule = None
                for rule in rules:
                    if (rule['sensor_device'] == alert['device_id']
                            and rule['sensor_field'] == sensor_field):
                        matched_rule = rule
                        break

                if not matched_rule:
                    continue

                # 3c. 从 message 提取实际数值并比较
                actual_value = _extract_actual_value_from_message(alert['message'])
                if actual_value is None:
                    logger.debug("Cannot parse actual_value from message: %s", alert['message'])
                    continue

                if not _compare_values(actual_value, matched_rule['condition_op'],
                                       matched_rule['condition_value']):
                    continue  # 不满足阈值条件

                # 3d. 冷却检查
                if matched_rule.get('last_triggered_at'):
                    cooldown = matched_rule.get('cooldown_sec', 5)
                    delta = datetime.now() - matched_rule['last_triggered_at']
                    if isinstance(delta, float):  # timedelta comparison
                        pass
                    if delta.total_seconds() < cooldown:
                        logger.debug("Rule %s in cooldown, skip", matched_rule['id'])
                        continue

                # 3e. 执行动作: 调用 SpringBoot ActuatorController
                import requests
                payload = {
                    "deviceId": matched_rule['action_device'],
                    "action": matched_rule['action_cmd']
                }
                try:
                    url = f"{_springboot_base_url}{_actuator_endpoint}"
                    rule_trace_id = f"rule-{int(time.time()*1000)}-{alert['id']}"
                    headers = {
                        "Authorization": f"Bearer {_api_key}",
                        "X-Trace-Id": rule_trace_id
                    }
                    resp = requests.post(url, json=payload, headers=headers, timeout=5)
                    if resp.status_code in (200, 201):
                        logger.info("Rule triggered: alert_id=%d, rule=%s, action=%s",
                                    alert['id'], matched_rule['rule_name'],
                                    matched_rule['action_cmd'],
                                    extra={'trace_id': rule_trace_id})
                        cursor.execute(
                            "UPDATE automation_rules SET last_triggered_at = NOW() WHERE id = %s",
                            (matched_rule['id'],)
                        )
                    else:
                        logger.warning("Rule trigger failed (HTTP %d): alert_id=%d",
                                       resp.status_code, alert['id'])
                except Exception as e:
                    logger.error("Rule trigger exception: alert_id=%d, err=%s",
                                 alert['id'], e)

                # 无论成败，标记告警已处理
                _mark_alerts_processed(cursor, [alert['id']])

            conn.commit()

    except Exception as e:
        logger.error("_process_pending_alerts fatal: %s", e, exc_info=True)
        conn.rollback()
    finally:
        conn.close()
