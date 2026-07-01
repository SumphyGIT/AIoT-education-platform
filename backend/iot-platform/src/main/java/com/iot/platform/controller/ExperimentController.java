package com.iot.platform.controller;

import com.iot.platform.dto.ApiResponse;
import com.iot.platform.model.Experiment;
import com.iot.platform.service.ExperimentService;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/api/experiments")
public class ExperimentController {

    @Autowired
    private ExperimentService experimentService;

    @GetMapping
    public ApiResponse<List<Experiment>> listPublished() {
        return ApiResponse.ok(experimentService.listPublished());
    }

    @GetMapping("/{code}")
    public ApiResponse<Experiment> getByCode(@PathVariable String code) {
        Experiment exp = experimentService.getByCode(code);
        if (exp == null) {
            return ApiResponse.fail("实验不存在: " + code);
        }
        return ApiResponse.ok(exp);
    }

    @GetMapping(params = "category")
    public ApiResponse<List<Experiment>> getByCategory(@RequestParam String category) {
        return ApiResponse.ok(experimentService.getByCategory(category));
    }
}
