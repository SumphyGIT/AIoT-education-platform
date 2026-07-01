"""
MQTT 监听模块 (M1 拆分)
职责:
  1. MQTT on_connect / on_message 回调
  2. 原始 Topic 解析 + JSON Payload 拆包
  3. 数据入库 sensor_data（仅写入）
  4. send_device_command —— 向 ESP32 下发 MQTT 指令
  5. _do_simulate —— 模拟设备数据（用于无硬件演示）
  6. init_mqtt —— MQTT 客户端启动

关键约束:
  - 告警逻辑委托给 alert_scheduler.check_alerts()，本模块不含告警业务逻辑
  - TODO: trace_id = f"{device_id}-{int(time.time()*1000)}"
    待 sensor_data 表增加 trace_id 列后写入
"""
import json
import logging
import threading
import time
import random

import paho.mqtt.client as mqtt

from .alert_scheduler import check_alerts

logger = logging.getLogger(__name__)

HEARTBEAT_TIMEOUT = 60  # 硬编码 = app.py 原值


# ============ MQTT 回调工厂 ============

def create_mqtt_callbacks(get_db, device_cache, device_cache_lock,
                          device_heartbeat, alert_cooldown, mqtt_client_ref):
    """创建 MQTT on_connect / on_message 回调（闭包注入共享状态）

    Args:
        get_db:              数据库连接工厂函数
        device_cache:        设备数据缓存 dict (shared)
        device_cache_lock:   threading.Lock (shared)
        device_heartbeat:    设备心跳记录 dict (shared)
        alert_cooldown:      告警冷却 dict (shared)
        mqtt_client_ref:     [mqtt_client] — 单元素列表, 用于延迟引用

    Returns:
        (on_connect, on_message, mqtt_state_dict)
        mqtt_state_dict 含 'connected', 'latency_ms', 'last_arrival' 键
    """
    mqtt_state = {
        'connected': False,
        'latency_ms': 0,
        'last_arrival': 0.0,
    }

    def on_connect(client, userdata, flags, rc):
        mqtt_state['connected'] = True
        mqtt_client_ref[0] = client
        logger.info(f"MQTT connected with result code {rc}")
        topics = [
            ("iot/esp32/+/data", 1),
            ("iot/esp32/+/status", 1),
            ("iot/sensor/+/+/+", 1),
            ("iot/actuator/+/+/status", 1),
        ]
        for topic, qos in topics:
            client.subscribe(topic, qos)
        logger.info(f"Subscribed to {len(topics)} MQTT topic patterns")

    def on_message(client, userdata, msg):
        try:
            payload = json.loads(msg.payload.decode('utf-8'))
            topic = msg.topic
            device_id = payload.get('device_id', 'unknown')

            # 生成 TraceID: {device_id}-{timestamp_ms}-{thread}
            trace_id = f"{device_id}-{int(time.time()*1000)}-{threading.get_ident()%1000:03d}"
            # TODO: 待 sensor_data 表增加 trace_id 列后写入
            logger.info("MQTT message received", extra={'trace_id': trace_id})

            # 计算延迟: 距上一条消息的间隔 (ESP32 2秒上报，正常约2000ms)
            now = time.time()
            if mqtt_state['last_arrival'] > 0:
                mqtt_state['latency_ms'] = round((now - mqtt_state['last_arrival']) * 1000)
            mqtt_state['last_arrival'] = now

            with device_cache_lock:
                device_cache[device_id] = {
                    'topic': topic,
                    'data': payload,
                    'updated_at': now
                }
                device_heartbeat[device_id] = now

            # 异步处理传感器数据
            threading.Thread(
                target=_process_sensor_data,
                args=(get_db, device_id, topic, payload, device_cache_lock,
                      device_heartbeat, alert_cooldown, trace_id),
                daemon=True
            ).start()

        except json.JSONDecodeError:
            logger.warning(f"Non-JSON MQTT message on {msg.topic}")
        except Exception as e:
            logger.error(f"Error processing MQTT message: {e}")

    return on_connect, on_message, mqtt_state


# ============ 传感器数据处理（私有） ============

