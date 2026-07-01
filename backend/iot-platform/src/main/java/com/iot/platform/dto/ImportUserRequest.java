package com.iot.platform.dto;

import lombok.Data;

import javax.validation.constraints.NotBlank;

@Data
public class ImportUserRequest {
    @NotBlank(message = "用户名不能为空")
    private String username;
    @NotBlank(message = "密码不能为空")
    private String password;
    private String name;        // 默认同 username
    private String role;        // 默认 "student"
    private String className;
    private String studentNo;
}
