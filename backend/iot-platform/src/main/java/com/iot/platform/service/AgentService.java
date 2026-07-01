package com.iot.platform.service;

import cn.hutool.http.HttpException;
import cn.hutool.http.HttpRequest;
import cn.hutool.http.HttpResponse;
import cn.hutool.http.HttpUtil;
import cn.hutool.json.JSONObject;
import cn.hutool.json.JSONUtil;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

import java.util.Map;

@Service
public class AgentService {

    private static final Logger log = LoggerFactory.getLogger(AgentService.class);

    @Value("${agent-engine.url}")
    private String agentEngineUrl;

    private static final int TIMEOUT_MS = 30000;  // 30秒超时
    private static final int RETRY_COUNT = 2;

    /**
     * 通用HTTP GET请求（含重试机制）
     */
    private String httpGet(String path, int retries) {
        String url = agentEngineUrl + path;
        for (int i = 0; i <= retries; i++) {
            try {
                HttpResponse resp = HttpRequest.get(url)
                        .timeout(TIMEOUT_MS)
                        .execute();
                if (resp.isOk()) {
                    return resp.body();
                }
                log.warn("Agent GET {} returned status {}", url, resp.getStatus());
            } catch (HttpException e) {
                log.warn("Agent GET {} attempt {}/{} failed: {}", url, i + 1, retries + 1, e.getMessage());
                if (i == retries) throw e;
                try { Thread.sleep(500); } catch (InterruptedException ignored) {}
            }
        }
        return "{}";
    }

    /**
     * 通用HTTP POST请求（含重试机制）
     */
    private String httpPost(String path, String body, int retries) {
        String url = agentEngineUrl + path;
        for (int i = 0; i <= retries; i++) {
            try {
                HttpResponse resp = HttpRequest.post(url)
                        .timeout(TIMEOUT_MS)
                        .body(body)
                        .header("Content-Type", "application/json")
                        .execute();
                if (resp.isOk()) {
                    return resp.body();
                }
                log.warn("Agent POST {} returned status {}", url, resp.getStatus());
            } catch (HttpException e) {
                log.warn("Agent POST {} attempt {}/{} failed: {}", url, i + 1, retries + 1, e.getMessage());
                if (i == retries) throw e;
                try { Thread.sleep(500); } catch (InterruptedException ignored) {}
            }
        }
        return "{}";
    }

    public JSONObject getAgentStatus() {
        try {
            return JSONUtil.parseObj(httpGet("/api/agent/status", 0));
        } catch (Exception e) {
            log.error("Failed to get agent status: {}", e.getMessage());
            JSONObject fallback = new JSONObject();
            fallback.set("success", true);
            fallback.set("agent", "DataConveyer v2.0 (connecting)");
            fallback.set("status", "agent_unreachable");
            fallback.set("error", e.getMessage());
            return fallback;
        }
    }

    public JSONObject startExperiment(String experimentCode, Long userId) {
        JSONObject body = new JSONObject();
        body.set("experiment_code", experimentCode);
        body.set("user_id", userId);
        try {
            return JSONUtil.parseObj(httpPost("/api/agent/start_experiment", body.toString(), RETRY_COUNT));
        } catch (Exception e) {
            log.error("Failed to start experiment: {}", e.getMessage());
            JSONObject err = new JSONObject();
            err.set("success", false);
            err.set("error", "智能体引擎不可达: " + e.getMessage());
            return err;
        }
    }

    public JSONObject autoExecuteExperiment(String experimentCode, Long userId) {
        JSONObject body = new JSONObject();
        body.set("user_id", userId);
        try {
            return JSONUtil.parseObj(
                    httpPost("/api/agent/auto_execute/" + experimentCode, body.toString(), RETRY_COUNT));
        } catch (Exception e) {
            log.error("Failed to auto-execute experiment: {}", e.getMessage());
            JSONObject err = new JSONObject();
            err.set("success", false);
            err.set("error", "智能体引擎不可达: " + e.getMessage());
            return err;
        }
    }

