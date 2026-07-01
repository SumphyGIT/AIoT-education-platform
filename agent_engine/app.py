"""
============================================
DataConveyer 智能体引擎 - Flask Application
物联网教育实验平台 - 智能体层 (Enhanced v2.0)
============================================
架构: M1 拆分后骨架
  - modules/mqtt_listener.py    MQTT 回调 + 数据入库 + 设备控制
  - modules/alert_scheduler.py  告警阈值检查
  - modules/experiment_verifier.py  实验自动校验
  - modules/device_health.py    设备心跳检测
============================================
"""
import os
import json
import time
import logging
import threading
import random
from datetime import datetime, timedelta
from functools import wraps
from collections import deque

from flask import Flask, request, jsonify
from flask_cors import CORS
import paho.mqtt.client as mqtt_lib
import pymysql
from dbutils.pooled_db import PooledDB

from modules.alert_scheduler import check_alerts
from modules.experiment_verifier import EXP_VERIFY_RULES, auto_verify
from modules.mqtt_listener import (
    create_mqtt_callbacks, send_device_command,
    simulate_device_data, init_mqtt as do_init_mqtt
)
from modules.device_health import create_health_thread
from modules.rule_engine import init_rule_engine, start_rule_processor
from modules.trace_service import query_trace

# ============ 配置 ============
class Config:
    MQTT_BROKER = os.environ.get('MQTT_BROKER', 'localhost')
    MQTT_PORT = int(os.environ.get('MQTT_PORT', 1883))
    MYSQL_HOST = os.environ.get('MYSQL_HOST', 'localhost')
    MYSQL_PORT = int(os.environ.get('MYSQL_PORT', 3307))
    MYSQL_USER = os.environ.get('MYSQL_USER', 'root')
    MYSQL_PASSWORD = os.environ.get('MYSQL_PASSWORD', 'changeme')
    MYSQL_DB = os.environ.get('MYSQL_DB', 'iot_platform')
    FLASK_PORT = int(os.environ.get('FLASK_PORT', 5000))
    FLASK_ENV = os.environ.get('FLASK_ENV', 'development')

# ============ 日志配置 ============
class TraceIdFilter(logging.Filter):
    """注入 trace_id 到每条日志记录（默认 'N/A'）"""
    def filter(self, record):
        if not hasattr(record, 'trace_id'):
            record.trace_id = 'N/A'
        return True

logging.basicConfig(
    level=logging.INFO,
    format='[%(asctime)s] [%(levelname)s] [%(trace_id)s] %(message)s',
    datefmt='%Y-%m-%d %H:%M:%S'
)
for handler in logging.root.handlers:
    handler.addFilter(TraceIdFilter())
logger = logging.getLogger('DataConveyer-Engine')

# ============ Flask 应用 ============
app = Flask(__name__)
CORS(app)

# ============ 数据库连接池 ============
db_pool = None
for attempt in range(30):
    try:
        db_pool = PooledDB(
            creator=pymysql,
            maxconnections=20,
            host=Config.MYSQL_HOST,
            port=Config.MYSQL_PORT,
            user=Config.MYSQL_USER,
            password=Config.MYSQL_PASSWORD,
            database=Config.MYSQL_DB,
            charset='utf8mb4',
            cursorclass=pymysql.cursors.DictCursor
        )
        test_conn = db_pool.connection()
        test_conn.close()
        logger.info(f"MySQL connected (attempt {attempt+1})")
        break
    except Exception as e:
        if attempt == 29:
            logger.error(f"MySQL connection failed after 30 attempts: {e}")
        else:
            logger.info(f"MySQL not ready (attempt {attempt+1}/30), retrying in 2s...")
            time.sleep(2)

def get_db():
    return db_pool.connection()

# ============ 共享状态（供模块注入） ============
device_cache = {}
device_cache_lock = threading.Lock()
device_heartbeat = {}
alert_cooldown = {}            # key="device_id:message" → last_timestamp
HEARTBEAT_TIMEOUT = 60         # 60秒无数据判定离线

# MQTT 客户端引用（模块回调中延迟赋值）
_mqtt_client_ref = [None]      # 单元素列表，方便闭包内赋值
_mqtt_state = {}                # 由 create_mqtt_callbacks 填充

# ============ DataConveyer 智能体核心 ============

