/*
 * ============================================
 * 物联网教育实验平台 - ESP32多传感器固件 v2.1
 * 基于OpenClaw智能体的物联网教育实验平台
 * 支持: DHT11/光敏/PIR/超声波/倾斜开关 + LED/继电器
 * 通信: MQTT over WiFi
 * 新增: 串口配网(EEPROM)/双SSID/WDT适配Core3.x
 * ============================================
 */

#include <WiFi.h>
#include <PubSubClient.h>
#include <DHT.h>
#include <ArduinoJson.h>
#include <esp_task_wdt.h>
#include <EEPROM.h>

// ============ 固件版本 ============
#define FIRMWARE_VERSION "2.1.0"
#define DEVICE_ID "esp32-001"
#define MQTT_CLIENT_ID "ESP32_001"

// ============ WiFi 配置 ============
const char* WIFI_SSID = "Zero";
const char* WIFI_PASSWORD = "11111asd";
const char* WIFI_BACKUP_SSID = "";
const char* WIFI_BACKUP_PASSWORD = "";

// ============ MQTT 默认配置（EEPROM 无数据时使用）============
const char* MQTT_BROKER_DEFAULT = "192.168.43.161";
const int   MQTT_PORT_DEFAULT = 1883;

// ============ 引脚定义 ============
#define DHT_PIN         4       // DHT11 温湿度传感器 (GPIO4)
#define DHT_TYPE        DHT11
#define PHOTO_PIN       34      // 光敏电阻 ADC (VP)
#define PIR_PIN         15      // 人体红外 HC-SR501
#define TRIG_PIN        27      // 超声波 HC-SR04 Trig (GPIO27, 安全启动脚)
#define ECHO_PIN        26      // 超声波 HC-SR04 Echo (从GPIO13迁来,原脚被5V击穿)
#define TILT_PIN        14      // 倾斜开关 (内部上拉)
#define LED_PIN         5       // LED 路灯模拟 (PWM)
#define RELAY_PIN       32      // 继电器控制 (GPIO32, 安全启动脚)
#define BUILTIN_LED      2      // ESP32内置LED (WiFi指示)

// ============ MQTT 主题 ============
const char* TOPICS[] = {
    "iot/sensor/dht11/001/temperature",
    "iot/sensor/dht11/001/humidity",
    "iot/sensor/photo/001",
    "iot/sensor/pir/001",
    "iot/sensor/ultrasonic/001",
    "iot/sensor/tilt/001",
    "iot/actuator/led/001/cmd",
    "iot/actuator/relay/001/cmd",
    "iot/actuator/led/001/status",
    "iot/actuator/relay/001/status",
    "iot/esp32/001/status",
    "iot/esp32/001/data",
    "iot/esp32/001/config"
};
#define TOPIC_TEMP      TOPICS[0]
#define TOPIC_HUMID     TOPICS[1]
#define TOPIC_LIGHT     TOPICS[2]
#define TOPIC_MOTION    TOPICS[3]
#define TOPIC_DISTANCE  TOPICS[4]
#define TOPIC_TILT      TOPICS[5]
#define TOPIC_LED_CMD   TOPICS[6]
#define TOPIC_RELAY_CMD TOPICS[7]
#define TOPIC_LED_STATUS TOPICS[8]
#define TOPIC_RELAY_STATUS TOPICS[9]
#define TOPIC_STATUS    TOPICS[10]
#define TOPIC_DATA      TOPICS[11]
#define TOPIC_CONFIG    TOPICS[12]

// ============ 时间间隔 ============
const unsigned long SENSOR_INTERVAL = 2000;   // 传感器读取间隔 2s
const unsigned long STATUS_INTERVAL = 30000;   // 状态上报间隔 30s
const unsigned long MQTT_RECONNECT_INTERVAL = 5000;  // MQTT重连间隔 5s

// ============ EEPROM 布局 ============
// offset 0:  CalibrationData (校准数据)
// offset 64: BrokerConfig    (MQTT Broker 配置)
#define EEPROM_SIZE        128
#define EEPROM_BROKER_OFFSET 64
#define BROKER_MAGIC 0xB00C0C

