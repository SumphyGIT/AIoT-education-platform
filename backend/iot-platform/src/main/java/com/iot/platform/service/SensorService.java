package com.iot.platform.service;

import com.iot.platform.model.AlertLog;
import com.iot.platform.model.SensorData;
import com.iot.platform.repository.AlertLogMapper;
import com.iot.platform.repository.SensorDataMapper;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Map;

@Service
public class SensorService {

    @Autowired
    private SensorDataMapper sensorDataMapper;

    @Autowired
    private AlertLogMapper alertLogMapper;

    public void saveData(SensorData data) {
        sensorDataMapper.insert(data);
    }

    public List<SensorData> getLatestByDevice(String deviceId, int limit) {
        return sensorDataMapper.findLatestByDevice(deviceId, limit);
    }

    public List<SensorData> getByDeviceAndTime(String deviceId, LocalDateTime start, LocalDateTime end) {
        return sensorDataMapper.findByDeviceAndTimeRange(deviceId, start, end);
    }

    public List<Map<String, Object>> getStatistics(LocalDateTime start, LocalDateTime end) {
        return sensorDataMapper.getStatistics(start, end);
    }

    public List<Map<String, Object>> getTrend(String deviceId, String dataType,
                                               LocalDateTime start, LocalDateTime end,
                                               int intervalSeconds) {
        return sensorDataMapper.findTrend(deviceId, dataType, start, end, intervalSeconds);
    }

    public List<AlertLog> getUnresolvedAlerts(int limit) {
        return alertLogMapper.findUnresolved(limit);
    }

    public List<AlertLog> getDeviceAlerts(String deviceId) {
        return alertLogMapper.findByDevice(deviceId);
    }

    public void resolveAlert(Long alertId) {
        AlertLog alert = alertLogMapper.selectById(alertId);
        if (alert != null) {
            alert.setResolved(1);
            alert.setResolvedAt(LocalDateTime.now());
            alertLogMapper.updateById(alert);
        }
    }
}