class DataConveyerAgent:
    """DataConveyer 智能体核心 —— 免代码自动化实验引擎 (Enhanced v2.0)"""

    @staticmethod
    def get_device_status(device_id=None):
        """获取设备状态（含健康信息）"""
        with device_cache_lock:
            if device_id:
                info = device_cache.get(device_id, {})
                hb = device_heartbeat.get(device_id, 0)
                online = (time.time() - hb) < HEARTBEAT_TIMEOUT if hb else False
                return {
                    'device_id': device_id,
                    'online': online,
                    'last_heartbeat': datetime.fromtimestamp(hb).isoformat() if hb else None,
                    'seconds_since_last': round(time.time() - hb, 1) if hb else None,
                    'data': info.get('data', {})
                }
        # 返回全部设备
        result = {}
        for did in device_cache:
            hb = device_heartbeat.get(did, 0)
            result[did] = {
                'online': (time.time() - hb) < HEARTBEAT_TIMEOUT if hb else False,
                'last_heartbeat': datetime.fromtimestamp(hb).isoformat() if hb else None,
                'data': device_cache[did].get('data', {})
            }
        return result

    @staticmethod
    def get_step_guidance(experiment_code, current_step):
        """获取实时步骤引导提示 —— 智能体教学辅助核心"""
        guidance_db = {
            'EXP-ENV-001': [
                {'hint': '请检查 DHT11 接线: VCC→3.3V, GND→GND, DATA→GPIO4', 'check': '接线确认'},
                {'hint': '确认 ESP32 已上电，蓝色 LED 常亮表示供电正常', 'check': '供电检查'},
                {'hint': '观察串口输出或平台页面，确认 MQTT 连接成功', 'check': 'MQTT连接检查'},
                {'hint': '温度参考范围 20°C~35°C，湿度 30%~80%RH。若偏离较大，检查传感器是否靠近热源', 'check': '数据合理性'}
            ],
            'EXP-LIGHT-001': [
                {'hint': '光敏电阻模块 VCC→3.3V, GND→GND, AO→VP(ADC)', 'check': '接线确认'},
                {'hint': 'LED正极→GPIO5(加220Ω限流电阻), 负极→GND', 'check': 'LED接线'},
                {'hint': '正常室内光照值约1500~3000，用手遮住光敏电阻模拟暗光', 'check': '光照校准'},
                {'hint': '暗光(<1000)→LED全亮，弱光(1000-2000)→LED半亮，亮光(>2000)→LED熄灭', 'check': '控制逻辑验证'}
            ],
            'EXP-FACILITY-001': [
                {'hint': '超声波 HC-SR04: VCC→5V, GND→GND, TRIG→GPIO12, ECHO→GPIO13', 'check': '超声波接线'},
                {'hint': '倾斜开关: 一端→GPIO14, 另一端→GND, 启用内部上拉', 'check': '倾斜开关接线'},
                {'hint': '用手靠近超声波传感器模拟垃圾满溢(距离<10cm触发告警)', 'check': '满溢模拟'},
                {'hint': '翻转倾斜开关模块模拟井盖异常(电平变化触发告警)', 'check': '倾斜模拟'}
            ],
            'EXP-PEOPLE-001': [
                {'hint': 'HC-SR501: VCC→5V, GND→GND, OUT→GPIO15', 'check': 'PIR接线'},
                {'hint': '调节PIR模块延时旋钮至最小(~3s)，灵敏度旋钮至最大', 'check': 'PIR灵敏度'},
                {'hint': '在PIR前方3-5米范围移动，观察LED指示灯闪烁', 'check': '检测验证'},
                {'hint': '注意: PIR上电后需约1分钟初始化时间', 'check': '初始化等待'}
            ],
            'EXP-LINKAGE-001': [
                {'hint': '确认所有传感器已正确连接并正常工作', 'check': '全设备检查'},
                {'hint': '联动规则1: 温度>28°C + 有人 → 继电器ON(风扇)', 'check': '规则1检查'},
                {'hint': '联动规则2: 光照<1000 + 有人 → LED ON(路灯)', 'check': '规则2检查'},
                {'hint': '用手给DHT11加热(>28°C)并在PIR前移动，观察继电器动作', 'check': '联动触发测试'}
            ],
        }
        steps = guidance_db.get(experiment_code, [])
        if current_step < len(steps):
            return steps[current_step]
        return {'hint': '实验步骤已完成，请查看结果', 'check': '完成'}

    @staticmethod
    def schedule_experiment(experiment_code, user_id=None):
        """编排实验流程 —— 智能体核心能力"""
        db = get_db()
        try:
            with db.cursor() as cursor:
                cursor.execute(
                    "SELECT * FROM experiment WHERE experiment_code=%s",
                    (experiment_code,)
                )
                experiment = cursor.fetchone()

                if not experiment:
                    return {'success': False, 'error': f'实验 {experiment_code} 不存在'}

                steps = json.loads(experiment['steps']) if isinstance(experiment['steps'], str) else experiment['steps']

                # 创建实验记录
                cursor.execute(
                    """INSERT INTO experiment_record (user_id, experiment_id, status, start_time)
                    VALUES (%s, %s, 'running', NOW())""",
                    (user_id or 1, experiment['id'])
                )
                record_id = cursor.lastrowid

                # 生成任务序列
                tasks = []
                for step in steps:
                    task = {
                        'task_type': 'scheduling',
                        'experiment_record_id': record_id,
                        'command': {'step': step['step'], 'action': step.get('title', '')},
                        'params': step,
                        'status': 'queued'
                    }
                    cursor.execute(
                        """INSERT INTO agent_task (task_type, experiment_record_id, command, params, status)
                        VALUES (%s, %s, %s, %s, 'queued')""",
                        (task['task_type'], record_id, json.dumps(task['command'], ensure_ascii=False),
                         json.dumps(task['params'], ensure_ascii=False))
                    )
                    tasks.append({'task_id': cursor.lastrowid, 'step': step})

                db.commit()

                # 记录智能体日志
                agent_log = f"[{datetime.now().strftime('%H:%M:%S')}] [智能体] 实验 '{experiment['experiment_name']}' 启动\n"
                agent_log += f"[{datetime.now().strftime('%H:%M:%S')}] [调度] 共 {len(steps)} 步骤已加入执行队列\n"

                cursor.execute(
                    "UPDATE experiment_record SET agent_log=%s WHERE id=%s",
                    (agent_log, record_id)
                )
                db.commit()

                return {
                    'success': True,
                    'record_id': record_id,
                    'experiment_name': experiment['experiment_name'],
                    'experiment_code': experiment_code,
                    'steps_count': len(steps),
                    'tasks': tasks,
                    'first_guidance': DataConveyerAgent.get_step_guidance(experiment_code, 0)
                }

        except Exception as e:
            logger.error(f"Schedule experiment error: {e}")
            db.rollback()
            return {'success': False, 'error': str(e)}
        finally:
            db.close()

    @staticmethod
    def execute_task(task_id):
        """执行单个智能体任务（含步骤引导）"""
        db = get_db()
        try:
            with db.cursor() as cursor:
                cursor.execute("SELECT * FROM agent_task WHERE id=%s", (task_id,))
                task = cursor.fetchone()
                if not task:
                    return {'success': False, 'error': f'任务 {task_id} 不存在'}

                # 标记执行中
                cursor.execute(
                    "UPDATE agent_task SET status='running', started_at=NOW() WHERE id=%s",
                    (task_id,)
                )
                db.commit()

                command = json.loads(task['command']) if isinstance(task['command'], str) else task['command']
                params = json.loads(task['params']) if isinstance(task['params'], str) else task['params']
                step_num = command['step']

                # 执行结果
                timestamp = datetime.now().isoformat()
                result = {
                    'task_id': task_id,
                    'step': step_num,
                    'action': command['action'],
                    'status': 'completed',
                    'output': f'[步骤{step_num}] {params.get("title", "")}: {params.get("description", "")}',
                    'timestamp': timestamp
                }

                # 如果涉及MQTT设备控制指令
                if 'mqtt_control' in params:
                    try:
                        mqtt_client = _mqtt_client_ref[0]
                        mqtt_client.publish(
                            params['mqtt_control']['topic'],
                            json.dumps(params['mqtt_control']['payload'])
                        )
                        result['mqtt_sent'] = True
                    except Exception as e:
                        result['mqtt_sent'] = False
                        result['mqtt_error'] = str(e)

                # 更新任务状态
                cursor.execute(
                    "UPDATE agent_task SET status='completed', result=%s, completed_at=NOW() WHERE id=%s",
                    (json.dumps(result, ensure_ascii=False), task_id)
                )

                # 追加智能体日志
                if task['experiment_record_id']:
                    cursor.execute(
                        "SELECT agent_log, experiment_id FROM experiment_record WHERE id=%s",
                        (task['experiment_record_id'],)
                    )
                    row = cursor.fetchone()
                    if row:
                        new_log = (row['agent_log'] or '') + \
                                  f"[{datetime.now().strftime('%H:%M:%S')}] [执行] {result['output']} ✓\n"

                        cursor.execute(
                            "SELECT experiment_code FROM experiment WHERE id=%s",
                            (row['experiment_id'],)
                        )
                        exp_row = cursor.fetchone()
                        if exp_row:
                            guidance = DataConveyerAgent.get_step_guidance(exp_row['experiment_code'], step_num)
                            new_log += f"[{datetime.now().strftime('%H:%M:%S')}] [引导] {guidance['hint']}\n"

                        cursor.execute(
                            "UPDATE experiment_record SET agent_log=%s WHERE id=%s",
                            (new_log, task['experiment_record_id'])
                        )

                db.commit()
                return {'success': True, 'result': result}

        except Exception as e:
            logger.error(f"Execute task error: {e}")
            db.rollback()
            return {'success': False, 'error': str(e)}
        finally:
            db.close()

    @staticmethod
    def auto_verify(record_id):
        """自动校验实验结果 —— 委托给 experiment_verifier 模块"""
        return auto_verify(record_id, get_db)

    @staticmethod
    def diagnose_device(device_id):
        """设备故障诊断 —— 增强版（多模式匹配）"""
        db = get_db()
        try:
            with db.cursor() as cursor:
                cursor.execute("SELECT * FROM device WHERE device_id=%s", (device_id,))
                device = cursor.fetchone()
                if not device:
                    return {'success': False, 'error': '设备不存在'}

                # 检查心跳
                with device_cache_lock:
                    hb = device_heartbeat.get(device_id, 0)
                    online = (time.time() - hb) < HEARTBEAT_TIMEOUT if hb else False

                diagnosis = {
                    'device_id': device_id,
                    'device_name': device['device_name'],
                    'device_category': device.get('device_category', ''),
                    'reported_status': device['status'],
                    'actual_online': online,
                    'last_online': str(device.get('last_online_at', '从未上线')),
                    'last_data_seconds_ago': round(time.time() - hb, 1) if hb else None,
                    'issues': [],
                    'suggestions': [],
                    'recent_data_available': False
                }

                # 获取最近数据
                cursor.execute("""
                    SELECT data_type, value, unit, timestamp
                    FROM sensor_data
                    WHERE device_id=%s
                    ORDER BY timestamp DESC LIMIT 20
                """, (device_id,))
                recent_data = cursor.fetchall()

                if recent_data:
                    diagnosis['recent_data_available'] = True
                    diagnosis['latest_data'] = [
                        {'type': d['data_type'], 'value': float(d['value']),
                         'unit': d['unit'], 'time': d['timestamp'].isoformat() if d['timestamp'] else None}
                        for d in recent_data[:5]
                    ]

                # 诊断模式1: 离线诊断
                if not online:
                    diagnosis['issues'].append('设备离线（心跳超时）')
                    diagnosis['suggestions'].extend([
                        '1. 检查 ESP32 USB 供电（5V/1A 确认）',
                        '2. 确认 WiFi 网络可用',
                        '3. 确认 MQTT Broker 运行: mosquitto -p 1883',
                        '4. 按 ESP32 RST 复位键重新启动',
                        '5. 重新烧录固件: Arduino IDE → ESP32 Dev Module'
                    ])

                # 诊断模式2: 在线无数据
                elif online and not recent_data:
                    diagnosis['issues'].append('设备在线但无数据上报')
                    diagnosis['suggestions'].extend([
                        '1. 检查传感器 VCC/GND 接线是否松动',
                        '2. 确认传感器数据引脚连接正确',
                        '3. 用串口监视器(115200波特率)查看ESP32输出',
                        '4. 检查传感器是否损坏（替换测试）'
                    ])

                # 诊断模式3: 特定传感器诊断
                if device.get('device_category') == 'dht11' and recent_data:
                    temps = [d for d in recent_data if d['data_type'] == 'temperature']
                    if temps and all(float(t['value']) == 0 for t in temps[:3]):
                        diagnosis['issues'].append('DHT11 读取全部为0（典型故障）')
                        diagnosis['suggestions'].extend([
                            'DHT11 DATA引脚应接GPIO4 + 4.7kΩ上拉电阻',
                            '检查 DHT11 正面朝向（有孔面为感应面）',
                            '尝试更换 DHT11 模块（DHT11 易损坏）'
                        ])

                if device.get('device_category') == 'ultrasonic':
                    dists = [d for d in recent_data if d['data_type'] == 'distance']
                    if dists and all(float(d['value']) <= 0 for d in dists[:3]):
                        diagnosis['issues'].append('HC-SR04 超声波读取异常')
                        diagnosis['suggestions'].extend([
                            '检查 TRIG(GPIO12)/ECHO(GPIO13) 接线',
                            '超声波传感器需5V供电（非3.3V）',
                            '确保传感器前方无障碍物遮挡'
                        ])

                # 检查未解决告警
                cursor.execute("""
                    SELECT * FROM alert_log
                    WHERE device_id=%s AND resolved=0
                    ORDER BY created_at DESC LIMIT 5
                """, (device_id,))
                unresolved_alerts = cursor.fetchall()
                if unresolved_alerts:
                    diagnosis['unresolved_alerts'] = len(unresolved_alerts)
                    diagnosis['recent_alerts'] = [
                        {'type': a['alert_type'], 'severity': a['severity'],
                         'message': a['message'],
                         'time': a['created_at'].isoformat() if a.get('created_at') else None}
                        for a in unresolved_alerts
                    ]

                return {'success': True, 'diagnosis': diagnosis}

        except Exception as e:
            logger.error(f"Diagnose error: {e}")
            return {'success': False, 'error': str(e)}
        finally:
            db.close()

