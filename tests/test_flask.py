import sys
import os
print("Python working")

# Test paho-mqtt
try:
    import paho.mqtt.client as mqtt
    c = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2)
    print("paho-mqtt v2 OK")
except Exception as e:
    print(f"paho-mqtt error: {e}")

# Test MySQL connection
try:
    import pymysql
    conn = pymysql.connect(host='127.0.0.1', port=3307, user='root', password=os.environ.get('MYSQL_PASSWORD', 'changeme'), database='iot_platform', connect_timeout=5)
    print("MySQL OK")
    conn.close()
except Exception as e:
    print(f"MySQL error: {e}")
