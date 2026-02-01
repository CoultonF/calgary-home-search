#!/bin/bash
echo "=== API base URL / axios / fetch config ==="
grep -oP '"https?://[^"]*housesigma[^"]*api[^"]*"' /tmp/hs_bundle.js | sort -u | head -20

echo ""
echo "=== baseURL / base_url ==="
grep -oP '.{0,50}base[Uu]rl.{0,80}' /tmp/hs_bundle.js | head -20

echo ""
echo "=== mapsearchv3 context ==="
grep -oP '.{0,100}mapsearchv3.{0,100}' /tmp/hs_bundle.js | head -10

echo ""
echo "=== /search/ paths ==="
grep -oP '"/search/[^"]*"' /tmp/hs_bundle.js | sort -u | head -20

echo ""
echo "=== member/auth paths ==="
grep -oP '"/member/[^"]*"' /tmp/hs_bundle.js | sort -u | head -20
grep -oP '"/user/[^"]*"' /tmp/hs_bundle.js | sort -u | head -20
grep -oP '"/auth/[^"]*"' /tmp/hs_bundle.js | sort -u | head -20

echo ""
echo "=== post request patterns ==="
grep -oP '\.post\([^)]{10,80}\)' /tmp/hs_bundle.js | head -20
