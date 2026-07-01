package com.iot.platform.dto;

import lombok.Data;

import javax.validation.Valid;
import javax.validation.constraints.NotEmpty;
import java.util.List;

@Data
public class BatchImportRequest {
    @NotEmpty(message = "用户列表不能为空")
    @Valid
    private List<ImportUserRequest> users;
}
