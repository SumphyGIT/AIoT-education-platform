package com.iot.platform.controller;

import com.iot.platform.dto.ApiResponse;
import com.iot.platform.dto.BatchImportRequest;
import com.iot.platform.dto.ImportResult;
import com.iot.platform.service.UserService;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.web.bind.annotation.*;

import javax.validation.Valid;

@RestController
@RequestMapping("/api/admin")
public class AdminController {

    @Autowired
    private UserService userService;

    @PostMapping("/import-users")
    public ApiResponse<ImportResult> importUsers(@Valid @RequestBody BatchImportRequest request) {
        ImportResult result = userService.importUsers(request.getUsers());
        if (result.getFailCount() > 0 || result.getSkipCount() > 0) {
            return ApiResponse.ok("导入完成: 成功" + result.getSuccessCount()
                    + " 跳过" + result.getSkipCount()
                    + " 失败" + result.getFailCount(), result);
        }
        return ApiResponse.ok("全部导入成功: " + result.getSuccessCount() + " 个用户", result);
    }
}
