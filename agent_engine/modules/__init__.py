# M1 拆分 — 模块初始化统一入口
# 各模块接受 db_pool / shared state 注入，避免循环导入

from .mqtt_listener import create_mqtt_callbacks, send_device_command, simulate_device_data, init_mqtt
from .alert_scheduler import check_alerts
from .experiment_verifier import EXP_VERIFY_RULES, auto_verify
from .device_health import create_health_thread
from .rule_engine import init_rule_engine, start_rule_processor
