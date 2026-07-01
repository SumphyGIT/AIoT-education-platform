"""
实验验证模块 (M1 拆分)
职责: auto_verify() 实验验证 + 实验特定校验规则常量
约束: 无状态，仅依赖传入的 DB 连接、device_id、record_id
"""
import json
import logging
from datetime import datetime

logger = logging.getLogger(__name__)


# ============ 实验特定校验规则 ============
# 原位置: app.py EXP_VERIFY_RULES (行 357-411)
EXP_VERIFY_RULES = {
    'EXP-ENV-001': {
        'name': '城市环境监测',
        'checks': [
            {'type': 'temperature', 'min': 10, 'max': 40, 'message': '温度应在10°C~40°C范围'},
            {'type': 'humidity', 'min': 15, 'max': 95, 'message': '湿度应在15%~95%范围'},
        ],
        'required_data_types': ['temperature', 'humidity'],
        'pass_message': '环境监测数据正常，温湿度均在合理范围内',
        'fail_message': '环境数据异常，请检查传感器接线和DHT11配置'
    },
    'EXP-LIGHT-001': {
        'name': '智慧路灯自动控制',
        'checks': [
            {'type': 'light', 'min': 0, 'max': 4095, 'message': '光照值应在0~4095范围'},
            {'type': 'led_state', 'min': 0, 'max': 1, 'message': 'LED应能正常响应'},
        ],
        'required_data_types': ['light', 'led_state'],
        'pass_message': '智慧路灯控制正常，LED响应光照变化',
        'fail_message': '路灯控制异常，请检查光敏电阻接线和LED模块'
    },
    'EXP-FACILITY-001': {
        'name': '城市公共设施状态监测',
        'checks': [
            {'type': 'distance', 'min': 0, 'max': 400, 'message': '超声波距离值应在有效范围'},
            {'type': 'tilt', 'min': 0, 'max': 1, 'message': '倾斜开关应能正常检测'},
        ],
        'required_data_types': ['distance', 'tilt'],
        'pass_message': '公共设施监测正常，超声波和倾斜传感器工作良好',
        'fail_message': '设施监测异常，请检查HC-SR04和倾斜开关接线'
    },
    'EXP-PEOPLE-001': {
        'name': '区域人流统计',
        'checks': [
            {'type': 'motion', 'min': 0, 'max': 1, 'message': 'PIR应能检测人体活动'},
            {'type': 'motion_count', 'min': 0, 'max': 9999, 'message': '人流计数应递增'},
        ],
        'required_data_types': ['motion', 'motion_count'],
        'pass_message': '人流统计正常，PIR传感器检测灵敏',
        'fail_message': '人流统计异常，请调节PIR灵敏度旋钮并检查接线'
    },
    'EXP-LINKAGE-001': {
        'name': 'MQTT多设备智慧城市联动',
        'checks': [
            {'type': 'temperature', 'min': 10, 'max': 40, 'message': '温度数据需正常'},
            {'type': 'motion', 'min': 0, 'max': 1, 'message': '人体检测需正常'},
            {'type': 'relay_state', 'min': 0, 'max': 1, 'message': '继电器应能联动响应'},
            {'type': 'light', 'min': 0, 'max': 4095, 'message': '光照值需正常'},
            {'type': 'led_state', 'min': 0, 'max': 1, 'message': 'LED应能联动响应'},
        ],
        'required_data_types': ['temperature', 'motion', 'relay_state', 'light', 'led_state'],
        'pass_message': '多设备联动正常，温度+人体→风扇，光照+人体→路灯联动规则生效',
        'fail_message': '联动异常，请检查各传感器和联动条件配置'
    },
}