// ============ 校准数据（offset 0）============
struct CalibrationData {
    float tempOffset = 0.0;
    float humidOffset = 0.0;
    int lightMin = 0;
    int lightMax = 4095;
    uint32_t magic = 0xCA11001;
} calibration;

// ============ Broker 配置（offset 64）============
struct BrokerConfig {
    char ip[16];
    uint16_t port;
    uint32_t magic;
};

// 运行时 broker 地址：优先 EEPROM，其次默认值
char mqttBroker[16] = "";
int  mqttPort = MQTT_PORT_DEFAULT;

// ============ 联动规则配置 ============
struct LinkageConfig {
    float tempThresholdHigh = 28.0;
    float tempThresholdLow = 25.0;
    int lightThresholdDark = 1000;
    int lightThresholdDim = 2000;
    unsigned long motionTimeout = 30000;
} linkageCfg;

// ============ 全局对象 ============
WiFiClient espClient;
PubSubClient mqttClient(espClient);
DHT dht(DHT_PIN, DHT_TYPE);

// ============ 状态变量 ============
unsigned long lastSensorRead = 0;
unsigned long lastStatusReport = 0;
unsigned long lastMqttReconnectAttempt = 0;

int motionCount = 0;
bool lastMotionState = false;
bool ledState = false;
int ledBrightness = 0;
bool relayState = false;
bool autoMode = true;

unsigned long lastMotionTime = 0;
unsigned long bootTime = 0;

// 传感器数据缓存
struct SensorCache {
    float temperature;
    float humidity;
    int light;
    bool motion;
    int motion_count;
    float distance;
    bool tilt;
    bool led_state;
    int led_brightness;
    bool relay_state;
};
SensorCache lastSensorData = {0, 0, 0, false, 0, 0, false, false, 0, false};

// 系统健康指标
struct SystemHealth {
    int wifiReconnectCount = 0;
    int mqttReconnectCount = 0;
    int sensorReadErrors = 0;
    int watchdogResets = 0;
    unsigned long lastErrorCode = 0;
} health;

// ============ 函数声明 ============
void setupWiFi();
void reconnectMQTT();
void readAllSensors(SensorCache* data);
void autoLightControl(int lightValue, bool motion);
void linkageControl(float temperature, bool motion);
void publishAllData();
void publishStatus(const char* status);
void publishSensorValue(const char* topic, float value, const char* unit);
void mqttCallback(char* topic, byte* payload, unsigned int length);
void handleLEDCommand(const char* message);
void handleRelayCommand(const char* message);
void handleConfigCommand(const char* message);
void loadCalibration();
void saveCalibration();
void loadBrokerConfig();
void saveBrokerConfig();
void listenForSerialConfig();
void blinkLED(int times, int delayMs);
void setLED(int brightness);
void setRelay(bool on);
void checkSystemHealth();

