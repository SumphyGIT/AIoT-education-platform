package com.iot.platform.dto;

import lombok.Data;
import javax.validation.constraints.NotBlank;

@Data
public class StartExperimentRequest {
    @NotBlank(message = "实验编码不能为空")
    private String experimentCode;
    private Long userId;
}
