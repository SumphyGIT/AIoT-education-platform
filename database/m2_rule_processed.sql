-- M2 规则引擎 DDL（幂等，可安全重复执行）
-- 在 MySQL 运行时执行: mysql.exe -uroot -p%MYSQL_PASSWORD% --port=3307 --host=127.0.0.1 iot_platform < m2_rule_processed.sql

ALTER TABLE alert_log ADD COLUMN IF NOT EXISTS rule_processed TINYINT(1) NOT NULL DEFAULT 0 COMMENT '规则引擎是否已处理(0=未处理,1=已触发)';
ALTER TABLE alert_log ADD INDEX IF NOT EXISTS idx_rule_processed (rule_processed);