// ============ 初始化 ============
void setup() {
    Serial.begin(115200);
    delay(1000);
    Serial.println();
    Serial.println("============================================");
    Serial.printf("  IoT Education Platform - ESP32 Firmware\n");
    Serial.printf("  Version: %s | Device: %s\n", FIRMWARE_VERSION, DEVICE_ID);
    Serial.println("============================================");

    bootTime = millis();

    // 引脚初始化
    pinMode(LED_PIN, OUTPUT);
    pinMode(RELAY_PIN, OUTPUT);
    pinMode(PIR_PIN, INPUT);
    pinMode(TILT_PIN, INPUT_PULLUP);
    pinMode(TRIG_PIN, OUTPUT);
    pinMode(ECHO_PIN, INPUT);
    pinMode(PHOTO_PIN, INPUT);
    pinMode(BUILTIN_LED, OUTPUT);

    digitalWrite(LED_PIN, LOW);
    digitalWrite(RELAY_PIN, LOW);
    digitalWrite(TRIG_PIN, LOW);
    digitalWrite(BUILTIN_LED, HIGH);

    // 初始化传感器
    dht.begin();

    // ── EEPROM 加载（校准 + Broker 配置）──
    EEPROM.begin(EEPROM_SIZE);
    loadCalibration();
    Serial.printf("Calibration: tempOff=%.1f, humidOff=%.1f\n",
        calibration.tempOffset, calibration.humidOffset);

    // 加载 broker 配置（EEPROM → 默认值）
    loadBrokerConfig();

    // ── Core 3.x WDT：用新 API 初始化 ──
    {
        esp_task_wdt_config_t wdt_cfg = {
            .timeout_ms = 60000,                      // 启动阶段 60s（WiFi 连接可能慢）
            .idle_core_mask = (1 << 0) | (1 << 1),    // 监视两个 idle 任务
            .trigger_panic = true
        };
        esp_task_wdt_reconfigure(&wdt_cfg);
        esp_task_wdt_add(NULL);  // 订阅 loopTask
    }

    // ── 串口配网（5 秒窗口）──
    listenForSerialConfig();

    // ── WiFi 连接 ──
    setupWiFi();

    // 连接成功后缩短 WDT 超时
    {
        esp_task_wdt_config_t wdt_cfg = {
            .timeout_ms = 15000,
            .idle_core_mask = (1 << 0) | (1 << 1),
            .trigger_panic = true
        };
        esp_task_wdt_reconfigure(&wdt_cfg);
    }

    // ── MQTT 设置 ──
    mqttClient.setServer(mqttBroker, mqttPort);
    mqttClient.setCallback(mqttCallback);
    mqttClient.setKeepAlive(60);
    mqttClient.setBufferSize(1024);

    digitalWrite(BUILTIN_LED, LOW);
    Serial.println("System initialized successfully!");
    blinkLED(3, 200);
}

// ============ 主循环 ============
void loop() {
    esp_task_wdt_reset();  // 喂狗
    unsigned long now = millis();

    // WiFi 检查与重连
    if (WiFi.status() != WL_CONNECTED) {
        digitalWrite(BUILTIN_LED, HIGH);
        setupWiFi();
        digitalWrite(BUILTIN_LED, LOW);
    }

    // MQTT 重连（非阻塞，带间隔控制）
    if (!mqttClient.connected() && (now - lastMqttReconnectAttempt >= MQTT_RECONNECT_INTERVAL)) {
        lastMqttReconnectAttempt = now;
        reconnectMQTT();
    }
    mqttClient.loop();

    // 定时读取传感器
    if (now - lastSensorRead >= SENSOR_INTERVAL) {
        lastSensorRead = now;
        readAllSensors(&lastSensorData);

        if (autoMode) {
            autoLightControl(lastSensorData.light, lastSensorData.motion);
            linkageControl(lastSensorData.temperature, lastSensorData.motion);
        }

        if (mqttClient.connected()) {
            publishAllData();
        }

        Serial.printf("[SENSOR] T:%.1f°C H:%.1f%% L:%d M:%d D:%.1fcm Ti:%d LED:%d Rel:%d Cnt:%d\n",
            lastSensorData.temperature, lastSensorData.humidity,
            lastSensorData.light, lastSensorData.motion,
            lastSensorData.distance, lastSensorData.tilt,
            ledState, relayState, motionCount);
    }

    // 定时上报状态
    if (now - lastStatusReport >= STATUS_INTERVAL) {
        lastStatusReport = now;
        if (mqttClient.connected()) {
            publishStatus("online");
        }
        checkSystemHealth();
        Serial.printf("[HEALTH] WifiRc:%d MqttRc:%d SenErr:%d WdtResets:%d Uptime:%lus\n",
            health.wifiReconnectCount, health.mqttReconnectCount,
            health.sensorReadErrors, health.watchdogResets,
            (now - bootTime) / 1000);
    }

    delay(10);
}

