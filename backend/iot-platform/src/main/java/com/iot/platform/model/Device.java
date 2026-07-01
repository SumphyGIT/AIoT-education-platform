package com.iot.platform.model;

import com.baomidou.mybatisplus.annotation.*;
import lombok.Data;
import java.time.LocalDateTime;

@Data
@TableName("device")
public class Device {
    @TableId(type = IdType.AUTO)
    private Long id;
    @TableField("device_id")
    private String deviceId;
    @TableField("device_name")
    private String deviceName;
    @TableField("device_type")
    private String deviceType;     // sensor, actuator, gateway
    @TableField("device_category")
    private String deviceCategory; // dht11, photoresistor, pir, ultrasonic, tilt, led, relay, esp32
    @TableField("mqtt_topic")
    private String mqttTopic;
    private String status;         // online, offline, error
    private String location;
    private String description;
    @TableField("last_online_at")
    private LocalDateTime lastOnlineAt;
    @TableField(value = "created_at", fill = FieldFill.INSERT)
    private LocalDateTime createdAt;
    @TableField(value = "updated_at", fill = FieldFill.INSERT_UPDATE)
    private LocalDateTime updatedAt;
}
