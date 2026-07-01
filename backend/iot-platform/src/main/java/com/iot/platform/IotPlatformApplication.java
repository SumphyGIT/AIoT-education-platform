package com.iot.platform;

import org.mybatis.spring.annotation.MapperScan;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.scheduling.annotation.EnableScheduling;

@SpringBootApplication
@MapperScan("com.iot.platform.repository")
@EnableScheduling
public class IotPlatformApplication {

    public static void main(String[] args) {
        SpringApplication.run(IotPlatformApplication.class, args);
        System.out.println("============================================");
        System.out.println("  物联网教育实验平台 v1.0 启动成功!");
        System.out.println("  基于OpenClaw智能体");
        System.out.println("  API: http://localhost:8080");
        System.out.println("  Swagger: http://localhost:8080/swagger-ui.html");
        System.out.println("============================================");
    }
}
