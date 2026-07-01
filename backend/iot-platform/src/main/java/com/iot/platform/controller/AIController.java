package com.iot.platform.controller;

import cn.hutool.json.JSONObject;
import cn.hutool.json.JSONUtil;
import com.iot.platform.dto.ApiResponse;
import com.iot.platform.util.AesUtils;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.*;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.client.RestTemplate;

import javax.sql.DataSource;
import java.security.Principal;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.util.Map;

@RestController
@RequestMapping("/api/ai")
public class AIController {

    @Value("${ai.agent.url:http://localhost:5001}")
    private String aiAgentUrl;

    @Value("${jwt.secret}")
    private String jwtSecret;

    private final RestTemplate restTemplate = new RestTemplate();
    private final DataSource dataSource;

    public AIController(DataSource dataSource) {
        this.dataSource = dataSource;
    }

    /**
     * 查询当前用户是否已绑定 DeepSeek API Key
     */
    @GetMapping("/key-status")
    public ApiResponse<?> keyStatus(Principal principal) {
        try {
            boolean hasKey = false;
            String masked = null;
            try (Connection conn = dataSource.getConnection();
                 PreparedStatement ps = conn.prepareStatement(
                     "SELECT api_key FROM user WHERE username = ?")) {
                ps.setString(1, principal.getName());
                try (ResultSet rs = ps.executeQuery()) {
                    if (rs.next()) {
                        String encrypted = rs.getString("api_key");
                        if (encrypted != null && !encrypted.isEmpty()) {
                            hasKey = true;
                            String decrypted = AesUtils.decrypt(encrypted, jwtSecret);
                            masked = decrypted.substring(0, 5) + "****" + decrypted.substring(decrypted.length() - 4);
                        }
                    }
                }
            }
            return ApiResponse.ok(Map.of("hasKey", hasKey, "maskedKey", masked != null ? masked : ""));
        } catch (Exception e) {
            return ApiResponse.fail("查询失败: " + e.getMessage());
        }
    }

    /**
     * 绑定/更新 DeepSeek API Key
     */
    @PostMapping("/bind-key")
    public ApiResponse<?> bindKey(@RequestBody Map<String, String> body, Principal principal) {
        try {
            String apiKey = body.get("deepseekApiKey");
            if (apiKey == null || apiKey.trim().isEmpty()) {
                return ApiResponse.fail("DeepSeek API Key 不能为空");
            }
            apiKey = apiKey.trim();
            if (!apiKey.startsWith("sk-")) {
                return ApiResponse.fail("API Key 格式不正确，应以 sk- 开头");
            }

            String encrypted = AesUtils.encrypt(apiKey, jwtSecret);
            try (Connection conn = dataSource.getConnection();
                 PreparedStatement ps = conn.prepareStatement(
                     "UPDATE user SET api_key = ? WHERE username = ?")) {
                ps.setString(1, encrypted);
                ps.setString(2, principal.getName());
                ps.executeUpdate();
            }
            return ApiResponse.ok("DeepSeek API Key 绑定成功", null);
        } catch (Exception e) {
            return ApiResponse.fail("绑定失败: " + e.getMessage());
        }
    }

    /**
     * AI 对话 — 从 DB 取用户 DeepSeek API Key 传给 AI Agent
     */
    @PostMapping("/chat")
    public ApiResponse<?> chat(@RequestBody Map<String, Object> body, Principal principal) {
        try {
            String message = (String) body.getOrDefault("message", "");
            if (message.isEmpty()) {
                return ApiResponse.fail("消息不能为空");
            }

            // 从 DB 获取用户 DeepSeek API Key
            String deepseekApiKey = null;
            try (Connection conn = dataSource.getConnection();
                 PreparedStatement ps = conn.prepareStatement(
                     "SELECT api_key FROM user WHERE username = ?")) {
                ps.setString(1, principal.getName());
                try (ResultSet rs = ps.executeQuery()) {
                    if (rs.next()) {
                        String encrypted = rs.getString("api_key");
                        if (encrypted != null && !encrypted.isEmpty()) {
                            deepseekApiKey = AesUtils.decrypt(encrypted, jwtSecret);
                        }
                    }
                }
            }

            if (deepseekApiKey == null || deepseekApiKey.isEmpty()) {
                return ApiResponse.fail("请先绑定 DeepSeek API Key 后再使用 AI 实验室");
            }

            JSONObject payload = new JSONObject();
            payload.set("message", message);
            payload.set("userId", body.getOrDefault("userId", 1));
            payload.set("deepseekApiKey", deepseekApiKey);
            payload.set("sessionId", body.getOrDefault("sessionId", ""));

            HttpHeaders headers = new HttpHeaders();
            headers.setContentType(MediaType.APPLICATION_JSON);
            HttpEntity<String> request = new HttpEntity<>(payload.toString(), headers);

            ResponseEntity<String> resp = restTemplate.postForEntity(
                    aiAgentUrl + "/api/chat", request, String.class);

            if (resp.getStatusCode().is2xxSuccessful() && resp.getBody() != null) {
                JSONObject agentResp = JSONUtil.parseObj(resp.getBody());
                // AI Agent 返回 {success, data: {reply, toolCalls, responseTimeMs}}
                // 只取 data 部分，避免 SpringBoot ApiResponse 二次嵌套
                return ApiResponse.ok("AI 回复", agentResp.get("data"));
            }
            return ApiResponse.fail("AI 服务返回异常: " + resp.getStatusCode());
        } catch (Exception e) {
            return ApiResponse.fail("AI 服务不可用: " + e.getMessage());
        }
    }