def _process_sensor_data(get_db, device_id, topic, payload,
                         device_cache_lock, device_heartbeat, alert_cooldown,
                         trace_id='N/A'):
    """处理传感器数据: 存储 + 委托告警检查"""
    log_extra = {'trace_id': trace_id}
    db = get_db()
    try:
        with db.cursor() as cursor:
            # 更新设备在线状态
            cursor.execute(
                "UPDATE device SET status='online', last_online_at=NOW() WHERE device_id=%s",
                (device_id,)
            )

            # 存储传感器数据 — 按类型拆分到对应逻辑设备
            data = payload.get('data', payload)
            if isinstance(data, dict):
                data_mapping = {
                    'temperature':    ('temperature',  '°C',    'dht11-001'),
                    'humidity':       ('humidity',     '%RH',   'dht11-001'),
                    'light':          ('light',        'lux',   'photo-001'),
                    'distance':       ('distance',     'cm',    'ultrasonic-001'),
                    'motion':         ('motion',       'bool',  'pir-001'),
                    'motion_count':   ('motion_count', 'count', 'pir-001'),
                    'tilt':           ('tilt',         'bool',  'tilt-001'),
                    'led_state':      ('led_state',    'bool',  'led-001'),
                    'led_brightness': ('led_brightness','pwm',   'led-001'),
                    'relay_state':    ('relay_state',  'bool',  'relay-001'),
                }

                updated_devices = set()
                for key, (data_type, unit, target_device_id) in data_mapping.items():
                    if key in data:
                        value = data[key]
                        if isinstance(value, bool):
                            value = 1 if value else 0
                        # 写入逻辑设备数据
                        cursor.execute(
                            """INSERT INTO sensor_data (device_id, data_type, value, unit)
                            VALUES (%s, %s, %s, %s)""",
                            (target_device_id, data_type, float(value), unit)
                        )
                        # 同步写入网关聚合数据
                        cursor.execute(
                            """INSERT INTO sensor_data (device_id, data_type, value, unit)
                            VALUES (%s, %s, %s, %s)""",
                            (device_id, data_type, float(value), unit)
                        )
                        # 计数器 +1
                        cursor.execute(
                            "UPDATE data_point_counter SET total_count = total_count + 2 WHERE id=1"
                        )
                        # 标记对应设备在线（DB + 内存缓存）
                        if target_device_id not in updated_devices:
                            cursor.execute(
                                "UPDATE device SET status='online', last_online_at=NOW() WHERE device_id=%s",
                                (target_device_id,)
                            )
                            updated_devices.add(target_device_id)
                            with device_cache_lock:
                                device_heartbeat[target_device_id] = time.time()

                # TODO: trace_id 预埋点位
                # trace_id = f"{device_id}-{int(time.time()*1000)}"
                # 待 sensor_data 表增加 trace_id 列后写入

                # 委托告警检查（不在本模块内实现告警逻辑）
                check_alerts(db, cursor, device_id, data, alert_cooldown)

        db.commit()

        # 归档：每设备保留最新 1000 条，溢出移至 archive
        _archive_old_data(db)

    except Exception as e:
        logger.error(f"Error storing sensor data: {e}")
        db.rollback()
    finally:
        db.close()


def _archive_old_data(db):
    """数据归档（best-effort，不影响主流程）"""
    try:
        with db.cursor() as cur:
            cur.execute("""
                INSERT INTO sensor_data_archive
                SELECT * FROM sensor_data s
                WHERE s.id NOT IN (
                    SELECT id FROM (
                        SELECT id FROM sensor_data
                        WHERE device_id IN (
                            SELECT DISTINCT device_id FROM sensor_data
                            WHERE (SELECT COUNT(*) FROM sensor_data WHERE device_id = sensor_data.device_id) > 1050
                        )
                    ) x
                )
                AND s.id NOT IN (
                    SELECT id FROM (
                        SELECT id, ROW_NUMBER() OVER (PARTITION BY device_id ORDER BY timestamp DESC) as rn
                        FROM sensor_data
                    ) ranked WHERE rn <= 1000
                )
            """)
            cur.execute("""
                DELETE s FROM sensor_data s
                WHERE s.id NOT IN (
                    SELECT id FROM (
                        SELECT id, ROW_NUMBER() OVER (PARTITION BY device_id ORDER BY timestamp DESC) as rn
                        FROM sensor_data
                    ) ranked WHERE rn <= 1000
                )
            """)
        db.commit()
    except Exception:
        pass  # archive is best-effort, don't break main flow


# ============ 设备控制指令下发 ============

