package com.iot.platform.repository;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.iot.platform.model.Device;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Select;
import org.apache.ibatis.annotations.Update;
import java.util.List;

@Mapper
public interface DeviceMapper extends BaseMapper<Device> {
    @Select("SELECT * FROM device WHERE device_id = #{deviceId}")
    Device findByDeviceId(String deviceId);

    @Select("SELECT * FROM device WHERE status = 'online'")
    List<Device> findOnlineDevices();

    @Select("SELECT * FROM device WHERE device_type = #{deviceType}")
    List<Device> findByType(String deviceType);

    @Update("UPDATE device SET status = #{status}, last_online_at = NOW() WHERE device_id = #{deviceId}")
    int updateStatus(String deviceId, String status);
}
