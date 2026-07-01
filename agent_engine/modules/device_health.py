"""
设备健康检查模块 (M1 拆分)
职责: health_check_loop 心跳扫描线程 —— 离线检测与设备状态更新
约束: 超时阈值 HEARTBEAT_TIMEOUT (60秒) 硬编码保留
"""
import logging
import threading
import time

logger = logging.getLogger(__name__)


def health_check_loop(get_db, device_heartbeat, device_cache_lock, heartbeat_timeout):
    """后台健康检查：检测设备心跳超时，自动标记离线"""
    while True:
        time.sleep(15)
        now = time.time()
        with device_cache_lock:
            offline_devices = []
            for did, last_hb in list(device_heartbeat.items()):
                if now - last_hb > heartbeat_timeout:
                    offline_devices.append(did)

        for did in offline_devices:
            db = get_db()
            try:
                with db.cursor() as cursor:
                    cursor.execute(
                        "UPDATE device SET status='offline' WHERE device_id=%s AND status='online'",
                        (did,)
                    )
                    if cursor.rowcount > 0:
                        cursor.execute(
                            """INSERT INTO alert_log (device_id, alert_type, severity, message)
                            VALUES (%s, 'device_offline', 'warning', %s)""",
                            (did, f'设备 {did} 心跳超时({heartbeat_timeout}s)，自动标记离线')
                        )
                        logger.warning(f"[HEALTH] Device {did} heartbeat timeout, marked offline")
                db.commit()
            except Exception as e:
                logger.error(f"Health check error: {e}")
                db.rollback()
            finally:
                db.close()


def create_health_thread(get_db, device_heartbeat, device_cache_lock, heartbeat_timeout):
    """创建健康检查守护线程（不启动，返回 Thread 对象）"""
    return threading.Thread(
        target=health_check_loop,
        args=(get_db, device_heartbeat, device_cache_lock, heartbeat_timeout),
        daemon=True
    )