agent = DataConveyerAgent()

# ============ REST API 路由 ============

# --- 状态 ---
@app.route('/api/agent/status', methods=['GET'])
def get_agent_status():
    """获取智能体完整运行状态"""
    with device_cache_lock:
        online_count = sum(1 for d in device_heartbeat if time.time() - device_heartbeat[d] < HEARTBEAT_TIMEOUT)

        data_rate = 0
        try:
            db = get_db()
            with db.cursor() as cursor:
                cursor.execute("SELECT COUNT(*) as cnt FROM sensor_data WHERE timestamp > DATE_SUB(NOW(), INTERVAL 60 SECOND)")
                row = cursor.fetchone()
                data_rate = round(row['cnt'] / 60.0, 1) if row else 0
            db.close()
        except:
            pass

        return jsonify({
            'success': True,
            'agent': 'DataConveyer v2.0',
            'status': 'running',
            'mqtt_connected': _mqtt_state.get('connected', False),
            'mqtt_latency_ms': _mqtt_state.get('latency_ms', 0),
            'cached_devices': len(device_cache),
            'online_devices': online_count,
            'offline_devices': len(device_cache) - online_count,
            'device_list': list(device_cache.keys()),
            'uptime_seconds': round(time.time() - start_time, 1),
            'total_data_points': 0,
            'data_rate_per_second': data_rate,
            'heartbeat_timeout': HEARTBEAT_TIMEOUT,
            'version': '2.0.0'
        })

