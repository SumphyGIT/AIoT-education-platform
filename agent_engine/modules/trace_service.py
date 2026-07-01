"""
Trace 查询服务模块
职责: 读取 Flask 日志文件，按 TraceID 过滤并返回结构化日志条目
"""
import os
import re
from typing import List, Dict

# 日志行格式: [2026-06-22 13:46:03] [INFO] [trace_id] message
LOG_PATTERN = re.compile(
    r'\[(?P<timestamp>[\d\-:\s]+)\]\s+'
    r'\[(?P<level>\w+)\]\s+'
    r'\[(?P<trace_id>[^\]]*)\]\s+'
    r'(?P<message>.*)'
)


def query_trace(trace_id: str, log_file_path: str = "logs/flask.log",
                max_lines: int = 10000) -> List[Dict]:
    """从日志文件中提取指定 TraceID 的所有日志行，按时间排序返回。

    Args:
        trace_id: 要查询的 TraceID（支持部分/前缀匹配）
        log_file_path: 日志文件路径
        max_lines: 最大扫描行数
    """
    if not os.path.exists(log_file_path):
        return []

    result = []
    try:
        with open(log_file_path, 'r', encoding='utf-8', errors='replace') as f:
            lines = f.readlines()
            scan_lines = lines[-max_lines:] if len(lines) > max_lines else lines

            for line in scan_lines:
                match = LOG_PATTERN.match(line.strip())
                if not match:
                    continue
                found_trace_id = match.group('trace_id')
                if found_trace_id and trace_id in found_trace_id:
                    result.append({
                        "timestamp": match.group('timestamp'),
                        "level": match.group('level'),
                        "trace_id": found_trace_id,
                        "message": match.group('message').strip()
                    })

        result.sort(key=lambda x: x['timestamp'])
        return result
    except Exception as e:
        return [{"error": f"Log read error: {str(e)}"}]
