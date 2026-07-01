#!/usr/bin/env python3
"""
批量导入用户脚本
用法: python3 tools/import_users.py 用户列表文件.txt

文件格式（每行一个用户，用户名和密码空格分隔）:
  zhangsan abc123
  lisi xyz789
  wangwu hello2026

可选：支持 TSV 完整格式（制表符分隔），可填更多字段:
  用户名\t密码\t姓名\t角色\t班级\t学号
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


def parse_file(filepath):
    """
    解析用户文件，支持两种格式:
    格式 A（空格分隔）: 用户名 密码
    格式 B（制表符分隔 CSV）: 用户名\t密码\t姓名\t角色\t班级\t学号
    """
    users = []
    delimiter = None  # 自动检测

    with open(filepath, "r", encoding="utf-8") as f:
        for lineno, line in enumerate(f, 1):
            line = line.strip()
            # 跳过空行和注释
            if not line or line.startswith("#"):
                continue

            # 自动检测分隔符
            if delimiter is None:
                # 先试制表符
                if "\t" in line and " " not in line:
                    delimiter = "\t"
                elif "," in line:
                    delimiter = ","
                else:
                    delimiter = " "

            parts = line.split(delimiter)

            if delimiter == " ":
                # 简单格式：用户名 密码
                if len(parts) < 2:
                    print(f"⚠️  第{lineno}行格式有误: {line}")
                    continue
                users.append({
                    "username": parts[0].strip(),
                    "password": parts[1].strip(),
                    "name": parts[0].strip(),
                    "role": "student",
                })
            else:
                # 详细格式
                if len(parts) < 2:
                    print(f"⚠️  第{lineno}行格式有误: {line}")
                    continue
                user = {
                    "username": parts[0].strip(),
                    "password": parts[1].strip(),
                    "name": parts[0].strip(),
                    "role": "student",
                }
                if len(parts) > 2:
                    user["name"] = parts[2].strip() or user["username"]
                if len(parts) > 3:
                    user["role"] = parts[3].strip() or "student"
                if len(parts) > 4:
                    user["className"] = parts[4].strip() or None
                if len(parts) > 5:
                    user["studentNo"] = parts[5].strip() or None
                users.append(user)

    return users


def import_users(filepath):
    """批量导入"""
    users = parse_file(filepath)
    if not users:
        print("❌ 文件中没有有效用户数据")
        sys.exit(1)

    print(f"📋 读取到 {len(users)} 个用户，开始导入...")
    token = login()

    result = api_post(
        f"{API_BASE}/admin/import-users",
        {"users": users},
        token=token,
    )

    if result.get("success"):
        data = result.get("data", {})
        print()
        print("=" * 50)
        print(f"📊 导入结果")
        print(f"   ✅ 新增: {data.get('successCount', 0)}")
        print(f"   ⏭️  跳过: {data.get('skipCount', 0)}")
        print(f"   ❌ 失败: {data.get('failCount', 0)}")
        print("=" * 50)

        errors = data.get("errors", [])
        if errors:
            print()
            print("详细信息:")
            for err in errors:
                print(f"   {err}")
    else:
        print(f"❌ 导入失败: {result.get('message', '未知错误')}")
        sys.exit(1)


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)

    filepath = sys.argv[1]
    import_users(filepath)


if __name__ == "__main__":
    main()