# --- 设备管理 ---
@app.route('/api/agent/devices', methods=['GET'])
def get_devices():
    return jsonify({
        'success': True,
        'devices': agent.get_device_status(),
        'total': len(device_cache)
    })

@app.route('/api/agent/devices/<device_id>', methods=['GET'])
def get_device_detail(device_id):
    db = get_db()
    try:
        with db.cursor() as cursor:
            cursor.execute("SELECT * FROM device WHERE device_id=%s", (device_id,))
            device = cursor.fetchone()
            if not device:
                return jsonify({'success': False, 'error': '设备不存在'}), 404

            cursor.execute("""
                SELECT data_type, value, unit, timestamp
                FROM sensor_data
                WHERE device_id=%s
                ORDER BY timestamp DESC LIMIT 100
            """, (device_id,))
            sensor_data = cursor.fetchall()
            for s in sensor_data:
                s['timestamp'] = s['timestamp'].isoformat() if s.get('timestamp') else None
                s['value'] = float(s['value']) if s.get('value') is not None else None

            for key in ['last_online_at', 'created_at', 'updated_at']:
                if device.get(key):
                    device[key] = device[key].isoformat()

            with device_cache_lock:
                realtime = device_cache.get(device_id, {}).get('data', {})

            return jsonify({
                'success': True,
                'device': device,
                'realtime_data': realtime,
                'sensor_history': sensor_data,
                'data_count': len(sensor_data)
            })
    finally:
        db.close()

