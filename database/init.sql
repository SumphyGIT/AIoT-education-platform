-- ============================================
-- 物联网教育实验平台 数据库初始化脚本
-- ============================================

CREATE DATABASE IF NOT EXISTS iot_platform DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE iot_platform;

-- 用户表
CREATE TABLE IF NOT EXISTS `user` (
    `id` BIGINT PRIMARY KEY AUTO_INCREMENT,
    `username` VARCHAR(50) NOT NULL UNIQUE,
    `password` VARCHAR(255) NOT NULL,
    `role` ENUM('student', 'teacher', 'admin') NOT NULL DEFAULT 'student',
    `name` VARCHAR(50),
    `class_name` VARCHAR(50),
    `student_no` VARCHAR(20),
    `created_at` DATETIME DEFAULT CURRENT_TIMESTAMP,
    `updated_at` DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX idx_username (`username`),
    INDEX idx_role (`role`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='用户表';

-- 设备表
CREATE TABLE IF NOT EXISTS `device` (
    `id` BIGINT PRIMARY KEY AUTO_INCREMENT,
    `device_id` VARCHAR(64) NOT NULL UNIQUE COMMENT '设备唯一标识',
    `device_name` VARCHAR(100) NOT NULL,
    `device_type` VARCHAR(50) NOT NULL COMMENT 'sensor/actuator/gateway',
    `device_category` VARCHAR(50) COMMENT 'dht11/photoresistor/pir/ultrasonic/tilt/led/relay/esp32',
    `mqtt_topic` VARCHAR(255),
    `status` ENUM('online', 'offline', 'error') DEFAULT 'offline',
    `location` VARCHAR(100),
    `description` TEXT,
    `last_online_at` DATETIME,
    `created_at` DATETIME DEFAULT CURRENT_TIMESTAMP,
    `updated_at` DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX idx_device_id (`device_id`),
    INDEX idx_device_type (`device_type`),
    INDEX idx_status (`status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='设备表';

-- 传感器数据表
CREATE TABLE IF NOT EXISTS `sensor_data` (
    `id` BIGINT PRIMARY KEY AUTO_INCREMENT,
    `device_id` VARCHAR(64) NOT NULL,
    `data_type` VARCHAR(50) NOT NULL COMMENT 'temperature/humidity/light/motion/distance/tilt/switch',
    `value` DOUBLE NOT NULL,
    `unit` VARCHAR(20),
    `timestamp` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    INDEX idx_device_data (`device_id`, `data_type`, `timestamp`),
    INDEX idx_timestamp (`timestamp`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='传感器数据表';

-- 实验模板表
CREATE TABLE IF NOT EXISTS `experiment` (
    `id` BIGINT PRIMARY KEY AUTO_INCREMENT,
    `experiment_code` VARCHAR(50) NOT NULL UNIQUE,
    `experiment_name` VARCHAR(200) NOT NULL,
    `category` VARCHAR(100) COMMENT 'environment/lighting/facility/people/collaborative',
    `description` TEXT,
    `objectives` TEXT COMMENT '实验目标',
    `instruments` TEXT COMMENT '所需仪器设备',
    `steps` JSON COMMENT '实验步骤JSON',
    `reference_result` TEXT COMMENT '参考结果',
    `mqtt_topics` JSON COMMENT '关联MQTT主题',
    `duration_minutes` INT DEFAULT 30,
    `difficulty` ENUM('easy', 'medium', 'hard') DEFAULT 'easy',
    `status` ENUM('draft', 'published', 'archived') DEFAULT 'published',
    `created_at` DATETIME DEFAULT CURRENT_TIMESTAMP,
    `updated_at` DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX idx_code (`experiment_code`),
    INDEX idx_category (`category`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='实验模板表';

-- 实验记录表
CREATE TABLE IF NOT EXISTS `experiment_record` (
    `id` BIGINT PRIMARY KEY AUTO_INCREMENT,
    `user_id` BIGINT NOT NULL,
    `experiment_id` BIGINT NOT NULL,
    `status` ENUM('preparing', 'running', 'completed', 'failed') DEFAULT 'preparing',
    `start_time` DATETIME,
    `end_time` DATETIME,
    `result_data` JSON COMMENT '实验采集数据JSON',
    `result_summary` TEXT COMMENT '实验结果摘要',
    `result_status` ENUM('pending', 'pass', 'fail') DEFAULT 'pending',
    `agent_log` TEXT COMMENT '智能体执行日志',
    `created_at` DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (`user_id`) REFERENCES `user`(`id`),
    FOREIGN KEY (`experiment_id`) REFERENCES `experiment`(`id`),
    INDEX idx_user (`user_id`),
    INDEX idx_experiment (`experiment_id`),
    INDEX idx_time (`start_time`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='实验记录表';

-- 智能体任务表
CREATE TABLE IF NOT EXISTS `agent_task` (
    `id` BIGINT PRIMARY KEY AUTO_INCREMENT,
    `task_type` VARCHAR(50) NOT NULL COMMENT 'scheduling/control/verify/diagnosis',
    `experiment_record_id` BIGINT,
    `device_id` VARCHAR(64),
    `command` JSON COMMENT '执行命令JSON',
    `params` JSON COMMENT '参数JSON',
    `status` ENUM('queued', 'running', 'completed', 'failed', 'cancelled') DEFAULT 'queued',
    `result` JSON COMMENT '执行结果JSON',
    `error_message` TEXT,
    `started_at` DATETIME,
    `completed_at` DATETIME,
    `created_at` DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (`experiment_record_id`) REFERENCES `experiment_record`(`id`),
    INDEX idx_task_status (`status`),
    INDEX idx_created (`created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='智能体任务表';

-- 告警日志表
CREATE TABLE IF NOT EXISTS `alert_log` (
    `id` BIGINT PRIMARY KEY AUTO_INCREMENT,
    `device_id` VARCHAR(64),
    `alert_type` VARCHAR(50) NOT NULL COMMENT 'device_offline/data_anomaly/threshold/exceeded',
    `severity` ENUM('info', 'warning', 'critical') DEFAULT 'warning',
    `message` TEXT,
    `resolved` TINYINT DEFAULT 0,
    `resolved_at` DATETIME,
    `created_at` DATETIME DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_alert_device (`device_id`, `created_at`),
    INDEX idx_unresolved (`resolved`, `created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='告警日志表';

-- ============================================
-- 初始数据
-- ============================================

-- 默认用户
INSERT INTO `user` (`username`, `password`, `role`, `name`) VALUES
('admin', '$2a$10$N.zmdr9k7uOCQb376NoUnuTJ8iAt6Z5EHsM8lE9lBOsl7iAt6Z5Eh', 'admin', '管理员'),
('teacher1', '$2a$10$N.zmdr9k7uOCQb376NoUnuTJ8iAt6Z5EHsM8lE9lBOsl7iAt6Z5Eh', 'teacher', '赵老师'),
('student1', '$2a$10$N.zmdr9k7uOCQb376NoUnuTJ8iAt6Z5EHsM8lE9lBOsl7iAt6Z5Eh', 'student', '学生甲');

-- 默认设备
INSERT INTO `device` (`device_id`, `device_name`, `device_type`, `device_category`, `mqtt_topic`, `location`) VALUES
('esp32-001', 'ESP32主控节点1', 'gateway', 'esp32', 'iot/esp32/001', '实验室A区'),
('dht11-001', '温湿度传感器1', 'sensor', 'dht11', 'iot/sensor/dht11/001', '实验室A区'),
('photo-001', '光敏传感器1', 'sensor', 'photoresistor', 'iot/sensor/photo/001', '实验室A区'),
('pir-001', '人体红外传感器1', 'sensor', 'pir', 'iot/sensor/pir/001', '实验室B区'),
('ultrasonic-001', '超声波传感器1', 'sensor', 'ultrasonic', 'iot/sensor/ultrasonic/001', '实验室A区'),
('tilt-001', '倾斜开关1', 'sensor', 'tilt', 'iot/sensor/tilt/001', '实验室A区'),
('led-001', 'LED灯模块1', 'actuator', 'led', 'iot/actuator/led/001', '实验室A区'),
('relay-001', '继电器模块1', 'actuator', 'relay', 'iot/actuator/relay/001', '实验室A区');

-- 5个实验模板
INSERT INTO `experiment` (`experiment_code`, `experiment_name`, `category`, `description`, `objectives`, `instruments`, `steps`, `reference_result`, `duration_minutes`, `difficulty`) VALUES
('EXP-ENV-001', '城市环境监测实验', 'environment',
 '本实验通过DHT11温湿度传感器采集环境数据，经由ESP32主控通过MQTT上传至平台，实现对城市环境温湿度的实时监测与数据分析。',
 '1. 掌握DHT11温湿度传感器的工作原理与接线方法\n2. 理解MQTT协议数据上报流程\n3. 学会分析环境数据变化趋势',
 'ESP32开发板、DHT11温湿度传感器、面包板、杜邦线、USB数据线',
 '[{"step": 1, "title": "仪器准备", "description": "将DHT11传感器VCC接ESP32 3.3V，GND接GND，DATA接GPIO4"}, {"step": 2, "title": "连接平台", "description": "ESP32上电后自动连接WiFi和MQTT服务器"}, {"step": 3, "title": "数据采集", "description": "点击开始实验，系统自动采集温湿度数据"}, {"step": 4, "title": "观察结果", "description": "查看实时温湿度曲线，对比参考值范围"}]',
 '温度参考范围：20°C ~ 35°C\n湿度参考范围：30% RH ~ 80% RH\n正常环境数据应在此范围内波动，超出范围时系统自动告警。',
 20, 'easy'),

('EXP-LIGHT-001', '智慧路灯自动控制实验', 'lighting',
 '本实验通过光敏电阻感知环境光照强度，实现LED路灯的自动开关与亮度调节，模拟智慧城市中路灯的智能控制。',
 '1. 理解光敏电阻的工作原理与分压电路\n2. 掌握ADC模拟量读取方法\n3. 实现基于阈值的自动控制逻辑',
 'ESP32开发板、光敏电阻模块、LED灯模块、面包板、杜邦线',
 '[{"step": 1, "title": "仪器准备", "description": "光敏电阻模块接ESP32 ADC(VP)，LED正极接GPIO5"}, {"step": 2, "title": "校准阈值", "description": "在正常光照下记录光照值作为参考"}, {"step": 3, "title": "自动控制", "description": "遮挡光敏电阻模拟天黑，观察LED是否自动点亮"}, {"step": 4, "title": "数据分析", "description": "查看光照-LED状态对应曲线"}]',
 '环境明亮（光照值 > 2000）：LED自动熄灭\n环境较暗（光照值 1000-2000）：LED半亮\n环境黑暗（光照值 < 1000）：LED全亮',
 25, 'easy'),

('EXP-FACILITY-001', '城市公共设施状态监测实验', 'facility',
 '本实验模拟城市公共设施（垃圾桶满溢、井盖倾斜）的远程状态监测，通过超声波传感器和倾斜开关实现设施异常检测与告警。',
 '1. 掌握HC-SR04超声波测距原理\n2. 理解倾斜开关的开关量检测\n3. 学习物联网设施监测与告警机制',
 'ESP32开发板、HC-SR04超声波模块、倾斜开关模块、面包板、杜邦线',
 '[{"step": 1, "title": "仪器准备", "description": "超声波TRIG接GPIO12，ECHO接GPIO13；倾斜开关接GPIO14"}, {"step": 2, "title": "模拟满溢", "description": "将手掌靠近超声波传感器，模拟垃圾桶满溢"}, {"step": 3, "title": "模拟倾斜", "description": "翻转倾斜开关模块，模拟井盖异常"}, {"step": 4, "title": "查看告警", "description": "观察平台告警页面，查看满溢与倾斜告警信息"}]',
 '超声波测距 < 10cm：触发满溢告警\n倾斜开关状态变化：触发倾斜告警\n告警响应时间 < 1s',
 25, 'medium'),

('EXP-PEOPLE-001', '区域人流统计实验', 'people',
 '本实验利用HC-SR501人体红外传感器检测人员经过事件，实现区域人流量的实时统计与展示。',
 '1. 掌握PIR人体红外传感器的工作原理\n2. 学习GPIO中断处理与计数\n3. 理解物联网数据统计与可视化',
 'ESP32开发板、HC-SR501人体红外传感器模块、LED指示模块、面包板、杜邦线',
 '[{"step": 1, "title": "仪器准备", "description": "PIR传感器VCC接5V，DATA接GPIO15，LED接GPIO2"}, {"step": 2, "title": "调整灵敏度", "description": "调节PIR模块上的灵敏度旋钮（延时最小、灵敏度最大）"}, {"step": 3, "title": "模拟人员经过", "description": "在PIR传感器前方移动，模拟人员进出"}, {"step": 4, "title": "查看统计", "description": "观察人流量实时计数和统计图表"}]',
 '人员经过PIR感应范围（3-5米）时触发计数\nLED指示灯每次检测到人时闪烁\n数据延迟 < 200ms',
 20, 'easy'),

('EXP-LINKAGE-001', 'MQTT多设备智慧城市联动实验', 'collaborative',
 '本实验模拟智慧城市中多设备协同联动场景：当环境温度过高且有人经过时，自动开启风扇（继电器）；当光照不足且有行人时自动点亮路灯。',
 '1. 理解多传感器数据融合与条件判断\n2. 掌握MQTT多主题订阅/发布模式\n3. 学习物联网自动联动规则设计',
 'ESP32开发板、DHT11传感器、光敏电阻、PIR传感器、继电器模块、LED模块、面包板、杜邦线',
 '[{"step": 1, "title": "仪器准备", "description": "所有传感器按之前实验方式连接，继电器接GPIO16控制风扇"}, {"step": 2, "title": "联动规则", "description": "温度>28°C 且 PIR检测到人 → 继电器吸合（风扇开启）"}, {"step": 3, "title": "触发场景", "description": "用手加热DHT11并在PIR前移动，观察继电器状态"}, {"step": 4, "title": "结果验证", "description": "查看联动日志，确认规则触发记录"}]',
 '温度 > 28°C 且 有人 → 继电器ON（风扇开启）\n温度 < 25°C 或 无人30秒 → 继电器OFF\n光照 < 1000 且 有人 → LED ON\n各条件互不冲突，独立判断',
 35, 'hard');
