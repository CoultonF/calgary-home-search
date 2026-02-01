#!/bin/bash
# Find the Vr function (encrypt) and Hr function (counter)
echo "=== Vr function ==="
grep -oP '.{0,30}(function Vr|async function Vr|const Vr=|Vr=async).{0,500}' /tmp/hs_bundle.js | head -5

echo ""
echo "=== Hr function ==="
grep -oP '.{0,30}(function Hr|async function Hr|const Hr=|Hr=async).{0,500}' /tmp/hs_bundle.js | head -5

echo ""
echo "=== crypto / AES ==="
grep -oP '.{0,100}(AES|aes|crypto\.subtle|importKey).{0,200}' /tmp/hs_bundle.js | head -10

echo ""
echo "=== encrypt function ==="
grep -oP '.{0,50}encrypt.{0,300}' /tmp/hs_bundle.js | grep -i 'key\|aes\|ctr\|counter\|iv' | head -10

echo ""
echo "=== Oa function (hex encode) ==="
grep -oP '.{0,20}function Oa.{0,200}' /tmp/hs_bundle.js | head -3

echo ""
echo "=== et_payload construction ==="
grep -oP '.{0,200}et_payload.{0,200}' /tmp/hs_bundle.js | head -5