@app.route('/api/agent/devices/<device_id>/command', methods=['POST'])
def control_device(device_id):
    data = request.get_json()
    cmd = data.get('cmd', '')
    params = data.get('params', {})

    sent, topic, payload = send_device_command(
        device_id, cmd, params, _mqtt_client_ref, _mqtt_state
    )
    return jsonify({
        'success': True,
        'mqtt_sent': sent,
        'message': '指令已通过MQTT发送' if sent else 'MQTT未连接，使用模拟模式',
        'device_id': device_id,
        'cmd': cmd,
        'topic': topic,
        'payload': payload
    })

# --- 实验管理 ---
@app.route('/api/agent/experiments', methods=['GET'])
def list_experiments():
    db = get_db()
    try:
        with db.cursor() as cursor:
            cursor.execute("""
                SELECT id, experiment_code, experiment_name, category,
                       description, duration_minutes, difficulty, status
                FROM experiment WHERE status='published'
                ORDER BY id
            """)
            experiments = cursor.fetchall()
            return jsonify({'success': True, 'experiments': experiments, 'count': len(experiments)})
    finally:
        db.close()

@app.route('/api/agent/experiments/<experiment_code>', methods=['GET'])
def get_experiment(experiment_code):
    db = get_db()
    try:
        with db.cursor() as cursor:
            cursor.execute("SELECT * FROM experiment WHERE experiment_code=%s", (experiment_code,))
            exp = cursor.fetchone()
            if not exp:
                return jsonify({'success': False, 'error': '实验不存在'}), 404

            if isinstance(exp.get('steps'), str):
                exp['steps'] = json.loads(exp['steps'])
            if isinstance(exp.get('mqtt_topics'), str):
                exp['mqtt_topics'] = json.loads(exp['mqtt_topics'])

            return jsonify({'success': True, 'experiment': exp})
    finally:
        db.close()

# --- 智能体任务 ---
@app.route('/api/agent/start_experiment', methods=['POST'])
def start_experiment():
    data = request.get_json()
    experiment_code = data.get('experiment_code')
    user_id = data.get('user_id', 1)
    if not experiment_code:
        return jsonify({'success': False, 'error': '缺少 experiment_code'}), 400
    result = agent.schedule_experiment(experiment_code, user_id)
    return jsonify(result)

@app.route('/api/agent/tasks/<int:task_id>/execute', methods=['POST'])
def execute_task_route(task_id):
    result = agent.execute_task(task_id)
    return jsonify(result)

