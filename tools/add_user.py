#!/usr/bin/env python3
"""
单用户添加脚本
用法: python3 tools/add_user.py 用户名 密码 [姓名] [角色]

示例:
  python3 tools/add_user.py zhangsan abc123
  python3 tools/add_user.py lisi xyz789 李四 teacher
"""

import sys
import json
import urllib.request
import urllib.error

# ===== 配置 =====
API_BASE = "http://localhost:8080/api"
ADMIN_USERNAME = "admin"
ADMIN_PASSWORD = "123456"


def api_post(url, data, token=None):
    """发送 POST 请求"""
    headers = {"Content-Type": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"

    req = urllib.request.Request(
        url,
        data=json.dumps(data).encode("utf-8"),
        headers=headers,
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=10) as resp:
            return json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        body = e.read().decode("utf-8", errors="replace")
        return {"success": False, "message": f"HTTP {e.code}: {body}"}
    except Exception as e:
        return {"success": False, "message": str(e)}


def login():
    """管理员登录获取 token"""
    result = api_post(f"{API_BASE}/auth/login", {
        "username": ADMIN_USERNAME,
        "password": ADMIN_PASSWORD,
    })
    if result.get("success") and result.get("data", {}).get("token"):
        return result["data"]["token"]
    print(f"❌ 管理员登录失败: {result.get('message', '未知错误')}")
    sys.exit(1)


def add_user(username, password, name=None, role="student"):
    """添加单个用户"""
    token = login()

    user_data = {
        "username": username,
        "password": password,
        "name": name or username,
        "role": role,
    }

    result = api_post(
        f"{API_BASE}/admin/import-users",
        {"users": [user_data]},
        token=token,
    )

    if result.get("success"):
        data = result.get("data", {})
        print(f"✅ {result.get('message', '导入完成')}")
        errors = data.get("errors", [])
        for err in errors:
            print(f"   ⚠️  {err}")
    else:
        print(f"❌ 导入失败: {result.get('message', '未知错误')}")
        sys.exit(1)


def main():
    if len(sys.argv) < 3:
        print(__doc__)
        sys.exit(1)

    username = sys.argv[1]
    password = sys.argv[2]
    name = sys.argv[3] if len(sys.argv) > 3 else None
    role = sys.argv[4] if len(sys.argv) > 4 else "student"

    add_user(username, password, name, role)


if __name__ == "__main__":
    main()
