package com.iot.platform.repository;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.iot.platform.model.AlertLog;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Select;
import java.util.List;

@Mapper
public interface AlertLogMapper extends BaseMapper<AlertLog> {
    @Select("SELECT * FROM alert_log WHERE resolved = 0 ORDER BY created_at DESC LIMIT #{limit}")
    List<AlertLog> findUnresolved(int limit);

    @Select("SELECT * FROM alert_log WHERE device_id = #{deviceId} ORDER BY created_at DESC")
    List<AlertLog> findByDevice(String deviceId);
}
