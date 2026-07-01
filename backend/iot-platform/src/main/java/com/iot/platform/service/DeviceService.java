package com.iot.platform.service;

import com.baomidou.mybatisplus.core.conditions.query.QueryWrapper;
import com.iot.platform.model.Device;
import com.iot.platform.repository.DeviceMapper;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import java.util.List;

@Service
public class DeviceService {

    @Autowired
    private DeviceMapper deviceMapper;

    public List<Device> listAll() {
        return deviceMapper.selectList(null);
    }

    public Device getByDeviceId(String deviceId) {
        return deviceMapper.findByDeviceId(deviceId);
    }

    public List<Device> getOnlineDevices() {
        return deviceMapper.findOnlineDevices();
    }

    public List<Device> getByType(String type) {
        return deviceMapper.findByType(type);
    }

    public Device save(Device device) {
        deviceMapper.insert(device);
        return device;
    }

    public void updateStatus(String deviceId, String status) {
        deviceMapper.updateStatus(deviceId, status);
    }

    public void delete(Long id) {
        deviceMapper.deleteById(id);
    }

    public long count() {
        return deviceMapper.selectCount(null);
    }

    public long countOnline() {
        return deviceMapper.selectCount(new QueryWrapper<Device>().eq("status", "online"));
    }
}
