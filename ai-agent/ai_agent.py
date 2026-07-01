"""
OpenClaw 认知智能体 (OpenClaw Cognitive Agent)
基于 DeepSeek API + 原生 Function Calling
端口: 5001
"""
import json
import logging
import pymysql
from datetime import datetime
from flask import Flask, request, jsonify
from flask_cors import CORS
from openai import OpenAI

from config import (DEEPSEEK_API_KEY, SPRINGBOOT_URL, AI_AGENT_API_KEY, FLASK_PORT, LOG_LEVEL,
                     MYSQL_HOST, MYSQL_PORT, MYSQL_USER, MYSQL_PASSWORD, MYSQL_DB)
from tools import (
    get_sensor_data, execute_experiment, set_threshold,
    control_actuator, generate_report, query_device_status,
    generate_chart, query_trace_by_id
)

logging.basicConfig(level=getattr(logging, LOG_LEVEL, logging.INFO), format='[%(asctime)s] [%(levelname)s] %(message)s')
logger = logging.getLogger(__name__)

app = Flask(__name__)
CORS(app)

# ============ Tool Definitions (OpenAI Function Calling format) ============

TOOLS = [
    {
        "type": "function",
        "function": {
            "name": "get_sensor_data",
            "description": "获取传感器历史数据的统计摘要（平均值、最大最小值等）",
            "parameters": {
                "type": "object",
                "properties": {
                    "device_id": {"type": "string", "description": "设备ID，如 dht11-001, photo-001"},
                    "hours": {"type": "integer", "description": "查询最近N小时，默认1"}
                },
                "required": ["device_id"]
            }
        }
    },
    {
        "type": "function",
        "function": {
            "name": "execute_experiment",
            "description": "执行标准实验。支持中文名称：城市环境监测、智慧路灯、公共设施监测、人流量统计、多设备联动",
            "parameters": {
                "type": "object",
                "properties": {
                    "experiment_name": {"type": "string", "description": "实验中文名称或编码(EXP-ENV-001等)"}
                },
                "required": ["experiment_name"]
            }
        }
    },
    {
        "type": "function",
        "function": {
            "name": "query_device_status",
            "description": "查询所有设备或指定设备的在线状态",
            "parameters": {
                "type": "object",
                "properties": {
                    "device_id": {"type": "string", "description": "可选，指定设备ID，不填查全部"}
                },
                "required": []
            }
        }
    },
    {
        "type": "function",
        "function": {
            "name": "control_actuator",
            "description": "控制LED灯或继电器开关",
            "parameters": {
                "type": "object",
                "properties": {
                    "device": {"type": "string", "description": "设备名: led 或 继电器"},
                    "action": {"type": "string", "enum": ["on", "off", "toggle"], "description": "操作: on/off/toggle"}
                },
                "required": ["device", "action"]
            }
        }
    },
    {
        "type": "function",
        "function": {
            "name": "set_threshold",
            "description": "设置传感器告警阈值（当前版本保存后将在后续实验中生效）",
            "parameters": {
                "type": "object",
                "properties": {
                    "device_id": {"type": "string"},
                    "data_type": {"type": "string", "description": "temperature/humidity/light/distance"},
                    "min_value": {"type": "number"},
                    "max_value": {"type": "number"}
                },
                "required": ["device_id", "data_type"]
            }
        }
    },
    {
        "type": "function",
        "function": {
            "name": "generate_report",
            "description": "根据设备最近24小时数据生成分析报告",
            "parameters": {
                "type": "object",
                "properties": {
                    "device_id": {"type": "string", "description": "设备ID"}
                },
                "required": ["device_id"]
            }
        }
    },
    {
        "type": "function",
        "function": {
            "name": "generate_chart",
            "description": "生成传感器趋势图表（PNG）。拿到返回的 chart_url 后，回复时必须用 ![](url) 语法嵌入图片，让前端直接渲染。支持 temperature/humidity/light/distance/motion_count",
            "parameters": {
                "type": "object",
                "properties": {
                    "device_id": {"type": "string", "description": "设备ID，如 dht11-001, photo-001"},
                    "data_type": {"type": "string", "description": "数据类型: temperature/humidity/light/distance/motion_count"},
                    "hours": {"type": "integer", "description": "时间范围（小时），默认24"},
                    "interval_sec": {"type": "integer", "description": "聚合间隔（秒），默认300（5分钟）"}
                },
                "required": ["device_id", "data_type"]
            }
        }
    },
    {
        "type": "function",
        "function": {
            "name": "query_trace_by_id",
            "description": "根据 TraceID 查询设备消息的完整处理链路日志。TraceID 格式如 esp32-001-1782107163732-62050 或 rule-1782107163732-62050。用于排障，可查看消息从 MQTT 接收到规则引擎触发的全部环节。",
            "parameters": {
                "type": "object",
                "properties": {
                    "trace_id": {"type": "string", "description": "TraceID，支持前缀匹配"}
                },
                "required": ["trace_id"]
            }
        }
    },
]