@app.route('/api/agent/auto_execute/<experiment_code>', methods=['POST'])
def auto_execute_experiment(experiment_code):
    data = request.get_json() or {}
    user_id = data.get('user_id', 1)

    schedule_result = agent.schedule_experiment(experiment_code, user_id)
    if not schedule_result['success']:
        return jsonify(schedule_result), 400

    record_id = schedule_result['record_id']

    executed_tasks = []
    for task in schedule_result['tasks']:
        task_result = agent.execute_task(task['task_id'])
        executed_tasks.append(task_result)
        time.sleep(0.3)

    verify_result = agent.auto_verify(record_id)

    db = get_db()
    final_log = ''
    try:
        with db.cursor() as cursor:
            cursor.execute("SELECT agent_log FROM experiment_record WHERE id=%s", (record_id,))
            row = cursor.fetchone()
            if row:
                final_log = row['agent_log']
    finally:
        db.close()

    return jsonify({
        'success': True,
        'record_id': record_id,
        'experiment_name': schedule_result['experiment_name'],
        'experiment_code': experiment_code,
        'tasks_executed': len(executed_tasks),
        'task_results': executed_tasks,
        'verification': verify_result,
        'agent_log': final_log,
        'message': f"DataConveyer: 实验 '{schedule_result['experiment_name']}' 全自动执行完成"
    })

@app.route('/api/agent/verify/<int:record_id>', methods=['POST'])
def verify_experiment(record_id):
    result = agent.auto_verify(record_id)
    return jsonify(result)

@app.route('/api/agent/guidance/<experiment_code>/<int:step>', methods=['GET'])
def get_guidance(experiment_code, step):
    guidance = agent.get_step_guidance(experiment_code, step)
    return jsonify({'success': True, 'guidance': guidance})

# --- 诊断 ---
@app.route('/api/agent/diagnose/<device_id>', methods=['GET'])
def diagnose_device_route(device_id):
    result = agent.diagnose_device(device_id)
    return jsonify(result)

@app.route('/api/agent/diagnose/all', methods=['GET'])
def diagnose_all():
    results = {}
    with device_cache_lock:
        device_ids = list(device_cache.keys())
    for did in device_ids:
        results[did] = agent.diagnose_device(did)
    return jsonify({
        'success': True,
        'devices_diagnosed': len(results),
        'results': results
    })

# --- 告警 ---
@app.route('/api/agent/alerts', methods=['GET'])
def get_alerts():
    db = get_db()
    try:
        with db.cursor() as cursor:
            resolved = request.args.get('resolved', '0')
            severity = request.args.get('severity')
            limit = int(request.args.get('limit', 100))

            query = "SELECT * FROM alert_log WHERE 1=1"
            params = []
            if resolved != 'all':
                query += " AND resolved=%s"
                params.append(int(resolved))
            if severity:
                query += " AND severity=%s"
                params.append(severity)
            query += " ORDER BY created_at DESC LIMIT %s"
            params.append(limit)

            cursor.execute(query, params)
            alerts = cursor.fetchall()
            for a in alerts:
                a['created_at'] = a['created_at'].isoformat() if a.get('created_at') else None
                a['resolved_at'] = a['resolved_at'].isoformat() if a.get('resolved_at') else None

            cursor.execute("""
                SELECT severity, COUNT(*) as cnt FROM alert_log
                WHERE resolved=0 GROUP BY severity
            """)
            stats = cursor.fetchall()

            return jsonify({
                'success': True,
                'alerts': alerts,
                'count': len(alerts),
                'stats': stats
            })
    finally:
        db.close()

@app.route('/api/agent/alerts/<int:alert_id>/resolve', methods=['POST'])
def resolve_alert(alert_id):
    db = get_db()
    try:
        with db.cursor() as cursor:
            cursor.execute(
                "UPDATE alert_log SET resolved=1, resolved_at=NOW() WHERE id=%s",
                (alert_id,)
            )
            db.commit()
            return jsonify({'success': True, 'message': '告警已解决'})
    finally:
        db.close()

@app.route('/api/agent/alerts/resolve_all', methods=['POST'])
def resolve_all_alerts():
    db = get_db()
    try:
        data = request.get_json() or {}
        device_id = data.get('device_id')
        if device_id:
            cursor = db.cursor()
            cursor.execute(
                "UPDATE alert_log SET resolved=1, resolved_at=NOW() WHERE device_id=%s AND resolved=0",
                (device_id,)
            )
            count = cursor.rowcount
        else:
            cursor = db.cursor()
            cursor.execute("UPDATE alert_log SET resolved=1, resolved_at=NOW() WHERE resolved=0")
            count = cursor.rowcount
        db.commit()
        return jsonify({'success': True, 'message': f'已解决 {count} 条告警'})
    finally:
        db.close()

