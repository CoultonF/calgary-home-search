#!/bin/bash
echo "=== H.post / H = / H.create ==="
grep -oP '.{0,80}const H.{0,120}' /tmp/hs_bundle.js | head -10
grep -oP 'H=.{0,120}' /tmp/hs_bundle.js | head -10

echo ""
echo "=== axios.create / fetch config ==="
grep -oP '.{0,50}create\({.{0,200}' /tmp/hs_bundle.js | grep -i 'base\|url\|host' | head -10

echo ""
echo "=== housesigma.com/api ==="
grep -oP '"https?://[^"]*housesigma\.com[^"]*"' /tmp/hs_bundle.js | sort -u | head -20

echo ""
echo "=== init/accesstoken ==="
grep -oP '.{0,100}accesstoken.{0,100}' /tmp/hs_bundle.js | head -10

echo ""
echo "=== init/app ==="
grep -oP '.{0,60}init/app.{0,100}' /tmp/hs_bundle.js | head -5

echo ""
echo "=== signin context ==="
grep -oP '.{0,80}signin.{0,80}' /tmp/hs_bundle.js | head -10

echo ""
echo "=== GATEWAY / api gateway ==="
grep -oiP '.{0,50}gateway.{0,80}' /tmp/hs_bundle.js | head -10

echo ""
echo "=== env / config with URLs ==="
grep -oP '.{0,30}(API_URL|API_BASE|VITE_|GATEWAY).{0,100}' /tmp/hs_bundle.js | head -15