// ============ WiFi 连接（状态检查 + 双SSID + WDT 安全）============
void setupWiFi() {
    wl_status_t currentStatus = WiFi.status();

    if (currentStatus == WL_CONNECTED) {
        Serial.printf("WiFi already connected! IP: %s\n", WiFi.localIP().toString().c_str());
        return;
    }

    // 中间态（连接中/断开中等）→ 只等不重配，避免 "sta is connecting"
    if (currentStatus != WL_IDLE_STATUS && currentStatus != WL_DISCONNECTED) {
        Serial.printf("WiFi in state %d, waiting for settle...\n", currentStatus);
        int settleWait = 0;
        while (WiFi.status() != WL_CONNECTED && WiFi.status() != WL_DISCONNECTED && settleWait < 20) {
            esp_task_wdt_reset();
            delay(500);
            Serial.print("w");
            settleWait++;
        }
        if (WiFi.status() == WL_CONNECTED) {
            Serial.printf("\nWiFi settled! IP: %s\n", WiFi.localIP().toString().c_str());
            return;
        }
        Serial.println();
    }

    // 状态安全，配置 WiFi
    WiFi.mode(WIFI_STA);
    WiFi.setAutoReconnect(true);
    WiFi.persistent(true);

    // ── 主 WiFi ──
    Serial.printf("Connecting to WiFi: %s\n", WIFI_SSID);
    WiFi.begin(WIFI_SSID, WIFI_PASSWORD);

    int retry = 0;
    const int maxRetries = 120;  // 60s

    while (WiFi.status() != WL_CONNECTED && retry < maxRetries) {
        esp_task_wdt_reset();
        delay(500);
        Serial.print(".");
        retry++;
    }

    if (WiFi.status() == WL_CONNECTED) {
        Serial.printf("\nWiFi connected! IP: %s, RSSI: %d dBm\n",
            WiFi.localIP().toString().c_str(), WiFi.RSSI());
        health.wifiReconnectCount = 0;
        return;
    }

    // ── 备用 WiFi ──
    if (strlen(WIFI_BACKUP_SSID) > 0) {
        Serial.printf("\nPrimary WiFi failed. Trying backup: %s\n", WIFI_BACKUP_SSID);
        WiFi.disconnect(true);
        delay(1000);
        WiFi.begin(WIFI_BACKUP_SSID, WIFI_BACKUP_PASSWORD);

        retry = 0;
        while (WiFi.status() != WL_CONNECTED && retry < maxRetries) {
            esp_task_wdt_reset();
            delay(500);
            Serial.print(".");
            retry++;
        }

        if (WiFi.status() == WL_CONNECTED) {
            Serial.printf("\nBackup WiFi connected! IP: %s, RSSI: %d dBm\n",
                WiFi.localIP().toString().c_str(), WiFi.RSSI());
            health.wifiReconnectCount = 0;
            return;
        }
    }

    // 两个都失败
    Serial.printf("\nWiFi connection FAILED! Status: %d\n", WiFi.status());
    health.wifiReconnectCount++;
    delay(1000);
    ESP.restart();
}

// ============ MQTT 重连 ============
void reconnectMQTT() {
    if (mqttClient.connected()) return;

    int retry = 0;
    while (!mqttClient.connected() && retry < 3) {
        Serial.print("MQTT connecting...");
        if (mqttClient.connect(MQTT_CLIENT_ID)) {
            Serial.println("connected!");
            mqttClient.subscribe(TOPIC_LED_CMD);
            mqttClient.subscribe(TOPIC_RELAY_CMD);
            mqttClient.subscribe(TOPIC_CONFIG);
            publishStatus("online");
            health.mqttReconnectCount = 0;
        } else {
            Serial.printf("failed (rc=%d), retry %d/3\n", mqttClient.state(), retry + 1);
            esp_task_wdt_reset();
            delay(1000);
            retry++;
            health.mqttReconnectCount++;
        }
    }
}

