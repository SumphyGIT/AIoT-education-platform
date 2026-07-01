package com.iot.platform.controller;

import cn.hutool.db.Db;
import cn.hutool.db.Entity;
import com.iot.platform.dto.ApiResponse;
import org.springframework.web.bind.annotation.*;

import javax.sql.DataSource;
import java.sql.SQLException;
import java.util.Map;

/**
 * 阈值配置控制器 — AI Agent 调用此接口保存自定义告警阈值
 * 阶段1: 仅存储到 threshold_config 表，不改变 Flask Agent 实际告警行为
 */
@RestController
@RequestMapping("/api/threshold")
public class ThresholdController {

    private final DataSource dataSource;

    public ThresholdController(DataSource dataSource) {
        this.dataSource = dataSource;
    }

    @PostMapping
    public ApiResponse<?> setThreshold(@RequestBody Map<String, Object> body) {
        try {
            String deviceId = (String) body.get("deviceId");
            String dataType = (String) body.get("dataType");
            Object minVal = body.get("minValue");
            Object maxVal = body.get("maxValue");

            if (deviceId == null || dataType == null) {
                return ApiResponse.fail("deviceId 和 dataType 不能为空");
            }

            Double minValue = minVal != null ? ((Number) minVal).doubleValue() : null;
            Double maxValue = maxVal != null ? ((Number) maxVal).doubleValue() : null;

            Db.use(dataSource).execute(
                "INSERT INTO threshold_config (device_id, data_type, min_value, max_value) " +
                "VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE min_value=VALUES(min_value), max_value=VALUES(max_value)",
                deviceId, dataType, minValue, maxValue
            );

            return ApiResponse.ok("阈值已保存", 
                Map.of("deviceId", deviceId, "dataType", dataType, 
                       "minValue", minValue, "maxValue", maxValue,
                       "note", "当前版本阈值保存后将在后续实验中生效"));
        } catch (SQLException e) {
            return ApiResponse.fail("阈值保存失败: " + e.getMessage());
        }
    }
}