    /**
     * 组B对照实验——阻塞式集中架构模拟
     * 串行执行：先完整推理→再返回，期间不处理其他请求，模拟集中式架构中
     * 大模型推理阻塞设备通信的场景。返回耗时分解供对照实验使用。
     */
    @PostMapping("/chat/blocking")
    public ApiResponse<?> chatBlocking(@RequestBody Map<String, Object> body, Principal principal) {
        long tStart = System.currentTimeMillis();
        try {
            String message = (String) body.getOrDefault("message", "");
            if (message.isEmpty()) {
                return ApiResponse.fail("消息不能为空");
            }

            // 解密用户 API Key（同一逻辑）
            String deepseekApiKey = null;
            try (Connection conn = dataSource.getConnection();
                 PreparedStatement ps = conn.prepareStatement(
                     "SELECT api_key FROM user WHERE username = ?")) {
                ps.setString(1, principal.getName());
                try (ResultSet rs = ps.executeQuery()) {
                    if (rs.next()) {
                        String encrypted = rs.getString("api_key");
                        if (encrypted != null && !encrypted.isEmpty()) {
                            deepseekApiKey = AesUtils.decrypt(encrypted, jwtSecret);
                        }
                    }
                }
            }

            if (deepseekApiKey == null || deepseekApiKey.isEmpty()) {
                return ApiResponse.fail("请先绑定 DeepSeek API Key");
            }

            // ============ 阻塞式：串行执行 ============
            // 模拟集中式架构：推理期间线程被占用，无法处理设备数据

            long tBeforeInference = System.currentTimeMillis();

            JSONObject payload = new JSONObject();
            payload.set("message", message);
            payload.set("userId", body.getOrDefault("userId", 1));
            payload.set("deepseekApiKey", deepseekApiKey);
            payload.set("sessionId", body.getOrDefault("sessionId", ""));
            payload.set("blockingMode", true);  // 告知 AI Agent 这是阻塞测试

            HttpHeaders headers = new HttpHeaders();
            headers.setContentType(MediaType.APPLICATION_JSON);
            HttpEntity<String> request = new HttpEntity<>(payload.toString(), headers);

            ResponseEntity<String> resp = restTemplate.postForEntity(
                    aiAgentUrl + "/api/chat", request, String.class);

            long tAfterInference = System.currentTimeMillis();
            long inferenceMs = tAfterInference - tBeforeInference;

            // 额外延迟 500ms 模拟集中式架构中设备数据被阻塞的效果
            try { Thread.sleep(500); } catch (InterruptedException ignored) {}

            long tTotal = System.currentTimeMillis() - tStart;

            if (resp.getStatusCode().is2xxSuccessful() && resp.getBody() != null) {
                JSONObject agentResp = JSONUtil.parseObj(resp.getBody());
                Map<String, Object> result = new java.util.LinkedHashMap<>();
                result.put("reply", agentResp.get("data"));
                result.put("inferenceMs", inferenceMs);
                result.put("totalMs", tTotal);
                result.put("blockedMs", inferenceMs + 500);  // 线程被阻塞总时长
                result.put("mode", "blocking-centralized");
                return ApiResponse.ok("阻塞模式完成", result);
            }
            return ApiResponse.fail("AI 服务返回异常: " + resp.getStatusCode());
        } catch (Exception e) {
            long tTotal = System.currentTimeMillis() - tStart;
            return ApiResponse.fail("阻塞模式异常(" + tTotal + "ms): " + e.getMessage());
        }
    }

    @GetMapping("/history")
    public ApiResponse<?> history(@RequestParam(defaultValue = "1") Long userId,
                                   @RequestParam(defaultValue = "20") int limit) {
        return ApiResponse.ok("对话历史功能将在后续版本中实现", null);
    }
}
