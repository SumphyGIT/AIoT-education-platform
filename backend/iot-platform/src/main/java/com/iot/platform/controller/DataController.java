package com.iot.platform.controller;

import com.iot.platform.dto.ApiResponse;
import com.iot.platform.model.ExperimentRecord;
import com.iot.platform.model.SensorData;
import com.iot.platform.service.ExperimentService;
import com.iot.platform.service.SensorService;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.web.bind.annotation.*;

import java.time.LocalDateTime;
import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api/data")
public class DataController {

    @Autowired
    private SensorService sensorService;

    @Autowired
    private ExperimentService experimentService;

    @GetMapping("/sensor/{deviceId}")
    public ApiResponse<List<SensorData>> getSensorData(
            @PathVariable String deviceId,
            @RequestParam(defaultValue = "50") int limit) {
        return ApiResponse.ok(sensorService.getLatestByDevice(deviceId, limit));
    }

    @GetMapping("/sensor/{deviceId}/range")
    public ApiResponse<List<SensorData>> getSensorDataRange(
            @PathVariable String deviceId,
            @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE_TIME) LocalDateTime start,
            @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE_TIME) LocalDateTime end) {
        return ApiResponse.ok(sensorService.getByDeviceAndTime(deviceId, start, end));
    }

    @GetMapping("/statistics")
    public ApiResponse<List<Map<String, Object>>> getStatistics(
            @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE_TIME) LocalDateTime start,
            @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE_TIME) LocalDateTime end) {
        return ApiResponse.ok(sensorService.getStatistics(start, end));
    }

    @GetMapping("/sensor/{deviceId}/trend")
    public ApiResponse<List<Map<String, Object>>> getTrend(
            @PathVariable String deviceId,
            @RequestParam String dataType,
            @RequestParam(defaultValue = "1") int hours,
            @RequestParam(defaultValue = "300") int intervalSec) {
        LocalDateTime end = LocalDateTime.now();
        LocalDateTime start = end.minusHours(hours);
        return ApiResponse.ok(sensorService.getTrend(deviceId, dataType, start, end, intervalSec));
    }

    @GetMapping("/records")
    public ApiResponse<List<ExperimentRecord>> getUserRecords(@RequestParam Long userId) {
        return ApiResponse.ok(experimentService.getUserRecords(userId));
    }

    @GetMapping("/records/recent")
    public ApiResponse<List<ExperimentRecord>> getRecentRecords(
            @RequestParam(defaultValue = "20") int limit) {
        return ApiResponse.ok(experimentService.getRecentRecords(limit));
    }

    @GetMapping("/records/{id}")
    public ApiResponse<ExperimentRecord> getRecord(@PathVariable Long id) {
        ExperimentRecord record = experimentService.getRecordById(id);
        if (record == null) {
            return ApiResponse.fail("实验记录不存在");
        }
        return ApiResponse.ok(record);
    }
}
