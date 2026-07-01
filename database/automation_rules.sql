-- 自动化规则引擎表
CREATE TABLE IF NOT EXISTS `automation_rules` (
    `id` BIGINT PRIMARY KEY AUTO_INCREMENT,
    `rule_name` VARCHAR(100) NOT NULL COMMENT '规则名称',
    `sensor_device` VARCHAR(64) NOT NULL COMMENT '触发传感器设备ID',
    `sensor_field` VARCHAR(50) NOT NULL COMMENT '传感器字段(temperature/humidity/light/motion/distance/tilt)',
    `condition_op` VARCHAR(10) NOT NULL COMMENT '比较符(<,>,<=,>=,==)',
    `condition_value` DOUBLE NOT NULL COMMENT '阈值',
    `action_device` VARCHAR(64) NOT NULL COMMENT '目标执行器ID',
    `action_cmd` VARCHAR(20) NOT NULL COMMENT '动作(on/off/toggle)',
    `action_params` JSON COMMENT '动作参数(如{"brightness":255})',
    `cooldown_sec` INT DEFAULT 5 COMMENT '冷却时间(秒),避免频繁触发',
    `last_triggered_at` DATETIME COMMENT '上次触发时间',
    `enabled` TINYINT DEFAULT 1 COMMENT '是否启用',
    `created_at` DATETIME DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_sensor (`sensor_device`),
    INDEX idx_enabled (`enabled`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='自动化规则引擎表';
