package com.iot.platform.repository;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.iot.platform.model.Experiment;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Select;
import java.util.List;

@Mapper
public interface ExperimentMapper extends BaseMapper<Experiment> {
    @Select("SELECT * FROM experiment WHERE experiment_code = #{code}")
    Experiment findByCode(String code);

    @Select("SELECT * FROM experiment WHERE status = 'published' ORDER BY id")
    List<Experiment> findAllPublished();

    @Select("SELECT * FROM experiment WHERE category = #{category}")
    List<Experiment> findByCategory(String category);
}