// ============ 传感器读取 ============
void readAllSensors(SensorCache* data) {
    // DHT11
    int dhtRetries = 3;
    while (dhtRetries > 0) {
        data->humidity = dht.readHumidity();
        data->temperature = dht.readTemperature();
        if (!isnan(data->temperature) && !isnan(data->humidity)) break;
        dhtRetries--;
        delay(100);
    }
    if (isnan(data->temperature) || isnan(data->humidity)) {
        data->temperature = 0; data->humidity = 0;
        health.sensorReadErrors++;
    } else {
        data->temperature += calibration.tempOffset;
        data->humidity += calibration.humidOffset;
    }

    // 光敏
    long lightSum = 0;
    for (int i = 0; i < 5; i++) { lightSum += analogRead(PHOTO_PIN); delay(2); }
    data->light = lightSum / 5;

    // PIR
    data->motion = digitalRead(PIR_PIN) == HIGH;
    if (data->motion && !lastMotionState) motionCount++;
    lastMotionState = data->motion;
    data->motion_count = motionCount;

    // 超声波
    digitalWrite(TRIG_PIN, LOW); delayMicroseconds(2);
    digitalWrite(TRIG_PIN, HIGH); delayMicroseconds(10);
    digitalWrite(TRIG_PIN, LOW);
    long duration = pulseIn(ECHO_PIN, HIGH, 30000);
    if (duration == 0) { data->distance = -1; health.sensorReadErrors++; }
    else { data->distance = duration * 0.034 / 2; if (data->distance > 400) data->distance = 400; }

    // 倾斜
    data->tilt = digitalRead(TILT_PIN) == HIGH;

    // 执行器状态
    data->led_state = ledState;
    data->led_brightness = ledBrightness;
    data->relay_state = relayState;
}

// ============ 自动控制 ============
void autoLightControl(int lightValue, bool motion) {
    if (!autoMode) return;
    if (lightValue < linkageCfg.lightThresholdDark && motion) setLED(255);
    else if (lightValue < linkageCfg.lightThresholdDark) setLED(128);
    else if (lightValue < linkageCfg.lightThresholdDim) setLED(64);
    else setLED(0);
}

void linkageControl(float temperature, bool motion) {
    if (!autoMode) return;
    if (motion) lastMotionTime = millis();
    bool timeout = (millis() - lastMotionTime) > linkageCfg.motionTimeout;
    if (temperature > linkageCfg.tempThresholdHigh && motion) setRelay(true);
    else if (temperature < linkageCfg.tempThresholdLow || timeout) setRelay(false);
}

// ============ 执行器 ============
void setLED(int brightness) {
    ledBrightness = constrain(brightness, 0, 255);
    analogWrite(LED_PIN, ledBrightness);
    ledState = (ledBrightness > 0);
    if (mqttClient.connected()) {
        StaticJsonDocument<128> doc;
        doc["device_id"] = DEVICE_ID; doc["state"] = ledState; doc["brightness"] = ledBrightness;
        char buf[128]; serializeJson(doc, buf);
        mqttClient.publish(TOPIC_LED_STATUS, buf);
    }
}

void setRelay(bool on) {
    relayState = on;
    digitalWrite(RELAY_PIN, on ? HIGH : LOW);
    if (mqttClient.connected()) {
        StaticJsonDocument<128> doc;
        doc["device_id"] = DEVICE_ID; doc["state"] = relayState;
        char buf[128]; serializeJson(doc, buf);
        mqttClient.publish(TOPIC_RELAY_STATUS, buf);
    }
}

// ============ MQTT 发布 ============
void publishAllData() {
    StaticJsonDocument<512> doc;
    doc["device_id"] = DEVICE_ID; doc["timestamp"] = millis(); doc["firmware"] = FIRMWARE_VERSION;
    JsonObject data = doc.createNestedObject("data");
    data["temperature"] = round(lastSensorData.temperature * 10) / 10.0;
    data["humidity"] = round(lastSensorData.humidity * 10) / 10.0;
    data["light"] = lastSensorData.light;
    data["motion"] = lastSensorData.motion;
    data["motion_count"] = lastSensorData.motion_count;
    data["distance"] = round(lastSensorData.distance * 10) / 10.0;
    data["tilt"] = lastSensorData.tilt;
    data["led_state"] = lastSensorData.led_state;
    data["led_brightness"] = lastSensorData.led_brightness;
    data["relay_state"] = lastSensorData.relay_state;
    data["auto_mode"] = autoMode;
    char buffer[512]; serializeJson(doc, buffer);
    mqttClient.publish(TOPIC_DATA, buffer);
}

