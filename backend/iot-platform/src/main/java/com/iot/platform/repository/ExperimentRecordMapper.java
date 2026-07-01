package com.iot.platform.repository;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.iot.platform.model.ExperimentRecord;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Select;
import java.util.List;

@Mapper
public interface ExperimentRecordMapper extends BaseMapper<ExperimentRecord> {
    @Select("SELECT er.*, e.experiment_name, e.experiment_code " +
            "FROM experiment_record er JOIN experiment e ON er.experiment_id = e.id " +
            "WHERE er.user_id = #{userId} ORDER BY er.created_at DESC")
    List<ExperimentRecord> findByUserId(Long userId);

    @Select("SELECT er.*, e.experiment_name, e.experiment_code " +
            "FROM experiment_record er JOIN experiment e ON er.experiment_id = e.id " +
            "ORDER BY er.created_at DESC LIMIT #{limit}")
    List<ExperimentRecord> findRecent(int limit);
}
