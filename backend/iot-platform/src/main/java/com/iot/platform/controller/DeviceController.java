package com.iot.platform.controller;

import com.iot.platform.dto.ApiResponse;
import com.iot.platform.model.Device;
import com.iot.platform.service.DeviceService;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/api/devices")
public class DeviceController {

    @Autowired
    private DeviceService deviceService;

    @GetMapping
    public ApiResponse<List<Device>> listAll(
            @RequestParam(required = false) String type) {
        if (type != null) {
            return ApiResponse.ok(deviceService.getByType(type));
        }
        return ApiResponse.ok(deviceService.listAll());
    }

    @GetMapping("/{deviceId}")
    public ApiResponse<Device> getByDeviceId(@PathVariable String deviceId) {
        Device device = deviceService.getByDeviceId(deviceId);
        if (device == null) {
            return ApiResponse.fail("设备不存在: " + deviceId);
        }
        return ApiResponse.ok(device);
    }

    @GetMapping("/online")
    public ApiResponse<List<Device>> getOnline() {
        return ApiResponse.ok(deviceService.getOnlineDevices());
    }

    @GetMapping("/stats")
    public ApiResponse<?> getStats() {
        var stats = new java.util.HashMap<String, Object>();
        stats.put("total", deviceService.count());
        stats.put("online", deviceService.countOnline());
        return ApiResponse.ok(stats);
    }
}