void publishStatus(const char* status) {
    StaticJsonDocument<256> doc;
    doc["device_id"] = DEVICE_ID; doc["status"] = status; doc["firmware"] = FIRMWARE_VERSION;
    doc["uptime"] = millis(); doc["rssi"] = WiFi.RSSI();
    doc["ip"] = WiFi.localIP().toString(); doc["free_heap"] = ESP.getFreeHeap();
    doc["health"] = health.watchdogResets;
    char buffer[256]; serializeJson(doc, buffer);
    mqttClient.publish(TOPIC_STATUS, buffer);
}

void publishSensorValue(const char* topic, float value, const char* unit) {
    StaticJsonDocument<128> doc;
    doc["device_id"] = DEVICE_ID; doc["value"] = value; doc["unit"] = unit; doc["timestamp"] = millis();
    char buffer[128]; serializeJson(doc, buffer);
    mqttClient.publish(topic, buffer);
}

// ============ MQTT 回调 ============
void mqttCallback(char* topic, byte* payload, unsigned int length) {
    char message[256];
    unsigned int copyLen = min(length, (unsigned int)255);
    memcpy(message, payload, copyLen); message[copyLen] = '\0';
    Serial.printf("MQTT RX [%s]: %s\n", topic, message);
    if (strcmp(topic, TOPIC_LED_CMD) == 0) handleLEDCommand(message);
    else if (strcmp(topic, TOPIC_RELAY_CMD) == 0) handleRelayCommand(message);
    else if (strcmp(topic, TOPIC_CONFIG) == 0) handleConfigCommand(message);
}

void handleLEDCommand(const char* message) {
    StaticJsonDocument<128> doc;
    if (deserializeJson(doc, message)) return;
    String cmd = doc["cmd"] | "";
    int brightness = doc["brightness"] | ledBrightness;
    if (cmd == "on") { autoMode = false; setLED(brightness > 0 ? brightness : 255); }
    else if (cmd == "off") { autoMode = false; setLED(0); }
    else if (cmd == "auto") { autoMode = true; }
    else if (cmd == "set_brightness") { autoMode = false; setLED(brightness); }
}

void handleRelayCommand(const char* message) {
    StaticJsonDocument<128> doc;
    if (deserializeJson(doc, message)) return;
    String cmd = doc["cmd"] | "";
    if (cmd == "on") { autoMode = false; setRelay(true); }
    else if (cmd == "off") { autoMode = false; setRelay(false); }
    else if (cmd == "auto") { autoMode = true; }
}

void handleConfigCommand(const char* message) {
    StaticJsonDocument<256> doc;
    if (deserializeJson(doc, message)) { Serial.println("Config JSON parse error"); return; }
    if (doc.containsKey("temp_threshold_high")) linkageCfg.tempThresholdHigh = doc["temp_threshold_high"];
    if (doc.containsKey("temp_threshold_low")) linkageCfg.tempThresholdLow = doc["temp_threshold_low"];
    if (doc.containsKey("light_threshold_dark")) linkageCfg.lightThresholdDark = doc["light_threshold_dark"];
    if (doc.containsKey("light_threshold_dim")) linkageCfg.lightThresholdDim = doc["light_threshold_dim"];
    if (doc.containsKey("motion_timeout")) linkageCfg.motionTimeout = doc["motion_timeout"];
    if (doc.containsKey("temp_offset")) { calibration.tempOffset = doc["temp_offset"]; saveCalibration(); }
    if (doc.containsKey("humid_offset")) { calibration.humidOffset = doc["humid_offset"]; saveCalibration(); }
    if (doc.containsKey("reset_counter") && doc["reset_counter"]) motionCount = 0;
    Serial.println("Configuration updated via MQTT");
    StaticJsonDocument<128> resp;
    resp["device_id"] = DEVICE_ID; resp["config_updated"] = true;
    char buf[128]; serializeJson(resp, buf);
    mqttClient.publish(TOPIC_CONFIG, buf);
}

// ============ EEPROM 管理 ============
void loadCalibration() {
    EEPROM.get(0, calibration);
    if (calibration.magic != 0xCA11001) {
        calibration.tempOffset = 0.0; calibration.humidOffset = 0.0;
        calibration.lightMin = 0; calibration.lightMax = 4095;
        calibration.magic = 0xCA11001;
        saveCalibration();
    }
}

