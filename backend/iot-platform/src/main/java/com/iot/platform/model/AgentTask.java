package com.iot.platform.model;

import com.baomidou.mybatisplus.annotation.*;
import lombok.Data;
import java.time.LocalDateTime;

@Data
@TableName("agent_task")
public class AgentTask {
    @TableId(type = IdType.AUTO)
    private Long id;
    @TableField("task_type")
    private String taskType;
    @TableField("experiment_record_id")
    private Long experimentRecordId;
    @TableField("device_id")
    private String deviceId;
    private String command;        // JSON
    private String params;         // JSON
    private String status;
    private String result;         // JSON
    @TableField("error_message")
    private String errorMessage;
    @TableField("started_at")
    private LocalDateTime startedAt;
    @TableField("completed_at")
    private LocalDateTime completedAt;
    @TableField(value = "created_at", fill = FieldFill.INSERT)
    private LocalDateTime createdAt;
}
