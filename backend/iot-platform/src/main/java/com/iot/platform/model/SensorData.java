package com.iot.platform.model;

import com.baomidou.mybatisplus.annotation.*;
import lombok.Data;
import java.time.LocalDateTime;

@Data
@TableName("sensor_data")
public class SensorData {
    @TableId(type = IdType.AUTO)
    private Long id;
    @TableField("device_id")
    private String deviceId;
    @TableField("data_type")
    private String dataType;
    private Double value;
    private String unit;
    private LocalDateTime timestamp;
}
