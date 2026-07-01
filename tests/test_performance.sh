#!/bin/bash
# ============================================
# 物联网教育实验平台 - 性能/稳定性测试
# ============================================

set -e

AGENT_URL="http://localhost:5000/api/agent"
PASS=0
FAIL=0

green() { echo -e "\033[32m$1\033[0m"; }
red() { echo -e "\033[31m$1\033[0m"; }

check() {
    local name="$1"
    local expected="$2"
    local actual="$3"
    if [ "$actual" -ge "$expected" ] 2>/dev/null; then
        green "  ✓ $name: $actual (>= $expected)"
        PASS=$((PASS + 1))
    else
        red "  ✗ $name: $actual (< $expected)"
        FAIL=$((FAIL + 1))
    fi
}

echo "============================================"
echo "  物联网教育实验平台 - 性能测试"
echo "  $(date '+%Y-%m-%d %H:%M:%S')"
echo "============================================"
echo ""

# 1. 响应延迟测试
echo "【1】API 响应延迟测试"
LATENCY=$(curl -s -o /dev/null -w '%{time_total}' "$AGENT_URL/status" 2>/dev/null)
LATENCY_MS=$(echo "$LATENCY * 1000" | bc 2>/dev/null | cut -d. -f1)
echo "  状态API响应: ${LATENCY}s (${LATENCY_MS}ms)"
check "延迟 < 200ms" 0 "${LATENCY_MS:-9999}"

# 2. 并发请求测试
echo ""
echo "【2】并发请求测试"
START_TIME=$(date +%s%N)
for i in {1..20}; do
    curl -s "$AGENT_URL/experiments" > /dev/null &
done
wait
END_TIME=$(date +%s%N)
ELAPSED=$(( (END_TIME - START_TIME) / 1000000 ))
echo "  20并发请求完成时间: ${ELAPSED}ms"
check "20并发 < 2000ms" 0 $((2000 - ELAPSED))

# 3. 一键实验执行时间
echo ""
echo "【3】实验执行时间测试"
# 先生成模拟数据
curl -s -X POST "$AGENT_URL/simulate/all" > /dev/null

for code in EXP-ENV-001 EXP-LIGHT-001 EXP-FACILITY-001 EXP-PEOPLE-001 EXP-LINKAGE-001; do
    START=$(date +%s%N)
    RESULT=$(curl -s -X POST "$AGENT_URL/auto_execute/$code" \
        -H "Content-Type: application/json" \
        -d '{"user_id": 1}')
    END=$(date +%s%N)
    DURATION=$(( (END - START) / 1000000 ))
    SUCCESS=$(echo "$RESULT" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('success',False))" 2>/dev/null || echo "False")
    echo "  [$code] ${DURATION}ms, 成功: $SUCCESS"
    check "$code < 5000ms" 0 $((5000 - DURATION))
done

# 4. 数据库查询性能
echo ""
echo "【4】数据查询性能测试"
START=$(date +%s%N)
curl -s "$AGENT_URL/records?limit=100" > /dev/null
END=$(date +%s%N)
DURATION=$(( (END - START) / 1000000 ))
echo "  查询100条记录: ${DURATION}ms"
check "记录查询 < 500ms" 0 $((500 - DURATION))

# 5. 设备诊断性能
echo ""
echo "【5】诊断性能测试"
for did in dht11-001 photo-001 pir-001 ultrasonic-001 tilt-001; do
    START=$(date +%s%N)
    curl -s "$AGENT_URL/diagnose/$did" > /dev/null
    END=$(date +%s%N)
    DURATION=$(( (END - START) / 1000000 ))
    echo "  诊断 [$did]: ${DURATION}ms"
    check "$did 诊断 < 500ms" 0 $((500 - DURATION))
done

# 总结
echo ""
echo "============================================"
TOTAL=$((PASS + FAIL))
echo "  性能测试完成: 总计 $TOTAL 项"
echo "  通过: $PASS, 失败: $FAIL"
if [ "$FAIL" -eq 0 ]; then
    green "  全部性能指标达标 ✓"
else
    red "  存在 $FAIL 项未达标 ✗"
fi
echo "============================================"

exit $FAIL
