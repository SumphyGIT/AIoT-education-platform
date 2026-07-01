package com.iot.platform.controller;

import cn.hutool.json.JSONObject;
import cn.hutool.json.JSONUtil;
import com.iot.platform.dto.ApiResponse;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.*;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.client.RestTemplate;

import java.util.Map;

/**
 * 执行器控制控制器 — AI Agent 调用此接口控制 LED/继电器
 * 流程: AI Agent → ActuatorController → Flask Agent MQTT publish → ESP32
 */
@RestController
@RequestMapping("/api/actuator")
public class ActuatorController {

    @Value("${agent-engine.url:http://localhost:5000}")
    private String agentUrl;

    private final RestTemplate restTemplate = new RestTemplate();

    @PostMapping("/control")
    public ApiResponse<?> control(@RequestBody Map<String, Object> body) {
        try {
            String deviceId = (String) body.get("deviceId");
            String action = (String) body.get("action");

            if (deviceId == null || action == null) {
                return ApiResponse.fail("参数 deviceId 和 action 不能为空");
            }

            // 调用 Flask Agent 的设备控制端点（内部使用正确的 MQTT 主题映射）
            JSONObject reqBody = new JSONObject();
            reqBody.set("cmd", action);
            reqBody.set("params", new JSONObject());

            HttpHeaders headers = new HttpHeaders();
            headers.setContentType(MediaType.APPLICATION_JSON);
            HttpEntity<String> request = new HttpEntity<>(reqBody.toString(), headers);

            ResponseEntity<String> resp = restTemplate.postForEntity(
                    agentUrl + "/api/agent/devices/" + deviceId + "/command",
                    request, String.class);

            if (resp.getStatusCode().is2xxSuccessful() && resp.getBody() != null) {
                JSONObject result = JSONUtil.parseObj(resp.getBody());
                boolean mqttSent = result.getBool("mqtt_sent", false);
                String topic = result.getStr("topic", "");
                if (mqttSent) {
                    return ApiResponse.ok("指令已通过MQTT发送",
                        Map.of("deviceId", deviceId, "action", action, "topic", topic));
                } else {
                    return ApiResponse.fail("MQTT未连接，指令未能发送到设备");
                }
            }
            return ApiResponse.fail("设备控制失败");
        } catch (Exception e) {
            return ApiResponse.fail("执行器控制失败: " + e.getMessage());
        }
    }
}
