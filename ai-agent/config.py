# OpenClaw 认知智能体 - 配置加载
import os
from dotenv import load_dotenv

load_dotenv()

DEEPSEEK_API_KEY = os.getenv("DEEPSEEK_API_KEY", "")
SPRINGBOOT_URL = os.getenv("SPRINGBOOT_URL", "http://localhost:8080")
AI_AGENT_API_KEY = os.getenv("AI_AGENT_API_KEY", "changeme")
FLASK_PORT = int(os.getenv("FLASK_PORT", "5001"))
LOG_LEVEL = os.getenv("LOG_LEVEL", "INFO")
MYSQL_HOST = os.getenv("MYSQL_HOST", "127.0.0.1")
MYSQL_PORT = int(os.getenv("MYSQL_PORT", "3307"))
MYSQL_USER = os.getenv("MYSQL_USER", "root")
MYSQL_PASSWORD = os.getenv("MYSQL_PASSWORD", "changeme")
MYSQL_DB = os.getenv("MYSQL_DB", "iot_platform")
