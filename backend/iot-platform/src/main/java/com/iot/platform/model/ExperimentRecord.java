package com.iot.platform.model;

import com.baomidou.mybatisplus.annotation.*;
import lombok.Data;
import java.time.LocalDateTime;

@Data
@TableName("experiment_record")
public class ExperimentRecord {
    @TableId(type = IdType.AUTO)
    private Long id;
    @TableField("user_id")
    private Long userId;
    @TableField("experiment_id")
    private Long experimentId;
    private String status;         // preparing, running, completed, failed
    @TableField("start_time")
    private LocalDateTime startTime;
    @TableField("end_time")
    private LocalDateTime endTime;
    @TableField("result_data")
    private String resultData;     // JSON
    @TableField("result_summary")
    private String resultSummary;
    @TableField("result_status")
    private String resultStatus;   // pending, pass, fail
    @TableField("agent_log")
    private String agentLog;
    @TableField(value = "created_at", fill = FieldFill.INSERT)
    private LocalDateTime createdAt;
}
