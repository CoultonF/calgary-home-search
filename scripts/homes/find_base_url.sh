#!/bin/bash
echo "=== Qe definition ==="
grep -oP '.{0,20}Qe\s*=\s*\{.{0,300}' /tmp/hs_bundle.js | head -5
grep -oP 'Qe\.base_url.{0,100}' /tmp/hs_bundle.js | head -10

echo ""
echo "=== base_url definition ==="
grep -oP 'base_url\s*[:=].{0,200}' /tmp/hs_bundle.js | head -10

echo ""
echo "=== dgw.housesigma ==="
grep -oP '.{0,100}dgw.housesigma.{0,100}' /tmp/hs_bundle.js | head -5

echo ""
echo "=== realAgentServicesBaseUrl ==="
grep -oP '.{0,100}realAgentServicesBaseUrl.{0,100}' /tmp/hs_bundle.js | head -5

echo ""
echo "=== token/auth in signin ==="
grep -oP '.{0,50}accessToken.{0,80}' /tmp/hs_bundle.js | head -10

echo ""
echo "=== token assignment after signin ==="
grep -oP '.{0,100}signin.{0,200}' /tmp/hs_bundle.js | grep -i 'token\|access' | head -5
