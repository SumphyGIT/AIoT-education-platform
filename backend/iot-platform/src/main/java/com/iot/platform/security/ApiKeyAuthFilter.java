package com.iot.platform.security;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

import javax.servlet.FilterChain;
import javax.servlet.ServletException;
import javax.servlet.http.HttpServletRequest;
import javax.servlet.http.HttpServletResponse;
import java.io.IOException;
import java.util.Collections;

/**
 * API Key 认证过滤器 — 为 OpenClaw 认知智能体提供长期有效的 Bearer Token 认证。
 * 插入 JwtAuthenticationFilter 之前，匹配即放行，不匹配则交由 JWT 处理。
 */
@Component
public class ApiKeyAuthFilter extends OncePerRequestFilter {

    @Value("${ai.agent.api-key:}")
    private String apiKey;

    private static final String BEARER_PREFIX = "Bearer ";

    @Override
    protected void doFilterInternal(HttpServletRequest request,
                                    HttpServletResponse response,
                                    FilterChain chain)
            throws ServletException, IOException {

        // 如果未配置 api-key，跳过
        if (apiKey == null || apiKey.isEmpty()) {
            chain.doFilter(request, response);
            return;
        }

        String authHeader = request.getHeader("Authorization");
        if (authHeader != null && authHeader.startsWith(BEARER_PREFIX)) {
            String token = authHeader.substring(BEARER_PREFIX.length());
            if (apiKey.equals(token)) {
                // API Key 匹配 → 设置认证上下文（AI_AGENT 角色）
                UsernamePasswordAuthenticationToken auth =
                        new UsernamePasswordAuthenticationToken(
                                "ai-agent", null,
                                Collections.singletonList(new SimpleGrantedAuthority("ROLE_AI_AGENT")));
                SecurityContextHolder.getContext().setAuthentication(auth);
                chain.doFilter(request, response);
                return;
            }
        }

        // 不匹配 → 交给 JWT Filter
        chain.doFilter(request, response);
    }
}