def send_device_command(device_id, cmd, params, mqtt_client_ref, mqtt_state):
    """发送设备控制指令（原 app.py 行 872-897）"""
    topic_map = {
        'led-001': 'iot/actuator/led/001/cmd',
        'relay-001': 'iot/actuator/relay/001/cmd',
    }
    topic = topic_map.get(device_id, f'iot/actuator/{device_id}/cmd')
    payload_dict = {'cmd': cmd, 'timestamp': int(time.time() * 1000)}
    if params:
        payload_dict.update(params)
    if device_id == 'led-001':
        if cmd == 'on' and 'brightness' not in payload_dict:
            payload_dict['brightness'] = 255
        elif cmd == 'off' and 'brightness' not in payload_dict:
            payload_dict['brightness'] = 0
    payload = json.dumps(payload_dict)

    mqtt_client = mqtt_client_ref[0]
    if mqtt_client and mqtt_state['connected']:
        result = mqtt_client.publish(topic, payload, qos=0)
        time.sleep(0.1)
        logger.info(f"MQTT Command: {topic} <- {payload} (rc={result.rc})")
        return True, topic, payload
    else:
        logger.warning(f"MQTT not connected, simulating: {topic} <- {payload}")
        return False, topic, payload


# ============ 模拟数据 ============

def simulate_device_data(device_id, get_db, device_cache, device_cache_lock,
                         device_heartbeat, alert_cooldown, mqtt_client_ref, mqtt_state,
                         overrides=None):
    """核心模拟逻辑（不依赖 Flask request）

    Args:
        overrides: 覆盖特定传感器值的 dict
    Returns:
        dict with success, message, data, mqtt_sent
    """
    if overrides is None:
        overrides = {}
    topic = f'iot/esp32/{device_id}/data'

    simulated = {
        'device_id': device_id,
        'timestamp': int(time.time() * 1000),
        'data': {
            'temperature': overrides.get('temperature', round(random.uniform(20.0, 35.0), 1)),
            'humidity': overrides.get('humidity', round(random.uniform(30.0, 80.0), 1)),
            'light': overrides.get('light', random.randint(500, 3500)),
            'motion': overrides.get('motion', random.choice([True, False])),
            'motion_count': overrides.get('motion_count', random.randint(0, 150)),
            'distance': overrides.get('distance', round(random.uniform(5.0, 200.0), 1)),
            'tilt': overrides.get('tilt', random.choice([True, False, False, False])),
            'led_state': overrides.get('led_state', False),
            'led_brightness': overrides.get('led_brightness', 0),
            'relay_state': overrides.get('relay_state', False),
        }
    }

    # 发布到MQTT
    mqtt_client = mqtt_client_ref[0]
    if mqtt_client and mqtt_state['connected']:
        mqtt_client.publish(topic, json.dumps(simulated))

    # 更新缓存
    now = time.time()
    with device_cache_lock:
        device_cache[device_id] = {
            'topic': topic,
            'data': simulated,
            'updated_at': now
        }
        device_heartbeat[device_id] = now

    # 存储到数据库
    sim_trace_id = f"{device_id}-{int(time.time()*1000)}-sim"
    _process_sensor_data(get_db, device_id, topic, simulated,
                         device_cache_lock, device_heartbeat, alert_cooldown, sim_trace_id)

    mqtt_connected = mqtt_state['connected']
    return {
        'success': True,
        'message': f'模拟数据已生成: {device_id}',
        'data': simulated,
        'mqtt_sent': mqtt_connected
    }


# ============ MQTT 启动引导 ============

def init_mqtt(mqtt_broker, mqtt_port, on_connect_fn, on_message_fn):
    """初始化 MQTT 连接（原 app.py 行 1481-1491）

    Returns:
        mqtt.Client 实例（已 loop_start）
    """
    mqtt_client = mqtt.Client(client_id="data_conveyer_engine", protocol=mqtt.MQTTv311)
    mqtt_client.on_connect = on_connect_fn
    mqtt_client.on_message = on_message_fn
    mqtt_client.on_disconnect = lambda client, userdata, rc: logger.warning(f"MQTT disconnected (rc={rc})")
    try:
        mqtt_client.connect(mqtt_broker, mqtt_port, 60)
        mqtt_client.loop_start()
        logger.info(f"MQTT client connecting to {mqtt_broker}:{mqtt_port}")
    except Exception as e:
        logger.error(f"MQTT init failed: {e}")
    return mqtt_client