# --- 实验记录 ---
@app.route('/api/agent/records', methods=['GET'])
def get_experiment_records():
    db = get_db()
    try:
        with db.cursor() as cursor:
            user_id = request.args.get('user_id')
            limit = int(request.args.get('limit', 20))

            if user_id:
                cursor.execute("""
                    SELECT er.*, e.experiment_name, e.experiment_code, u.name as student_name
                    FROM experiment_record er
                    JOIN experiment e ON er.experiment_id = e.id
                    JOIN user u ON er.user_id = u.id
                    WHERE er.user_id=%s
                    ORDER BY er.created_at DESC LIMIT %s
                """, (user_id, limit))
            else:
                cursor.execute("""
                    SELECT er.*, e.experiment_name, e.experiment_code, u.name as student_name
                    FROM experiment_record er
                    JOIN experiment e ON er.experiment_id = e.id
                    JOIN user u ON er.user_id = u.id
                    ORDER BY er.created_at DESC LIMIT %s
                """, (limit,))

            records = cursor.fetchall()
            for r in records:
                r['created_at'] = r['created_at'].isoformat() if r.get('created_at') else None
                r['start_time'] = r['start_time'].isoformat() if r.get('start_time') else None
                r['end_time'] = r['end_time'].isoformat() if r.get('end_time') else None
                if isinstance(r.get('result_data'), str):
                    try:
                        r['result_data'] = json.loads(r['result_data'])
                    except:
                        pass

            cursor.execute("SELECT COUNT(*) as total FROM experiment_record")
            total = cursor.fetchone()['total']
            cursor.execute("SELECT COUNT(*) as passed FROM experiment_record WHERE result_status='pass'")
            passed = cursor.fetchone()['passed']
            cursor.execute("SELECT COUNT(*) as today FROM experiment_record WHERE DATE(created_at)=CURDATE()")
            today = cursor.fetchone()['today']

            return jsonify({
                'success': True,
                'records': records,
                'count': len(records),
                'stats': {'total': total, 'passed': passed, 'today': today}
            })
    finally:
        db.close()

@app.route('/api/agent/records/<int:record_id>', methods=['GET'])
def get_record_detail(record_id):
    db = get_db()
    try:
        with db.cursor() as cursor:
            cursor.execute("""
                SELECT er.*, e.experiment_name, e.experiment_code, e.category,
                       u.name as student_name, u.username
                FROM experiment_record er
                JOIN experiment e ON er.experiment_id = e.id
                JOIN user u ON er.user_id = u.id
                WHERE er.id=%s
            """, (record_id,))
            record = cursor.fetchone()
            if not record:
                return jsonify({'success': False, 'error': '实验记录不存在'}), 404

            for key in ['created_at', 'start_time', 'end_time']:
                if record.get(key):
                    record[key] = record[key].isoformat()
            if isinstance(record.get('result_data'), str):
                try:
                    record['result_data'] = json.loads(record['result_data'])
                except:
                    pass

            cursor.execute("SELECT * FROM agent_task WHERE experiment_record_id=%s ORDER BY id", (record_id,))
            tasks = cursor.fetchall()
            for t in tasks:
                for key in ['started_at', 'completed_at', 'created_at']:
                    if t.get(key):
                        t[key] = t[key].isoformat()

            return jsonify({
                'success': True,
                'record': record,
                'tasks': tasks,
                'task_count': len(tasks)
            })
    finally:
        db.close()

# --- 模拟数据 ---
@app.route('/api/agent/simulate/<device_id>', methods=['POST'])
def simulate_device_data_route(device_id):
    data = request.get_json(silent=True) or {}
    result = simulate_device_data(
        device_id, get_db, device_cache, device_cache_lock,
        device_heartbeat, alert_cooldown,
        _mqtt_client_ref, _mqtt_state, data
    )
    return jsonify(result)

@app.route('/api/agent/simulate/all', methods=['POST'])
def simulate_all_devices():
    device_ids = [
        'dht11-001', 'photo-001', 'pir-001',
        'ultrasonic-001', 'tilt-001', 'led-001', 'relay-001'
    ]
    results = []
    for did in device_ids:
        result = simulate_device_data(
            did, get_db, device_cache, device_cache_lock,
            device_heartbeat, alert_cooldown,
            _mqtt_client_ref, _mqtt_state
        )
        results.append(result)

    return jsonify({
        'success': True,
        'devices_simulated': len(results),
        'results': results
    })