void saveCalibration() {
    EEPROM.put(0, calibration);
    EEPROM.commit();
}

void loadBrokerConfig() {
    BrokerConfig cfg;
    EEPROM.get(EEPROM_BROKER_OFFSET, cfg);
    if (cfg.magic == BROKER_MAGIC && strlen(cfg.ip) > 0) {
        strncpy(mqttBroker, cfg.ip, 15);
        mqttBroker[15] = '\0';
        mqttPort = cfg.port;
    } else {
        // 首次启动：使用硬编码默认值
        strncpy(mqttBroker, MQTT_BROKER_DEFAULT, 15);
        mqttPort = MQTT_PORT_DEFAULT;
    }
}

void saveBrokerConfig() {
    BrokerConfig cfg;
    memset(&cfg, 0, sizeof(cfg));
    strncpy(cfg.ip, mqttBroker, 15);
    cfg.ip[15] = '\0';
    cfg.port = mqttPort;
    cfg.magic = BROKER_MAGIC;
    EEPROM.put(EEPROM_BROKER_OFFSET, cfg);
    EEPROM.commit();
}

// ============ 串口配网 ============
void listenForSerialConfig() {
    // 打印当前配置来源
    BrokerConfig stored;
    EEPROM.get(EEPROM_BROKER_OFFSET, stored);
    Serial.printf("Broker: %s:%d", mqttBroker, mqttPort);
    if (stored.magic == BROKER_MAGIC) {
        Serial.println(" (EEPROM)");
    } else {
        Serial.println(" (default)");
    }
    Serial.println("Send 'broker=IP[:PORT]' within 5s to reconfigure...");

    String input = "";
    unsigned long start = millis();

    while (millis() - start < 5000) {
        while (Serial.available()) {
            char c = Serial.read();
            if (c == '\n' || c == '\r') {
                input.trim();
                if (input.length() > 0) {
                    processBrokerCommand(input);
                    input = "";
                }
            } else {
                input += c;
            }
        }
        delay(5);
    }

    // 处理缓冲区残留
    input.trim();
    if (input.length() > 0) {
        processBrokerCommand(input);
    }
}

void processBrokerCommand(String input) {
    if (!input.startsWith("broker=")) {
        Serial.printf("Unknown: %s\n", input.c_str());
        return;
    }

    String addr = input.substring(7);
    addr.trim();
    if (addr.length() == 0) {
        Serial.println("Usage: broker=IP[:PORT]  e.g. broker=192.168.31.75:1883");
        return;
    }

    int colonPos = addr.indexOf(':');
    if (colonPos > 0) {
        strncpy(mqttBroker, addr.substring(0, colonPos).c_str(), 15);
        mqttPort = addr.substring(colonPos + 1).toInt();
    } else {
        strncpy(mqttBroker, addr.c_str(), 15);
        // 端口保持原值
    }
    mqttBroker[15] = '\0';

    if (mqttPort < 1 || mqttPort > 65535) {
        mqttPort = MQTT_PORT_DEFAULT;
    }

    saveBrokerConfig();
    Serial.printf(">>> Broker saved: %s:%d (will use after restart)\n", mqttBroker, mqttPort);
}

// ============ 系统健康检查 ============
void checkSystemHealth() {
    if (ESP.getFreeHeap() < 20000) {
        Serial.printf("[HEALTH] WARNING: Low memory! Free heap: %u bytes\n", ESP.getFreeHeap());
    }
    int rssi = WiFi.RSSI();
    if (rssi < -80) {
        Serial.printf("[HEALTH] WARNING: Poor WiFi signal! RSSI: %d dBm\n", rssi);
    }
    if (health.sensorReadErrors > 100) {
        Serial.printf("[HEALTH] WARNING: High sensor read errors: %d\n", health.sensorReadErrors);
    }
}

// ============ 辅助 ============
void blinkLED(int times, int delayMs) {
    for (int i = 0; i < times; i++) {
        digitalWrite(BUILTIN_LED, HIGH); delay(delayMs);
        digitalWrite(BUILTIN_LED, LOW);  delay(delayMs);
    }
}