def auto_verify(record_id, get_db):
    """自动校验实验结果 —— 使用实验特定规则"""
    db = get_db()
    try:
        with db.cursor() as cursor:
            cursor.execute("""
                SELECT er.*, e.reference_result, e.experiment_name, e.experiment_code
                FROM experiment_record er
                JOIN experiment e ON er.experiment_id = e.id
                WHERE er.id = %s
            """, (record_id,))
            record = cursor.fetchone()
            if not record:
                return {'success': False, 'error': '实验记录不存在'}

            # 获取传感器数据统计 — 使用最近一次上线后 60 秒窗口
            cursor.execute("""
                SELECT data_type, AVG(value) as avg_val, MAX(value) as max_val,
                       MIN(value) as min_val, COUNT(*) as cnt
                FROM sensor_data
                WHERE timestamp >= (
                    SELECT last_online_at FROM device WHERE device_id='esp32-001'
                )
                AND timestamp <= (
                    SELECT DATE_ADD(last_online_at, INTERVAL 60 SECOND) FROM device WHERE device_id='esp32-001'
                )
                GROUP BY data_type
            """)
            sensor_stats = cursor.fetchall()
            stats_map = {s['data_type']: s for s in sensor_stats}

            # 获取实验特定规则
            rules = EXP_VERIFY_RULES.get(record['experiment_code'], {
                'name': record.get('experiment_name', '未知实验'),
                'checks': [
                    {'type': 'temperature', 'min': 10, 'max': 40, 'message': '温度范围检查'},
                    {'type': 'humidity', 'min': 15, 'max': 95, 'message': '湿度范围检查'},
                ],
                'required_data_types': ['temperature'],
                'pass_message': '实验数据正常',
                'fail_message': '实验数据异常'
            })

            verify_results = []
            all_checks_pass = True

            # 按实验规则校验
            for check in rules['checks']:
                stat = stats_map.get(check['type'])
                if stat:
                    avg = float(stat['avg_val'])
                    passed = check['min'] <= avg <= check['max']
                    verify_results.append({
                        'data_type': check['type'],
                        'avg': round(avg, 2),
                        'min': round(float(stat['min_val']), 2),
                        'max': round(float(stat['max_val']), 2),
                        'count': stat['cnt'],
                        'expected_range': f'{check["min"]} ~ {check["max"]}',
                        'pass': passed,
                        'message': check['message'] if passed else f'{check["message"]} — 当前值: {round(avg, 2)}, 异常'
                    })
                    if not passed:
                        all_checks_pass = False
                else:
                    verify_results.append({
                        'data_type': check['type'],
                        'avg': 0, 'min': 0, 'max': 0, 'count': 0,
                        'expected_range': f'{check["min"]} ~ {check["max"]}',
                        'pass': False,
                        'message': f'缺少 {check["type"]} 数据, {check["message"]}'
                    })
                    all_checks_pass = False

            # 检查必需数据类型
            for req_type in rules.get('required_data_types', []):
                if req_type not in stats_map:
                    verify_results.append({
                        'data_type': req_type,
                        'avg': 0, 'min': 0, 'max': 0, 'count': 0,
                        'pass': False,
                        'message': f'缺少必需数据类型: {req_type}'
                    })
                    all_checks_pass = False

            result_status = 'pass' if all_checks_pass else 'fail'
            summary = rules['pass_message'] if all_checks_pass else rules['fail_message']

            log_addition = f"[{datetime.now().strftime('%H:%M:%S')}] [校验] {'✓ 实验通过' if all_checks_pass else '✗ 实验未通过'}: {summary}\n"

            cursor.execute(
                """UPDATE experiment_record
                SET result_status=%s, result_summary=%s, end_time=NOW(),
                    agent_log=CONCAT(IFNULL(agent_log,''), %s)
                WHERE id=%s""",
                (result_status, summary, log_addition, record_id)
            )
            db.commit()

            return {
                'success': True,
                'overall_pass': all_checks_pass,
                'result_status': result_status,
                'summary': summary,
                'experiment_code': record['experiment_code'],
                'checks': verify_results
            }

    except Exception as e:
        logger.error(f"Auto verify error: {e}")
        db.rollback()
        return {'success': False, 'error': str(e)}
    finally:
        db.close()