# --- 系统统计 ---
@app.route('/api/agent/stats', methods=['GET'])
def get_system_stats():
    db = get_db()
    try:
        with db.cursor() as cursor:
            stats = {}

            cursor.execute("SELECT COUNT(*) as total FROM device")
            stats['total_devices'] = cursor.fetchone()['total']
            cursor.execute("SELECT COUNT(*) as online FROM device WHERE status='online'")
            stats['online_devices'] = cursor.fetchone()['online']

            cursor.execute("SELECT total_count FROM data_point_counter WHERE id=1")
            row = cursor.fetchone()
            stats['total_data_points'] = row['total_count'] if row else 0
            cursor.execute("SELECT COUNT(*) as today FROM sensor_data WHERE DATE(timestamp)=CURDATE()")
            stats['today_data_points'] = cursor.fetchone()['today']

            cursor.execute("SELECT COUNT(*) as total FROM experiment_record")
            stats['total_experiments'] = cursor.fetchone()['total']
            cursor.execute("SELECT COUNT(*) as passed FROM experiment_record WHERE result_status='pass'")
            stats['passed_experiments'] = cursor.fetchone()['passed']

            cursor.execute("SELECT COUNT(*) as unresolved FROM alert_log WHERE resolved=0")
            stats['unresolved_alerts'] = cursor.fetchone()['unresolved']

            cursor.execute("SELECT COUNT(*) as total_tasks FROM agent_task")
            stats['total_agent_tasks'] = cursor.fetchone()['total_tasks']
            cursor.execute("SELECT COUNT(*) as completed FROM agent_task WHERE status='completed'")
            stats['completed_tasks'] = cursor.fetchone()['completed']

            return jsonify({'success': True, 'stats': stats})
    finally:
        db.close()

# ============ 错误处理 ============
@app.errorhandler(404)
def not_found(e):
    return jsonify({'success': False, 'error': '资源不存在'}), 404

@app.errorhandler(500)
def server_error(e):
    return jsonify({'success': False, 'error': '服务器内部错误'}), 500

@app.errorhandler(Exception)
def handle_exception(e):
    logger.error(f"Unhandled exception: {e}")
    return jsonify({'success': False, 'error': str(e)}), 500

# ============ MQTT 发布端点（供 ActuatorController 调用） ============
@app.route('/api/agent/mqtt_publish', methods=['POST'])
def mqtt_publish():
    try:
        if not _mqtt_state.get('connected', False):
            return jsonify({'success': False, 'error': 'MQTT 未连接'}), 503
        data = request.get_json()
        topic = data.get('topic', '')
        payload = data.get('payload', {})
        if not topic:
            return jsonify({'success': False, 'error': 'topic 不能为空'}), 400
        mqtt_client = _mqtt_client_ref[0]
        mqtt_client.publish(topic, json.dumps(payload))
        logger.info(f"MQTT published to {topic}: {payload}")
        return jsonify({'success': True, 'topic': topic})
    except Exception as e:
        logger.error(f"MQTT publish failed: {e}")
        return jsonify({'success': False, 'error': str(e)}), 500

# ============ Trace 查询端点 ============
@app.route('/api/trace/<trace_id>', methods=['GET'])
def get_trace(trace_id):
    """按 TraceID 查询完整处理链路日志"""
    rows = query_trace(trace_id, log_file_path="../logs/flask.log")
    return jsonify({
        "trace_id": trace_id,
        "total": len(rows),
        "logs": rows
    })

# ============ 启动 ============
start_time = time.time()

if __name__ == '__main__':
    # ---- 1. 创建 MQTT 回调（注入共享状态） ----
    on_connect, on_message, _mqtt_state = create_mqtt_callbacks(
        get_db, device_cache, device_cache_lock,
        device_heartbeat, alert_cooldown, _mqtt_client_ref
    )

    # ---- 2. 初始化 MQTT 客户端 ----
    mqtt_client_inst = do_init_mqtt(Config.MQTT_BROKER, Config.MQTT_PORT, on_connect, on_message)
    _mqtt_client_ref[0] = mqtt_client_inst

    # ---- 3. 启动时将所有设备标记离线 ----
    try:
        db = get_db()
        with db.cursor() as cursor:
            cursor.execute("UPDATE device SET status='offline' WHERE status='online'")
            count = cursor.rowcount
        db.commit()
        db.close()
        if count > 0:
            logger.info(f"[INIT] Reset {count} devices to offline (waiting for MQTT heartbeat)")
    except Exception as e:
        logger.error(f"[INIT] Device reset failed: {e}")

    # ---- 4. 启动健康检查线程 ----
    health_thread = create_health_thread(
        get_db, device_heartbeat, device_cache_lock, HEARTBEAT_TIMEOUT
    )
    health_thread.start()

    # ---- 5. 启动规则引擎线程 (M2) ----
    springboot_url = os.environ.get('SPRINGBOOT_BASE_URL', 'http://localhost:8080')
    init_rule_engine(get_db, springboot_url)
    start_rule_processor(interval_seconds=15)

    # ---- 6. 启动 Flask ----
    # use_reloader=False 保证只有单进程，无需担心 MQTT client_id 冲突
    logger.info(f"DataConveyer Engine v2.0 (M1 modularized) starting on port {Config.FLASK_PORT}")
    app.run(host='0.0.0.0', port=Config.FLASK_PORT, debug=False, use_reloader=False)
