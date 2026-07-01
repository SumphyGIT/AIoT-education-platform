package com.iot.platform.repository;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.iot.platform.model.AgentTask;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Select;
import java.util.List;

@Mapper
public interface AgentTaskMapper extends BaseMapper<AgentTask> {
    @Select("SELECT * FROM agent_task WHERE experiment_record_id = #{recordId} ORDER BY id")
    List<AgentTask> findByRecordId(Long recordId);

    @Select("SELECT * FROM agent_task WHERE status = 'queued' ORDER BY id LIMIT #{limit}")
    List<AgentTask> findQueuedTasks(int limit);
}
