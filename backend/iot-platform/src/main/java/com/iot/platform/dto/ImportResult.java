package com.iot.platform.dto;

import lombok.AllArgsConstructor;
import lombok.Data;

import java.util.ArrayList;
import java.util.List;

@Data
@AllArgsConstructor
public class ImportResult {
    private int successCount;
    private int failCount;
    private int skipCount;
    private List<String> errors;

    public static ImportResult empty() {
        return new ImportResult(0, 0, 0, new ArrayList<>());
    }
}