    public JSONObject executeTask(Long taskId) {
        try {
            return JSONUtil.parseObj(httpPost("/api/agent/tasks/" + taskId + "/execute", "{}", 0));
        } catch (Exception e) {
            log.error("Failed to execute task: {}", e.getMessage());
            JSONObject err = new JSONObject();
            err.set("success", false);
            err.set("error", e.getMessage());
            return err;
        }
    }

    public JSONObject verifyExperiment(Long recordId) {
        try {
            return JSONUtil.parseObj(httpPost("/api/agent/verify/" + recordId, "{}", 1));
        } catch (Exception e) {
            log.error("Failed to verify experiment: {}", e.getMessage());
            JSONObject err = new JSONObject();
            err.set("success", false);
            err.set("error", e.getMessage());
            return err;
        }
    }

    public JSONObject getStepGuidance(String experimentCode, int step) {
        try {
            return JSONUtil.parseObj(httpGet("/api/agent/guidance/" + experimentCode + "/" + step, 0));
        } catch (Exception e) {
            JSONObject err = new JSONObject();
            err.set("success", false);
            err.set("error", e.getMessage());
            return err;
        }
    }

    public JSONObject diagnoseDevice(String deviceId) {
        try {
            return JSONUtil.parseObj(httpGet("/api/agent/diagnose/" + deviceId, 1));
        } catch (Exception e) {
            log.error("Failed to diagnose device: {}", e.getMessage());
            JSONObject err = new JSONObject();
            err.set("success", false);
            err.set("error", "诊断服务不可达: " + e.getMessage());
            return err;
        }
    }

    public JSONObject sendDeviceCommand(String deviceId, String cmd, Map<String, Object> params) {
        JSONObject body = new JSONObject();
        body.set("cmd", cmd);
        body.set("params", params != null ? params : Map.of());
        try {
            return JSONUtil.parseObj(
                    httpPost("/api/agent/devices/" + deviceId + "/command", body.toString(), 0));
        } catch (Exception e) {
            log.error("Failed to send device command: {}", e.getMessage());
            JSONObject err = new JSONObject();
            err.set("success", false);
            err.set("error", e.getMessage());
            return err;
        }
    }

    public JSONObject simulateData(String deviceId, Map<String, Object> data) {
        JSONObject body = new JSONObject();
        if (data != null) body.putAll(data);
        try {
            return JSONUtil.parseObj(
                    httpPost("/api/agent/simulate/" + deviceId, body.toString(), 0));
        } catch (Exception e) {
            log.error("Failed to simulate data: {}", e.getMessage());
            JSONObject err = new JSONObject();
            err.set("success", false);
            err.set("error", e.getMessage());
            return err;
        }
    }

    public JSONObject simulateAllDevices() {
        try {
            return JSONUtil.parseObj(httpPost("/api/agent/simulate/all", "{}", 0));
        } catch (Exception e) {
            JSONObject err = new JSONObject();
            err.set("success", false);
            err.set("error", e.getMessage());
            return err;
        }
    }

    public JSONObject getAlerts(int resolved) {
        try {
            String resolvedParam = resolved == -1 ? "all" : String.valueOf(resolved);
            return JSONUtil.parseObj(httpGet("/api/agent/alerts?resolved=" + resolvedParam, 0));
        } catch (Exception e) {
            JSONObject err = new JSONObject();
            err.set("success", false);
            err.set("error", e.getMessage());
            return err;
        }
    }

    public JSONObject resolveAlert(Long alertId) {
        try {
            return JSONUtil.parseObj(httpPost("/api/agent/alerts/" + alertId + "/resolve", "{}", 0));
        } catch (Exception e) {
            JSONObject err = new JSONObject();
            err.set("success", false);
            err.set("error", e.getMessage());
            return err;
        }
    }

    public JSONObject getSystemStats() {
        try {
            return JSONUtil.parseObj(httpGet("/api/agent/stats", 0));
        } catch (Exception e) {
            JSONObject err = new JSONObject();
            err.set("success", false);
            err.set("error", e.getMessage());
            return err;
        }
    }
}
