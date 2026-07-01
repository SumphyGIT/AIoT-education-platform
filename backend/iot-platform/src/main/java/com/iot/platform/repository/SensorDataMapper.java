package com.iot.platform.repository;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.iot.platform.model.SensorData;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Select;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Map;

@Mapper
public interface SensorDataMapper extends BaseMapper<SensorData> {
    @Select("SELECT * FROM sensor_data WHERE device_id = #{deviceId} ORDER BY timestamp DESC LIMIT #{limit}")
    List<SensorData> findLatestByDevice(String deviceId, int limit);

    @Select("SELECT data_type, AVG(value) as avg_val, MAX(value) as max_val, MIN(value) as min_val, COUNT(*) as count " +
            "FROM sensor_data WHERE timestamp BETWEEN #{start} AND #{end} GROUP BY data_type")
    List<Map<String, Object>> getStatistics(LocalDateTime start, LocalDateTime end);

    @Select("SELECT * FROM sensor_data WHERE device_id = #{deviceId} AND timestamp BETWEEN #{start} AND #{end} ORDER BY timestamp")
    List<SensorData> findByDeviceAndTimeRange(String deviceId, LocalDateTime start, LocalDateTime end);

    @Select("SELECT "
            + "FROM_UNIXTIME(FLOOR(UNIX_TIMESTAMP(timestamp) / #{intervalSeconds}) * #{intervalSeconds}) as time_bucket, "
            + "AVG(value) as avg_val, MIN(value) as min_val, MAX(value) as max_val, COUNT(*) as cnt "
            + "FROM sensor_data "
            + "WHERE device_id = #{deviceId} AND data_type = #{dataType} "
            + "AND timestamp BETWEEN #{start} AND #{end} "
            + "GROUP BY time_bucket ORDER BY time_bucket")
    List<Map<String, Object>> findTrend(String deviceId, String dataType,
                                         LocalDateTime start, LocalDateTime end,
                                         int intervalSeconds);
}