TOOL_FUNCTIONS = {
    "get_sensor_data": lambda args: get_sensor_data(args.get("device_id", ""), args.get("hours", 1)),
    "execute_experiment": lambda args: execute_experiment(args.get("experiment_name", "")),
    "query_device_status": lambda args: query_device_status(args.get("device_id")),
    "control_actuator": lambda args: control_actuator(args.get("device", ""), args.get("action", "")),
    "set_threshold": lambda args: set_threshold(
        args.get("device_id", ""), args.get("data_type", ""),
        args.get("min_value"), args.get("max_value")
    ),
    "generate_report": lambda args: generate_report(args.get("device_id", ""), 24),
    "generate_chart": lambda args: generate_chart(
        args.get("device_id"), args.get("data_type"),
        args.get("hours", 24), args.get("interval_sec", 300)
    ),
    "query_trace_by_id": lambda args: query_trace_by_id(args.get("trace_id", "")),
}

SYSTEM_PROMPT = """你是物联网教育平台的AI助手。必须遵守以下规则。

【最高优先级：禁止输出可执行代码】
- 严禁输出任何编程语言代码块（如 ```python、```json、```sql）、原生 JSON 对象或 XML/DSML 标签。
- 严禁输出工具调用的原始返回结果（如 {"success": true}）。

【允许使用的展示类 Markdown 格式】
为了提升前端阅读体验，你可以使用以下轻量级 Markdown 语法：
1. 图片：当需要展示图表时，必须使用 ![](图表URL) 格式嵌入，例如：![](/charts/abc.png)
2. 表格：使用标准 Markdown 表格语法（| 列1 | 列2 |）。
3. 强调：可以使用 **加粗** 或 *斜体*。

【输出格式硬性约束】
- 你的最终回复内容禁止用 ```markdown 或 ``` 等任何代码块包裹。
- 直接输出裸的 Markdown 语法，不要用三段反引号包裹。

【工作方式】
- 需要数据时通过 function calling 调用工具。
- 当调用 generate_chart 工具成功后，你必须将返回的 chart_url 以 ![](url) 的形式放在回复中。
- 工具返回的数据用自然语言总结，并将关键指标整理为 Markdown 表格。

【回复风格】
- 保持纯中文对话风格，语气友好专业。
- 绝不在回复中输出原始错误堆栈。"""


# ============ Database ============

def save_conversation(user_id, session_id, user_message, ai_reply, tool_calls, response_time_ms):
    try:
        conn = pymysql.connect(
            host=MYSQL_HOST, port=MYSQL_PORT, user=MYSQL_USER,
            password=MYSQL_PASSWORD, database=MYSQL_DB,
            charset='utf8mb4', connect_timeout=5
        )
        with conn.cursor() as cur:
            cur.execute(
                """INSERT INTO ai_conversation_log 
                   (user_id, session_id, user_message, ai_reply, tool_calls, response_time_ms)
                   VALUES (%s, %s, %s, %s, %s, %s)""",
                (user_id, session_id, user_message, ai_reply,
                 json.dumps(tool_calls, ensure_ascii=False) if tool_calls else None,
                 response_time_ms)
            )
        conn.commit()
        conn.close()
    except Exception as e:
        logger.error(f"Failed to save conversation: {e}")


def load_history(session_id, limit=5):
    """加载最近 N 轮对话历史"""
    try:
        conn = pymysql.connect(
            host=MYSQL_HOST, port=MYSQL_PORT, user=MYSQL_USER,
            password=MYSQL_PASSWORD, database=MYSQL_DB,
            charset='utf8mb4', connect_timeout=5
        )
        with conn.cursor() as cur:
            cur.execute(
                """SELECT user_message, ai_reply FROM ai_conversation_log 
                   WHERE session_id=%s ORDER BY created_at DESC LIMIT %s""",
                (session_id, limit)
            )
            rows = cur.fetchall()
        conn.close()
        history = []
        for row in reversed(rows):
            history.append({"role": "user", "content": row[0]})
            history.append({"role": "assistant", "content": row[1]})
        return history
    except Exception as e:
        logger.error(f"Failed to load history: {e}")
        return []


# ============ API Routes ============

