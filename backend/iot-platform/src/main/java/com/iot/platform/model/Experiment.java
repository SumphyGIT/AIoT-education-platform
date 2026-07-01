package com.iot.platform.model;

import com.baomidou.mybatisplus.annotation.*;
import lombok.Data;
import java.time.LocalDateTime;

@Data
@TableName("experiment")
public class Experiment {
    @TableId(type = IdType.AUTO)
    private Long id;
    @TableField("experiment_code")
    private String experimentCode;
    @TableField("experiment_name")
    private String experimentName;
    private String category;
    private String description;
    private String objectives;
    private String instruments;
    private String steps;          // JSON
    @TableField("reference_result")
    private String referenceResult;
    @TableField("mqtt_topics")
    private String mqttTopics;     // JSON
    @TableField("duration_minutes")
    private Integer durationMinutes;
    private String difficulty;
    private String status;
    @TableField(value = "created_at", fill = FieldFill.INSERT)
    private LocalDateTime createdAt;
    @TableField(value = "updated_at", fill = FieldFill.INSERT_UPDATE)
    private LocalDateTime updatedAt;
}
