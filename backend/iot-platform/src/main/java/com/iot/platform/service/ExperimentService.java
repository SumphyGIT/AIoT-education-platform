package com.iot.platform.service;

import com.iot.platform.model.Experiment;
import com.iot.platform.model.ExperimentRecord;
import com.iot.platform.repository.ExperimentMapper;
import com.iot.platform.repository.ExperimentRecordMapper;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import java.time.LocalDateTime;
import java.util.List;

@Service
public class ExperimentService {

    @Autowired
    private ExperimentMapper experimentMapper;

    @Autowired
    private ExperimentRecordMapper recordMapper;

    public List<Experiment> listPublished() {
        return experimentMapper.findAllPublished();
    }

    public Experiment getByCode(String code) {
        return experimentMapper.findByCode(code);
    }

    public Experiment getById(Long id) {
        return experimentMapper.selectById(id);
    }

    public List<Experiment> getByCategory(String category) {
        return experimentMapper.findByCategory(category);
    }

    public ExperimentRecord createRecord(Long userId, Long experimentId) {
        ExperimentRecord record = new ExperimentRecord();
        record.setUserId(userId);
        record.setExperimentId(experimentId);
        record.setStatus("preparing");
        record.setResultStatus("pending");
        recordMapper.insert(record);
        return record;
    }

    public void updateRecordStatus(Long recordId, String status) {
        ExperimentRecord record = recordMapper.selectById(recordId);
        if (record != null) {
            record.setStatus(status);
            if ("running".equals(status) && record.getStartTime() == null) {
                record.setStartTime(LocalDateTime.now());
            }
            if ("completed".equals(status) || "failed".equals(status)) {
                record.setEndTime(LocalDateTime.now());
            }
            recordMapper.updateById(record);
        }
    }

    public void updateRecordResult(Long recordId, String resultStatus, String summary, String data) {
        ExperimentRecord record = recordMapper.selectById(recordId);
        if (record != null) {
            record.setResultStatus(resultStatus);
            record.setResultSummary(summary);
            record.setResultData(data);
            if ("running".equals(record.getStatus())) {
                record.setStatus("completed");
                record.setEndTime(LocalDateTime.now());
            }
            recordMapper.updateById(record);
        }
    }

    public List<ExperimentRecord> getUserRecords(Long userId) {
        return recordMapper.findByUserId(userId);
    }

    public List<ExperimentRecord> getRecentRecords(int limit) {
        return recordMapper.findRecent(limit);
    }

    public ExperimentRecord getRecordById(Long id) {
        return recordMapper.selectById(id);
    }
}