@app.route('/api/chat', methods=['POST'])
def chat():
    data = request.get_json()
    message = data.get('message', '').strip()
    user_id = data.get('userId', 1)
    user_api_key = data.get('deepseekApiKey', '')
    session_id = data.get('sessionId', '')

    if not message:
        return jsonify({"success": False, "error": "消息不能为空"}), 400

    api_key = user_api_key or DEEPSEEK_API_KEY
    if not api_key or api_key.startswith("sk-your-"):
        return jsonify({
            "success": False,
            "error": "DeepSeek API Key 未配置。请在 AI 实验室页面绑定你的 API Key。"
        }), 500

    start_time = datetime.now()
    tool_calls_log = []

    try:
        client = OpenAI(api_key=api_key, base_url="https://api.deepseek.com")

        # 构建消息列表：system + 历史 + 当前用户消息
        messages = [{"role": "system", "content": SYSTEM_PROMPT}]
        if session_id:
            history = load_history(session_id)
            if history:
                messages.extend(history)
        messages.append({"role": "user", "content": message})

        resp = client.chat.completions.create(
            model="deepseek-chat",
            messages=messages,
            tools=TOOLS,
            temperature=0.3,
            max_tokens=1024
        )

        choice = resp.choices[0]
        assistant_msg = choice.message

        # 如果模型要调用工具
        if assistant_msg.tool_calls:
            messages.append(assistant_msg.model_dump())

            for tool_call in assistant_msg.tool_calls:
                fn_name = tool_call.function.name
                fn_args = json.loads(tool_call.function.arguments)
                logger.info(f"Tool call: {fn_name}({fn_args})")

                fn = TOOL_FUNCTIONS.get(fn_name)
                if fn:
                    result = fn(fn_args)
                else:
                    result = {"success": False, "error": f"未知工具: {fn_name}"}

                tool_calls_log.append({"tool": fn_name, "args": fn_args, "result": result})
                messages.append({
                    "role": "tool",
                    "tool_call_id": tool_call.id,
                    "content": json.dumps(result, ensure_ascii=False)
                })

            # 第二轮：让模型根据工具结果生成回复
            final_resp = client.chat.completions.create(
                model="deepseek-chat",
                messages=messages,
                temperature=0.3,
                max_tokens=1024
            )
            reply = final_resp.choices[0].message.content or "（无回复）"
            # 检测代码/DSML
            code_markers = ['DSML', 'tool_calls', '<|',
                           '<invoke', '{"success"', '{"device"', '```',
                           'def ', 'import ']
            if reply and any(m in reply for m in code_markers):
                logger.warning("Post-tool reply contains code/DSML, retrying")
                messages.append({"role": "user", "content": "请用纯中文回复，不要输出任何代码或标记语言。"})
                retry_resp = client.chat.completions.create(
                    model="deepseek-chat", messages=messages,
                    temperature=0.7, max_tokens=1024
                )
                reply = retry_resp.choices[0].message.content or "（无回复）"
        else:
            reply = assistant_msg.content or "（无回复）"
            code_markers = ['DSML', 'tool_calls', '<|',
                           '<invoke', '{"success"', '```',
                           'def ', 'import ']
            if reply and any(m in reply for m in code_markers):
                logger.warning("Model returned raw tool call text, retrying with explicit instruction")
                messages.append({"role": "user", "content": "请直接用中文回复，不要输出任何工具调用的代码或XML格式。"})
                retry_resp = client.chat.completions.create(
                    model="deepseek-chat",
                    messages=messages,
                    tools=TOOLS,
                    temperature=0.7,
                    max_tokens=1024
                )
                reply = retry_resp.choices[0].message.content or "（无回复）"

        response_time_ms = int((datetime.now() - start_time).total_seconds() * 1000)
        save_conversation(user_id, session_id, message, reply, tool_calls_log, response_time_ms)

        return jsonify({
            "success": True,
            "data": {
                "reply": reply,
                "toolCalls": tool_calls_log,
                "responseTimeMs": response_time_ms
            }
        })
    except Exception as e:
        response_time_ms = int((datetime.now() - start_time).total_seconds() * 1000)
        logger.error(f"Agent error: {e}")
        save_conversation(user_id, session_id, message, f"[ERROR] {e}", tool_calls_log, response_time_ms)
        return jsonify({
            "success": False,
            "error": f"处理请求时出错: {str(e)}"
        }), 500


@app.route('/api/health', methods=['GET'])
def health():
    return jsonify({"status": "ok", "service": "DataConveyer"})


if __name__ == '__main__':
    logger.info(f"OpenClaw Cognitive Agent starting on port {FLASK_PORT}")
    logger.info(f"SpringBoot URL: {SPRINGBOOT_URL}")
    has_key = DEEPSEEK_API_KEY and not DEEPSEEK_API_KEY.startswith("sk-your-")
    logger.info(f"DeepSeek API: {'configured' if has_key else 'NOT CONFIGURED (will use per-user keys)'}")
    app.run(host='0.0.0.0', port=FLASK_PORT, debug=False)
