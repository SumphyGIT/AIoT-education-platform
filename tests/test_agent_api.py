#!/usr/bin/env python3
"""
============================================
物联网教育实验平台 - 系统测试脚本
测试范围: Agent Engine API 全功能测试
============================================
"""
import requests
import json
import time
import sys
from datetime import datetime

BASE_URL = "http://localhost:5000/api/agent"
PASS_COUNT = 0
FAIL_COUNT = 0

def test(name, result, expected_success=True):
    global PASS_COUNT, FAIL_COUNT
    success = result.get('success') == expected_success
    status = "✓ PASS" if success else "✗ FAIL"
    if success:
        PASS_COUNT += 1
    else:
        FAIL_COUNT += 1
        print(f"  {status}: {name} - {json.dumps(result, ensure_ascii=False)[:200]}")
    print(f"  {status}: {name}")
    return success

def api_get(path):
    try:
        r = requests.get(f"{BASE_URL}{path}", timeout=10)
        return r.json()
    except Exception as e:
        return {'success': False, 'error': str(e)}

def api_post(path, data=None):
    try:
        r = requests.post(f"{BASE_URL}{path}", json=data or {}, timeout=30)
        return r.json()
    except Exception as e:
        return {'success': False, 'error': str(e)}

def run_tests():
    global PASS_COUNT, FAIL_COUNT
    PASS_COUNT = 0
    FAIL_COUNT = 0

    print("=" * 60)
    print(f"  物联网教育实验平台 - 智能体 API 测试")
    print(f"  时间: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}")
    print("=" * 60)
    print()

    # 1. 智能体状态测试
    print("【1】智能体状态测试")
    r = api_get("/status")
    test("获取智能体运行状态", r)
    if r.get('success'):
        test("MQTT状态字段存在", {'success': 'mqtt_connected' in r.get('data', r)})
        test("设备列表字段存在", {'success': 'device_list' in r.get('data', r)})
        test("在线设备数存在", {'success': 'online_devices' in r.get('data', r)})

    # 2. 系统统计测试
    print("\n【2】系统统计测试")
    r = api_get("/stats")
    test("获取系统统计", r)
    if r.get('success'):
        stats = r.get('data', r.get('stats', {}))
        test("设备总数存在", {'success': 'total_devices' in stats})
        test("数据点数存在", {'success': 'total_data_points' in stats})

    # 3. 实验模板测试
    print("\n【3】实验模板测试")
    r = api_get("/experiments")
    test("获取实验列表", r)
    if r.get('success'):
        experiments = r.get('experiments', [])
        test(f"实验数量检查(>=5): {len(experiments)}", {'success': len(experiments) >= 5})

        # 逐个实验详情
        for exp in experiments[:5]:
            code = exp.get('experiment_code', '')
            r2 = api_get(f"/experiments/{code}")
            test(f"获取实验详情[{code}]", r2)
            if r2.get('success'):
                exp_data = r2.get('experiment', {})
                test(f"  实验步骤解析[{code}]", {'success': isinstance(exp_data.get('steps'), list)})

    # 4. 一键实验自动执行测试
    print("\n【4】一键实验自动执行测试")
    experiment_codes = ['EXP-ENV-001', 'EXP-LIGHT-001', 'EXP-FACILITY-001',
                        'EXP-PEOPLE-001', 'EXP-LINKAGE-001']
    for code in experiment_codes:
        # 先模拟数据，确保有传感器数据可校验
        api_post("/simulate/all")

        r = api_post(f"/auto_execute/{code}", {"user_id": 1})
        test(f"一键执行实验[{code}]", r)
        if r.get('success'):
            record_id = r.get('record_id')
            test(f"  实验记录ID存在[{code}]", {'success': record_id is not None})
            test(f"  任务已执行[{code}]", {'success': r.get('tasks_executed', 0) > 0})
            test(f"  校验结果存在[{code}]", {'success': r.get('verification') is not None})
            if r.get('verification'):
                test(f"  校验包含checks[{code}]", {'success': 'checks' in r.get('verification', {})})

    # 5. 步骤引导测试
    print("\n【5】步骤引导测试")
    for code in experiment_codes[:1]:
        for step in range(4):
            r = api_get(f"/guidance/{code}/{step}")
            test(f"引导[{code}][步骤{step}]", r)

    # 6. 模拟数据测试
    print("\n【6】模拟数据测试")
    device_ids = ['dht11-001', 'photo-001', 'pir-001', 'ultrasonic-001', 'tilt-001']
    for did in device_ids:
        r = api_post(f"/simulate/{did}")
        test(f"模拟设备[{did}]数据", r)
        if r.get('success'):
            test(f"  返回数据含device_id[{did}]", {'success': r.get('data', {}).get('device_id') == did})

    # 批量模拟
    r = api_post("/simulate/all")
    test("批量模拟所有设备", r)
    test("批量模拟返回7个设备", {'success': r.get('devices_simulated', 0) >= 7})

    # 7. 设备管理测试
    print("\n【7】设备管理测试")
    r = api_get("/devices")
    test("获取设备列表", r)

    for did in device_ids:
        r = api_get(f"/devices/{did}")
        test(f"获取设备详情[{did}]", r)

    # 8. 设备故障诊断测试
    print("\n【8】设备故障诊断测试")
    for did in device_ids:
        r = api_get(f"/diagnose/{did}")
        test(f"诊断设备[{did}]", r)
        if r.get('success') and r.get('diagnosis'):
            diag = r['diagnosis']
            test(f"  诊断含设备名[{did}]", {'success': 'device_name' in diag})
            test(f"  诊断含建议列表[{did}]", {'success': isinstance(diag.get('suggestions'), list)})

    # 9. 设备控制测试
    print("\n【9】设备控制测试")
    r = api_post("/devices/led-001/command", {"cmd": "on", "params": {"brightness": 128}})
    test("控制LED开", r)
    r = api_post("/devices/led-001/command", {"cmd": "off"})
    test("控制LED关", r)
    r = api_post("/devices/relay-001/command", {"cmd": "on"})
    test("控制继电器吸合", r)
    r = api_post("/devices/relay-001/command", {"cmd": "off"})
    test("控制继电器断开", r)

    # 10. 告警测试
    print("\n【10】告警测试")
    r = api_get("/alerts")
    test("获取未解决告警", r)
    if r.get('success') and r.get('alerts'):
        alerts = r['alerts']
        if alerts:
            first_alert_id = alerts[0]['id']
            r2 = api_post(f"/alerts/{first_alert_id}/resolve")
            test(f"解决告警[{first_alert_id}]", r2)

    r = api_get("/alerts?resolved=1")
    test("获取已解决告警", r)

    # 11. 实验记录测试
    print("\n【11】实验记录测试")
    r = api_get("/records?limit=10")
    test("获取实验记录", r)
    if r.get('success') and r.get('records'):
        record_id = r['records'][0]['id']
        r2 = api_get(f"/records/{record_id}")
        test(f"获取记录详情[{record_id}]", r2)

    # 12. 手动校验测试
    print("\n【12】手动校验测试")
    if r.get('success') and r.get('records'):
        record_id = r['records'][0]['id']
        r2 = api_post(f"/verify/{record_id}")
        test(f"手动触发校验[{record_id}]", r2)

    # 13. 异常处理测试
    print("\n【13】异常处理测试")
    r = api_get("/devices/non-existent-device")
    test("不存在的设备查询", r, expected_success=False)

    r = api_post("/auto_execute/INVALID-CODE")
    test("不存在的实验代码", r, expected_success=False)

    r = api_get("/diagnose/non-existent")
    test("不存在的设备诊断", r, expected_success=False)

    # 总结
    print()
    print("=" * 60)
    total = PASS_COUNT + FAIL_COUNT
    print(f"  测试完成: 总计 {total} 项, 通过 {PASS_COUNT}, 失败 {FAIL_COUNT}")
    if FAIL_COUNT == 0:
        print(f"  通过率: 100% ✓ 全部通过")
    else:
        print(f"  通过率: {PASS_COUNT * 100 // total}%")
    print("=" * 60)

    return FAIL_COUNT == 0


if __name__ == '__main__':
    success = run_tests()
    sys.exit(0 if success else 1)
