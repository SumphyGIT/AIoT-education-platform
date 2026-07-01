package com.iot.platform.model;

import com.baomidou.mybatisplus.annotation.*;
import lombok.Data;
import java.time.LocalDateTime;

@Data
@TableName("alert_log")
public class AlertLog {
    @TableId(type = IdType.AUTO)
    private Long id;
    @TableField("device_id")
    private String deviceId;
    @TableField("alert_type")
    private String alertType;
    private String severity;
    private String message;
    private Integer resolved;
    @TableField("resolved_at")
    private LocalDateTime resolvedAt;
    @TableField(value = "created_at", fill = FieldFill.INSERT)
    private LocalDateTime createdAt;
}
