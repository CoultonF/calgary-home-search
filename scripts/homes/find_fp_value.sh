#!/bin/bash
echo "=== fp definition ==="
grep -oP '(fp|gp|vp|yp|wp|bp|Ep)\s*=\s*"[^"]*"' /tmp/hs_bundle.js | head -20

echo ""
echo "=== context around fp = ==="
grep -oP '.{0,30}fp=.{0,60}' /tmp/hs_bundle.js | grep -i 'http\|url\|sigma\|api' | head -10

echo ""
echo "=== HS-Client headers ==="
grep -oP '.{0,50}HS-Client.{0,100}' /tmp/hs_bundle.js | head -5

echo ""
echo "=== all housesigma.com URLs with path ==="
grep -oP '"https://housesigma\.com/[^"]{1,50}"' /tmp/hs_bundle.js | sort -u | head -20

echo ""
echo "=== variables before Qe ==="
grep -oP '.{0,500}var Qe=' /tmp/hs_bundle.js | grep -oP '[a-z]p="[^"]*"' | head -20
