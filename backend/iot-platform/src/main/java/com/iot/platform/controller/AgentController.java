package com.iot.platform.controller;

import cn.hutool.json.JSONObject;
import com.iot.platform.dto.ApiResponse;
import com.iot.platform.dto.StartExperimentRequest;
import com.iot.platform.service.AgentService;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.web.bind.annotation.*;

import javax.validation.Valid;
import java.util.Map;

@RestController
@RequestMapping("/api/agent")
public class AgentController {

    @Autowired
    private AgentService agentService;

    @GetMapping("/status")
    public ApiResponse<?> getAgentStatus() {
        JSONObject status = agentService.getAgentStatus();
        return ApiResponse.ok("智能体状态", status);
    }

    @GetMapping("/stats")
    public ApiResponse<?> getStats() {
        JSONObject stats = agentService.getSystemStats();
        return ApiResponse.ok("系统统计", stats);
    }

    @PostMapping("/experiment/start")
    public ApiResponse<?> startExperiment(@Valid @RequestBody StartExperimentRequest request) {
        JSONObject result = agentService.startExperiment(request.getExperimentCode(), request.getUserId());
        return result.getBool("success")
                ? ApiResponse.ok("实验已启动", result)
                : ApiResponse.failMsg(result.getStr("error"), result);
    }

    @PostMapping("/experiment/auto/{experimentCode}")
    public ApiResponse<?> autoExecute(@PathVariable String experimentCode,
                                       @RequestBody(required = false) Map<String, Object> body) {
        Long userId = body != null ? ((Number) body.getOrDefault("userId", 1)).longValue() : 1L;
        JSONObject result = agentService.autoExecuteExperiment(experimentCode, userId);
        return result.getBool("success")
                ? ApiResponse.ok("一键实验执行完成", result)
                : ApiResponse.failMsg(result.getStr("error"), result);
    }

    @PostMapping("/task/{taskId}/execute")
    public ApiResponse<?> executeTask(@PathVariable Long taskId) {
        JSONObject result = agentService.executeTask(taskId);
        return ApiResponse.ok("任务已执行", result);
    }

    @PostMapping("/verify/{recordId}")
    public ApiResponse<?> verifyResult(@PathVariable Long recordId) {
        JSONObject result = agentService.verifyExperiment(recordId);
        return ApiResponse.ok("校验完成", result);
    }

    @GetMapping("/guidance/{experimentCode}/{step}")
    public ApiResponse<?> getGuidance(@PathVariable String experimentCode, @PathVariable int step) {
        JSONObject result = agentService.getStepGuidance(experimentCode, step);
        return ApiResponse.ok("步骤引导", result);
    }

    @GetMapping("/diagnose/{deviceId}")
    public ApiResponse<?> diagnoseDevice(@PathVariable String deviceId) {
        JSONObject result = agentService.diagnoseDevice(deviceId);
        return ApiResponse.ok("诊断结果", result);
    }

    @PostMapping("/command/{deviceId}")
    public ApiResponse<?> sendCommand(@PathVariable String deviceId,
                                       @RequestBody Map<String, Object> body) {
        String cmd = (String) body.get("cmd");
        @SuppressWarnings("unchecked")
        Map<String, Object> params = (Map<String, Object>) body.get("params");
        JSONObject result = agentService.sendDeviceCommand(deviceId, cmd, params);
        return ApiResponse.ok("指令已发送", result);
    }

    @PostMapping("/simulate/{deviceId}")
    public ApiResponse<?> simulateData(@PathVariable String deviceId,
                                        @RequestBody(required = false) Map<String, Object> data) {
        JSONObject result = agentService.simulateData(deviceId, data != null ? data : Map.of());
        return ApiResponse.ok("模拟数据已生成", result);
    }

    @PostMapping("/simulate/all")
    public ApiResponse<?> simulateAll() {
        JSONObject result = agentService.simulateAllDevices();
        return ApiResponse.ok("全部设备模拟完成", result);
    }

    @GetMapping("/alerts")
    public ApiResponse<?> getAlerts(@RequestParam(defaultValue = "0") String resolved) {
        int resolvedInt;
        if ("all".equals(resolved)) {
            resolvedInt = -1;  // Flask treats -1/any non-0/1 as "all"
        } else {
            resolvedInt = Integer.parseInt(resolved);
        }
        JSONObject result = agentService.getAlerts(resolvedInt);
        return ApiResponse.ok("告警列表", result);
    }

    @PostMapping("/alerts/{alertId}/resolve")
    public ApiResponse<?> resolveAlert(@PathVariable Long alertId) {
        JSONObject result = agentService.resolveAlert(alertId);
        return ApiResponse.ok("告警已解决", result);
    }
}
